//! Revoking the lifter's Sign in with Apple grant when they delete their
//! account (App Store Review Guideline 5.1.1(v); design: ["Account
//! deletion"]).
//!
//! The app signs in with Apple again just before deleting and sends the fresh
//! authorization code. [`AppleRevoker`] swaps the code for a refresh token at
//! Apple's [token endpoint] and revokes it at the [revoke endpoint]. Both
//! calls authenticate with a client secret: a short-lived ES256 JWT signed
//! with the team's Sign in with Apple key. The key's PEM lives in SSM
//! Parameter Store as a `SecureString` (free); the Lambda reads it on the
//! first deletion and keeps it for the instance's life.
//!
//! ["Account deletion"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#account-deletion
//! [token endpoint]: https://developer.apple.com/documentation/sign_in_with_apple/generate_and_validate_tokens
//! [revoke endpoint]: https://developer.apple.com/documentation/sign_in_with_apple/revoke_tokens

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use serde::{Deserialize, Serialize};
use tokio::sync::OnceCell;

/// Apple's token endpoint.
pub const TOKEN_URL: &str = "https://appleid.apple.com/auth/token";
/// Apple's revoke endpoint.
pub const REVOKE_URL: &str = "https://appleid.apple.com/auth/revoke";

/// Why Apple's grant wasn't revoked. The account is still deleted; the app
/// tells the lifter to remove PixelLift under Settings › Apple ID › Sign in
/// with Apple.
#[derive(Debug, PartialEq, Eq)]
pub enum RevokeError {
    /// No Apple key is configured (`APPLE_*` settings missing).
    NotConfigured,
    /// The key couldn't be read from SSM or isn't a valid EC key.
    Key(String),
    /// Apple refused or couldn't be reached: the step and Apple's reply.
    Apple(String),
}

/// Revokes a lifter's Apple grant from a fresh authorization code.
pub trait Revoker {
    /// Swaps `code` for a refresh token and revokes it.
    fn revoke(&self, code: &str) -> impl Future<Output = Result<(), RevokeError>>;
}

/// No Apple key configured: every revocation fails with
/// [`RevokeError::NotConfigured`]. Used by tests and before the key exists.
pub struct NoApple;

impl Revoker for NoApple {
    async fn revoke(&self, _code: &str) -> Result<(), RevokeError> {
        Err(RevokeError::NotConfigured)
    }
}

/// `None` (no key configured) fails like [`NoApple`]; the binary uses this,
/// so the Lambda runs before the key exists.
impl Revoker for Option<AppleRevoker> {
    async fn revoke(&self, code: &str) -> Result<(), RevokeError> {
        match self {
            Some(r) => r.revoke(code).await,
            None => Err(RevokeError::NotConfigured),
        }
    }
}

/// The team's Sign in with Apple key, as [`AppleRevoker`] needs it.
pub struct AppleConfig {
    /// The Apple Developer team id (`APPLE_TEAM_ID`).
    pub team_id: String,
    /// The key's id (`APPLE_KEY_ID`).
    pub key_id: String,
    /// The app's bundle id (`APPLE_CLIENT_ID`): the code's audience.
    pub client_id: String,
    /// The SSM parameter holding the key's PEM (`APPLE_KEY_PARAMETER`).
    pub key_parameter: String,
}

/// [`Revoker`] that calls Apple. One per Lambda instance, built at cold
/// start; the key is read from SSM on first use.
pub struct AppleRevoker {
    config: AppleConfig,
    http: reqwest::Client,
    ssm: aws_sdk_ssm::Client,
    key: OnceCell<EncodingKey>,
}

#[derive(Serialize)]
struct SecretClaims<'a> {
    iss: &'a str,
    iat: u64,
    exp: u64,
    aud: &'a str,
    sub: &'a str,
}

#[derive(Deserialize)]
struct TokenReply {
    refresh_token: Option<String>,
}

impl AppleRevoker {
    /// A revoker with a 3-second HTTP timeout per Apple call, so two calls
    /// and the deletion fit the Lambda's 10 seconds.
    ///
    /// # Errors
    ///
    /// The `reqwest` error if the HTTP client can't be built, which happens
    /// only when the TLS backend fails to initialize.
    pub fn new(config: AppleConfig, ssm: aws_sdk_ssm::Client) -> Result<Self, reqwest::Error> {
        Ok(AppleRevoker {
            config,
            http: reqwest::Client::builder()
                .timeout(Duration::from_secs(3))
                .build()?,
            ssm,
            key: OnceCell::new(),
        })
    }

    async fn key(&self) -> Result<&EncodingKey, RevokeError> {
        self.key
            .get_or_try_init(|| async {
                let out = self
                    .ssm
                    .get_parameter()
                    .name(&self.config.key_parameter)
                    .with_decryption(true)
                    .send()
                    .await
                    .map_err(|e| {
                        RevokeError::Key(aws_sdk_ssm::error::DisplayErrorContext(e).to_string())
                    })?;
                let pem = out
                    .parameter
                    .and_then(|p| p.value)
                    .ok_or_else(|| RevokeError::Key("the parameter has no value".into()))?;
                EncodingKey::from_ec_pem(pem.as_bytes())
                    .map_err(|e| RevokeError::Key(e.to_string()))
            })
            .await
    }

