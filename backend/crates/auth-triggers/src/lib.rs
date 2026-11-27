//! Cognito user-pool triggers for native Sign in with Apple.
//!
//! One Lambda (`pixellift-auth-triggers`, Terraform:
//! [`backend/infra/code/auth_triggers.tf`]) handles four [Cognito trigger]
//! events through [`handle`]:
//!
//! * **Pre sign-up** (`PreSignUp_SignUp`): the first time. The app calls
//!   `SignUp` with username = Apple's `sub`, a random password it throws away,
//!   the email Apple returned, and `clientMetadata` = `{apple_identity_token,
//!   apple_nonce}`. The token must be valid, its `sub` must equal the
//!   username, and any email given must match the token's. Then the user is
//!   confirmed (and the email marked verified when Apple says so). Without a
//!   valid token, sign-up is refused, so self sign-up only works through Apple.
//! * **Define / Create / Verify auth challenge**: every sign-in ([custom
//!   authentication]). One challenge, at most [`MAX_ATTEMPTS`] answers; the
//!   answer is a fresh Apple token whose `sub` equals the username, with the
//!   raw nonce in `clientMetadata.apple_nonce`. Password sign-in fails.
//!
//! Token checks are in [`apple`]. Being in the `invited` group (not this
//! Lambda) decides who can back up. The app side is `CognitoAuthClient` in
//! [`ios/…/Backup/Auth/CognitoAuthClient.swift`]. Design: ["Sign in with Apple"].
//!
//! # Examples
//!
//! A sign-up without an Apple token is refused, so Cognito creates no user:
//!
//! ```
//! use auth_triggers::{handle, Config, apple::{AppleError, KeySource}};
//! use jsonwebtoken::jwk::JwkSet;
//!
//! struct NoKeys;
//! impl KeySource for NoKeys {
//!     async fn keys(&self, _: bool) -> Result<JwkSet, AppleError> {
//!         Ok(serde_json::from_str(r#"{"keys": []}"#).unwrap())
//!     }
//! }
//!
//! # tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
//! let cfg = Config { audience: "io.github.jessn-dev.WorkoutApp".into() };
//! let event = serde_json::json!({
//!     "triggerSource": "PreSignUp_SignUp", "userName": "001234.abc.5678",
//!     "request": { "userAttributes": {}, "clientMetadata": {} },
//!     "response": { "autoConfirmUser": false }
//! });
//! let refused = handle(&cfg, &NoKeys, event).await.unwrap_err();
//! assert_eq!(refused.to_string(), "Sign up with Apple only");
//!
//! // The first sign-in step asks for the Apple token challenge.
//! let define = serde_json::json!({
//!     "triggerSource": "DefineAuthChallenge_Authentication", "userName": "001234.abc.5678",
//!     "request": { "session": [] }, "response": {}
//! });
//! let out = handle(&cfg, &NoKeys, define).await.unwrap();
//! assert_eq!(out["response"]["challengeName"], "CUSTOM_CHALLENGE");
//! # });
//! ```
//!
//! [`backend/infra/code/auth_triggers.tf`]: https://github.com/jessn-dev/PixelLift/blob/main/backend/infra/code/auth_triggers.tf
//! [Cognito trigger]: https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools-working-with-lambda-triggers.html
//! [custom authentication]: https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-lambda-challenge.html
//! [`ios/…/Backup/Auth/CognitoAuthClient.swift`]: https://github.com/jessn-dev/PixelLift/blob/main/ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
//! ["Sign in with Apple"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#identity-and-sign-in-d1-d3

#![forbid(unsafe_code)]
#![warn(missing_docs)]

pub mod apple;

use apple::{KeySource, verify};
use serde_json::{Value, json};

/// `clientMetadata` key for the Apple identity token at sign-up.
pub const TOKEN_KEY: &str = "apple_identity_token";
/// `clientMetadata` key for the raw nonce, at sign-up and sign-in.
pub const NONCE_KEY: &str = "apple_nonce";
/// Wrong answers allowed in one sign-in before Cognito fails it.
pub const MAX_ATTEMPTS: usize = 3;

