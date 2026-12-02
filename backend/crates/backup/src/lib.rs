//! The PixelLift backup Lambda: one-way backup and restore of a phone's diary.
//!
//! It runs behind a [Lambda Function URL] with auth `AWS_IAM`, so unsigned
//! calls never reach it. [`App::handle`] routes four calls:
//!
//! | Route | What it does | Replies |
//! | :--- | :--- | :--- |
//! | `POST /v1/events` | Stores a batch ([`wire`]); moves the high-water mark | 200 `{stored, high_water_seq, stubs}`, 409 `other_diary`, 412 `not_next` + the mark, 400/413 [`wire::WireError`], 503 `incomplete` |
//! | `GET /v1/head` | The partition's diary id and mark | 200 `{diary_id, high_water_seq}` (`null` and 0 when empty) |
//! | `GET /v1/events?after=<token>` | One restore page, up to [`PAGE_LIMIT`] events | 200 `{events, next}`, 400 `bad_token` |
//! | `DELETE /v1/account` | Deletes the partition: the head first, then up to [`DELETE_LIMIT`] events per call; revokes Apple's grant when the body carries `apple_authorization_code` ([`apple`]) | 200 `{deleted, more, apple_revoked}`, 400 `bad_body`, 503 `incomplete` |
//!
//! Every route first takes the partition key from the authenticated caller
//! ([`auth::partition_key`]): never from the body. Errors: 401/403
//! ([`auth::AuthError`]), 500 `store_error`.
//!
//! Modules: [`wire`] (format and checks), [`store`] (DynamoDB), [`auth`]
//! (identity), [`caller`] (slice 0 rule). Design: ["Backend API"]. Runbooks:
//! [`docs/runbooks/`].
//!
//! # Examples
//!
//! Driving the handler with a Function URL event (here with the slice 0 test
//! identity and a store with no data):
//!
//! ```
//! use backup::{App, PAGE_LIMIT, auth::IdentityMode, store::*};
//!
//! struct NoTable;
//! impl Store for NoTable {
//!     async fn get_head(&self, _: &str) -> Result<Option<Head>, StoreError> { Ok(None) }
//!     async fn write_batch(&self, i: Vec<Item>) -> Result<Vec<Item>, StoreError> { Ok(i) }
//!     async fn advance_head(&self, _: &str, _: &str, _: i64, _: i64) -> Result<bool, StoreError> { Ok(false) }
//!     async fn delete_batch(&self, _: &str, _: Vec<String>) -> Result<Vec<String>, StoreError> { Ok(vec![]) }
//!     async fn query_events(&self, _: &str, _: &str, _: i32) -> Result<Page, StoreError> {
//!         Ok(Page { items: vec![], last_sk: None })
//!     }
//! }
//!
//! # tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
//! let app = App { store: NoTable, identity: IdentityMode::IamCallerTest,
//!                 retry: Retry::LAMBDA, page_limit: PAGE_LIMIT, apple: backup::apple::NoApple };
//! let event = serde_json::from_value(serde_json::json!({
//!     "rawPath": "/v1/head", "isBase64Encoded": false,
//!     "requestContext": { "timeEpoch": 0, "http": { "method": "GET" },
//!         "authorizer": { "iam": { "userArn": "arn:aws:sts::1:assumed-role/Admin/me" } } }
//! })).unwrap();
//! let reply = app.handle(event).await;
//! assert_eq!(reply.status_code, 200);
//! assert!(reply.body.unwrap().contains(r#""high_water_seq":0"#));
//! # });
//! ```
//!
//! [Lambda Function URL]: https://docs.aws.amazon.com/lambda/latest/dg/urls-configuration.html
//! ["Backend API"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#backend-api
//! [`docs/runbooks/`]: https://github.com/jessn-dev/PixelLift/tree/main/docs/runbooks

#![forbid(unsafe_code)]
#![warn(missing_docs)]

pub mod apple;
pub mod auth;
pub mod caller;
pub mod store;
pub mod wire;

use aws_lambda_events::http::{HeaderMap, HeaderValue, header::CONTENT_TYPE};
use aws_lambda_events::lambda_function_urls::{
    LambdaFunctionUrlRequest, LambdaFunctionUrlResponse,
};
use lambda_runtime::tracing;
use serde::Serialize;
use serde_json::json;

