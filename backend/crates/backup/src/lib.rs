//! Backup Lambda (Epic 1b design, "Backend API").
//!
//! * `POST /v1/events`: upload a batch (M6.2 contract: head, 409, 412, stubs).
//! * `GET /v1/head`: the partition's diary id and high-water mark.
//! * `GET /v1/events?after=<token>`: one restore page (D20).
//!
//! Every route takes the partition key from the authenticated caller only:
//! the invited IAM role plus a verified user-pool ID token (`auth.rs`).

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

use store::{HEAD_SK, Head, Retry, Store, StoreError};
use wire::{FORMAT_NAME, FORMAT_VERSION, MAX_BODY_BYTES, WireError, WireEvent};

/// Header the client may send so one upload can be traced across retries.
pub const BATCH_ID_HEADER: &str = "x-pixellift-batch-id";

/// Items per restore page. DynamoDB also stops a page at 1 MB, which keeps a
/// response far under the 6 MB Function URL limit.
pub const PAGE_LIMIT: i32 = 100;

pub struct App<S> {
    pub store: S,
    pub identity: auth::IdentityMode,
    pub retry: Retry,
    pub page_limit: i32,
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

impl<S: Store> App<S> {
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
            ("POST", "/v1/events") | ("GET", "/v1/events") | ("GET", "/v1/head") => {
                match auth::partition_key(&self.identity, ctx, &req.headers) {
                    Err(e) => error(e.status(), e.code(), "caller has no valid backup identity"),
                    Ok(pk) => {
                        log.identity_hash = Some(caller::identity_hash(&pk));
                        match method {
                            "POST" => self.upload(&pk, &req, &mut log).await,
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
