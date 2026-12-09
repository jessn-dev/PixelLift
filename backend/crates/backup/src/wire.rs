//! The upload and restore wire format, `pixellift-backup` v1.
//!
//! A [`POST /v1/events`] body or a [`GET /v1/events`] page is a JSON object:
//!
//! ```json
//! {
//!   "format": "pixellift-backup",
//!   "format_version": 1,
//!   "diary_id": "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01",
//!   "events": [
//!     { "seq": 1, "id": "0190a1b2-…", "type": "ProgramVersionSaved",
//!       "schema_version": 1, "created_at_utc": "2026-11-10T10:00:00.000Z",
//!       "tz_offset_minutes": 480, "payload": { "…": "…" } }
//!   ]
//! }
//! ```
//!
//! Each event has the shape of the app's [`DiaryFile.Event`] as the export file
//! writes it: `snake_case` keys, the payload embedded as a JSON value. The
//! payload is kept as the exact bytes the client sent ([`RawValue`]), so a
//! restore returns it byte for byte (design decision [D6]).
//!
//! The Lambda checks **structure only** ([`parse_upload`]). It never rejects an
//! unknown event type or a `schema_version` newer than it knows, because a newer
//! app may write events this server has never seen.
//!
//! A **stub** ([D10]) stands in for an event too big to store: `"stub": true` and
//! no `payload`. The high-water mark may pass it (see [`crate::store::Store::advance_head`]).
//!
//! The golden files in [`contracts/`] pin this format on both sides: the Rust
//! tests here and the app's Swift tests read the same files.
//!
//! [`POST /v1/events`]: crate::App
//! [`GET /v1/events`]: crate::App
//! [`DiaryFile.Event`]: https://github.com/jessn-dev/PixelLift/blob/main/ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
//! [D6]: https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d6--upload-format
//! [D10]: https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d10--an-event-the-server-can-never-store
//! [`contracts/`]: https://github.com/jessn-dev/PixelLift/blob/main/contracts/README.md

use serde::{Deserialize, Serialize};
use serde_json::value::RawValue;

/// The `format` value every request and page carries: `"pixellift-backup"`.
pub const FORMAT_NAME: &str = "pixellift-backup";

/// The only `format_version` this server reads. A newer one is refused with
/// [`WireError::UnsupportedVersion`], so an old server never half-reads a new format.
pub const FORMAT_VERSION: i64 = 1;

/// Most events one upload may carry ([D11]). [`crate::store::write_all`] splits
/// them into `BatchWriteItem` calls of [`crate::store::BATCH_SIZE`].
///
/// [D11]: https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d11--batch-size-and-the-daily-limit
pub const MAX_EVENTS_PER_REQUEST: usize = 500;

/// Largest request body the Lambda accepts, in bytes: 1 MiB ([D11]). Bigger
/// bodies get HTTP 413 before they are parsed.
///
/// [D11]: https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d11--batch-size-and-the-daily-limit
pub const MAX_BODY_BYTES: usize = 1024 * 1024;

/// Largest payload stored as one item, in bytes (350 KiB).
///
/// It sits under DynamoDB's [400 KB item limit] with room for the other
/// attributes. Measured 2026-11-24: the largest real `ProgramVersionSaved`
/// payload is 14.1 KB, so the cap leaves about 25 times headroom (design,
/// ["Stub cap"]). The app sends any event over it as a stub; the server
/// refuses a full payload over it with [`WireError::PayloadTooLarge`].
///
/// [400 KB item limit]: https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/ServiceQuotas.html#limits-items
/// ["Stub cap"]: https://github.com/jessn-dev/PixelLift/blob/main/docs/designs/epic1b_aws_backup.md#staging
pub const MAX_PAYLOAD_BYTES: usize = 350 * 1024;

