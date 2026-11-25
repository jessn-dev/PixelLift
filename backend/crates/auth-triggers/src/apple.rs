//! Verifying a Sign in with Apple identity token (Epic 1b design, "Sign in
//! with Apple").
//!
//! The app gets the token from the native Face ID sheet and sends it to
//! Cognito: with `SignUp` the first time, as the custom-auth answer after
//! that. Checks: RS256 signature against Apple's published keys, `iss` =
//! Apple, `aud` = the app's bundle ID, not expired, and `nonce` = SHA-256 of
//! the raw nonce the app kept (so a token can't be replayed from elsewhere).

use std::time::{Duration, Instant};

use jsonwebtoken::jwk::JwkSet;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode, decode_header};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use tokio::sync::Mutex;

pub const APPLE_ISSUER: &str = "https://appleid.apple.com";
pub const APPLE_KEYS_URL: &str = "https://appleid.apple.com/auth/keys";

/// What a verified token says.
#[derive(Debug, PartialEq, Eq)]
pub struct AppleIdentity {
    /// Apple's stable user ID for this app team. Becomes the Cognito username.
    pub sub: String,
    /// The real address or a Hide My Email relay; may be absent after sign-up.
    pub email: Option<String>,
    pub email_verified: bool,
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppleError {
    Malformed,
    UnknownKey,
    BadSignatureOrClaims,
    Expired,
    NonceMismatch,
    KeysUnavailable,
}

#[derive(Deserialize)]
struct Claims {
    sub: String,
    nonce: Option<String>,
    email: Option<String>,
    /// Apple sends `true` or `"true"`.
    email_verified: Option<serde_json::Value>,
}

/// Where Apple's signing keys come from: fetched (cached) in the Lambda, fixed
/// in tests.
pub trait KeySource {
    /// The key set; `refresh` asks for a fresh copy (an unknown `kid` may mean
    /// Apple rotated its keys).
    fn keys(
        &self,
        refresh: bool,
    ) -> impl std::future::Future<Output = Result<JwkSet, AppleError>> + Send;
}

/// Lowercase hex SHA-256, the form the app puts in `request.nonce`.
pub fn sha256_hex(s: &str) -> String {
    Sha256::digest(s.as_bytes())
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

pub async fn verify<K: KeySource>(
    keys: &K,
    token: &str,
    audience: &str,
    raw_nonce: &str,
) -> Result<AppleIdentity, AppleError> {
    let header = decode_header(token).map_err(|_| AppleError::Malformed)?;
    if header.alg != Algorithm::RS256 {
        return Err(AppleError::Malformed);
    }
    let kid = header.kid.ok_or(AppleError::Malformed)?;
    let mut set = keys.keys(false).await?;
    if set.find(&kid).is_none() {
        set = keys.keys(true).await?;
    }
    let jwk = set.find(&kid).ok_or(AppleError::UnknownKey)?;
    let key = DecodingKey::from_jwk(jwk).map_err(|_| AppleError::UnknownKey)?;

    let mut v = Validation::new(Algorithm::RS256);
    v.set_issuer(&[APPLE_ISSUER]);
    v.set_audience(&[audience]);
    v.leeway = 60;
    let data = decode::<Claims>(token, &key, &v).map_err(|e| match e.kind() {
        jsonwebtoken::errors::ErrorKind::ExpiredSignature => AppleError::Expired,
        _ => AppleError::BadSignatureOrClaims,
    })?;
    let claims = data.claims;
    if raw_nonce.is_empty() || claims.nonce.as_deref() != Some(sha256_hex(raw_nonce).as_str()) {
        return Err(AppleError::NonceMismatch);
    }
    if claims.sub.is_empty() {
        return Err(AppleError::BadSignatureOrClaims);
    }
    let email_verified = match claims.email_verified {
        Some(serde_json::Value::Bool(b)) => b,
        Some(serde_json::Value::String(s)) => s == "true",
        _ => false,
    };
    Ok(AppleIdentity {
        sub: claims.sub,
        email: claims.email,
        email_verified,
    })
}

/// Apple's keys over HTTPS, cached for an hour; refreshed at most once a minute.
pub struct AppleKeys {
    client: reqwest::Client,
    cache: Mutex<Option<(JwkSet, Instant)>>,
}

impl Default for AppleKeys {
    fn default() -> Self {
        AppleKeys {
            client: reqwest::Client::builder()
                .timeout(Duration::from_secs(3))
                .build()
                .expect("HTTP client"),
            cache: Mutex::new(None),
        }
    }
}

impl KeySource for AppleKeys {
    async fn keys(&self, refresh: bool) -> Result<JwkSet, AppleError> {
        let mut cache = self.cache.lock().await;
        if let Some((set, at)) = cache.as_ref() {
            let age = at.elapsed();
            let fresh = age < Duration::from_secs(3600);
            let recently = age < Duration::from_secs(60);
            if (fresh && !refresh) || (refresh && recently) {
                return Ok(set.clone());
            }
        }
        let set: JwkSet = self
            .client
            .get(APPLE_KEYS_URL)
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(|_| AppleError::KeysUnavailable)?
            .json()
            .await
            .map_err(|_| AppleError::KeysUnavailable)?;
        *cache = Some((set.clone(), Instant::now()));
        Ok(set)
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use jsonwebtoken::{EncodingKey, Header, encode};
    use serde_json::json;
    use std::time::{SystemTime, UNIX_EPOCH};

    pub const AUD: &str = "io.github.jessn-dev.WorkoutApp";
    pub const NONCE: &str = "raw-nonce-123";

    pub struct FixedKeys(pub JwkSet);

    impl KeySource for FixedKeys {
        async fn keys(&self, _refresh: bool) -> Result<JwkSet, AppleError> {
            Ok(self.0.clone())
        }
    }

    pub fn keys() -> FixedKeys {
        FixedKeys(serde_json::from_str(include_str!("testdata/test_apple_jwks.json")).unwrap())
    }

    fn now() -> u64 {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_secs()
    }

    /// A fake Apple token signed with the test key; `overrides` replace claims.
    pub fn token(sub: &str, overrides: serde_json::Value) -> String {
        let mut claims = json!({
            "iss": APPLE_ISSUER, "aud": AUD, "sub": sub,
            "iat": now(), "exp": now() + 600,
            "nonce": sha256_hex(NONCE),
            "email": "abc123@privaterelay.appleid.com", "email_verified": "true",
        });
        for (k, v) in overrides.as_object().unwrap() {
            if v.is_null() {
                claims.as_object_mut().unwrap().remove(k);
            } else {
                claims[k] = v.clone();
            }
        }
        let mut header = Header::new(Algorithm::RS256);
        header.kid = Some("apple-test-kid".into());
        let key = EncodingKey::from_rsa_pem(include_bytes!("testdata/test_rsa_key.pem")).unwrap();
        encode(&header, &claims, &key).unwrap()
    }

    const SUB: &str = "001234.abcdef0123456789.1234";

    #[tokio::test]
    async fn a_valid_token_gives_the_apple_identity() {
        let id = verify(&keys(), &token(SUB, json!({})), AUD, NONCE)
            .await
            .unwrap();
        assert_eq!(id.sub, SUB);
        assert_eq!(id.email.as_deref(), Some("abc123@privaterelay.appleid.com"));
        assert!(id.email_verified);
    }

    #[tokio::test]
    async fn email_verified_may_be_a_bool_and_email_may_be_absent() {
        let t = token(SUB, json!({"email_verified": true}));
        assert!(
            verify(&keys(), &t, AUD, NONCE)
                .await
                .unwrap()
                .email_verified
        );
        let t = token(SUB, json!({"email": null, "email_verified": null}));
        let id = verify(&keys(), &t, AUD, NONCE).await.unwrap();
        assert_eq!((id.email, id.email_verified), (None, false));
    }

    #[tokio::test]
    async fn wrong_claims_are_refused() {
        let cases = [
            (
                json!({"iss": "https://evil.example"}),
                AppleError::BadSignatureOrClaims,
            ),
            (
                json!({"aud": "com.other.app"}),
                AppleError::BadSignatureOrClaims,
            ),
            (json!({"exp": now() - 3600}), AppleError::Expired),
            (
                json!({"nonce": sha256_hex("other")}),
                AppleError::NonceMismatch,
            ),
            (json!({"nonce": null}), AppleError::NonceMismatch),
        ];
        for (overrides, want) in cases {
            let r = verify(&keys(), &token(SUB, overrides.clone()), AUD, NONCE).await;
            assert_eq!(r, Err(want), "{overrides}");
        }
    }

    #[tokio::test]
    async fn an_empty_raw_nonce_is_refused() {
        let r = verify(&keys(), &token(SUB, json!({})), AUD, "").await;
        assert_eq!(r, Err(AppleError::NonceMismatch));
    }

    #[tokio::test]
    async fn a_tampered_token_or_unknown_key_is_refused() {
        let t = token(SUB, json!({}));
        let other = token("someone-else", json!({}));
        let mut parts: Vec<&str> = t.split('.').collect();
        parts[1] = other.split('.').nth(1).unwrap();
        assert_eq!(
            verify(&keys(), &parts.join("."), AUD, NONCE).await,
            Err(AppleError::BadSignatureOrClaims)
        );
        let empty = FixedKeys(serde_json::from_str(r#"{"keys":[]}"#).unwrap());
        assert_eq!(
            verify(&empty, &t, AUD, NONCE).await,
            Err(AppleError::UnknownKey)
        );
        assert_eq!(
            verify(&keys(), "garbage", AUD, NONCE).await,
            Err(AppleError::Malformed)
        );
    }

    #[test]
    fn the_nonce_hash_matches_the_app() {
        // Same vector as the Swift test (FIPS 180-2 "abc").
        assert_eq!(
            sha256_hex("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }
}
