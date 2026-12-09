//! DynamoDB items, the head item and batched writes.
//!
//! One table (`pixellift-backup`, Terraform: [`backend/infra/data/main.tf`]),
//! partition key `pk`, sort key `sk`, both strings. See the design's
//! ["Data model"] and ["Backend API"] sections.
//!
//! | Item | `pk` | `sk` | Other attributes |
//! | :--- | :--- | :--- | :--- |
//! | Event ([`event_item`]) | the caller's partition ([`crate::auth::partition_key`]) | event id, lower case | `diary_id` (missing on items stored before 2026-12-09), `seq` (N), `type`, `schema_version` (N), `created_at_utc`, `tz_offset_minutes` (N), then `payload` (exact string, never a map) **or** `stub = true` |
//! | Head ([`Head`]) | same | [`HEAD_SK`] (`#head`) | `diary_id`, `high_water_seq` (N), `format`, `format_version` (N); **or**, after an account deletion, only `deleted_at` ([`Store::mark_deleted`]) |
//! | Active device ([`Device`]) | same | [`DEVICE_SK`] (`#device`) | `device_id`, `claimed_at`, `last_backup_at` (optional) |
//!
//! Event writes are plain overwrites keyed by event id, so a retried batch
//! stores nothing twice. `#` sorts before every hex digit, so the head is
//! never inside a restore page that starts after it.
//!
//! [`Store`] is the seam: [`DynamoStore`] talks to DynamoDB, the unit tests
//! use an in-memory store with the same conditions, and
//! `tests/dynamodb_local.rs` runs the real expressions against
//! [DynamoDB Local](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DynamoDBLocal.html).
//!
//! [`backend/infra/data/main.tf`]: https://github.com/jessn-dev/PixelLift/blob/main/backend/infra/data/main.tf
//! ["Data model"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#data-model
//! ["Backend API"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#backend-api

use std::collections::HashMap;
use std::future::Future;
use std::time::Duration;

use aws_sdk_dynamodb::error::SdkError;
use aws_sdk_dynamodb::operation::update_item::{UpdateItemError, UpdateItemOutput};
use aws_sdk_dynamodb::types::{
    AttributeValue, DeleteRequest, PutRequest, ReturnValue, WriteRequest,
};
use serde_json::value::RawValue;

use crate::wire::{FORMAT_NAME, FORMAT_VERSION, WireEvent};

/// One DynamoDB item: attribute name to [`AttributeValue`].
pub type Item = HashMap<String, AttributeValue>;

/// Items per [`BatchWriteItem`] call: DynamoDB's limit.
///
/// [`BatchWriteItem`]: https://docs.aws.amazon.com/amazondynamodb/latest/APIReference/API_BatchWriteItem.html
pub const BATCH_SIZE: usize = 25;

/// Sort key of the head item (see [`Head`]).
pub const HEAD_SK: &str = "#head";

/// A partition's head item: which diary it holds and how far it is complete.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Head {
    /// The diary this partition holds (the id of its `seq` 1 event, lower
    /// case). Set by the first upload; a different one gets HTTP 409.
    pub diary_id: String,
    /// The highest `seq` up to which every event is stored with no gap. Moved
    /// only by [`Store::advance_head`].
    pub high_water_seq: i64,
}

/// Sort key of the active-device item (see [`Device`]). `#device` sorts
/// before [`HEAD_SK`], so it is never inside a restore page.
pub const DEVICE_SK: &str = "#device";

/// The account's active phone (one active phone per account, JBN-decision
/// 2026-12-02; API decided 2026-12-04). Only this device's calls are served;
/// any other device gets HTTP 409 `device_not_active` until it takes over.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Device {
    /// The phone's random device id (lower-case UUID), sent in
    /// [`crate::DEVICE_HEADER`].
    pub device_id: String,
    /// When this device became active (RFC 3339, UTC).
    pub claimed_at: String,
    /// When this device last stored a batch (RFC 3339, UTC), if it has.
    pub last_backup_at: Option<String>,
}

/// Why a table call failed. The handler answers 503 for
/// [`Incomplete`](StoreError::Incomplete) and 500 for the rest.
#[derive(Debug, PartialEq, Eq)]
pub enum StoreError {
    /// Items still unprocessed after every retry. The client resends the whole
    /// request later (5xx), which is safe because writes are idempotent.
    Incomplete {
        /// Items not stored: the stuck batch plus every batch not yet sent.
        unprocessed: usize,
    },
    /// The SDK call itself failed.
    Sdk(String),
    /// A stored item does not have the expected shape.
    Corrupt(String),
}

/// One page of a partition's events in sort-key order.
pub struct Page {
    /// Event items, in sort-key (event id) order, not `seq` order.
    pub items: Vec<Item>,
    /// Sort key of the last item, when DynamoDB says there may be more.
    pub last_sk: Option<String>,
}

/// Everything the Lambda needs from the table. The DynamoDB implementation is
/// [`DynamoStore`]; tests use an in-memory one.
///
/// Methods return `impl Future` (Rust 2024 async-in-trait), so the trait is
/// used through generics ([`crate::App<S>`]), not `dyn Store`.
pub trait Store {
    /// The partition's head, read with strong consistency. A deletion marker
    /// ([`Store::mark_deleted`]) reads as no head.
    fn get_head(&self, pk: &str) -> impl Future<Output = Result<Option<Head>, StoreError>>;

