//! Slice 0's caller rule, and hashing for log lines.
//!
//! The partition key comes only from the authenticated caller in the
//! [Function URL request context], never from the request body.
//!
//! **Slice 0 rule (temporary).** The M6.1 spike fixed the permanent rule: the
//! user-pool `sub`, in [`crate::auth`]. Until the app signs in, the only
//! callers are the author's laptop credentials, so with
//! [`IdentityMode::IamCallerTest`](crate::auth::IdentityMode::IamCallerTest)
//! the partition is [`TEST_PARTITION_PREFIX`] plus a hash of the caller's IAM
//! ARN. Only synthetic diaries are written under it, and those partitions are
//! deleted when the switch to Cognito lands (design ["Spike result"]).
//!
//! [Function URL request context]: https://docs.aws.amazon.com/lambda/latest/dg/urls-invocation.html#urls-payloads
//! ["Spike result"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#identity-and-sign-in-d1-d3

use aws_lambda_events::lambda_function_urls::LambdaFunctionUrlRequestContext;
use sha2::{Digest, Sha256};

/// Prefix for slice 0 partitions, so they can never collide with a real one.
pub const TEST_PARTITION_PREFIX: &str = "test#";

/// Slice 0's partition: `test#` plus the first 32 hex digits of the SHA-256 of
/// the caller's IAM ARN. `None` unless `allow_iam_caller`, or when the request
/// has no IAM caller.
///
/// It never panics: a SHA-256 hex string is always 64 characters, so the
/// slice is in range.
///
/// # Examples
///
/// ```
/// use aws_lambda_events::lambda_function_urls::LambdaFunctionUrlRequestContext;
/// use backup::caller::partition_key;
///
/// let ctx: LambdaFunctionUrlRequestContext = serde_json::from_value(serde_json::json!({
///     "timeEpoch": 0, "http": {},
///     "authorizer": { "iam": { "userArn": "arn:aws:sts::123456789012:assumed-role/Admin/me" } }
/// })).unwrap();
/// let pk = partition_key(&ctx, true).unwrap();
/// assert!(pk.starts_with("test#") && pk.len() == 5 + 32);
/// assert_eq!(partition_key(&ctx, false), None);
/// ```
pub fn partition_key(
    ctx: &LambdaFunctionUrlRequestContext,
    allow_iam_caller: bool,
) -> Option<String> {
    if !allow_iam_caller {
        // No other identity source exists until M6.1.
        return None;
    }
    let arn = ctx.authorizer.as_ref()?.iam.as_ref()?.user_arn.as_deref()?;
    if arn.is_empty() {
        return None;
    }
    Some(format!("{TEST_PARTITION_PREFIX}{}", &sha256_hex(arn)[..32]))
}

/// Short hash of the partition key for log lines (16 hex digits). Logs never
/// hold the key itself, which for real users is their user-pool `sub`.
///
/// It never panics (see [`partition_key`]).
///
/// ```
/// assert_eq!(backup::caller::identity_hash("anything").len(), 16);
/// ```
pub fn identity_hash(pk: &str) -> String {
    sha256_hex(pk)[..16].to_string()
}

fn sha256_hex(s: &str) -> String {
    Sha256::digest(s.as_bytes())
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ctx(user_arn: Option<&str>) -> LambdaFunctionUrlRequestContext {
        let json = match user_arn {
            Some(a) => format!(
                r#"{{"timeEpoch":0,"http":{{}},"authorizer":{{"iam":{{"userArn":"{a}"}}}}}}"#
            ),
            None => r#"{"timeEpoch":0,"http":{}}"#.to_string(),
        };
        serde_json::from_str(&json).unwrap()
    }

    const ARN: &str = "arn:aws:sts::123456789012:assumed-role/AWSReservedSSO_Admin/dev";

    #[test]
    fn iam_caller_gets_a_stable_test_partition() {
        let a = partition_key(&ctx(Some(ARN)), true).unwrap();
        assert!(a.starts_with("test#"));
        assert_eq!(a.len(), 5 + 32);
        assert_eq!(Some(a), partition_key(&ctx(Some(ARN)), true));
        assert!(
            !partition_key(&ctx(Some(ARN)), true)
                .unwrap()
                .contains("123456789012")
        );
    }

    #[test]
    fn different_callers_get_different_partitions() {
        let other = "arn:aws:sts::123456789012:assumed-role/AWSReservedSSO_Admin/other";
        assert_ne!(
            partition_key(&ctx(Some(ARN)), true),
            partition_key(&ctx(Some(other)), true)
        );
    }

    #[test]
    fn refuses_without_the_slice_0_switch_or_without_a_caller() {
        assert_eq!(partition_key(&ctx(Some(ARN)), false), None);
        assert_eq!(partition_key(&ctx(None), true), None);
        assert_eq!(partition_key(&ctx(Some("")), true), None);
    }
}