use apple::{RevokeError, Revoker};
use store::{HEAD_SK, Head, Retry, Store, StoreError};
use wire::{FORMAT_NAME, FORMAT_VERSION, MAX_BODY_BYTES, WireError, WireEvent};

/// Header the client may send so one upload can be traced across retries. Its
/// first 64 characters go into the call's log line.
pub const BATCH_ID_HEADER: &str = "x-pixellift-batch-id";

/// Items per restore page. DynamoDB also stops a page at 1 MB, which keeps a
/// response far under the 6 MB Function URL limit.
pub const PAGE_LIMIT: i32 = 100;

/// Most events one `DELETE /v1/account` call deletes, so the call fits the
/// Lambda's 10 seconds; the app repeats the call while `more` is true.
pub const DELETE_LIMIT: usize = 500;

/// The handler and its dependencies. The binary builds one at cold start
/// with a [`store::DynamoStore`]; tests use other [`Store`]s.
pub struct App<S, R = apple::NoApple> {
    /// The table.
    pub store: S,
    /// How callers are identified ([`auth::IdentityMode`]).
    pub identity: auth::IdentityMode,
    /// Backoff for unprocessed batch items ([`Retry::LAMBDA`] in production).
    pub retry: Retry,
    /// Items per restore page ([`PAGE_LIMIT`] in production).
    pub page_limit: i32,
    /// Revokes Apple's grant on account deletion ([`apple::AppleRevoker`] in
    /// production once the key is configured).
    pub apple: R,
}

/// What happened to one call, for the single INFO log line.
#[derive(Default)]
struct CallLog {
    identity_hash: Option<String>,
    items: usize,
    unprocessed: usize,
    stubs: usize,
    first_seq: i64,
    last_seq: i64,
}