    /// Replaces the head with a deletion marker holding only `deleted_at =
    /// now` (account deletion). Until the marker is older than the
    /// `deleted_before` that [`Store::advance_head`] is given, no upload can
    /// create a new head, so a batch still in flight when the account was
    /// deleted can't bring the backup back.
    fn mark_deleted(&self, pk: &str, now: &str) -> impl Future<Output = Result<(), StoreError>>;

    /// One `BatchWriteItem` call of at most [`BATCH_SIZE`] items. Returns the
    /// items DynamoDB did not process (`UnprocessedItems`, e.g. when
    /// throttled); [`write_all`] retries those.
    fn write_batch(&self, items: Vec<Item>) -> impl Future<Output = Result<Vec<Item>, StoreError>>;

    /// Moves the high-water mark to `last` in one conditional update. It
    /// succeeds only if the head names `diary_id` and its mark is between
    /// `first - 1` and `last - 1`, or, when `first` is 1, if there is no head
    /// yet or only a deletion marker set before `deleted_before` (then it
    /// creates one). So the mark never passes a gap and never moves back.
    /// Returns `false` when the condition fails.
    ///
    /// Call it only after every item of the batch is stored: the mark promises
    /// that everything up to it is there.
    fn advance_head(
        &self,
        pk: &str,
        diary_id: &str,
        first: i64,
        last: i64,
        deleted_before: &str,
    ) -> impl Future<Output = Result<bool, StoreError>>;

    /// One `BatchWriteItem` call deleting at most [`BATCH_SIZE`] items of
    /// partition `pk` by sort key. Returns the sort keys DynamoDB did not
    /// process; [`delete_all`] retries those. Deleting a missing item is a
    /// no-op, so a repeated deletion is safe.
    fn delete_batch(
        &self,
        pk: &str,
        sks: Vec<String>,
    ) -> impl Future<Output = Result<Vec<String>, StoreError>>;

    /// Up to `limit` event items with a sort key after `after` (pass
    /// [`HEAD_SK`] to start from the beginning). DynamoDB also stops a page at
    /// 1 MB; [`Page::last_sk`] says where to continue.
    fn query_events(
        &self,
        pk: &str,
        after: &str,
        limit: i32,
    ) -> impl Future<Output = Result<Page, StoreError>>;

    /// The `deleted_at` of the partition's deletion marker, if the head is one
    /// ([`Store::mark_deleted`]), read with strong consistency. The default
    /// (a store without markers) is `None`.
    fn deleted_at(&self, _pk: &str) -> impl Future<Output = Result<Option<String>, StoreError>> {
        async { Ok(None) }
    }

    /// The partition's active device, read with strong consistency. The
    /// default (a store with no device item) is `None`.
    fn get_device(&self, _pk: &str) -> impl Future<Output = Result<Option<Device>, StoreError>> {
        async { Ok(None) }
    }

    /// Makes `device_id` the active device in one conditional update. Without
    /// `take_over` it succeeds only when there is no active device yet or it
    /// is already `device_id` (then `claimed_at` is kept). With `take_over` it
    /// always succeeds and clears `last_backup_at`. Returns the device item as
    /// this update left it, or `None` when another device is active and
    /// `take_over` is off. Returning it from the update itself means a
    /// take-over by another phone just after can't show in the reply.
    fn claim_device(
        &self,
        _pk: &str,
        device_id: &str,
        now: &str,
        _take_over: bool,
    ) -> impl Future<Output = Result<Option<Device>, StoreError>> {
        let device = Device {
            device_id: device_id.into(),
            claimed_at: now.into(),
            last_backup_at: None,
        };
        async { Ok(Some(device)) }
    }

    /// Sets `last_backup_at` to `now`, only while `device_id` is still the
    /// active device (a takeover in between wins). Not being active is not an
    /// error.
    fn touch_device(
        &self,
        _pk: &str,
        _device_id: &str,
        _now: &str,
    ) -> impl Future<Output = Result<(), StoreError>> {
        async { Ok(()) }
    }
}

