//! Backup Lambda entry point. Configuration comes from the environment:
//!
//! * `TABLE_NAME`: the DynamoDB table.
//! * Production identity (`auth.rs`): `COGNITO_ISSUER`, `COGNITO_CLIENT_ID`,
//!   `COGNITO_JWKS` (the pool's JWKS JSON) and `INVITED_ROLE_NAME`.
//! * `ALLOW_IAM_CALLER`: `1` in slice 0 only, used when no Cognito settings
//!   are present (see `caller.rs`).
//! * Account deletion's Apple revocation (`apple.rs`): `APPLE_TEAM_ID`,
//!   `APPLE_KEY_ID`, `APPLE_CLIENT_ID` and `APPLE_KEY_PARAMETER` (the SSM
//!   parameter with the key's PEM). Without all four, deletion still works
//!   and replies `apple_revoked: false`.

#![forbid(unsafe_code)]
#![warn(missing_docs)]

use aws_lambda_events::lambda_function_urls::{
    LambdaFunctionUrlRequest, LambdaFunctionUrlResponse,
};
use backup::apple::{AppleConfig, AppleRevoker};
use backup::auth::{CognitoConfig, IdentityMode};
use backup::store::{DynamoStore, Retry};
use backup::{App, PAGE_LIMIT};
use lambda_runtime::{Error, LambdaEvent, service_fn};

#[tokio::main]
async fn main() -> Result<(), Error> {
    lambda_runtime::tracing::init_default_subscriber();

    let table = std::env::var("TABLE_NAME").map_err(|_| "TABLE_NAME is not set")?;
    let identity = identity_from_env()?;
    let config = aws_config::load_from_env().await;
    let app = App {
        store: DynamoStore {
            client: aws_sdk_dynamodb::Client::new(&config),
            table,
        },
        identity,
        retry: Retry::LAMBDA,
        page_limit: PAGE_LIMIT,
        apple: apple_from_env(&config)?,
    };
    let app = &app;

    lambda_runtime::run(service_fn(
        move |event: LambdaEvent<LambdaFunctionUrlRequest>| async move {
            Ok::<LambdaFunctionUrlResponse, Error>(app.handle(event.payload).await)
        },
    ))
    .await
}

/// The Apple revoker when all four `APPLE_*` settings are present.
fn apple_from_env(config: &aws_config::SdkConfig) -> Result<Option<AppleRevoker>, Error> {
    let get = |k: &str| std::env::var(k).ok().filter(|v| !v.is_empty());
    match (
        get("APPLE_TEAM_ID"),
        get("APPLE_KEY_ID"),
        get("APPLE_CLIENT_ID"),
        get("APPLE_KEY_PARAMETER"),
    ) {
        (Some(team_id), Some(key_id), Some(client_id), Some(key_parameter)) => {
            let apple = AppleConfig {
                team_id,
                key_id,
                client_id,
                key_parameter,
            };
            Ok(Some(AppleRevoker::new(
                apple,
                aws_sdk_ssm::Client::new(config),
            )?))
        }
        _ => Ok(None),
    }
}

/// Cognito settings win; all four must be present. Without them, slice 0's
/// test rule applies only if `ALLOW_IAM_CALLER=1`; otherwise every call is refused.
fn identity_from_env() -> Result<IdentityMode, Error> {
    let get = |k: &str| std::env::var(k).ok().filter(|v| !v.is_empty());
    match (
        get("COGNITO_ISSUER"),
        get("COGNITO_CLIENT_ID"),
        get("COGNITO_JWKS"),
        get("INVITED_ROLE_NAME"),
    ) {
        (Some(issuer), Some(client_id), Some(jwks), Some(invited_role)) => {
            Ok(IdentityMode::Cognito(CognitoConfig {
                issuer,
                client_id,
                jwks: serde_json::from_str(&jwks).map_err(|e| format!("COGNITO_JWKS: {e}"))?,
                invited_role,
            }))
        }
        (None, None, None, None) if get("ALLOW_IAM_CALLER").as_deref() == Some("1") => {
            Ok(IdentityMode::IamCallerTest)
        }
        (None, None, None, None) => Ok(IdentityMode::Off),
        _ => Err(
            "set all of COGNITO_ISSUER, COGNITO_CLIENT_ID, COGNITO_JWKS, INVITED_ROLE_NAME".into(),
        ),
    }
}
