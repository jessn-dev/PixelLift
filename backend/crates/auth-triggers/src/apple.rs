//! Verifying a Sign in with Apple identity token.
//!
//! The app gets the token from the native Face ID sheet
//! ([`ASAuthorizationAppleIDCredential.identityToken`]) and sends it to
//! Cognito: with `SignUp` the first time, as the custom-auth answer after
//! that (see the [crate docs](crate)). [`verify`] checks, as Apple documents in
//! [Verifying a user]:
//!
//! * the RS256 signature against Apple's published keys ([`APPLE_KEYS_URL`]),
//! * `iss` = [`APPLE_ISSUER`], `aud` = the app's bundle ID, not expired,
//! * `nonce` = [`sha256_hex`] of the raw nonce the app kept, so a token
//!   captured elsewhere can't be replayed.
//!
//! The app side that sets the nonce is `SignInView` in
//! [`ios/…/Features/SignIn/SignInView.swift`]. Design: ["Sign in with Apple"].
//!
//! [`ASAuthorizationAppleIDCredential.identityToken`]: https://developer.apple.com/documentation/authenticationservices/asauthorizationappleidcredential/identitytoken
//! [Verifying a user]: https://developer.apple.com/documentation/sign_in_with_apple/sign_in_with_apple_rest_api/verifying_a_user
//! [`ios/…/Features/SignIn/SignInView.swift`]: https://github.com/jessn-dev/PixelLift/blob/main/ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
//! ["Sign in with Apple"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#identity-and-sign-in-d1-d3

use std::time::{Duration, SystemTime};

use jsonwebtoken::jwk::JwkSet;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode, decode_header};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use tokio::sync::Mutex;

/// The `iss` of every Apple identity token.
pub const APPLE_ISSUER: &str = "https://appleid.apple.com";

/// Apple's public signing keys, as a [JWK set](https://datatracker.ietf.org/doc/html/rfc7517).
/// Fetched by [`AppleKeys`].
pub const APPLE_KEYS_URL: &str = "https://appleid.apple.com/auth/keys";

/// What a verified token says.
#[derive(Debug, PartialEq, Eq)]
pub struct AppleIdentity {
    /// Apple's stable user ID for this app team. Becomes the Cognito username.
    pub sub: String,
    /// The real address or a Hide My Email relay; may be absent after sign-up.
    pub email: Option<String>,
    /// Whether Apple says the email is verified (a relay address always is).
    pub email_verified: bool,
}