/// The DynamoDB item for one event in partition `pk` (layout in the
/// [module docs](self)), uploaded for diary `diary_id`. A stub gets `stub =
/// true` and no `payload`.
///
/// # Examples
///
/// ```
/// use aws_sdk_dynamodb::types::AttributeValue;
/// use backup::store::{event_item, item_diary_id};
/// use backup::wire::WireEvent;
///
/// let e: WireEvent = serde_json::from_str(r#"{"seq": 3, "id": "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b",
///   "type": "SetVoided", "schema_version": 1, "created_at_utc": "2026-11-24T10:00:00.000Z",
///   "tz_offset_minutes": -300, "payload": {"b":1, "a":2.50}}"#).unwrap();
/// let item = event_item("partition-1", "diary-1", &e);
/// assert_eq!(item["sk"], AttributeValue::S("0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b".into()));
/// assert_eq!(item["seq"], AttributeValue::N("3".into()));
/// assert_eq!(item_diary_id(&item), Some("diary-1"));
/// // The payload's bytes are kept exactly, spacing and number format included.
/// assert_eq!(item["payload"], AttributeValue::S(r#"{"b":1, "a":2.50}"#.into()));
/// ```
pub fn event_item(pk: &str, diary_id: &str, e: &WireEvent) -> Item {
    let mut item = HashMap::from([
        ("pk".into(), AttributeValue::S(pk.into())),
        ("sk".into(), AttributeValue::S(e.id.clone())),
        ("diary_id".into(), AttributeValue::S(diary_id.into())),
        ("seq".into(), AttributeValue::N(e.seq.to_string())),
        ("type".into(), AttributeValue::S(e.event_type.clone())),
        (
            "schema_version".into(),
            AttributeValue::N(e.schema_version.to_string()),
        ),
        (
            "created_at_utc".into(),
            AttributeValue::S(e.created_at_utc.clone()),
        ),
        (
            "tz_offset_minutes".into(),
            AttributeValue::N(e.tz_offset_minutes.to_string()),
        ),
    ]);
    match &e.payload {
        Some(p) if !e.stub => {
            item.insert("payload".into(), AttributeValue::S(p.get().into()));
        }
        _ => {
            item.insert("stub".into(), AttributeValue::Bool(true));
        }
    }
    item
}

/// The diary an event item was uploaded for, or `None` for an item stored
/// before items carried it (2026-12-09).
pub fn item_diary_id(item: &Item) -> Option<&str> {
    item.get("diary_id")
        .and_then(|v| v.as_s().ok())
        .map(String::as_str)
}

/// Turns a stored event item back into the [`WireEvent`] restore returns; the
/// inverse of [`event_item`].
///
/// # Errors
///
/// [`StoreError::Corrupt`] if an attribute is missing or has the wrong type,
/// or the stored payload is not valid JSON.
pub fn item_event(item: &Item) -> Result<WireEvent, StoreError> {
    let s = |k: &str| match item.get(k) {
        Some(AttributeValue::S(v)) => Ok(v.clone()),
        _ => Err(StoreError::Corrupt(format!(
            "{k} is missing or not a string"
        ))),
    };
    let n = |k: &str| match item.get(k) {
        Some(AttributeValue::N(v)) => v
            .parse::<i64>()
            .map_err(|_| StoreError::Corrupt(format!("{k} is not an integer"))),
        _ => Err(StoreError::Corrupt(format!(
            "{k} is missing or not a number"
        ))),
    };
    let stub = matches!(item.get("stub"), Some(AttributeValue::Bool(true)));
    let payload = if stub {
        None
    } else {
        let raw = s("payload")?;
        Some(
            RawValue::from_string(raw)
                .map_err(|e| StoreError::Corrupt(format!("payload is not JSON: {e}")))?,
        )
    };
    Ok(WireEvent {
        seq: n("seq")?,
        id: s("sk")?,
        event_type: s("type")?,
        schema_version: n("schema_version")?,
        created_at_utc: s("created_at_utc")?,
        tz_offset_minutes: n("tz_offset_minutes")?,
        payload,
        stub,
    })
}

fn device_from_item(item: &Item) -> Result<Device, StoreError> {
    let text = |k: &str| match item.get(k) {
        Some(AttributeValue::S(v)) => Some(v.clone()),
        _ => None,
    };
    Ok(Device {
        device_id: text("device_id")
            .ok_or_else(|| StoreError::Corrupt("device has no device_id".into()))?,
        claimed_at: text("claimed_at").unwrap_or_default(),
        last_backup_at: text("last_backup_at"),
    })
}

fn head_from_item(item: &Item) -> Result<Head, StoreError> {
    let diary_id = match item.get("diary_id") {
        Some(AttributeValue::S(v)) => v.clone(),
        _ => return Err(StoreError::Corrupt("head has no diary_id".into())),
    };
    let high_water_seq = match item.get("high_water_seq") {
        Some(AttributeValue::N(v)) => v
            .parse()
            .map_err(|_| StoreError::Corrupt("head high_water_seq is not an integer".into()))?,
        _ => return Err(StoreError::Corrupt("head has no high_water_seq".into())),
    };
    Ok(Head {
        diary_id,
        high_water_seq,
    })
}

/// Retry policy for `UnprocessedItems`: `attempts` calls per batch in total,
/// with the delay doubling from `base_delay` (100 ms, 200 ms, 400 ms, …), and
/// at most `max_wait` of waiting in one call across all its batches.
#[derive(Clone, Copy, Debug)]
pub struct Retry {
    /// Calls per batch, the first included. 1 means no retry.
    pub attempts: u32,
    /// The wait before the first retry.
    pub base_delay: Duration,
    /// The most waiting in one [`write_all`] or [`delete_all`] call. A
    /// zero budget still allows waits of zero (tests).
    pub max_wait: Duration,
}

