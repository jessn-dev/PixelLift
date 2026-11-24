//! Backup Lambda (Epic 1b). Slice 0 serves `POST /v1/events` only; the head,
//! the conditional high-water mark, 409/412 and stubs arrive in M6.2, restore
//! (`GET /v1/events`) in M6.5.

pub mod caller;
pub mod store;
pub mod wire;

use aws_lambda_events::http::{HeaderMap, HeaderValue, header::CONTENT_TYPE};
use aws_lambda_events::lambda_function_urls::{
    LambdaFunctionUrlRequest, LambdaFunctionUrlResponse,
};
use lambda_runtime::tracing;
use serde_json::json;

use store::{BatchWriter, Retry, StoreError};
use wire::{MAX_BODY_BYTES, WireError};

/// Header the client may send so one upload can be traced across retries.
pub const BATCH_ID_HEADER: &str = "x-pixellift-batch-id";

pub struct App<W> {
    pub writer: W,
    pub allow_iam_caller: bool,
    pub retry: Retry,
}

/// What happened to one call, for the single INFO log line.
#[derive(Default)]
struct CallLog {
    identity_hash: Option<String>,
    items: usize,
    unprocessed: usize,
    first_seq: i64,
    last_seq: i64,
}

impl<W: BatchWriter> App<W> {
    pub async fn handle(&self, req: LambdaFunctionUrlRequest) -> LambdaFunctionUrlResponse {
        let ctx = &req.request_context;
        let method = ctx.http.method.as_deref().unwrap_or("");
        let path = req.raw_path.as_deref().unwrap_or("");
        let batch_id = req
            .headers
            .get(BATCH_ID_HEADER)
            .and_then(|v| v.to_str().ok())
            .map(|s| s.chars().take(64).collect::<String>())
            .unwrap_or_default();

        let mut log = CallLog::default();
        let (status, outcome, body) = match (method, path) {
            ("POST", "/v1/events") => self.upload(&req, &mut log).await,
            _ => (404, "not_found", error_body("not_found", "no such route")),
        };

        tracing::info!(
            request_id = ctx.request_id.as_deref().unwrap_or(""),
            batch_id,
            identity = log.identity_hash.as_deref().unwrap_or(""),
            route = format!("{method} {path}"),
            items = log.items,
            unprocessed = log.unprocessed,
            first_seq = log.first_seq,
            last_seq = log.last_seq,
            status,
            outcome,
            "call"
        );
        response(status, body)
    }

    async fn upload(
        &self,
        req: &LambdaFunctionUrlRequest,
        log: &mut CallLog,
    ) -> (i64, &'static str, serde_json::Value) {
        let Some(pk) = caller::partition_key(&req.request_context, self.allow_iam_caller) else {
            return (
                403,
                "forbidden",
                error_body("forbidden", "caller has no backup identity"),
            );
        };
        log.identity_hash = Some(caller::identity_hash(&pk));

        if req.is_base64_encoded {
            return (
                415,
                "unsupported_media_type",
                error_body(
                    "unsupported_media_type",
                    "send the body as application/json",
                ),
            );
        }
        let body = req.body.as_deref().unwrap_or("");
        if body.len() > MAX_BODY_BYTES {
            return (
                413,
                "body_too_large",
                error_body(
                    "body_too_large",
                    &format!("body is over {MAX_BODY_BYTES} bytes"),
                ),
            );
        }
        let upload = match wire::parse_upload(body) {
            Ok(u) => u,
            Err(e) => {
                let status = if matches!(e, WireError::PayloadTooLarge { .. }) {
                    413
                } else {
                    400
                };
                return (status, e.code(), error_body(e.code(), &e.message()));
            }
        };
        log.items = upload.events.len();
        log.first_seq = upload.first_seq();
        log.last_seq = upload.last_seq();

        let items = upload
            .events
            .iter()
            .map(|e| store::event_item(&pk, e))
            .collect();
        match store::write_all(&self.writer, items, self.retry).await {
            Ok(stored) => (
                200,
                "stored",
                json!({
                    "stored": stored,
                    "first_seq": upload.first_seq(),
                    "last_seq": upload.last_seq(),
                }),
            ),
            Err(StoreError::Incomplete { unprocessed }) => {
                log.unprocessed = unprocessed;
                (
                    503,
                    "incomplete",
                    error_body(
                        "incomplete",
                        "not every event was stored; resend the request",
                    ),
                )
            }
            Err(StoreError::Sdk(e)) => {
                tracing::error!(error = e, "dynamodb write failed");
                (
                    500,
                    "store_error",
                    error_body("store_error", "storage failed; resend later"),
                )
            }
        }
    }
}

fn error_body(code: &str, message: &str) -> serde_json::Value {
    json!({ "error": code, "message": message })
}