/// Why [`verify`] refused a token.
#[derive(Debug, PartialEq, Eq)]
pub enum AppleError {
    /// Not a JWT, not RS256, or no `kid` in the header.
    Malformed,
    /// No Apple key with the header's `kid`, even after a refresh.
    UnknownKey,
    /// Bad signature, wrong `iss` or `aud`, or an empty `sub`.
    BadSignatureOrClaims,
    /// Past `exp` (more than 60 s, the allowed clock skew).
    Expired,
    /// The `nonce` claim is missing or is not the hash of the raw nonce.
    NonceMismatch,
    /// Apple's keys could not be fetched (network or HTTP error).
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

/// Lowercase hex SHA-256, the form the app puts in `request.nonce` (Apple then
/// copies it into the token's `nonce` claim).
///
/// ```
/// use auth_triggers::apple::sha256_hex;
/// // FIPS 180-2 test vector; the Swift app's test uses the same one.
/// assert_eq!(sha256_hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
/// ```
pub fn sha256_hex(s: &str) -> String {
    Sha256::digest(s.as_bytes())
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

/// Verifies an Apple identity token for `audience` (the bundle ID) and the
/// app's `raw_nonce`, and returns who it is.
///
/// Looks the header's `kid` up in `keys`; if it is missing, asks once for a
/// refreshed set (Apple may have rotated keys).
///
/// # Errors
///
/// An [`AppleError`] for the first failed check.
///
/// # Examples
///
/// ```
/// use auth_triggers::apple::{verify, AppleError, KeySource};
/// use jsonwebtoken::jwk::JwkSet;
///
/// struct NoKeys;
/// impl KeySource for NoKeys {
///     async fn keys(&self, _refresh: bool) -> Result<JwkSet, AppleError> {
///         Ok(serde_json::from_str(r#"{"keys": []}"#).unwrap())
///     }
/// }
///
/// # tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
/// let r = verify(&NoKeys, "not-a-jwt", "io.github.jessn-dev.WorkoutApp", "raw-nonce").await;
/// assert_eq!(r, Err(AppleError::Malformed));
/// # });
/// ```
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

/// Apple's keys over HTTPS ([`APPLE_KEYS_URL`]), cached for an hour; refreshed
/// at most once a minute. One per Lambda instance, built at cold start.
///
/// The cache age uses the wall clock ([`SystemTime`]), not [`std::time::Instant`]: the
/// monotonic clock can stand still while Lambda freezes the instance, so
/// keys hours old would still read as a minute old and a refresh after
/// Apple rotates its keys would be refused. When a fetch fails, the cached
/// keys are used rather than failing the sign-in.
pub struct AppleKeys {
    client: reqwest::Client,
    cache: Mutex<KeyCache>,
}

/// The cached keys and when the last fetch failed.
#[derive(Default)]
struct KeyCache {
    keys: Option<(JwkSet, SystemTime)>,
    /// A failed fetch in the last minute means no new fetch while there are
    /// cached keys to use: with a stale cache and an unknown `kid`, `verify`
    /// asked twice, and two 3-second timeouts pass Cognito's 5-second limit.
    failed_at: Option<SystemTime>,
}

impl AppleKeys {
    /// A key source with a 3-second HTTP timeout (Cognito waits at most 5
    /// seconds for a trigger).
    ///
    /// # Errors
    ///
    /// The `reqwest` error if the HTTP client can't be built, which happens
    /// only when the TLS backend fails to initialize.
    pub fn new() -> Result<Self, reqwest::Error> {
        Ok(AppleKeys {
            client: reqwest::Client::builder()
                .timeout(Duration::from_secs(3))
                .build()?,
            cache: Mutex::new(KeyCache::default()),
        })
    }
}

impl Default for AppleKeys {
    /// Same as [`AppleKeys::new`].
    ///
    /// # Panics
    ///
    /// If the HTTP client can't be built (the TLS backend failed to
    /// initialize). Use [`AppleKeys::new`] to handle that instead.
    fn default() -> Self {
        AppleKeys::new().expect("HTTP client (TLS backend) failed to initialize")
    }
}

impl AppleKeys {
    /// One GET of [`APPLE_KEYS_URL`].
    async fn fetch(&self) -> Result<JwkSet, AppleError> {
        self.client
            .get(APPLE_KEYS_URL)
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(|_| AppleError::KeysUnavailable)?
            .json()
            .await
            .map_err(|_| AppleError::KeysUnavailable)
    }
}

impl KeySource for AppleKeys {
    async fn keys(&self, refresh: bool) -> Result<JwkSet, AppleError> {
        let mut cache = self.cache.lock().await;
        if let Some((set, at)) = cache.keys.as_ref() {
            // A clock that moved backwards reads as stale, so the keys are fetched.
            let age = at.elapsed().unwrap_or(Duration::MAX);
            let fresh = age < Duration::from_secs(3600);
            let recently = age < Duration::from_secs(60);
            if (fresh && !refresh) || (refresh && recently) {
                return Ok(set.clone());
            }
        }
        // Only with keys to fall back on: with none (a cold start whose first
        // fetch failed), skipping the fetch failed every sign-in for a minute.
        let failed_recently = cache.keys.is_some()
            && cache
                .failed_at
                .is_some_and(|t| t.elapsed().is_ok_and(|age| age < Duration::from_secs(60)));
        let result = if failed_recently {
            Err(AppleError::KeysUnavailable)
        } else {
            self.fetch().await
        };
        match result {
            Ok(set) => {
                cache.keys = Some((set.clone(), SystemTime::now()));
                cache.failed_at = None;
                Ok(set)
            }
            // Apple unreachable for a moment: older keys still verify most tokens.
            Err(e) => {
                if !failed_recently {
                    cache.failed_at = Some(SystemTime::now());
                }
                cache.keys.as_ref().map(|(set, _)| set.clone()).ok_or(e)
            }
        }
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