impl Retry {
    /// About 1.5 s of waiting at most per batch and 3 s per call, so a
    /// 500-event upload (20 batches) answers 503 `incomplete` well inside
    /// the 10 s Lambda timeout instead of being killed (502).
    pub const LAMBDA: Retry = Retry {
        attempts: 5,
        base_delay: Duration::from_millis(100),
        max_wait: Duration::from_secs(3),
    };
}

/// Writes every item in batches of [`BATCH_SIZE`], retrying unprocessed items
/// with backoff ([`Retry`]). Returns the number of items stored.
///
/// It never panics: the backoff multiplication saturates, so any `attempts`
/// value is safe.
///
/// # Errors
///
/// * [`StoreError::Incomplete`] when a batch still has unprocessed items after
///   `retry.attempts` calls. Later batches are not sent.
/// * Any error from [`Store::write_batch`], as returned.
pub async fn write_all<S: Store>(
    store: &S,
    items: Vec<Item>,
    retry: Retry,
) -> Result<usize, StoreError> {
    retry_batches(items, retry, |batch| store.write_batch(batch)).await
}

/// Deletes every sort key in `sks` from partition `pk`, in batches of
/// [`BATCH_SIZE`], retrying unprocessed keys like [`write_all`]. Returns how
/// many were deleted (account deletion, 2026-12-02).
///
/// # Errors
///
/// As [`write_all`].
pub async fn delete_all<S: Store>(
    store: &S,
    pk: &str,
    sks: Vec<String>,
    retry: Retry,
) -> Result<usize, StoreError> {
    retry_batches(sks, retry, |batch| store.delete_batch(pk, batch)).await
}

/// Sends `items` in batches of [`BATCH_SIZE`] through `send`, which returns
/// what it did not process; those are sent again with backoff ([`Retry`]).
/// Returns the number of items. Shared by [`write_all`] and [`delete_all`].
///
/// It never panics: the backoff multiplication saturates, so any `attempts`
/// value is safe.
///
/// # Errors
///
/// As [`write_all`].
async fn retry_batches<T, F, Fut>(
    items: Vec<T>,
    retry: Retry,
    mut send: F,
) -> Result<usize, StoreError>
where
    F: FnMut(Vec<T>) -> Fut,
    Fut: Future<Output = Result<Vec<T>, StoreError>>,
{
    let total = items.len();
    let mut waited = Duration::ZERO;
    let mut rest = items.into_iter().peekable();
    while rest.peek().is_some() {
        let mut pending: Vec<T> = rest.by_ref().take(BATCH_SIZE).collect();
        let mut attempt = 0;
        loop {
            pending = send(pending).await?;
            attempt += 1;
            if pending.is_empty() {
                break;
            }
            // Saturating, so a large `attempts` can't overflow and panic.
            let delay = retry
                .base_delay
                .saturating_mul(2u32.saturating_pow(attempt - 1));
            if attempt >= retry.attempts || waited.saturating_add(delay) > retry.max_wait {
                let left = rest.count();
                return Err(StoreError::Incomplete {
                    unprocessed: pending.len() + left,
                });
            }
            waited += delay;
            tokio::time::sleep(delay).await;
        }
    }
    Ok(total)
}

/// [`Store`] on a real DynamoDB table.
///
/// Uses `GetItem` (strongly consistent) for the head, `BatchWriteItem` for
/// events (puts, and deletes when an account is deleted), a conditional
/// `UpdateItem` for the high-water mark, and `Query` (strongly consistent,
/// since 2026-12-09) for restore pages and account deletion. The active
/// device uses `GetItem` and conditional `UpdateItem` too. The Lambda role allows exactly
/// these four actions on the table (Terraform:
/// [`backend/infra/code/lambdas.tf`](https://github.com/jessn-dev/PixelLift/blob/main/backend/infra/code/lambdas.tf)).
pub struct DynamoStore {
    /// The SDK client (from `aws_config::load_from_env` in the Lambda).
    pub client: aws_sdk_dynamodb::Client,
    /// The table name, from `TABLE_NAME`.
    pub table: String,
}

fn sdk_err<E: std::error::Error + 'static>(e: E) -> StoreError {
    StoreError::Sdk(aws_sdk_dynamodb::error::DisplayErrorContext(e).to_string())
}

/// The result of a conditional `UpdateItem`: its output when applied, `None`
/// when its condition failed, else the error.
fn conditional<R: std::fmt::Debug + 'static>(
    result: Result<UpdateItemOutput, SdkError<UpdateItemError, R>>,
) -> Result<Option<UpdateItemOutput>, StoreError> {
    match result {
        Ok(out) => Ok(Some(out)),
        Err(e)
            if e.as_service_error()
                .is_some_and(|s| s.is_conditional_check_failed_exception()) =>
        {
            Ok(None)
        }
        Err(e) => Err(sdk_err(e)),
    }
}

/// [`conditional`] as `true` when applied, `false` when the condition failed.
fn applied<R: std::fmt::Debug + 'static>(
    result: Result<UpdateItemOutput, SdkError<UpdateItemError, R>>,
) -> Result<bool, StoreError> {
    conditional(result).map(|out| out.is_some())
}

