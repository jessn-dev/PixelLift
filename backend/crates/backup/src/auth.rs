//! Who is calling, and which partition they may read and write.
//!
//! Design: ["Spike result"] (package A). Called once per request by
//! [`crate::App::handle`] before any table access.
//!
//! The M6.1 spike showed that IAM alone can't tell family members apart: every
//! Cognito identity reaches the Lambda as the same `…:CognitoIdentityCredentials`
//! session. So each call carries two proofs:
//!
//! * **IAM** (SigV4, checked by the Function URL before the Lambda runs): the
//!   caller holds the `invited` role, so they are on the family list. The
//!   Lambda also checks the role name, so another principal in the account
//!   can't write a partition.
//! * **The user-pool ID token** in `X-Pixellift-Id-Token`: which member it is.
//!   The partition key is the token's `sub`.
//!
//! The token is verified locally by [`verify_id_token`]: RS256 against the
//! pool's [JWKS] (passed in at deploy time; Cognito pool keys don't rotate on
//! their own), `iss` = the pool, `aud` = the app client, `token_use = id`, and
//! not expired. See AWS: [Verifying a JSON Web Token].
//!
//! The app side is `CognitoSession` in
//! [`ios/…/Backup/Auth/CognitoSession.swift`], which refreshes the token and
//! sends it with every call.
//!
//! ["Spike result"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#identity-and-sign-in-d1-d3
//! [JWKS]: https://datatracker.ietf.org/doc/html/rfc7517
//! [Verifying a JSON Web Token]: https://docs.aws.amazon.com/cognito/latest/developerguide/amazon-cognito-user-pools-using-tokens-verifying-a-jwt.html
//! [`ios/…/Backup/Auth/CognitoSession.swift`]: https://github.com/jessn-dev/PixelLift/blob/main/ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift

use aws_lambda_events::http::HeaderMap;
use aws_lambda_events::lambda_function_urls::LambdaFunctionUrlRequestContext;
use jsonwebtoken::jwk::JwkSet;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode, decode_header};
use serde::Deserialize;

use crate::caller;

/// The request header that carries the user-pool ID token (lower case, as the
/// Function URL event delivers header names). The SigV4 signature covers it.
pub const ID_TOKEN_HEADER: &str = "x-pixellift-id-token";

/// How the Lambda identifies callers. Chosen from the environment at startup
/// (see the binary's `identity_from_env`); Terraform sets it through the code
/// stack's `identity_mode` variable.
pub enum IdentityMode {
    /// Production: the invited role plus a verified user-pool ID token.
    Cognito(CognitoConfig),
    /// Slice 0 only (`ALLOW_IAM_CALLER=1`): `test#` + a hash of the IAM ARN,
    /// for synthetic data. Removed once the pools are deployed.
    IamCallerTest,
    /// Nothing configured: every call is refused.
    Off,
}

/// The family user pool, as [`IdentityMode::Cognito`] needs it. Terraform fills
/// it from the data stack's outputs (`COGNITO_*` and `INVITED_ROLE_NAME`).
pub struct CognitoConfig {
    /// `https://cognito-idp.<region>.amazonaws.com/<pool id>`: the tokens' `iss`.
    pub issuer: String,
    /// The app client id: the tokens' `aud`.
    pub client_id: String,
    /// The pool's signing keys, from `<issuer>/.well-known/jwks.json`.
    pub jwks: JwkSet,
    /// The identity pool's role for invited members, e.g. `pixellift-invited`.
    pub invited_role: String,
}

