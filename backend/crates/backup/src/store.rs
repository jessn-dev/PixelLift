//! DynamoDB items and batched writes (Epic 1b design, "Data model" and D11).
//!
//! Event item: `pk` (identity), `sk` (event id, lower case), `seq`, `type`,
//! `schema_version`, `created_at_utc`, `tz_offset_minutes`, `payload` (exact
//! string, never a map). Writes are plain overwrites, so retries are safe.

use std::collections::HashMap;
use std::future::Future;
use std::time::Duration;

use aws_sdk_dynamodb::types::{AttributeValue, PutRequest, WriteRequest};

use crate::wire::WireEvent;

pub type Item = HashMap<String, AttributeValue>;

/// DynamoDB's `BatchWriteItem` limit.
pub const BATCH_SIZE: usize = 25;

pub fn event_item(pk: &str, e: &WireEvent) -> Item {
    HashMap::from([
        ("pk".into(), AttributeValue::S(pk.into())),
        ("sk".into(), AttributeValue::S(e.id.clone())),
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
        ("payload".into(), AttributeValue::S(e.payload.get().into())),
    ])
}

#[derive(Debug, PartialEq, Eq)]
pub enum StoreError {
    /// Items still unprocessed after every retry. The client resends the whole
    /// request later (5xx), which is safe because writes are idempotent.
    Incomplete { unprocessed: usize },
    /// The SDK call itself failed.
    Sdk(String),
}

/// One `BatchWriteItem` call of at most [`BATCH_SIZE`] items. Returns the items
/// DynamoDB did not process.
pub trait BatchWriter {
    fn write_batch(&self, items: Vec<Item>) -> impl Future<Output = Result<Vec<Item>, StoreError>>;
}

/// Retry policy for `UnprocessedItems`: `attempts` calls per batch in total,
/// with the delay doubling from `base_delay`.
#[derive(Clone, Copy, Debug)]
pub struct Retry {
    pub attempts: u32,
    pub base_delay: Duration,
}

impl Retry {
    /// About 1.5 s of waiting at most per batch, well inside the Lambda timeout.
    pub const LAMBDA: Retry = Retry {
        attempts: 5,
        base_delay: Duration::from_millis(100),
    };
}

/// Writes every item in batches of 25, retrying unprocessed items with backoff.
/// Returns the number of items stored.
pub async fn write_all<W: BatchWriter>(
    writer: &W,
    items: Vec<Item>,
    retry: Retry,
) -> Result<usize, StoreError> {
    let total = items.len();
    let mut rest = items.into_iter().peekable();
    while rest.peek().is_some() {
        let mut pending: Vec<Item> = rest.by_ref().take(BATCH_SIZE).collect();
        let mut attempt = 0;
        loop {
            pending = writer.write_batch(pending).await?;
            attempt += 1;
            if pending.is_empty() {
                break;
            }
            if attempt >= retry.attempts {
                let left = rest.count();
                return Err(StoreError::Incomplete {
                    unprocessed: pending.len() + left,
                });
            }
            tokio::time::sleep(retry.base_delay * 2u32.pow(attempt - 1)).await;
        }
    }
    Ok(total)
}

pub struct DynamoWriter {
    pub client: aws_sdk_dynamodb::Client,
    pub table: String,
}

impl BatchWriter for DynamoWriter {
    async fn write_batch(&self, items: Vec<Item>) -> Result<Vec<Item>, StoreError> {
        let requests = items
            .into_iter()
            .map(|item| {
                let put = PutRequest::builder()
                    .set_item(Some(item))
                    .build()
                    .map_err(|e| StoreError::Sdk(e.to_string()))?;
                Ok(WriteRequest::builder().put_request(put).build())
            })
            .collect::<Result<Vec<_>, StoreError>>()?;
        let out = self
            .client
            .batch_write_item()
            .request_items(&self.table, requests)
            .send()
            .await
            .map_err(|e| {
                StoreError::Sdk(aws_sdk_dynamodb::error::DisplayErrorContext(e).to_string())
            })?;
        let unprocessed = out
            .unprocessed_items
            .and_then(|mut m| m.remove(&self.table))
            .unwrap_or_default()
            .into_iter()
            .filter_map(|w| w.put_request.map(|p| p.item))
            .collect();
        Ok(unprocessed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::RefCell;

    /// Leaves the first `drop[n]` items of call `n` unprocessed.
    struct FakeWriter {
        drop: Vec<usize>,
        calls: RefCell<Vec<usize>>,
    }

    impl BatchWriter for FakeWriter {
        async fn write_batch(&self, mut items: Vec<Item>) -> Result<Vec<Item>, StoreError> {
            let n = self.calls.borrow().len();
            self.calls.borrow_mut().push(items.len());
            assert!(items.len() <= BATCH_SIZE);
            let keep = self.drop.get(n).copied().unwrap_or(0).min(items.len());
            items.truncate(keep);
            Ok(items)
        }
    }

    fn items(n: usize) -> Vec<Item> {
        (0..n)
            .map(|i| HashMap::from([("sk".into(), AttributeValue::S(i.to_string()))]))
            .collect()
    }

    const NO_WAIT: Retry = Retry {
        attempts: 3,
        base_delay: Duration::ZERO,
    };

    #[tokio::test]
    async fn splits_into_batches_of_25() {
        let w = FakeWriter {
            drop: vec![],
            calls: RefCell::default(),
        };
        assert_eq!(write_all(&w, items(60), NO_WAIT).await, Ok(60));
        assert_eq!(*w.calls.borrow(), vec![25, 25, 10]);
    }

    #[tokio::test]
    async fn retries_unprocessed_items() {
        let w = FakeWriter {
            drop: vec![7, 2],
            calls: RefCell::default(),
        };
        assert_eq!(write_all(&w, items(25), NO_WAIT).await, Ok(25));
        assert_eq!(*w.calls.borrow(), vec![25, 7, 2]);
    }

    #[tokio::test]
    async fn gives_up_after_the_last_attempt_and_counts_what_is_left() {
        let w = FakeWriter {
            drop: vec![5, 5, 5],
            calls: RefCell::default(),
        };
        let err = write_all(&w, items(40), NO_WAIT).await.unwrap_err();
        // 5 stuck in the first batch plus the 15 never sent.
        assert_eq!(err, StoreError::Incomplete { unprocessed: 20 });
        assert_eq!(*w.calls.borrow(), vec![25, 5, 5]);
    }

    #[test]
    fn event_item_stores_payload_as_an_exact_string() {
        let body = r#"{"seq":3,"id":"0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b","type":"SetVoided",
            "schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z",
            "tz_offset_minutes":-300,"payload":{"b":1, "a":2}}"#;
        let e: WireEvent = serde_json::from_str(body).unwrap();
        let item = event_item("test#abc", &e);
        assert_eq!(
            item["payload"],
            AttributeValue::S(r#"{"b":1, "a":2}"#.into())
        );
        assert_eq!(item["seq"], AttributeValue::N("3".into()));
        assert_eq!(item["tz_offset_minutes"], AttributeValue::N("-300".into()));
        assert_eq!(item["type"], AttributeValue::S("SetVoided".into()));
        assert_eq!(item.len(), 8);
    }
}