/// An upload body as sent, before [`parse_upload`] checks it.
#[derive(Debug, Deserialize)]
pub struct UploadRequest {
    /// Must be [`FORMAT_NAME`].
    pub format: String,
    /// Must be [`FORMAT_VERSION`].
    pub format_version: i64,
    /// The id of the diary's `seq` 1 event, in any case. See the diary guard
    /// ([D7](https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d7--stopping-two-diaries-from-mixing-in-one-backup)).
    pub diary_id: String,
    /// The batch, contiguous in `seq`.
    pub events: Vec<WireEvent>,
}

/// One diary event, as uploaded and as returned by restore.
///
/// Field names match the export file's `snake_case` keys. Only `id` is
/// rewritten by the server (to lower case, by [`parse_upload`]); everything
/// else is stored and returned as sent.
#[derive(Debug, Deserialize, Serialize)]
pub struct WireEvent {
    /// The event's position in the diary, from 1. Used for ordering only,
    /// never as a key.
    pub seq: i64,
    /// The event id (a UUIDv7 made on the phone). Lower case once checked; it
    /// is the DynamoDB sort key (see [`crate::store::event_item`]).
    pub id: String,
    /// The event type, e.g. `"SetLogged"`. Unknown types are kept.
    #[serde(rename = "type")]
    pub event_type: String,
    /// The payload's schema version. Newer than this server knows is fine.
    pub schema_version: i64,
    /// UTC time with milliseconds, as the export file writes it.
    pub created_at_utc: String,
    /// The phone's offset from UTC when the event was logged.
    pub tz_offset_minutes: i64,
    /// The payload's exact JSON bytes. Absent only on a stub.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub payload: Option<Box<RawValue>>,
    /// `true` on a stub ([D10](https://github.com/jessn-dev/PixelLift/blob/main/epic1b_decisions.md#d10--an-event-the-server-can-never-store)).
    /// Omitted from JSON when `false`.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub stub: bool,
}

/// Why an upload was refused. Each maps to one HTTP status (413 for
/// [`PayloadTooLarge`](WireError::PayloadTooLarge), otherwise 400) and one stable
/// [`code`](WireError::code) the app can switch on.
#[derive(Debug, PartialEq, Eq)]
pub enum WireError {
    /// The body is not JSON of the [`UploadRequest`] shape. Holds the parser's message.
    Malformed(String),
    /// `format` is not [`FORMAT_NAME`]. Holds what was sent.
    WrongFormat(String),
    /// `format_version` is not [`FORMAT_VERSION`]. Holds what was sent.
    UnsupportedVersion(i64),
    /// `events` is empty.
    NoEvents,
    /// More than [`MAX_EVENTS_PER_REQUEST`] events. Holds the count.
    TooManyEvents(usize),
    /// An event id (or the `diary_id`, reported at `seq` 1) is not a UUID.
    BadId {
        /// The offending event's `seq`.
        seq: i64,
    },
    /// An event id repeats an earlier one in the batch (compared in lower case).
    DuplicateId {
        /// The repeat's `seq`.
        seq: i64,
    },
    /// `seq` values must start at 1 or above and rise by exactly 1.
    SeqNotContiguous {
        /// The first `seq` that broke the run.
        seq: i64,
    },
    /// A full payload is over [`MAX_PAYLOAD_BYTES`]; the app should send a stub.
    PayloadTooLarge {
        /// The event's `seq`.
        seq: i64,
        /// The payload's size in bytes.
        bytes: usize,
    },
    /// A normal event without a payload, or a stub with one.
    PayloadShape {
        /// The event's `seq`.
        seq: i64,
    },
    /// A batch starting at `seq` 1 must name that event's id as the diary id.
    DiaryIdMismatch,
}

