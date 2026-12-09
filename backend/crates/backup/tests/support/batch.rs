//! Test helper shared by the unit tests (`src/tests.rs`) and the DynamoDB
//! Local test (`tests/dynamodb_local.rs`), each including it with
//! `#[path]`. Files in `tests/` subfolders are not test crates of their own.

/// Synthetic upload body: events `from..=to` of a diary whose seq 1 id is
/// `diary`. Ids are `<diary prefix><seq as 12 hex digits>`.
pub fn batch(diary: &str, from: i64, to: i64) -> String {
    let prefix = &diary[..24];
    let events: Vec<String> = (from..=to)
        .map(|s| {
            let id = if s == 1 { diary.to_string() } else { format!("{prefix}{s:012x}") };
            format!(
                r#"{{"seq":{s},"id":"{id}","type":"SetLogged","schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z","tz_offset_minutes":0,"payload":{{"n":{s}}}}}"#
            )
        })
        .collect();
    format!(
        r#"{{"format":"pixellift-backup","format_version":1,"diary_id":"{diary}","events":[{}]}}"#,
        events.join(",")
    )
}
