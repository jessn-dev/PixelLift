# Backup contract fixtures

Golden files shared by the backend's Rust tests and, from M6.4, the app's Swift tests (Epic 1b design D14). They replace a shared Rust crate, so the wire format never lives in protected code (`core/`, `ffi/`).

Every file is synthetic. Never put a real diary export here.

| File | What it pins |
| :--- | :--- |
| `upload/valid_upload.json` | A `POST /v1/events` body: `pixellift-backup` v1, 10 contiguous events, upper- and lower-case event IDs, `SetVoided`, `DaySkipped`, an unknown event type with a newer schema version, a negative time-zone offset, non-ASCII text in a payload. |
| `upload/valid_upload.expected_items.json` | The DynamoDB items the backup Lambda stores for that body: `sk` in lower case, numbers as DynamoDB `N` strings, `payload` as the exact bytes sent. `pk` depends on the caller and is not listed. |
| `upload/gap_in_seq.json` | A body whose `seq` jumps from 3 to 5. The Lambda refuses it with 400 `seq_not_contiguous` and stores nothing. |
| `upload/with_stub.json` | Three events where `seq` 2 is a stub (D10): `stub: true` and no payload. Stored, and the high-water mark passes it. |
| `restore/valid_upload.page.json` | The exact `GET /v1/events` page the Lambda returns after storing `upload/valid_upload.json`: events in sort-key order, IDs in lower case, payload bytes unchanged. The Swift restore tests (M6.5) decode this file. Regenerate with `UPDATE_CONTRACTS=1 cargo test` in `backend/` only when the format changes on purpose. |

Generated cases (in the Rust tests, not as files): an oversized payload, a partial `BatchWriteItem` result, more than 500 events, a second diary (409) and batches that don't follow the high-water mark (412).
