//! The PixelLift backup Lambda: one-way backup and restore of a phone's diary.
//!
//! It runs behind a [Lambda Function URL] with auth `AWS_IAM`, so unsigned
//! calls never reach it. [`App::handle`] routes five calls:
//!
//! | Route | What it does | Replies |
//! | :--- | :--- | :--- |
//! | `POST /v1/events` | Stores a batch ([`wire`]); moves the high-water mark | 200 `{stored, high_water_seq, stubs}`, 409 `other_diary`, 412 `not_next` + the mark, 400/413 [`wire::WireError`], 503 `incomplete` |
//! | `GET /v1/head` | The partition's diary id and mark | 200 `{diary_id, high_water_seq}` (`null` and 0 when empty) |
//! | `GET /v1/events?after=<token>` | One restore page, up to [`PAGE_LIMIT`] events | 200 `{events, next}`, 400 `bad_token` |
//! | `POST /v1/device/claim` | Makes the caller's phone ([`DEVICE_HEADER`]) the account's active device; with `{"take_over": true}` it replaces another one | 200 `{active, claimed_at, last_backup_at}`, 409 `device_not_active` + `claimed_at`, `last_backup_at`, 400 `bad_device`/`bad_body` |
//! | `DELETE /v1/account` | Deletes the partition: the head first, then up to [`DELETE_LIMIT`] events per call; revokes Apple's grant when the body carries `apple_authorization_code` ([`apple`]) | 200 `{deleted, more, apple_revoked}`, 400 `bad_body`, 503 `incomplete` |
//!
//! Every route first takes the partition key from the authenticated caller
//! ([`auth::partition_key`]): never from the body. One active phone per
//! account (JBN-decisions 2026-12-02 and 2026-12-04): once a phone has
//! claimed, the three backup routes answer only that phone's
//! [`DEVICE_HEADER`] and give everyone else, builds without the header
//! included, 409 `device_not_active`. Before any claim, the first phone that
//! uploads with the header claims (reads never claim); builds without it are
//! served. `DELETE /v1/account`
//! works from any phone. Errors: 401/403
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
//!     async fn mark_deleted(&self, _: &str, _: &str) -> Result<(), StoreError> { Ok(()) }
//!     async fn advance_head(&self, _: &str, _: &str, _: i64, _: i64, _: &str) -> Result<bool, StoreError> { Ok(false) }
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
use store::{DEVICE_SK, Device, HEAD_SK, Head, Retry, Store, StoreError};
use wire::{FORMAT_NAME, FORMAT_VERSION, MAX_BODY_BYTES, WireError, WireEvent};

/// Header the client may send so one upload can be traced across retries. Its
/// first 64 characters go into the call's log line.
pub const BATCH_ID_HEADER: &str = "x-pixellift-batch-id";

/// Header carrying the phone's random device id (a UUID kept in the iPhone's
/// Keychain). One active phone per account: see [`Device`] and
/// `POST /v1/device/claim`. Builds before 16 don't send it.
pub const DEVICE_HEADER: &str = "x-pixellift-device";

/// Items per restore page. DynamoDB also stops a page at 1 MB, which keeps a
/// response far under the 6 MB Function URL limit.
pub const PAGE_LIMIT: i32 = 100;

/// Most events one `DELETE /v1/account` call deletes, so the call fits the
/// Lambda's 10 seconds; the app repeats the call while `more` is true.
pub const DELETE_LIMIT: usize = 500;

/// The time one `DELETE /v1/account` call spends (Apple revocation and
/// batch retries together) before it stops with `more` set: 5 of the
/// Lambda's 10 seconds, leaving 5 for the last page and the reply
/// (JBN-decision 2026-12-09).
pub const DELETE_TIME_BUDGET: std::time::Duration = std::time::Duration::from_secs(5);