impl DynamoStore {
    /// One `BatchWriteItem` call; returns the requests DynamoDB did not
    /// process. Shared by [`Store::write_batch`] and [`Store::delete_batch`].
    async fn batch_write(
        &self,
        requests: Vec<WriteRequest>,
    ) -> Result<Vec<WriteRequest>, StoreError> {
        let out = self
            .client
            .batch_write_item()
            .request_items(&self.table, requests)
            .send()
            .await
            .map_err(sdk_err)?;
        Ok(out
            .unprocessed_items
            .and_then(|mut m| m.remove(&self.table))
            .unwrap_or_default())
    }
}

impl Store for DynamoStore {
    async fn deleted_at(&self, pk: &str) -> Result<Option<String>, StoreError> {
        let out = self
            .client
            .get_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(HEAD_SK.into()))
            .consistent_read(true)
            .send()
            .await
            .map_err(sdk_err)?;
        Ok(out
            .item
            .and_then(|i| i.get("deleted_at").and_then(|v| v.as_s().ok()).cloned()))
    }

    async fn get_head(&self, pk: &str) -> Result<Option<Head>, StoreError> {
        let out = self
            .client
            .get_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(HEAD_SK.into()))
            .consistent_read(true)
            .send()
            .await
            .map_err(sdk_err)?;
        out.item
            .as_ref()
            .filter(|i| !i.contains_key("deleted_at"))
            .map(head_from_item)
            .transpose()
    }

    async fn mark_deleted(&self, pk: &str, now: &str) -> Result<(), StoreError> {
        // `UpdateItem`, which the role already has (no `PutItem`): it creates
        // the item when there is no head and strips a head down to the marker.
        self.client
            .update_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(HEAD_SK.into()))
            .update_expression(
                "SET deleted_at = :now REMOVE diary_id, high_water_seq, #format, format_version",
            )
            .expression_attribute_names("#format", "format")
            .expression_attribute_values(":now", AttributeValue::S(now.into()))
            .send()
            .await
            .map_err(sdk_err)?;
        Ok(())
    }

    async fn write_batch(&self, items: Vec<Item>) -> Result<Vec<Item>, StoreError> {
        let requests = items
            .into_iter()
            .map(|item| {
                let put = PutRequest::builder()
                    .set_item(Some(item))
                    .build()
                    .map_err(sdk_err)?;
                Ok(WriteRequest::builder().put_request(put).build())
            })
            .collect::<Result<Vec<_>, StoreError>>()?;
        let unprocessed = self
            .batch_write(requests)
            .await?
            .into_iter()
            .filter_map(|w| w.put_request.map(|p| p.item))
            .collect();
        Ok(unprocessed)
    }

    async fn advance_head(
        &self,
        pk: &str,
        diary_id: &str,
        first: i64,
        last: i64,
        deleted_before: &str,
    ) -> Result<bool, StoreError> {
        // A deletion marker has no `diary_id`, so `moves` never matches it.
        let moves = "(diary_id = :d AND high_water_seq >= :from AND high_water_seq < :last)";
        let condition = if first == 1 {
            format!("attribute_not_exists(sk) OR deleted_at < :deleted_before OR {moves}")
        } else {
            moves.to_string()
        };
        let mut request = self
            .client
            .update_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(HEAD_SK.into()))
            .update_expression(
                "SET high_water_seq = :last, diary_id = if_not_exists(diary_id, :d), \
                 #format = :format, format_version = :fv REMOVE deleted_at",
            );
        // DynamoDB rejects a value the expressions don't use.
        if first == 1 {
            request = request.expression_attribute_values(
                ":deleted_before",
                AttributeValue::S(deleted_before.into()),
            );
        }
        let result = request
            .condition_expression(condition)
            .expression_attribute_names("#format", "format")
            .expression_attribute_values(":d", AttributeValue::S(diary_id.into()))
            .expression_attribute_values(":from", AttributeValue::N((first - 1).to_string()))
            .expression_attribute_values(":last", AttributeValue::N(last.to_string()))
            .expression_attribute_values(":format", AttributeValue::S(FORMAT_NAME.into()))
            .expression_attribute_values(":fv", AttributeValue::N(FORMAT_VERSION.to_string()))
            .send()
            .await;
        applied(result)
    }

    async fn delete_batch(&self, pk: &str, sks: Vec<String>) -> Result<Vec<String>, StoreError> {
        let requests = sks
            .into_iter()
            .map(|sk| {
                let delete = DeleteRequest::builder()
                    .key("pk", AttributeValue::S(pk.into()))
                    .key("sk", AttributeValue::S(sk))
                    .build()
                    .map_err(sdk_err)?;
                Ok(WriteRequest::builder().delete_request(delete).build())
            })
            .collect::<Result<Vec<_>, StoreError>>()?;
        let unprocessed = self
            .batch_write(requests)
            .await?
            .into_iter()
            .filter_map(|w| w.delete_request)
            .filter_map(|d| d.key.get("sk").and_then(|v| v.as_s().ok()).cloned())
            .collect();
        Ok(unprocessed)
    }

    async fn query_events(&self, pk: &str, after: &str, limit: i32) -> Result<Page, StoreError> {
        // Strongly consistent, like the head: a restore right after an upload
        // (sign-in on a second phone) must not miss events at or under the
        // high-water mark, and an account deletion must not miss events just
        // written. It costs twice the read units, which is negligible here.
        let out = self
            .client
            .query()
            .table_name(&self.table)
            .consistent_read(true)
            .key_condition_expression("pk = :pk AND sk > :after")
            .expression_attribute_values(":pk", AttributeValue::S(pk.into()))
            .expression_attribute_values(":after", AttributeValue::S(after.into()))
            .limit(limit)
            .send()
            .await
            .map_err(sdk_err)?;
        let last_sk = out
            .last_evaluated_key
            .and_then(|mut k| k.remove("sk"))
            .and_then(|v| v.as_s().ok().cloned());
        Ok(Page {
            items: out.items.unwrap_or_default(),
            last_sk,
        })
    }

    async fn get_device(&self, pk: &str) -> Result<Option<Device>, StoreError> {
        let out = self
            .client
            .get_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(DEVICE_SK.into()))
            .consistent_read(true)
            .send()
            .await
            .map_err(sdk_err)?;
        out.item.as_ref().map(device_from_item).transpose()
    }

    async fn claim_device(
        &self,
        pk: &str,
        device_id: &str,
        now: &str,
        take_over: bool,
    ) -> Result<Option<Device>, StoreError> {
        let update = self
            .client
            .update_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(DEVICE_SK.into()))
            .return_values(ReturnValue::AllNew)
            .expression_attribute_values(":me", AttributeValue::S(device_id.into()))
            .expression_attribute_values(":now", AttributeValue::S(now.into()));
        let update = if take_over {
            update.update_expression("SET device_id = :me, claimed_at = :now REMOVE last_backup_at")
        } else {
            update
                .update_expression(
                    "SET device_id = :me, claimed_at = if_not_exists(claimed_at, :now)",
                )
                .condition_expression("attribute_not_exists(sk) OR device_id = :me")
        };
        match conditional(update.send().await)? {
            Some(out) => out
                .attributes
                .as_ref()
                .map(device_from_item)
                .transpose()?
                .map(Some)
                .ok_or_else(|| StoreError::Sdk("the claim returned no device".into())),
            None => Ok(None),
        }
    }

    async fn touch_device(&self, pk: &str, device_id: &str, now: &str) -> Result<(), StoreError> {
        let result = self
            .client
            .update_item()
            .table_name(&self.table)
            .key("pk", AttributeValue::S(pk.into()))
            .key("sk", AttributeValue::S(DEVICE_SK.into()))
            .update_expression("SET last_backup_at = :now")
            .condition_expression("device_id = :me")
            .expression_attribute_values(":me", AttributeValue::S(device_id.into()))
            .expression_attribute_values(":now", AttributeValue::S(now.into()))
            .send()
            .await;
        // A failed condition (another phone took over) is not an error here.
        applied(result).map(|_| ())
    }
}