    async fn post(&self, url: &str, form: &[(&str, &str)]) -> Result<String, RevokeError> {
        let step = if url == TOKEN_URL { "token" } else { "revoke" };
        let reply = self
            .http
            .post(url)
            .header("content-type", "application/x-www-form-urlencoded")
            .body(form_body(form))
            .send()
            .await
            .map_err(|e| RevokeError::Apple(format!("{step}: {e}")))?;
        let status = reply.status();
        let text = reply.text().await.unwrap_or_default();
        if status.is_success() {
            Ok(text)
        } else {
            // Apple's error body is `{"error": "invalid_grant"}`: no secrets.
            Err(RevokeError::Apple(format!("{step}: {status} {text}")))
        }
    }
}

impl Revoker for AppleRevoker {
    async fn revoke(&self, code: &str) -> Result<(), RevokeError> {
        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| d.as_secs());
        let secret = client_secret(&self.config, self.key().await?, now)?;
        let client_id = self.config.client_id.as_str();
        let token = self
            .post(
                TOKEN_URL,
                &[
                    ("client_id", client_id),
                    ("client_secret", &secret),
                    ("code", code),
                    ("grant_type", "authorization_code"),
                ],
            )
            .await?;
        let refresh = serde_json::from_str::<TokenReply>(&token)
            .ok()
            .and_then(|t| t.refresh_token)
            .ok_or_else(|| RevokeError::Apple("token: no refresh_token in the reply".into()))?;
        self.post(
            REVOKE_URL,
            &[
                ("client_id", client_id),
                ("client_secret", &secret),
                ("token", &refresh),
                ("token_type_hint", "refresh_token"),
            ],
        )
        .await
        .map(|_| ())
    }
}

/// The client secret Apple asks for: an ES256 JWT from the team to Apple,
/// about the app, valid for 5 minutes.
///
/// # Errors
///
/// [`RevokeError::Key`] if signing fails.
pub fn client_secret(
    config: &AppleConfig,
    key: &EncodingKey,
    now: u64,
) -> Result<String, RevokeError> {
    let mut header = Header::new(Algorithm::ES256);
    header.kid = Some(config.key_id.clone());
    let claims = SecretClaims {
        iss: &config.team_id,
        iat: now,
        exp: now + 300,
        aud: "https://appleid.apple.com",
        sub: &config.client_id,
    };
    encode(&header, &claims, key).map_err(|e| RevokeError::Key(e.to_string()))
}

/// `application/x-www-form-urlencoded`: unreserved characters as they are,
/// everything else percent-encoded.
///
/// # Examples
///
/// ```
/// assert_eq!(backup::apple::form_body(&[("a", "x y"), ("b", "c.d-e_f~")]), "a=x%20y&b=c.d-e_f~");
/// ```
pub fn form_body(pairs: &[(&str, &str)]) -> String {
    let encode = |s: &str| {
        s.bytes()
            .map(|b| match b {
                b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => {
                    (b as char).to_string()
                }
                _ => format!("%{b:02X}"),
            })
            .collect::<String>()
    };
    pairs
        .iter()
        .map(|(k, v)| format!("{}={}", encode(k), encode(v)))
        .collect::<Vec<_>>()
        .join("&")
}

#[cfg(test)]
mod tests {
    use super::*;
    use jsonwebtoken::{DecodingKey, Validation, decode, decode_header};

    // A throwaway P-256 key made for this test only.
    const TEST_KEY: &str = include_str!("testdata/apple_test_key.pem");
    const TEST_PUB: &str = include_str!("testdata/apple_test_key.pub.pem");

    #[test]
    fn the_client_secret_is_an_es256_jwt_from_the_team() {
        let config = AppleConfig {
            team_id: "TEAM123456".into(),
            key_id: "KEY1234567".into(),
            client_id: "io.github.jessn-dev.WorkoutApp".into(),
            key_parameter: "/p".into(),
        };
        let key = EncodingKey::from_ec_pem(TEST_KEY.as_bytes()).unwrap();
        let now = 1_800_000_000;
        let jwt = client_secret(&config, &key, now).unwrap();
        let header = decode_header(&jwt).unwrap();
        assert_eq!(header.alg, Algorithm::ES256);
        assert_eq!(header.kid.as_deref(), Some("KEY1234567"));
        let mut v = Validation::new(Algorithm::ES256);
        v.set_audience(&["https://appleid.apple.com"]);
        v.validate_exp = false;
        let claims = decode::<serde_json::Value>(
            &jwt,
            &DecodingKey::from_ec_pem(TEST_PUB.as_bytes()).unwrap(),
            &v,
        )
        .unwrap()
        .claims;
        assert_eq!(claims["iss"], "TEAM123456");
        assert_eq!(claims["sub"], "io.github.jessn-dev.WorkoutApp");
        assert_eq!(claims["exp"], now + 300);
    }
}