impl WireError {
    /// The stable error code sent as `"error"` in the JSON reply, e.g.
    /// `"seq_not_contiguous"`.
    ///
    /// ```
    /// use backup::wire::WireError;
    /// assert_eq!(WireError::SeqNotContiguous { seq: 7 }.code(), "seq_not_contiguous");
    /// ```
    pub fn code(&self) -> &'static str {
        match self {
            WireError::Malformed(_) => "malformed",
            WireError::WrongFormat(_) => "wrong_format",
            WireError::UnsupportedVersion(_) => "unsupported_version",
            WireError::NoEvents => "no_events",
            WireError::TooManyEvents(_) => "too_many_events",
            WireError::BadId { .. } => "bad_id",
            WireError::DuplicateId { .. } => "duplicate_id",
            WireError::SeqNotContiguous { .. } => "seq_not_contiguous",
            WireError::PayloadTooLarge { .. } => "payload_too_large",
            WireError::PayloadShape { .. } => "payload_shape",
            WireError::DiaryIdMismatch => "diary_id_mismatch",
        }
    }

    /// A human-readable explanation, sent as `"message"` in the JSON reply.
    pub fn message(&self) -> String {
        match self {
            WireError::Malformed(e) => format!("request body is not a valid upload: {e}"),
            WireError::WrongFormat(f) => format!("format must be '{FORMAT_NAME}', got '{f}'"),
            WireError::UnsupportedVersion(v) => {
                format!("format_version {v} is newer than this server reads ({FORMAT_VERSION})")
            }
            WireError::NoEvents => "events is empty".into(),
            WireError::TooManyEvents(n) => {
                format!("{n} events in one call; the limit is {MAX_EVENTS_PER_REQUEST}")
            }
            WireError::BadId { seq } => format!("event at seq {seq} has an id that is not a UUID"),
            WireError::DuplicateId { seq } => format!("event at seq {seq} repeats an earlier id"),
            WireError::SeqNotContiguous { seq } => {
                format!("seq must start at 1 or above and rise by 1; broke at {seq}")
            }
            WireError::PayloadTooLarge { seq, bytes } => format!(
                "event at seq {seq} has a {bytes}-byte payload; the limit is {MAX_PAYLOAD_BYTES}; send it as a stub"
            ),
            WireError::PayloadShape { seq } => {
                format!("event at seq {seq}: a stub has no payload, every other event has one")
            }
            WireError::DiaryIdMismatch => "diary_id must be the id of the seq 1 event".into(),
        }
    }
}

/// An upload that passed [`parse_upload`]: ids are lower case, `seq` is
/// contiguous, payloads are within [`MAX_PAYLOAD_BYTES`].
#[derive(Debug)]
pub struct CheckedUpload {
    /// The diary id, lower case.
    pub diary_id: String,
    /// The events, in `seq` order.
    pub events: Vec<WireEvent>,
}

impl CheckedUpload {
    /// The first event's `seq` (0 for an empty batch, which [`parse_upload`]
    /// never returns).
    pub fn first_seq(&self) -> i64 {
        self.events.first().map_or(0, |e| e.seq)
    }
    /// The last event's `seq`: the high-water mark once the batch is stored.
    pub fn last_seq(&self) -> i64 {
        self.events.last().map_or(0, |e| e.seq)
    }
    /// How many events are stubs.
    pub fn stubs(&self) -> usize {
        self.events.iter().filter(|e| e.stub).count()
    }
}

