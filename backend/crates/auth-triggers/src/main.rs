//! Cognito trigger Lambda for native Sign in with Apple (see `lib.rs`).
//!
//! Configuration: `APPLE_AUDIENCE`, the app's bundle ID.

#![forbid(unsafe_code)]
#![warn(missing_docs)]

use auth_triggers::apple::AppleKeys;
use auth_triggers::{Config, handle};
use lambda_runtime::{Error, LambdaEvent, service_fn, tracing};
use serde_json::Value;

#[tokio::main]
async fn main() -> Result<(), Error> {
    tracing::init_default_subscriber();
    let audience = std::env::var("APPLE_AUDIENCE").map_err(|_| "APPLE_AUDIENCE is not set")?;
    let cfg = Config { audience };
    let keys = AppleKeys::new().map_err(|e| format!("HTTP client: {e}"))?;
    let (cfg, keys) = (&cfg, &keys);

    lambda_runtime::run(service_fn(move |event: LambdaEvent<Value>| async move {
        let source = event
            .payload
            .get("triggerSource")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string();
        match handle(cfg, keys, event.payload).await {
            Ok(out) => {
                tracing::info!(trigger = source, "ok");
                Ok::<Value, Error>(out)
            }
            Err(e) => {
                // No token, username or email in the log line.
                tracing::warn!(trigger = source, reason = %e, "refused");
                Err(e.into())
            }
        }
    }))
    .await
}