/// Trigger settings, from the environment (`APPLE_AUDIENCE`).
pub struct Config {
    /// The app's bundle ID: the `aud` of its Apple tokens.
    pub audience: String,
}

/// Why a trigger refused. Cognito shows the message to the client.
#[derive(Debug, PartialEq, Eq)]
pub struct Refused(pub &'static str);

impl std::fmt::Display for Refused {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.0)
    }
}

impl std::error::Error for Refused {}

fn str_at<'a>(event: &'a Value, pointer: &str) -> &'a str {
    event.pointer(pointer).and_then(Value::as_str).unwrap_or("")
}

/// Handles one trigger event and returns it with `response` filled in, as
/// Cognito expects.
///
/// `PreSignUp_AdminCreateUser` (an admin creating a test user) passes through
/// without auto-confirm. Verify never fails the call: a bad answer sets
/// `answerCorrect = false`.
///
/// # Errors
///
/// [`Refused`] for an invalid sign-up (Cognito then rejects it with
/// `UserLambdaValidationException` and creates no user), or for a trigger
/// source this Lambda doesn't handle.
pub async fn handle<K: KeySource>(
    cfg: &Config,
    keys: &K,
    mut event: Value,
) -> Result<Value, Refused> {
    let source = str_at(&event, "/triggerSource").to_string();
    match source.as_str() {
        "PreSignUp_SignUp" => pre_sign_up(cfg, keys, &mut event).await?,
        // An admin creating a test user from the CLI: no auto-confirm.
        "PreSignUp_AdminCreateUser" => {}
        "DefineAuthChallenge_Authentication" => define(&mut event),
        "CreateAuthChallenge_Authentication" => create(&mut event),
        "VerifyAuthChallengeResponse_Authentication" => verify_answer(cfg, keys, &mut event).await,
        _ => return Err(Refused("unsupported trigger")),
    }
    Ok(event)
}

async fn pre_sign_up<K: KeySource>(
    cfg: &Config,
    keys: &K,
    event: &mut Value,
) -> Result<(), Refused> {
    let username = str_at(event, "/userName").to_string();
    let token = str_at(event, &format!("/request/clientMetadata/{TOKEN_KEY}")).to_string();
    let nonce = str_at(event, &format!("/request/clientMetadata/{NONCE_KEY}")).to_string();
    if token.is_empty() {
        return Err(Refused("Sign up with Apple only"));
    }
    let id = verify(keys, &token, &cfg.audience, &nonce)
        .await
        .map_err(|_| Refused("Apple sign-in could not be verified"))?;
    if id.sub != username {
        return Err(Refused("Apple account does not match the username"));
    }
    let given_email = str_at(event, "/request/userAttributes/email").to_string();
    let email_ok = match (&id.email, given_email.is_empty()) {
        (_, true) => false,
        (Some(e), false) => e.eq_ignore_ascii_case(&given_email),
        (None, false) => return Err(Refused("email does not match the Apple account")),
    };
    if !given_email.is_empty() && !email_ok {
        return Err(Refused("email does not match the Apple account"));
    }
    event["response"]["autoConfirmUser"] = json!(true);
    event["response"]["autoVerifyEmail"] = json!(email_ok && id.email_verified);
    Ok(())
}

fn define(event: &mut Value) {
    let session = event
        .pointer("/request/session")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let last_ok = session
        .last()
        .is_some_and(|s| s["challengeName"] == "CUSTOM_CHALLENGE" && s["challengeResult"] == true);
    let r = &mut event["response"];
    if last_ok {
        r["issueTokens"] = json!(true);
        r["failAuthentication"] = json!(false);
    } else if session.len() >= MAX_ATTEMPTS
        || session
            .iter()
            .any(|s| s["challengeName"] != "CUSTOM_CHALLENGE")
    {
        r["issueTokens"] = json!(false);
        r["failAuthentication"] = json!(true);
    } else {
        r["issueTokens"] = json!(false);
        r["failAuthentication"] = json!(false);
        r["challengeName"] = json!("CUSTOM_CHALLENGE");
    }
}