/// Parses and checks an upload body.
///
/// Checks, in order: the [`UploadRequest`] shape, [`FORMAT_NAME`] and
/// [`FORMAT_VERSION`], a UUID `diary_id`, 1 to [`MAX_EVENTS_PER_REQUEST`]
/// events, `seq` starting at 1 or above and rising by 1, UUID ids (stored in
/// lower case) with no repeats, a payload on every event except stubs, payloads
/// within [`MAX_PAYLOAD_BYTES`], and, for a batch from `seq` 1, `diary_id` equal
/// to that event's id. It does **not** check event types or payload contents.
///
/// # Errors
///
/// The first failed check, as a [`WireError`].
///
/// # Examples
///
/// ```
/// use backup::wire::{parse_upload, WireError};
///
/// let body = r#"{
///   "format": "pixellift-backup", "format_version": 1,
///   "diary_id": "0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A01",
///   "events": [{
///     "seq": 1, "id": "0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A01", "type": "SetLogged",
///     "schema_version": 1, "created_at_utc": "2026-11-24T10:00:00.000Z",
///     "tz_offset_minutes": 480, "payload": {"reps": 5, "load": "100.5"}
///   }]
/// }"#;
/// let upload = parse_upload(body).unwrap();
/// assert_eq!(upload.events[0].id, "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01"); // lower case
/// assert_eq!(upload.events[0].payload.as_ref().unwrap().get(), r#"{"reps": 5, "load": "100.5"}"#);
///
/// let gap = body.replace(r#""seq": 1"#, r#""seq": 0"#);
/// assert_eq!(parse_upload(&gap).unwrap_err(), WireError::SeqNotContiguous { seq: 0 });
/// ```
pub fn parse_upload(body: &str) -> Result<CheckedUpload, WireError> {
    let req: UploadRequest =
        serde_json::from_str(body).map_err(|e| WireError::Malformed(e.to_string()))?;
    check(req)
}

fn check(req: UploadRequest) -> Result<CheckedUpload, WireError> {
    if req.format != FORMAT_NAME {
        return Err(WireError::WrongFormat(req.format));
    }
    if req.format_version != FORMAT_VERSION {
        return Err(WireError::UnsupportedVersion(req.format_version));
    }
    let diary_id = normalize_uuid(&req.diary_id).ok_or(WireError::BadId { seq: 1 })?;
    if req.events.is_empty() {
        return Err(WireError::NoEvents);
    }
    if req.events.len() > MAX_EVENTS_PER_REQUEST {
        return Err(WireError::TooManyEvents(req.events.len()));
    }

    let mut events = req.events;
    let mut seen = std::collections::HashSet::with_capacity(events.len());
    let first = events[0].seq;
    // The last `seq` must fit in an i64, and the loop runs over `first..=last`:
    // `first..` computes the value after each one, which overflows at
    // `i64::MAX` even for the last event.
    let last = i64::try_from(events.len() - 1)
        .ok()
        .and_then(|n| first.checked_add(n));
    let Some(last) = last.filter(|_| first >= 1) else {
        return Err(WireError::SeqNotContiguous { seq: first });
    };
    for (expected, e) in (first..=last).zip(events.iter_mut()) {
        if e.seq != expected {
            return Err(WireError::SeqNotContiguous { seq: e.seq });
        }
        // Swift writes upper case and Rust's uuid crate lower case. One stored
        // form, or a retry would create a second item for the same event.
        e.id = normalize_uuid(&e.id).ok_or(WireError::BadId { seq: e.seq })?;
        if !seen.insert(e.id.clone()) {
            return Err(WireError::DuplicateId { seq: e.seq });
        }
        match (&e.payload, e.stub) {
            (Some(p), false) if p.get().len() > MAX_PAYLOAD_BYTES => {
                return Err(WireError::PayloadTooLarge {
                    seq: e.seq,
                    bytes: p.get().len(),
                });
            }
            (Some(_), false) | (None, true) => {}
            _ => return Err(WireError::PayloadShape { seq: e.seq }),
        }
    }
    if first == 1 && events[0].id != diary_id {
        return Err(WireError::DiaryIdMismatch);
    }
    Ok(CheckedUpload { diary_id, events })
}