/// In-memory [`Store`] for unit tests, with the same conditions as DynamoDB.
#[cfg(test)]
pub mod memory {
    use super::*;
    use std::cell::RefCell;
    use std::collections::BTreeMap;

    /// A [`Store`] in memory with the same conditions as [`DynamoStore`]
    /// (including [`Store::advance_head`]'s), plus knobs to simulate throttling.
    #[derive(Default)]
    pub struct MemoryStore {
        /// (pk, sk) to item; BTreeMap keeps sort-key order like DynamoDB.
        pub items: RefCell<BTreeMap<(String, String), Item>>,
        /// Partition key to head.
        pub heads: RefCell<HashMap<String, Head>>,
        /// Partition key to active device.
        pub devices: RefCell<HashMap<String, Device>>,
        /// For call `n` of `write_batch`, leave the first `drop[n]` items unprocessed.
        pub drop: Vec<usize>,
        /// The batch size of every `write_batch` call, in order.
        pub batch_calls: RefCell<Vec<usize>>,
        /// Partition key to the `deleted_at` of its deletion marker.
        pub deleted: RefCell<HashMap<String, String>>,
        /// Every `delete_batch` call leaves all its items unprocessed (throttled).
        pub stuck_deletes: bool,
    }

    impl Store for MemoryStore {
        async fn deleted_at(&self, pk: &str) -> Result<Option<String>, StoreError> {
            Ok(self.deleted.borrow().get(pk).cloned())
        }

        async fn get_head(&self, pk: &str) -> Result<Option<Head>, StoreError> {
            Ok(self.heads.borrow().get(pk).cloned())
        }

        async fn mark_deleted(&self, pk: &str, now: &str) -> Result<(), StoreError> {
            self.heads.borrow_mut().remove(pk);
            self.deleted.borrow_mut().insert(pk.into(), now.into());
            Ok(())
        }

        async fn write_batch(&self, mut items: Vec<Item>) -> Result<Vec<Item>, StoreError> {
            let n = self.batch_calls.borrow().len();
            self.batch_calls.borrow_mut().push(items.len());
            assert!(items.len() <= BATCH_SIZE);
            let keep = self.drop.get(n).copied().unwrap_or(0).min(items.len());
            let stored = items.split_off(keep);
            for item in stored {
                let key = |k: &str| item[k].as_s().unwrap().clone();
                self.items
                    .borrow_mut()
                    .insert((key("pk"), key("sk")), item.clone());
            }
            Ok(items)
        }