/// How long after an account deletion no upload can start a new backup in
/// that partition (24 hours, in milliseconds; JBN-decision 2026-12-09). Longer than any token or
/// credential a signed-in phone still holds (1 hour), so another phone
/// still signed in to the deleted account can't bring the backup back.
pub const DELETED_HOLD_MS: i64 = 24 * 60 * 60 * 1000;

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

        let now = rfc3339(ctx.time_epoch);
        let deleted_before = rfc3339(ctx.time_epoch - DELETED_HOLD_MS);
        let mut log = CallLog::default();
        let (status, outcome, body) = match (method, path) {
            ("POST", "/v1/events")
            | ("GET", "/v1/events")
            | ("GET", "/v1/head")
            | ("POST", "/v1/device/claim")
            | ("DELETE", "/v1/account") => {
                match auth::partition_key(&self.identity, ctx, &req.headers) {
                    Err(e) => error(e.status(), e.code(), "caller has no valid backup identity"),
                    Ok(pk) => {
                        log.identity_hash = Some(caller::identity_hash(&pk));
                        match device_header(&req) {
                            Err(r) => r,
                            // Account deletion works from any signed-in phone.
                            Ok(_) if method == "DELETE" => {
                                self.delete_account(&pk, &req, &now, &mut log).await
                            }
                            Ok(device) if path == "/v1/device/claim" => match device {
                                None => error(400, "bad_device", "send the device id header"),
                                Some(d) => self.claim(&pk, &d, &req, &now).await,
                            },
                            Ok(device) => {
                                match self.check_device(&pk, device.as_deref()).await {
                                    DeviceCheck::Refuse(r) => r,
                                    check => match method {
                                        "POST" => {
                                            // The claim waits for the upload's head check, so a
                                            // refused batch never leaves a device item.
                                            let claim = match (&check, &device) {
                                                (DeviceCheck::Claim, Some(d)) => {
                                                    Some((d.as_str(), now.as_str()))
                                                }
                                                _ => None,
                                            };
                                            let reply = self
                                                .upload(&pk, &req, &deleted_before, claim, &mut log)
                                                .await;
                                            if reply.0 == 200
                                                && let Some(d) = &device
                                                && let Err(e) =
                                                    self.store.touch_device(&pk, d, &now).await
                                            {
                                                tracing::warn!(error = ?e, "last_backup_at not updated");
                                            }
                                            reply
                                        }
                                        _ if path == "/v1/head" => self.head(&pk).await,
                                        _ => self.restore_page(&pk, &req, &mut log).await,
                                    },
                                }
                            }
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

    /// One active phone per account (JBN-decisions 2026-12-02 and 2026-12-04).
    ///
    /// * No active device yet: an upload with a device id makes that phone
    ///   the active device (first to back up wins: [`DeviceCheck::Claim`],
    ///   claimed by the upload only after its head check passes, so a refused
    ///   batch never leaves a device item behind). Reads (head,
    ///   restore pages) never claim, so signing in and restoring on a new
    ///   iPhone doesn't stop the old one. A caller without a device id (builds
    ///   before 16) is let through.
    /// * An active device: only a caller with that device id is served.
    ///   Everyone else, a caller without a device id included, gets 409
    ///   `device_not_active` (decision A, 2026-12-04).
    async fn check_device(&self, pk: &str, device: Option<&str>) -> DeviceCheck {
        let active = match self.store.get_device(pk).await {
            Ok(d) => d,
            Err(e) => return DeviceCheck::Refuse(store_failure(e)),
        };
        match (active, device) {
            (Some(a), Some(me)) if a.device_id == me => DeviceCheck::Pass,
            (Some(a), _) => DeviceCheck::Refuse(not_active(&a)),
            (None, None) => DeviceCheck::Pass,
            (None, Some(_)) => DeviceCheck::Claim,
        }
    }

    /// Makes `me` the active device when there is none (first to back up
    /// wins). `None` lets the upload go on; otherwise the 409 or error reply.
    async fn claim_free_device(&self, pk: &str, me: &str, now: &str) -> Option<Reply> {
        match self.store.claim_device(pk, me, now, false).await {
            Ok(Some(_)) => None,
            // Another phone claimed between the read and the update.
            Ok(None) => match self.store.get_device(pk).await {
                Ok(Some(a)) => Some(not_active(&a)),
                Ok(None) => Some(error(503, "incomplete", "try again")),
                Err(e) => Some(store_failure(e)),
            },
            Err(e) => Some(store_failure(e)),
        }
    }

    /// `POST /v1/device/claim` with `{"take_over": bool}`: makes the caller's
    /// device active. Without `take_over`, another active device gets 409
    /// `device_not_active` with its `claimed_at` and `last_backup_at`, so the
    /// app can ask "Take over?". With it, the caller replaces that device.
    async fn claim(
        &self,
        pk: &str,
        device: &str,
        req: &LambdaFunctionUrlRequest,
        now: &str,
    ) -> Reply {
        #[derive(serde::Deserialize)]
        struct Body {
            #[serde(default)]
            take_over: bool,
        }
        let text = req.body.as_deref().unwrap_or("").trim();
        let take_over = if text.is_empty() {
            false
        } else {
            match serde_json::from_str::<Body>(text) {
                Ok(b) => b.take_over,
                Err(_) => return error(400, "bad_body", "the body is not a claim request"),
            }
        };
        match self.store.claim_device(pk, device, now, take_over).await {
            // The device as the claim left it, not a second read that another
            // phone's take-over could change.
            Ok(Some(d)) => (
                200,
                if take_over { "taken_over" } else { "claimed" },
                json!({
                    "active": true,
                    "claimed_at": d.claimed_at,
                    "last_backup_at": d.last_backup_at,
                })
                .to_string(),
            ),
            Ok(None) => match self.store.get_device(pk).await {
                Ok(Some(a)) => not_active(&a),
                Ok(None) => error(503, "incomplete", "try again"),
                Err(e) => store_failure(e),
            },
            Err(e) => store_failure(e),
        }
    }

    async fn upload(
        &self,
        pk: &str,
        req: &LambdaFunctionUrlRequest,
        deleted_before: &str,
        claim: Option<(&str, &str)>,
        log: &mut CallLog,
    ) -> Reply {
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
        // A batch 1 on a partition deleted less than DELETED_HOLD_MS ago:
        // refused before anything is written or claimed.
        if head.is_none() {
            match self.deleted_recently(pk, deleted_before).await {
                Ok(true) => return account_deleted(),
                Ok(false) => {}
                Err(e) => return store_failure(e),
            }
        }
        if let Some((me, now)) = claim
            && let Some(r) = self.claim_free_device(pk, me, now).await
        {
            return r;
        }

        let items = upload
            .events
            .iter()
            .map(|e| store::event_item(pk, &upload.diary_id, e))
            .collect();
        if let Err(e) = store::write_all(&self.store, items, self.retry).await {
            // Deleted while this batch was being written, whatever stopped the
            // write: remove what it wrote rather than leave part of it (and
            // the device item it claimed) in the deleted partition.
            if head.is_none() && matches!(self.deleted_recently(pk, deleted_before).await, Ok(true))
            {
                return self.undo_after_deletion(pk, &upload).await;
            }
            return match e {
                StoreError::Incomplete { unprocessed } => {
                    log.unprocessed = unprocessed;
                    error(
                        503,
                        "incomplete",
                        "not every event was stored; resend the request",
                    )
                }
                e => store_failure(e),
            };
        }

        // Move the mark only after every item is stored.
        match self
            .store
            .advance_head(pk, &upload.diary_id, first, last, deleted_before)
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
                    // No head although the update failed: the account was
                    // deleted while this batch was being stored (a batch 1
                    // fails only on a recent deletion marker; a later batch
                    // had a head when it started). Remove what this call
                    // wrote, and the device item its check may have created,
                    // so nothing outlives the deletion.
                    Ok(None) => self.undo_after_deletion(pk, &upload).await,
                    Ok(h) => check_head(h.as_ref(), &upload.diary_id, first)
                        .unwrap_or_else(|| not_next(h.map_or(0, |h| h.high_water_seq))),
                    Err(e) => store_failure(e),
                }
            }
            Err(e) => store_failure(e),
        }
    }

    /// Whether the partition's head is a deletion marker set at or after
    /// `deleted_before` (inside [`DELETED_HOLD_MS`]).
    async fn deleted_recently(&self, pk: &str, deleted_before: &str) -> Result<bool, StoreError> {
        Ok(self
            .store
            .deleted_at(pk)
            .await?
            .is_some_and(|at| at.as_str() >= deleted_before))
    }

    /// Removes what an upload wrote, and the device item it may have claimed,
    /// in a partition deleted meanwhile, and answers 409 `account_deleted`,
    /// so nothing outlives the deletion.
    async fn undo_after_deletion(&self, pk: &str, upload: &wire::CheckedUpload) -> Reply {
        let mut sks: Vec<String> = upload.events.iter().map(|e| e.id.clone()).collect();
        sks.push(DEVICE_SK.to_string());
        if let Err(e) = store::delete_all(&self.store, pk, sks, self.retry).await {
            tracing::error!(error = ?e, "cleanup after a deletion failed");
        }
        account_deleted()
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
            // An item of another diary (stored by a batch whose head check
            // raced with a new diary) is never part of this backup. Items
            // from before 2026-12-09 have no diary id and count.
            if store::item_diary_id(item).is_some_and(|d| d != head.diary_id) {
                continue;
            }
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
    /// Deletes the caller's backup: the head first, replaced by a deletion
    /// marker ([`Store::mark_deleted`]), so the backup reads as empty at once,
    /// a restore never sees part of it, and for [`DELETED_HOLD_MS`] no upload
    /// still in flight can start it again; then the device item and up to
    /// [`DELETE_LIMIT`] events. With `apple_authorization_code` in the body it
    /// first revokes Apple's grant. A failed revocation doesn't stop the
    /// deletion: `apple_revoked` is `false` and the app says how to remove
    /// PixelLift from Apple's list. The Cognito user is deleted by the app
    /// with its own access token.
    async fn delete_account(
        &self,
        pk: &str,
        req: &LambdaFunctionUrlRequest,
        now: &str,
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
        // One time budget for the whole call: Apple (up to 2 x 3 s) and every
        // page's retries share it, so the call ends with `more` well inside
        // the Lambda's 10 seconds instead of being cut off at 10 s.
        let started = std::time::Instant::now();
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

        if let Err(e) = self.store.mark_deleted(pk, now).await {
            return store_failure(e);
        }
        // From here the backup reads as deleted. Anything left over (the time
        // budget spent, items DynamoDB didn't process) answers 200 with `more`,
        // and the app sends the call again: a 503 said nothing was deleted and
        // lost Apple's single-use code and its result.
        let retry = || Retry {
            max_wait: self
                .retry
                .max_wait
                .min(DELETE_TIME_BUDGET.saturating_sub(started.elapsed())),
            ..self.retry
        };
        let mut deleted = 0;
        let more = 'run: {
            match store::delete_all(&self.store, pk, vec![DEVICE_SK.to_string()], retry()).await {
                Ok(_) => {}
                Err(StoreError::Incomplete { unprocessed }) => {
                    log.unprocessed = unprocessed;
                    break 'run true;
                }
                Err(e) => return store_failure(e),
            }
            let mut after = HEAD_SK.to_string();
            loop {
                if started.elapsed() >= DELETE_TIME_BUDGET {
                    break 'run true;
                }
                let page = match self.store.query_events(pk, &after, self.page_limit).await {
                    Ok(p) => p,
                    Err(e) => return store_failure(e),
                };
                let sks: Vec<String> = page
                    .items
                    .iter()
                    .filter_map(|i| i.get("sk").and_then(|v| v.as_s().ok()).cloned())
                    .collect();
                match store::delete_all(&self.store, pk, sks, retry()).await {
                    Ok(n) => deleted += n,
                    Err(StoreError::Incomplete { unprocessed }) => {
                        log.unprocessed = unprocessed;
                        break 'run true;
                    }
                    Err(e) => return store_failure(e),
                }
                match page.last_sk {
                    None => break 'run false,
                    Some(_) if deleted >= DELETE_LIMIT => break 'run true,
                    Some(sk) => after = sk,
                }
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

/// What the device check lets a call do.
enum DeviceCheck {
    /// Served.
    Pass,
    /// No active device and the caller sent one: a read is served; an upload
    /// claims the account once its head check passes.
    Claim,
    /// Refused with this reply (another phone is active, or the store failed).
    Refuse(Reply),
}

/// `None` when the batch may be stored; otherwise the 409 or 412 reply.
fn check_head(head: Option<&Head>, diary_id: &str, first: i64) -> Option<Reply> {
    match head {
        Some(h) if h.diary_id != diary_id => Some(error(
            409,
            "other_diary",
            "this backup holds a different diary; nothing was stored",
        )),
        // Checked: a mark at `i64::MAX` has no next batch.
        Some(h) if h.high_water_seq.checked_add(1) != Some(first) => {
            Some(not_next(h.high_water_seq))
        }
        None if first != 1 => Some(not_next(0)),
        _ => None,
    }
}

fn account_deleted() -> Reply {
    error(
        409,
        "account_deleted",
        "this backup was deleted; nothing was stored",
    )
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

/// The caller's device id from [`DEVICE_HEADER`], lower case. `Ok(None)`
/// when the header is missing (builds before 16); 400 `bad_device` when it
/// isn't a UUID.
fn device_header(req: &LambdaFunctionUrlRequest) -> Result<Option<String>, Reply> {
    match req.headers.get(DEVICE_HEADER).map(|v| v.to_str()) {
        None => Ok(None),
        Some(Ok(v)) => match wire::normalize_uuid(v.trim()) {
            Some(id) => Ok(Some(id)),
            None => Err(error(400, "bad_device", "the device id is not a UUID")),
        },
        Some(Err(_)) => Err(error(400, "bad_device", "the device id is not a UUID")),
    }
}

/// 409 `device_not_active`: another phone is the account's active device.
fn not_active(active: &Device) -> Reply {
    (
        409,
        "device_not_active",
        json!({
            "error": "device_not_active",
            "message": "this account is active on another iPhone; take over to back up here",
            "claimed_at": active.claimed_at,
            "last_backup_at": active.last_backup_at,
        })
        .to_string(),
    )
}

/// `epoch_ms` (the request's `timeEpoch`) as RFC 3339 UTC with
/// milliseconds, e.g. `2026-12-04T21:06:00.000Z`.
///
/// # Examples
///
/// ```
/// assert_eq!(backup::rfc3339(0), "1970-01-01T00:00:00.000Z");
/// assert_eq!(backup::rfc3339(1_796_418_360_123), "2026-12-04T21:06:00.123Z");
/// ```
pub fn rfc3339(epoch_ms: i64) -> String {
    let ms = epoch_ms.rem_euclid(1000);
    let secs = epoch_ms.div_euclid(1000);
    let days = secs.div_euclid(86_400);
    let sod = secs.rem_euclid(86_400);
    // Howard Hinnant's civil_from_days.
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z.rem_euclid(146_097);
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + i64::from(m <= 2);
    format!(
        "{y:04}-{m:02}-{d:02}T{:02}:{:02}:{:02}.{ms:03}Z",
        sod / 3600,
        sod % 3600 / 60,
        sod % 60
    )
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