/// Returns the UUID in lower-case hyphenated form, or `None` if it is not one.
///
/// Accepts only the 36-character hyphenated form (`8-4-4-4-12` hex digits), in
/// any case. Swift's `UUID.uuidString` writes upper case and Rust's `uuid`
/// crate lower case; storing one form keeps a retry from creating a second
/// item for the same event.
///
/// # Examples
///
/// ```
/// use backup::wire::normalize_uuid;
/// assert_eq!(
///     normalize_uuid("0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A01").as_deref(),
///     Some("0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01"),
/// );
/// assert_eq!(normalize_uuid("not-a-uuid"), None);
/// assert_eq!(normalize_uuid("0190a1b20c1d2e3f4a01c3d47e5f8a9b"), None); // no hyphens
/// ```
pub fn normalize_uuid(s: &str) -> Option<String> {
    let b = s.as_bytes();
    if b.len() != 36 {
        return None;
    }
    for (i, c) in b.iter().enumerate() {
        let ok = match i {
            8 | 13 | 18 | 23 => *c == b'-',
            _ => c.is_ascii_hexdigit(),
        };
        if !ok {
            return None;
        }
    }
    Some(s.to_ascii_lowercase())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(seq: i64, id: &str) -> String {
        format!(
            r#"{{"seq":{seq},"id":"{id}","type":"SetLogged","schema_version":1,
                "created_at_utc":"2026-11-24T10:00:00.000Z","tz_offset_minutes":480,
                "payload":{{"reps":5}}}}"#
        )
    }

    fn body(events: &[String]) -> String {
        format!(
            r#"{{"format":"pixellift-backup","format_version":1,
                "diary_id":"{ID1}","events":[{}]}}"#,
            events.join(",")
        )
    }

    const ID1: &str = "0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A5B";
    const ID2: &str = "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5c";

    #[test]
    fn accepts_contiguous_events_and_lowercases_ids() {
        let up = parse_upload(&body(&[event(1, ID1), event(2, ID2)])).unwrap();
        assert_eq!(up.diary_id, ID1.to_ascii_lowercase());
        assert_eq!(up.events[0].id, ID1.to_ascii_lowercase());
        assert_eq!((up.first_seq(), up.last_seq()), (1, 2));
    }

    #[test]
    fn keeps_payload_bytes_exactly() {
        let raw = r#"{"z":1,  "a":[1.50,"x"]}"#;
        let ev = event(1, ID1).replace(r#"{"reps":5}"#, raw);
        let up = parse_upload(&body(&[ev])).unwrap();
        assert_eq!(up.events[0].payload.as_ref().unwrap().get(), raw);
    }

    #[test]
    fn accepts_a_batch_that_does_not_start_at_one() {
        let up = parse_upload(&body(&[event(41, ID2)])).unwrap();
        assert_eq!(up.first_seq(), 41);
    }

    #[test]
    fn refuses_a_gap() {
        let err = parse_upload(&body(&[event(1, ID1), event(3, ID2)])).unwrap_err();
        assert_eq!(err, WireError::SeqNotContiguous { seq: 3 });
    }

    #[test]
    fn refuses_seq_zero() {
        let err = parse_upload(&body(&[event(0, ID1)])).unwrap_err();
        assert_eq!(err, WireError::SeqNotContiguous { seq: 0 });
    }

    #[test]
    fn refuses_the_same_id_in_two_cases() {
        let err =
            parse_upload(&body(&[event(1, ID1), event(2, &ID1.to_ascii_lowercase())])).unwrap_err();
        assert_eq!(err, WireError::DuplicateId { seq: 2 });
    }

    #[test]
    fn refuses_a_bad_id() {
        let err = parse_upload(&body(&[event(1, "not-a-uuid")])).unwrap_err();
        assert_eq!(err, WireError::BadId { seq: 1 });
    }

    #[test]
    fn refuses_other_formats_and_newer_versions() {
        let b = body(&[event(1, ID1)]);
        let err = parse_upload(&b.replace("pixellift-backup", "workout-diary")).unwrap_err();
        assert_eq!(err.code(), "wrong_format");
        let err =
            parse_upload(&b.replace(r#""format_version":1"#, r#""format_version":2"#)).unwrap_err();
        assert_eq!(err, WireError::UnsupportedVersion(2));
    }

    #[test]
    fn refuses_empty_and_oversized_batches() {
        assert_eq!(parse_upload(&body(&[])).unwrap_err(), WireError::NoEvents);
        let many: Vec<String> = (2..=502)
            .map(|i| event(i, &format!("0190a1b2-c3d4-7e5f-8a9b-{i:012x}")))
            .collect();
        assert_eq!(
            parse_upload(&body(&many)).unwrap_err(),
            WireError::TooManyEvents(501)
        );
    }

    #[test]
    fn refuses_an_oversized_payload() {
        let big = format!(r#"{{"blob":"{}"}}"#, "x".repeat(MAX_PAYLOAD_BYTES));
        let ev = event(7, ID1).replace(r#"{"reps":5}"#, &big);
        let err = parse_upload(&body(&[ev])).unwrap_err();
        assert_eq!(err.code(), "payload_too_large");
    }

    #[test]
    fn accepts_unknown_types_and_newer_schema_versions() {
        let ev = event(1, ID1)
            .replace("SetLogged", "SomethingFromTheFuture")
            .replace(r#""schema_version":1"#, r#""schema_version":99"#);
        let up = parse_upload(&body(&[ev])).unwrap();
        assert_eq!(up.events[0].event_type, "SomethingFromTheFuture");
        assert_eq!(up.events[0].schema_version, 99);
    }

    #[test]
    fn refuses_a_missing_field() {
        let ev = event(1, ID1).replace(r#""tz_offset_minutes":480,"#, "");
        assert_eq!(parse_upload(&body(&[ev])).unwrap_err().code(), "malformed");
    }

    #[test]
    fn accepts_a_stub_without_payload() {
        let ev = event(2, ID2).replace(r#""payload":{"reps":5}"#, r#""stub":true"#);
        let up = parse_upload(&body(&[event(1, ID1), ev])).unwrap();
        assert!(up.events[1].stub);
        assert!(up.events[1].payload.is_none());
        assert_eq!(up.stubs(), 1);
    }

    #[test]
    fn refuses_a_stub_with_payload_and_an_event_without_one() {
        let stub_with = event(1, ID1).replace(r#""payload""#, r#""stub":true,"payload""#);
        assert_eq!(
            parse_upload(&body(&[stub_with])).unwrap_err(),
            WireError::PayloadShape { seq: 1 }
        );
        let bare = event(1, ID1).replace(r#""payload":{"reps":5}"#, r#""note":null"#);
        assert_eq!(
            parse_upload(&body(&[bare])).unwrap_err(),
            WireError::PayloadShape { seq: 1 }
        );
    }

    /// `seq` values at the top of the i64 range never panic: the last one may be
    /// `i64::MAX`, and a batch running past it is refused.
    #[test]
    fn seq_at_i64_max_never_panics() {
        let max = i64::MAX;
        let up = parse_upload(&body(&[event(max, ID1)])).unwrap();
        assert_eq!(up.last_seq(), max);
        let past = parse_upload(&body(&[event(max, ID1), event(max, ID2)])).unwrap_err();
        assert_eq!(past, WireError::SeqNotContiguous { seq: max });
    }

    #[test]
    fn a_batch_from_seq_1_must_name_its_first_event_as_the_diary() {
        let err = parse_upload(&body(&[event(1, ID2)])).unwrap_err();
        assert_eq!(err, WireError::DiaryIdMismatch);
    }

    #[test]
    fn serializes_back_with_the_same_payload_bytes_and_no_stub_flag() {
        let raw = r#"{"a":1.50}"#;
        let ev = event(1, ID1).replace(r#"{"reps":5}"#, raw);
        let up = parse_upload(&body(&[ev])).unwrap();
        let out = serde_json::to_string(&up.events[0]).unwrap();
        assert!(out.contains(r#""payload":{"a":1.50}"#), "{out}");
        assert!(!out.contains("stub"), "{out}");
    }
}