/// Status, a stable outcome code for the log, and the JSON body.
type Reply = (i64, &'static str, String);

impl<S: Store, R: Revoker> App<S, R> {
    /// Handles one Function URL request and writes one JSON log line
    /// (request id, batch id, hashed identity, counts, status, outcome; never
    /// payloads or tokens). See the [crate docs](crate) for routes and replies.
    ///
    /// It never fails: every error becomes an HTTP status in the response.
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
            ("POST", "/v1/events")
            | ("GET", "/v1/events")
            | ("GET", "/v1/head")
            | ("DELETE", "/v1/account") => {
                match auth::partition_key(&self.identity, ctx, &req.headers) {
                    Err(e) => error(e.status(), e.code(), "caller has no valid backup identity"),
                    Ok(pk) => {
                        log.identity_hash = Some(caller::identity_hash(&pk));
                        match method {
                            "POST" => self.upload(&pk, &req, &mut log).await,
                            "DELETE" => self.delete_account(&pk, &req, &mut log).await,
                            _ if path == "/v1/head" => self.head(&pk).await,
                            _ => self.restore_page(&pk, &req, &mut log).await,
                        }
                    }
                }
            }
            _ => error(404, "not_found", "no such route"),
        };

        tracing::info!(
            request_id = ctx.request_id.as_deref().unwrap_or(""),
            batch_id,
            identity = log.identity_hash.as_deref().unwrap_or(""),
            route = format!("{method} {path}"),
            items = log.items,
            unprocessed = log.unprocessed,
            stubs = log.stubs,
            first_seq = log.first_seq,
            last_seq = log.last_seq,
            status,
            outcome,
            "call"
        );
        response(status, body)
    }

    async fn upload(&self, pk: &str, req: &LambdaFunctionUrlRequest, log: &mut CallLog) -> Reply {
        if req.is_base64_encoded {
            return error(
                415,
                "unsupported_media_type",
                "send the body as application/json",
            );
        }
        let body = req.body.as_deref().unwrap_or("");
        if body.len() > MAX_BODY_BYTES {
            return error(
                413,
                "body_too_large",
                &format!("body is over {MAX_BODY_BYTES} bytes"),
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
                return error(status, e.code(), &e.message());
            }
        };
        let (first, last) = (upload.first_seq(), upload.last_seq());
        log.items = upload.events.len();
        log.stubs = upload.stubs();
        log.first_seq = first;
        log.last_seq = last;

        // The diary guard (D7) and the "next batch" rule (412).
        let head = match self.store.get_head(pk).await {
            Ok(h) => h,
            Err(e) => return store_failure(e),
        };
        if let Some(r) = check_head(head.as_ref(), &upload.diary_id, first) {
            return r;
        }

        let items = upload
            .events
            .iter()
            .map(|e| store::event_item(pk, e))
            .collect();
        match store::write_all(&self.store, items, self.retry).await {
            Ok(_) => {}
            Err(StoreError::Incomplete { unprocessed }) => {
                log.unprocessed = unprocessed;
                return error(
                    503,
                    "incomplete",
                    "not every event was stored; resend the request",
                );
            }
            Err(e) => return store_failure(e),
        }

        // Move the mark only after every item is stored.
        match self
            .store
            .advance_head(pk, &upload.diary_id, first, last)
            .await
        {
            Ok(true) => stored(log.items, last, log.stubs),
            Ok(false) => {
                // Another call moved the head between our read and update.
                // Re-read and answer from what the server holds now.
                match self.store.get_head(pk).await {
                    Ok(Some(h)) if h.diary_id == upload.diary_id && h.high_water_seq >= last => {
                        stored(log.items, h.high_water_seq, log.stubs)
                    }
                    Ok(h) => check_head(h.as_ref(), &upload.diary_id, first)
                        .unwrap_or_else(|| not_next(h.map_or(0, |h| h.high_water_seq))),
                    Err(e) => store_failure(e),
                }
            }
            Err(e) => store_failure(e),
        }
    }

    async fn head(&self, pk: &str) -> Reply {
        match self.store.get_head(pk).await {
            Ok(h) => (
                200,
                "head",
                json!({
                    "format": FORMAT_NAME,
                    "format_version": FORMAT_VERSION,
                    "diary_id": h.as_ref().map(|h| h.diary_id.clone()),
                    "high_water_seq": h.map_or(0, |h| h.high_water_seq),
                })
                .to_string(),
            ),
            Err(e) => store_failure(e),
        }
    }

    /// One page of events in sort-key order. Only events up to the head's
    /// high-water mark are returned: anything above it was stored by a batch
    /// whose head update never happened, and its client will resend it.
    async fn restore_page(
        &self,
        pk: &str,
        req: &LambdaFunctionUrlRequest,
        log: &mut CallLog,
    ) -> Reply {
        let after = match req.query_string_parameters.get("after") {
            None => HEAD_SK.to_string(),
            Some(t) => match wire::normalize_uuid(t) {
                Some(sk) => sk,
                None => return error(400, "bad_token", "after is not a page token"),
            },
        };
        let head = match self.store.get_head(pk).await {
            Ok(h) => h,
            Err(e) => return store_failure(e),
        };
        let Some(head) = head else {
            return page_reply(None, vec![], None);
        };
        let page = match self.store.query_events(pk, &after, self.page_limit).await {
            Ok(p) => p,
            Err(e) => return store_failure(e),
        };
        let mut events = Vec::with_capacity(page.items.len());
        for item in &page.items {
            match store::item_event(item) {
                Ok(e) if e.seq <= head.high_water_seq => events.push(e),
                Ok(_) => {}
                Err(e) => return store_failure(e),
            }
        }
        log.items = events.len();
        log.stubs = events.iter().filter(|e| e.stub).count();
        page_reply(Some(&head), events, page.last_sk)
    }
}