        async fn advance_head(
            &self,
            pk: &str,
            diary_id: &str,
            first: i64,
            last: i64,
            deleted_before: &str,
        ) -> Result<bool, StoreError> {
            let mut heads = self.heads.borrow_mut();
            let mut deleted = self.deleted.borrow_mut();
            let ok = match heads.get(pk) {
                None => {
                    first == 1
                        && deleted
                            .get(pk)
                            .is_none_or(|at| at.as_str() < deleted_before)
                }
                Some(h) => {
                    h.diary_id == diary_id
                        && h.high_water_seq >= first - 1
                        && h.high_water_seq < last
                }
            };
            if ok {
                deleted.remove(pk);
                heads.insert(
                    pk.into(),
                    Head {
                        diary_id: diary_id.into(),
                        high_water_seq: last,
                    },
                );
            }
            Ok(ok)
        }

        async fn delete_batch(
            &self,
            pk: &str,
            sks: Vec<String>,
        ) -> Result<Vec<String>, StoreError> {
            assert!(sks.len() <= BATCH_SIZE);
            if self.stuck_deletes {
                return Ok(sks);
            }
            for sk in sks {
                if sk == HEAD_SK {
                    self.heads.borrow_mut().remove(pk);
                    self.deleted.borrow_mut().remove(pk);
                }
                if sk == DEVICE_SK {
                    self.devices.borrow_mut().remove(pk);
                }
                self.items.borrow_mut().remove(&(pk.to_string(), sk));
            }
            Ok(Vec::new())
        }

        async fn query_events(
            &self,
            pk: &str,
            after: &str,
            limit: i32,
        ) -> Result<Page, StoreError> {
            let items: Vec<Item> = self
                .items
                .borrow()
                .iter()
                .filter(|((p, s), _)| p == pk && s.as_str() > after)
                .take(limit as usize)
                .map(|(_, v)| v.clone())
                .collect();
            let last_sk = (items.len() == limit as usize)
                .then(|| items.last().map(|i| i["sk"].as_s().unwrap().clone()))
                .flatten();
            Ok(Page { items, last_sk })
        }

        async fn get_device(&self, pk: &str) -> Result<Option<Device>, StoreError> {
            Ok(self.devices.borrow().get(pk).cloned())
        }

        async fn claim_device(
            &self,
            pk: &str,
            device_id: &str,
            now: &str,
            take_over: bool,
        ) -> Result<Option<Device>, StoreError> {
            let mut devices = self.devices.borrow_mut();
            match devices.get_mut(pk) {
                Some(d) if !take_over && d.device_id != device_id => Ok(None),
                Some(d) if !take_over => {
                    d.device_id = device_id.into();
                    Ok(Some(d.clone()))
                }
                _ => {
                    let d = Device {
                        device_id: device_id.into(),
                        claimed_at: now.into(),
                        last_backup_at: None,
                    };
                    devices.insert(pk.into(), d.clone());
                    Ok(Some(d))
                }
            }
        }

        async fn touch_device(
            &self,
            pk: &str,
            device_id: &str,
            now: &str,
        ) -> Result<(), StoreError> {
            if let Some(d) = self.devices.borrow_mut().get_mut(pk)
                && d.device_id == device_id
            {
                d.last_backup_at = Some(now.into());
            }
            Ok(())
        }
    }
}

#[cfg(test)]
mod tests {
    use super::memory::MemoryStore;
    use super::*;

    fn items(n: usize) -> Vec<Item> {
        (0..n)
            .map(|i| {
                HashMap::from([
                    ("pk".into(), AttributeValue::S("p".into())),
                    ("sk".into(), AttributeValue::S(format!("{i:04}"))),
                ])
            })
            .collect()
    }

    const NO_WAIT: Retry = Retry {
        attempts: 3,
        base_delay: Duration::ZERO,
        max_wait: Duration::ZERO,
    };

    #[tokio::test]
    async fn splits_into_batches_of_25() {
        let s = MemoryStore::default();
        assert_eq!(write_all(&s, items(60), NO_WAIT).await, Ok(60));
        assert_eq!(*s.batch_calls.borrow(), vec![25, 25, 10]);
        assert_eq!(s.items.borrow().len(), 60);
    }

    #[tokio::test]
    async fn retries_unprocessed_items() {
        let s = MemoryStore {
            drop: vec![7, 2],
            ..Default::default()
        };
        assert_eq!(write_all(&s, items(25), NO_WAIT).await, Ok(25));
        assert_eq!(*s.batch_calls.borrow(), vec![25, 7, 2]);
        assert_eq!(s.items.borrow().len(), 25);
    }

    #[tokio::test]
    async fn gives_up_after_the_last_attempt_and_counts_what_is_left() {
        let s = MemoryStore {
            drop: vec![5, 5, 5],
            ..Default::default()
        };
        let err = write_all(&s, items(40), NO_WAIT).await.unwrap_err();
        // 5 stuck in the first batch plus the 15 never sent.
        assert_eq!(err, StoreError::Incomplete { unprocessed: 20 });
        assert_eq!(*s.batch_calls.borrow(), vec![25, 5, 5]);
    }