fn response(status: i64, body: serde_json::Value) -> LambdaFunctionUrlResponse {
    let mut headers = HeaderMap::new();
    headers.insert(CONTENT_TYPE, HeaderValue::from_static("application/json"));
    let mut r = LambdaFunctionUrlResponse::default();
    r.status_code = status;
    r.headers = headers;
    r.body = Some(body.to_string());
    r
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::RefCell;
    use std::time::Duration;
    use store::Item;

    #[derive(Default)]
    struct Recorder {
        written: RefCell<Vec<Item>>,
        fail: bool,
    }

    impl BatchWriter for Recorder {
        async fn write_batch(&self, items: Vec<Item>) -> Result<Vec<Item>, StoreError> {
            if self.fail {
                return Ok(items);
            }
            self.written.borrow_mut().extend(items);
            Ok(vec![])
        }
    }

    fn app(writer: Recorder) -> App<Recorder> {
        App {
            writer,
            allow_iam_caller: true,
            retry: Retry {
                attempts: 2,
                base_delay: Duration::ZERO,
            },
        }
    }

    fn request(method: &str, path: &str, body: &str) -> LambdaFunctionUrlRequest {
        let event = json!({
            "rawPath": path,
            "headers": { "x-pixellift-batch-id": "b-1" },
            "requestContext": {
                "requestId": "r-1",
                "timeEpoch": 0,
                "http": { "method": method, "path": path },
                "authorizer": { "iam": { "userArn": "arn:aws:sts::123456789012:assumed-role/x/dev" } }
            },
            "body": body,
            "isBase64Encoded": false
        });
        serde_json::from_value(event).unwrap()
    }

    fn contract(name: &str) -> String {
        let path = format!(
            "{}/../../../contracts/upload/{name}",
            env!("CARGO_MANIFEST_DIR")
        );
        std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{path}: {e}"))
    }

    fn body_json(r: &LambdaFunctionUrlResponse) -> serde_json::Value {
        serde_json::from_str(r.body.as_deref().unwrap()).unwrap()
    }

    #[tokio::test]
    async fn stores_the_synthetic_contract_diary() {
        let a = app(Recorder::default());
        let r = a
            .handle(request(
                "POST",
                "/v1/events",
                &contract("valid_upload.json"),
            ))
            .await;
        assert_eq!(r.status_code, 200, "{:?}", r.body);
        let written = a.writer.written.borrow();
        let expected: serde_json::Value =
            serde_json::from_str(&contract("valid_upload.expected_items.json")).unwrap();
        let expected = expected.as_array().unwrap();
        assert_eq!(written.len(), expected.len());
        assert_eq!(body_json(&r)["stored"], expected.len());
        for (item, want) in written.iter().zip(expected) {
            let s = |k: &str| match &item[k] {
                aws_sdk_dynamodb::types::AttributeValue::S(v) => v.clone(),
                aws_sdk_dynamodb::types::AttributeValue::N(v) => v.clone(),
                other => panic!("{k}: {other:?}"),
            };
            assert!(s("pk").starts_with("test#"));
            for k in [
                "sk",
                "seq",
                "type",
                "schema_version",
                "created_at_utc",
                "tz_offset_minutes",
                "payload",
            ] {
                assert_eq!(s(k), want[k].as_str().unwrap(), "{k} at sk {}", s("sk"));
            }
        }
    }

    #[tokio::test]
    async fn the_gap_contract_is_refused_and_nothing_is_written() {
        let a = app(Recorder::default());
        let r = a
            .handle(request("POST", "/v1/events", &contract("gap_in_seq.json")))
            .await;
        assert_eq!(r.status_code, 400);
        assert_eq!(body_json(&r)["error"], "seq_not_contiguous");
        assert!(a.writer.written.borrow().is_empty());
    }

    #[tokio::test]
    async fn unknown_routes_are_404() {
        let r = app(Recorder::default())
            .handle(request("GET", "/v1/head", ""))
            .await;
        assert_eq!(r.status_code, 404);
    }

    #[tokio::test]
    async fn without_an_identity_the_call_is_403() {
        let mut a = app(Recorder::default());
        a.allow_iam_caller = false;
        let r = a
            .handle(request(
                "POST",
                "/v1/events",
                &contract("valid_upload.json"),
            ))
            .await;
        assert_eq!(r.status_code, 403);
    }

    #[tokio::test]
    async fn stuck_writes_are_503_so_the_client_resends() {
        let a = app(Recorder {
            fail: true,
            ..Default::default()
        });
        let r = a
            .handle(request(
                "POST",
                "/v1/events",
                &contract("valid_upload.json"),
            ))
            .await;
        assert_eq!(r.status_code, 503);
        assert_eq!(body_json(&r)["error"], "incomplete");
    }

    #[tokio::test]
    async fn a_base64_body_is_refused() {
        let mut req = request("POST", "/v1/events", "e30=");
        req.is_base64_encoded = true;
        let r = app(Recorder::default()).handle(req).await;
        assert_eq!(r.status_code, 415);
    }

    #[tokio::test]
    async fn an_oversized_body_is_413() {
        let big = " ".repeat(MAX_BODY_BYTES + 1);
        let r = app(Recorder::default())
            .handle(request("POST", "/v1/events", &big))
            .await;
        assert_eq!(r.status_code, 413);
    }
}