impl<S: Store, R: Revoker> App<S, R> {
    /// Deletes the caller's backup: the head first, so the backup reads as
    /// empty at once and a restore never sees part of it; then up to
    /// [`DELETE_LIMIT`] events. With `apple_authorization_code` in the body it
    /// first revokes Apple's grant. A failed revocation doesn't stop the
    /// deletion: `apple_revoked` is `false` and the app says how to remove
    /// PixelLift from Apple's list. The Cognito user is deleted by the app
    /// with its own access token.
    async fn delete_account(
        &self,
        pk: &str,
        req: &LambdaFunctionUrlRequest,
        log: &mut CallLog,
    ) -> Reply {
        #[derive(serde::Deserialize)]
        struct Body {
            apple_authorization_code: Option<String>,
        }
        let text = req.body.as_deref().unwrap_or("").trim();
        let code = if text.is_empty() {
            None
        } else {
            match serde_json::from_str::<Body>(text) {
                Ok(b) => b.apple_authorization_code.filter(|c| !c.is_empty()),
                Err(_) => return error(400, "bad_body", "the body is not a deletion request"),
            }
        };
        let apple_revoked = match code {
            None => None,
            Some(code) => match self.apple.revoke(&code).await {
                Ok(()) => Some(true),
                Err(e) => {
                    let reason = match &e {
                        RevokeError::NotConfigured => "not_configured".to_string(),
                        RevokeError::Key(m) | RevokeError::Apple(m) => m.clone(),
                    };
                    tracing::warn!(reason, "apple revocation failed");
                    Some(false)
                }
            },
        };

        if let Err(e) =
            store::delete_all(&self.store, pk, vec![HEAD_SK.to_string()], self.retry).await
        {
            return delete_failure(e, log);
        }
        let mut deleted = 0;
        let mut after = HEAD_SK.to_string();
        let more = loop {
            let page = match self.store.query_events(pk, &after, self.page_limit).await {
                Ok(p) => p,
                Err(e) => return store_failure(e),
            };
            let sks: Vec<String> = page
                .items
                .iter()
                .filter_map(|i| i.get("sk").and_then(|v| v.as_s().ok()).cloned())
                .collect();
            match store::delete_all(&self.store, pk, sks, self.retry).await {
                Ok(n) => deleted += n,
                Err(e) => return delete_failure(e, log),
            }
            match page.last_sk {
                None => break false,
                Some(_) if deleted >= DELETE_LIMIT => break true,
                Some(sk) => after = sk,
            }
        };
        log.items = deleted;
        (
            200,
            if more { "deleting" } else { "deleted" },
            json!({ "deleted": deleted, "more": more, "apple_revoked": apple_revoked }).to_string(),
        )
    }
}

fn delete_failure(e: StoreError, log: &mut CallLog) -> Reply {
    match e {
        StoreError::Incomplete { unprocessed } => {
            log.unprocessed = unprocessed;
            error(
                503,
                "incomplete",
                "not everything was deleted; send the request again",
            )
        }
        e => store_failure(e),
    }
}

/// `None` when the batch may be stored; otherwise the 409 or 412 reply.
fn check_head(head: Option<&Head>, diary_id: &str, first: i64) -> Option<Reply> {
    match head {
        Some(h) if h.diary_id != diary_id => Some(error(
            409,
            "other_diary",
            "this backup holds a different diary; nothing was stored",
        )),
        Some(h) if first != h.high_water_seq + 1 => Some(not_next(h.high_water_seq)),
        None if first != 1 => Some(not_next(0)),
        _ => None,
    }
}

fn not_next(high_water_seq: i64) -> Reply {
    (
        412,
        "not_next",
        json!({
            "error": "not_next",
            "message": "the batch must start at high_water_seq + 1",
            "high_water_seq": high_water_seq,
        })
        .to_string(),
    )
}

fn stored(count: usize, high_water_seq: i64, stubs: usize) -> Reply {
    (
        200,
        "stored",
        json!({ "stored": count, "high_water_seq": high_water_seq, "stubs": stubs }).to_string(),
    )
}

#[derive(Serialize)]
struct PageBody<'a> {
    format: &'a str,
    format_version: i64,
    diary_id: Option<&'a str>,
    high_water_seq: i64,
    events: Vec<WireEvent>,
    /// Opaque token for the next page; `null` on the last page.
    next: Option<String>,
}

fn page_reply(head: Option<&Head>, events: Vec<WireEvent>, next: Option<String>) -> Reply {
    let body = PageBody {
        format: FORMAT_NAME,
        format_version: FORMAT_VERSION,
        diary_id: head.map(|h| h.diary_id.as_str()),
        high_water_seq: head.map_or(0, |h| h.high_water_seq),
        events,
        next,
    };
    // Serialized directly so each payload keeps its exact bytes.
    match serde_json::to_string(&body) {
        Ok(s) => (200, "page", s),
        Err(e) => store_failure(StoreError::Corrupt(e.to_string())),
    }
}

fn store_failure(e: StoreError) -> Reply {
    tracing::error!(error = ?e, "store call failed");
    error(500, "store_error", "storage failed; try again later")
}

fn error(status: i64, code: &'static str, message: &str) -> Reply {
    (
        status,
        code,
        json!({ "error": code, "message": message }).to_string(),
    )
}

fn response(status: i64, body: String) -> LambdaFunctionUrlResponse {
    let mut headers = HeaderMap::new();
    headers.insert(CONTENT_TYPE, HeaderValue::from_static("application/json"));
    let mut r = LambdaFunctionUrlResponse::default();
    r.status_code = status;
    r.headers = headers;
    r.body = Some(body);
    r
}

#[cfg(test)]
mod tests;