fn create(event: &mut Value) {
    let r = &mut event["response"];
    r["publicChallengeParameters"] = json!({ "type": "apple_identity_token" });
    r["privateChallengeParameters"] = json!({ "type": "apple_identity_token" });
    r["challengeMetadata"] = json!("APPLE");
}

async fn verify_answer<K: KeySource>(cfg: &Config, keys: &K, event: &mut Value) {
    let username = str_at(event, "/userName").to_string();
    let token = str_at(event, "/request/challengeAnswer").to_string();
    let nonce = str_at(event, &format!("/request/clientMetadata/{NONCE_KEY}")).to_string();
    let correct = match verify(keys, &token, &cfg.audience, &nonce).await {
        Ok(id) => id.sub == username,
        Err(_) => false,
    };
    event["response"]["answerCorrect"] = json!(correct);
}

#[cfg(test)]
mod tests {
    use super::*;
    use apple::tests::{AUD, NONCE, keys, token};

    const SUB: &str = "001234.abcdef0123456789.1234";

    fn cfg() -> Config {
        Config {
            audience: AUD.into(),
        }
    }

    fn sign_up(username: &str, email: Option<&str>, token: &str, nonce: &str) -> Value {
        let mut attrs = json!({});
        if let Some(e) = email {
            attrs["email"] = json!(e);
        }
        json!({
            "version": "1", "triggerSource": "PreSignUp_SignUp", "region": "us-east-2",
            "userPoolId": "us-east-2_TEST", "userName": username,
            "request": { "userAttributes": attrs,
                         "clientMetadata": { TOKEN_KEY: token, NONCE_KEY: nonce } },
            "response": { "autoConfirmUser": false, "autoVerifyEmail": false, "autoVerifyPhone": false }
        })
    }

    #[tokio::test]
    async fn sign_up_with_a_valid_apple_token_is_confirmed_and_email_verified() {
        let t = token(SUB, json!({}));
        let out = handle(
            &cfg(),
            &keys(),
            sign_up(SUB, Some("ABC123@privaterelay.appleid.com"), &t, NONCE),
        )
        .await
        .unwrap();
        assert_eq!(out["response"]["autoConfirmUser"], true);
        assert_eq!(out["response"]["autoVerifyEmail"], true);
    }

    #[tokio::test]
    async fn sign_up_without_email_is_confirmed_but_nothing_verified() {
        let t = token(SUB, json!({}));
        let out = handle(&cfg(), &keys(), sign_up(SUB, None, &t, NONCE))
            .await
            .unwrap();
        assert_eq!(out["response"]["autoConfirmUser"], true);
        assert_eq!(out["response"]["autoVerifyEmail"], false);
    }

    #[tokio::test]
    async fn sign_up_is_refused_without_a_valid_matching_token() {
        let good = token(SUB, json!({}));
        let cases = [
            sign_up(SUB, None, "", NONCE),                         // no token
            sign_up("someone-else", None, &good, NONCE),           // username != sub
            sign_up(SUB, Some("other@example.com"), &good, NONCE), // email mismatch
            sign_up(SUB, None, &good, "wrong-nonce"),              // nonce mismatch
            sign_up(SUB, None, &token(SUB, json!({"aud": "com.other"})), NONCE), // other app
        ];
        for event in cases {
            assert!(
                handle(&cfg(), &keys(), event.clone()).await.is_err(),
                "{event}"
            );
        }
        let no_email_in_token = token(SUB, json!({"email": null}));
        let r = handle(
            &cfg(),
            &keys(),
            sign_up(SUB, Some("a@b.c"), &no_email_in_token, NONCE),
        )
        .await;
        assert!(r.is_err());
    }