    /// The wait budget is per call, across batches: 1 ms + 2 ms fit in 3 ms,
    /// the next 4 ms wait doesn't, so it gives up before the last attempt.
    #[tokio::test]
    async fn gives_up_when_the_wait_budget_is_spent() {
        let s = MemoryStore {
            drop: vec![5, 5, 5, 5],
            ..Default::default()
        };
        let retry = Retry {
            attempts: 10,
            base_delay: Duration::from_millis(1),
            max_wait: Duration::from_millis(3),
        };
        let err = write_all(&s, items(25), retry).await.unwrap_err();
        assert_eq!(err, StoreError::Incomplete { unprocessed: 5 });
        assert_eq!(*s.batch_calls.borrow(), vec![25, 5, 5]);
    }

    fn wire(body: &str) -> WireEvent {
        serde_json::from_str(body).unwrap()
    }

    #[test]
    fn event_item_stores_payload_as_an_exact_string_and_round_trips() {
        let e = wire(
            r#"{"seq":3,"id":"0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b","type":"SetVoided",
            "schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z",
            "tz_offset_minutes":-300,"payload":{"b":1, "a":2.50}}"#,
        );
        let item = event_item("test#abc", "d", &e);
        assert_eq!(
            item["payload"],
            AttributeValue::S(r#"{"b":1, "a":2.50}"#.into())
        );
        assert_eq!(item["seq"], AttributeValue::N("3".into()));
        assert_eq!(item["tz_offset_minutes"], AttributeValue::N("-300".into()));
        assert_eq!(item["diary_id"], AttributeValue::S("d".into()));
        assert_eq!(item.len(), 9);
        assert!(!item.contains_key("stub"));

        let back = item_event(&item).unwrap();
        assert_eq!(
            serde_json::to_string(&back).unwrap(),
            serde_json::to_string(&e).unwrap()
        );
    }

    #[test]
    fn a_stub_is_stored_without_payload_and_round_trips() {
        let e = wire(
            r#"{"seq":9,"id":"0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b","type":"ProgramVersionSaved",
            "schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z",
            "tz_offset_minutes":0,"stub":true}"#,
        );
        let item = event_item("p", "d", &e);
        assert_eq!(item["stub"], AttributeValue::Bool(true));
        assert!(!item.contains_key("payload"));
        let back = item_event(&item).unwrap();
        assert!(back.stub && back.payload.is_none());
    }

    #[test]
    fn a_corrupt_item_is_reported() {
        let mut item = event_item(
            "p",
            "d",
            &wire(
                r#"{"seq":1,"id":"0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b","type":"X",
                "schema_version":1,"created_at_utc":"t","tz_offset_minutes":0,"payload":{}}"#,
            ),
        );
        item.insert("payload".into(), AttributeValue::S("{not json".into()));
        assert!(matches!(item_event(&item), Err(StoreError::Corrupt(_))));
    }

    #[tokio::test]
    async fn the_memory_head_follows_the_dynamodb_conditions() {
        let s = MemoryStore::default();
        assert!(
            !s.advance_head("p", "d", 2, 5, "").await.unwrap(),
            "no head: must start at 1"
        );
        assert!(s.advance_head("p", "d", 1, 5, "").await.unwrap());
        assert!(
            !s.advance_head("p", "other", 6, 9, "").await.unwrap(),
            "other diary"
        );
        assert!(!s.advance_head("p", "d", 7, 9, "").await.unwrap(), "gap");
        assert!(
            !s.advance_head("p", "d", 1, 5, "").await.unwrap(),
            "would not move"
        );
        assert!(s.advance_head("p", "d", 6, 9, "").await.unwrap());
        assert_eq!(s.get_head("p").await.unwrap().unwrap().high_water_seq, 9);
    }

    #[tokio::test]
    async fn a_deletion_marker_holds_off_a_new_head() {
        let s = MemoryStore::default();
        assert!(s.advance_head("p", "d", 1, 5, "").await.unwrap());
        s.mark_deleted("p", "2026-12-09T10:00:00.000Z")
            .await
            .unwrap();
        assert_eq!(
            s.get_head("p").await.unwrap(),
            None,
            "a marker reads as no head"
        );
        assert!(
            !s.advance_head("p", "d", 6, 9, "").await.unwrap(),
            "a later batch never matches a marker"
        );
        assert!(
            !s.advance_head("p", "d", 1, 5, "2026-12-09T10:00:00.000Z")
                .await
                .unwrap(),
            "a batch 1 waits until the marker is older than the cutoff"
        );
        assert!(
            s.advance_head("p", "e", 1, 2, "2026-12-10T10:00:00.001Z")
                .await
                .unwrap()
        );
        assert_eq!(s.get_head("p").await.unwrap().unwrap().diary_id, "e");
        assert!(
            s.deleted.borrow().is_empty(),
            "the new head replaces the marker"
        );
    }
}
