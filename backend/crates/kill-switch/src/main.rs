//! Kill-switch Lambda (Epic 1b design D4, D5, D16).
//!
//! CloudWatch invokes it directly when the backup Lambda's `Invocations` alarm
//! enters ALARM. It sets the backup Lambda's reserved concurrency to 0, which
//! stops every new call. It changes nothing else. Re-enabling is a manual step:
//! `aws lambda delete-function-concurrency --function-name <backup>`
//! (docs/runbooks/kill-switch.md).
//!
//! It shares no code or deployment with the backup Lambda, so it still runs
//! when the backup Lambda is stopped or broken.
//!
//! Configuration: `BACKUP_FUNCTION_NAME`.

#![forbid(unsafe_code)]
#![warn(missing_docs)]

use lambda_runtime::{Error, LambdaEvent, service_fn, tracing};
use serde_json::{Value, json};

#[tokio::main]
async fn main() -> Result<(), Error> {
    tracing::init_default_subscriber();

    let target =
        std::env::var("BACKUP_FUNCTION_NAME").map_err(|_| "BACKUP_FUNCTION_NAME is not set")?;
    let config = aws_config::load_from_env().await;
    let client = aws_sdk_lambda::Client::new(&config);
    let (client, target) = (&client, target.as_str());

    lambda_runtime::run(service_fn(move |event: LambdaEvent<Value>| async move {
        let alarm = alarm_name(&event.payload);
        let state = alarm_state(&event.payload);
        // Act on any invocation, not only "ALARM": the only principal allowed to
        // invoke this function is the one alarm, and stopping is always safe.
        client
            .put_function_concurrency()
            .function_name(target)
            .reserved_concurrent_executions(0)
            .send()
            .await
            .inspect_err(|e| {
                tracing::error!(alarm, state, error = %aws_sdk_lambda::error::DisplayErrorContext(e), "kill switch failed");
            })?;
        tracing::warn!(alarm, state, target, "kill switch: backup Lambda concurrency set to 0");
        Ok::<Value, Error>(json!({ "stopped": target }))
    }))
    .await
}

/// The alarm event's `alarmData.alarmName`, or "" for a manual test invoke.
fn alarm_name(event: &Value) -> &str {
    event
        .pointer("/alarmData/alarmName")
        .and_then(Value::as_str)
        .unwrap_or("")
}

fn alarm_state(event: &Value) -> &str {
    event
        .pointer("/alarmData/state/value")
        .and_then(Value::as_str)
        .unwrap_or("")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_cloudwatch_alarm_event() {
        // Shape of the event CloudWatch sends to a Lambda alarm action.
        let event = json!({
            "source": "aws.cloudwatch",
            "alarmArn": "arn:aws:cloudwatch:us-east-1:123456789012:alarm:pixellift-backup-calls",
            "accountId": "123456789012",
            "time": "2026-11-24T00:00:00.000+0000",
            "region": "us-east-1",
            "alarmData": {
                "alarmName": "pixellift-backup-calls",
                "state": { "value": "ALARM", "reason": "Threshold Crossed" },
                "previousState": { "value": "OK" }
            }
        });
        assert_eq!(alarm_name(&event), "pixellift-backup-calls");
        assert_eq!(alarm_state(&event), "ALARM");
    }

    #[test]
    fn tolerates_a_manual_test_event() {
        assert_eq!(alarm_name(&json!({})), "");
        assert_eq!(alarm_state(&json!({})), "");
    }
}