    #[tokio::test]
    async fn admin_created_users_pass_without_auto_confirm() {
        let mut e = sign_up(SUB, None, "", "");
        e["triggerSource"] = json!("PreSignUp_AdminCreateUser");
        let out = handle(&cfg(), &keys(), e).await.unwrap();
        assert_eq!(out["response"]["autoConfirmUser"], false);
    }

    fn define_event(session: Value) -> Value {
        json!({ "triggerSource": "DefineAuthChallenge_Authentication", "userName": SUB,
                "request": { "session": session }, "response": {} })
    }

    #[tokio::test]
    async fn define_asks_once_then_issues_tokens_or_fails() {
        let out = handle(&cfg(), &keys(), define_event(json!([])))
            .await
            .unwrap();
        assert_eq!(out["response"]["challengeName"], "CUSTOM_CHALLENGE");
        assert_eq!(out["response"]["issueTokens"], false);

        let ok = json!([{ "challengeName": "CUSTOM_CHALLENGE", "challengeResult": true }]);
        let out = handle(&cfg(), &keys(), define_event(ok)).await.unwrap();
        assert_eq!(out["response"]["issueTokens"], true);

        let wrong = json!({ "challengeName": "CUSTOM_CHALLENGE", "challengeResult": false });
        let out = handle(&cfg(), &keys(), define_event(json!([wrong])))
            .await
            .unwrap();
        assert_eq!(
            out["response"]["failAuthentication"], false,
            "one retry allowed"
        );
        let out = handle(&cfg(), &keys(), define_event(json!([wrong, wrong, wrong])))
            .await
            .unwrap();
        assert_eq!(out["response"]["failAuthentication"], true);

        let password = json!([{ "challengeName": "PASSWORD_VERIFIER", "challengeResult": true }]);
        let out = handle(&cfg(), &keys(), define_event(password))
            .await
            .unwrap();
        assert_eq!(
            out["response"]["failAuthentication"], true,
            "no password sign-in"
        );
    }

    #[tokio::test]
    async fn create_sets_one_apple_challenge() {
        let e = json!({ "triggerSource": "CreateAuthChallenge_Authentication", "userName": SUB,
                        "request": { "challengeName": "CUSTOM_CHALLENGE" }, "response": {} });
        let out = handle(&cfg(), &keys(), e).await.unwrap();
        assert_eq!(
            out["response"]["publicChallengeParameters"]["type"],
            "apple_identity_token"
        );
    }

    fn verify_event(username: &str, answer: &str, nonce: &str) -> Value {
        json!({ "triggerSource": "VerifyAuthChallengeResponse_Authentication", "userName": username,
                "request": { "challengeAnswer": answer, "clientMetadata": { NONCE_KEY: nonce } },
                "response": {} })
    }

    #[tokio::test]
    async fn verify_accepts_only_a_fresh_token_for_this_user() {
        let t = token(SUB, json!({}));
        let out = handle(&cfg(), &keys(), verify_event(SUB, &t, NONCE))
            .await
            .unwrap();
        assert_eq!(out["response"]["answerCorrect"], true);
        for e in [
            verify_event("someone-else", &t, NONCE),
            verify_event(SUB, &t, "wrong-nonce"),
            verify_event(SUB, "garbage", NONCE),
            verify_event(SUB, &token(SUB, json!({"exp": 1})), NONCE),
        ] {
            let out = handle(&cfg(), &keys(), e).await.unwrap();
            assert_eq!(out["response"]["answerCorrect"], false);
        }
    }

    #[tokio::test]
    async fn unknown_triggers_are_refused() {
        let e = json!({ "triggerSource": "PostConfirmation_ConfirmSignUp", "request": {}, "response": {} });
        assert!(handle(&cfg(), &keys(), e).await.is_err());
    }
}