/// Why a call was refused before reaching the table. Each variant carries a
/// stable error code for the JSON reply.
#[derive(Debug, PartialEq, Eq)]
pub enum AuthError {
    /// 403: not the invited role, or no identity configured.
    Forbidden(&'static str),
    /// 401: the ID token is missing, invalid or expired. The app refreshes
    /// its tokens and retries; a lasting 401 means "Sign in again".
    Unauthorized(&'static str),
}

impl AuthError {
    /// The HTTP status: 403 or 401.
    pub fn status(&self) -> i64 {
        match self {
            AuthError::Forbidden(_) => 403,
            AuthError::Unauthorized(_) => 401,
        }
    }
    /// The stable code sent as `"error"`, e.g. `"id_token_expired"`.
    pub fn code(&self) -> &'static str {
        match self {
            AuthError::Forbidden(c) | AuthError::Unauthorized(c) => c,
        }
    }
}

#[derive(Debug, Deserialize)]
struct IdClaims {
    sub: String,
    token_use: String,
}

/// The partition key for this call, or why it is refused.
///
/// * [`IdentityMode::Cognito`]: the caller must be the invited role, and the
///   [`ID_TOKEN_HEADER`] must hold a valid ID token; the key is its `sub`.
/// * [`IdentityMode::IamCallerTest`]: slice 0's rule, [`caller::partition_key`].
/// * [`IdentityMode::Off`]: always refused.
///
/// # Errors
///
/// * [`AuthError::Forbidden`] `"not_invited"` for another role, or
///   `"forbidden"` when no identity is configured.
/// * [`AuthError::Unauthorized`] `"id_token_missing"`, or any error from
///   [`verify_id_token`].
pub fn partition_key(
    mode: &IdentityMode,
    ctx: &LambdaFunctionUrlRequestContext,
    headers: &HeaderMap,
) -> Result<String, AuthError> {
    match mode {
        IdentityMode::Off => Err(AuthError::Forbidden("forbidden")),
        IdentityMode::IamCallerTest => {
            caller::partition_key(ctx, true).ok_or(AuthError::Forbidden("forbidden"))
        }
        IdentityMode::Cognito(cfg) => {
            if !is_invited_role(ctx, &cfg.invited_role) {
                return Err(AuthError::Forbidden("not_invited"));
            }
            let token = headers
                .get(ID_TOKEN_HEADER)
                .and_then(|v| v.to_str().ok())
                .filter(|t| !t.is_empty())
                .ok_or(AuthError::Unauthorized("id_token_missing"))?;
            verify_id_token(cfg, token)
        }
    }
}

/// `arn:aws:sts::<acct>:assumed-role/<invited_role>/<session>`
fn is_invited_role(ctx: &LambdaFunctionUrlRequestContext, invited_role: &str) -> bool {
    let Some(arn) = ctx
        .authorizer
        .as_ref()
        .and_then(|a| a.iam.as_ref())
        .and_then(|i| i.user_arn.as_deref())
    else {
        return false;
    };
    let mut parts = arn.splitn(2, ":assumed-role/");
    let (Some(prefix), Some(rest)) = (parts.next(), parts.next()) else {
        return false;
    };
    prefix.starts_with("arn:aws:sts::") && rest.split('/').next() == Some(invited_role)
}

/// Verifies a user-pool ID token and returns its `sub`.
///
/// Checks: header `alg` is RS256 and its `kid` is in [`CognitoConfig::jwks`];
/// the signature; `iss` and `aud`; expiry, with 60 s leeway for clock skew;
/// `token_use = "id"`; a non-empty `sub`.
///
/// # Errors
///
/// [`AuthError::Unauthorized`] with `"id_token_unknown_key"` (no matching
/// key), `"id_token_expired"`, or `"id_token_invalid"` (anything else).
pub fn verify_id_token(cfg: &CognitoConfig, token: &str) -> Result<String, AuthError> {
    let invalid = AuthError::Unauthorized("id_token_invalid");
    let header = decode_header(token).map_err(|_| AuthError::Unauthorized("id_token_invalid"))?;
    if header.alg != Algorithm::RS256 {
        return Err(invalid);
    }
    let kid = header
        .kid
        .ok_or(AuthError::Unauthorized("id_token_invalid"))?;
    let jwk = cfg
        .jwks
        .find(&kid)
        .ok_or(AuthError::Unauthorized("id_token_unknown_key"))?;
    let key =
        DecodingKey::from_jwk(jwk).map_err(|_| AuthError::Unauthorized("id_token_invalid"))?;

    let mut v = Validation::new(Algorithm::RS256);
    v.set_issuer(&[cfg.issuer.as_str()]);
    v.set_audience(&[cfg.client_id.as_str()]);
    v.leeway = 60;
    let data = decode::<IdClaims>(token, &key, &v).map_err(|e| match e.kind() {
        jsonwebtoken::errors::ErrorKind::ExpiredSignature => {
            AuthError::Unauthorized("id_token_expired")
        }
        _ => AuthError::Unauthorized("id_token_invalid"),
    })?;
    if data.claims.token_use != "id" || data.claims.sub.is_empty() {
        return Err(AuthError::Unauthorized("id_token_invalid"));
    }
    Ok(data.claims.sub)
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use jsonwebtoken::{EncodingKey, Header, encode};
    use serde_json::json;
    use std::time::{SystemTime, UNIX_EPOCH};

    pub const ISSUER: &str = "https://cognito-idp.us-east-2.amazonaws.com/us-east-2_TEST";
    pub const CLIENT: &str = "test-client-id";
    pub const ROLE: &str = "pixellift-invited";
    pub const INVITED_ARN: &str =
        "arn:aws:sts::123456789012:assumed-role/pixellift-invited/CognitoIdentityCredentials";

    pub fn config() -> CognitoConfig {
        CognitoConfig {
            issuer: ISSUER.into(),
            client_id: CLIENT.into(),
            jwks: serde_json::from_str(include_str!("testdata/test_jwks.json")).unwrap(),
            invited_role: ROLE.into(),
        }
    }

    fn now() -> u64 {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_secs()
    }

    /// A token signed by the test key; `claims` overrides the defaults.
    pub fn token(sub: &str, overrides: serde_json::Value) -> String {
        let mut claims = json!({
            "sub": sub, "token_use": "id", "iss": ISSUER, "aud": CLIENT,
            "iat": now(), "exp": now() + 3600,
        });
        for (k, v) in overrides.as_object().unwrap() {
            claims[k] = v.clone();
        }
        let mut header = Header::new(Algorithm::RS256);
        header.kid = Some("test-kid-1".into());
        let key = EncodingKey::from_rsa_pem(include_bytes!("testdata/test_rsa_key.pem")).unwrap();
        encode(&header, &claims, &key).unwrap()
    }

    fn ctx(arn: &str) -> LambdaFunctionUrlRequestContext {
        serde_json::from_value(json!({
            "timeEpoch": 0, "http": {},
            "authorizer": { "iam": { "userArn": arn } }
        }))
        .unwrap()
    }

    fn headers(token: &str) -> HeaderMap {
        let mut h = HeaderMap::new();
        h.insert(ID_TOKEN_HEADER, token.parse().unwrap());
        h
    }

    const SUB: &str = "2b1c4d5e-0000-4000-8000-00000000abcd";

    #[test]
    fn a_valid_token_from_the_invited_role_gives_its_sub() {
        let mode = IdentityMode::Cognito(config());
        let pk = partition_key(&mode, &ctx(INVITED_ARN), &headers(&token(SUB, json!({}))));
        assert_eq!(pk, Ok(SUB.to_string()));
    }

    #[test]
    fn two_members_get_two_partitions() {
        let mode = IdentityMode::Cognito(config());
        let a = partition_key(
            &mode,
            &ctx(INVITED_ARN),
            &headers(&token("sub-a", json!({}))),
        );
        let b = partition_key(
            &mode,
            &ctx(INVITED_ARN),
            &headers(&token("sub-b", json!({}))),
        );
        assert_ne!(a, b);
    }

    #[test]
    fn another_role_is_forbidden_even_with_a_valid_token() {
        let mode = IdentityMode::Cognito(config());
        let admin = "arn:aws:sts::123456789012:assumed-role/AccountFullAccessRole/session";
        let r = partition_key(&mode, &ctx(admin), &headers(&token(SUB, json!({}))));
        assert_eq!(r, Err(AuthError::Forbidden("not_invited")));
        let lookalike = "arn:aws:sts::123456789012:assumed-role/pixellift-invited-not/x";
        let r = partition_key(&mode, &ctx(lookalike), &headers(&token(SUB, json!({}))));
        assert_eq!(r, Err(AuthError::Forbidden("not_invited")));
    }

    #[test]
    fn a_missing_token_is_401() {
        let mode = IdentityMode::Cognito(config());
        let r = partition_key(&mode, &ctx(INVITED_ARN), &HeaderMap::new());
        assert_eq!(r, Err(AuthError::Unauthorized("id_token_missing")));
    }

    #[test]
    fn wrong_issuer_audience_use_or_expiry_is_refused() {
        let cfg = config();
        let cases = [
            (
                json!({"iss": "https://cognito-idp.us-east-2.amazonaws.com/other"}),
                "id_token_invalid",
            ),
            (json!({"aud": "another-client"}), "id_token_invalid"),
            (json!({"token_use": "access"}), "id_token_invalid"),
            (json!({"exp": now() - 3600}), "id_token_expired"),
        ];
        for (overrides, code) in cases {
            let r = verify_id_token(&cfg, &token(SUB, overrides.clone()));
            assert_eq!(r, Err(AuthError::Unauthorized(code)), "{overrides}");
        }
    }

    #[test]
    fn a_tampered_or_garbage_token_is_refused() {
        let cfg = config();
        let t = token(SUB, json!({}));
        let mut parts: Vec<&str> = t.split('.').collect();
        let other = token("someone-else", json!({}));
        let other_payload = other.split('.').nth(1).unwrap();
        parts[1] = other_payload; // swap the claims, keep the old signature
        assert_eq!(
            verify_id_token(&cfg, &parts.join(".")),
            Err(AuthError::Unauthorized("id_token_invalid"))
        );
        assert_eq!(
            verify_id_token(&cfg, "not.a.jwt"),
            Err(AuthError::Unauthorized("id_token_invalid"))
        );
    }

    #[test]
    fn an_unknown_key_id_is_refused() {
        let cfg = CognitoConfig {
            jwks: serde_json::from_str(r#"{"keys":[]}"#).unwrap(),
            ..config()
        };
        assert_eq!(
            verify_id_token(&cfg, &token(SUB, json!({}))),
            Err(AuthError::Unauthorized("id_token_unknown_key"))
        );
    }

    #[test]
    fn off_refuses_and_test_mode_keeps_the_slice_0_rule() {
        let none = HeaderMap::new();
        assert_eq!(
            partition_key(&IdentityMode::Off, &ctx(INVITED_ARN), &none),
            Err(AuthError::Forbidden("forbidden"))
        );
        let pk = partition_key(&IdentityMode::IamCallerTest, &ctx(INVITED_ARN), &none).unwrap();
        assert!(pk.starts_with("test#"));
    }
}
