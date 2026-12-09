//! Handler tests against the in-memory store. The same flows run against
//! DynamoDB Local in `tests/dynamodb_local.rs`.

use super::*;
use std::time::Duration;
use store::memory::MemoryStore;

const ARN: &str = "arn:aws:sts::123456789012:assumed-role/x/dev";

fn app() -> App<MemoryStore> {
    App {
        store: MemoryStore::default(),
        identity: crate::auth::IdentityMode::IamCallerTest,
        retry: Retry {
            attempts: 2,
            base_delay: Duration::ZERO,
            max_wait: Duration::ZERO,
        },
        page_limit: 4,
        apple: crate::apple::NoApple,
    }
}

fn request(method: &str, path: &str, query: Option<&str>, body: &str) -> LambdaFunctionUrlRequest {
    request_as(ARN, method, path, query, body)
}

fn request_as(
    arn: &str,
    method: &str,
    path: &str,
    query: Option<&str>,
    body: &str,
) -> LambdaFunctionUrlRequest {
    let qs = query.map_or(json!({}), |a| json!({ "after": a }));
    serde_json::from_value(json!({
        "rawPath": path,
        "headers": { "x-pixellift-batch-id": "b-1" },
        "queryStringParameters": qs,
        "requestContext": {
            "requestId": "r-1",
            "timeEpoch": 0,
            "http": { "method": method, "path": path },
            "authorizer": { "iam": { "userArn": arn } }
        },
        "body": body,
        "isBase64Encoded": false
    }))
    .unwrap()
}

pub(crate) fn contract(name: &str) -> String {
    let path = format!("{}/../../../contracts/{name}", env!("CARGO_MANIFEST_DIR"));
    std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{path}: {e}"))
}

fn body(r: &LambdaFunctionUrlResponse) -> serde_json::Value {
    serde_json::from_str(r.body.as_deref().unwrap()).unwrap()
}

#[path = "../tests/support/batch.rs"]
mod batch_support;
use batch_support::batch;

const DIARY: &str = "0190a1b2-c3d4-7e5f-8a9b-000000000001";
const OTHER: &str = "0190ffff-c3d4-7e5f-8a9b-000000000001";

async fn post(a: &App<MemoryStore>, b: &str) -> LambdaFunctionUrlResponse {
    a.handle(request("POST", "/v1/events", None, b)).await
}

#[tokio::test]
async fn stores_the_synthetic_contract_diary() {
    let a = app();
    let r = post(&a, &contract("upload/valid_upload.json")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    let expected: serde_json::Value =
        serde_json::from_str(&contract("upload/valid_upload.expected_items.json")).unwrap();
    let expected = expected.as_array().unwrap();
    assert_eq!(body(&r)["stored"], expected.len());
    assert_eq!(body(&r)["high_water_seq"], 10);

    let items = a.store.items.borrow();
    assert_eq!(items.len(), expected.len());
    for want in expected {
        let sk = want["sk"].as_str().unwrap();
        let (_, item) = items.iter().find(|((_, s), _)| s == sk).expect(sk);
        for k in [
            "seq",
            "type",
            "schema_version",
            "created_at_utc",
            "tz_offset_minutes",
            "payload",
        ] {
            let got = match &item[k] {
                aws_sdk_dynamodb::types::AttributeValue::S(v)
                | aws_sdk_dynamodb::types::AttributeValue::N(v) => v.clone(),
                other => panic!("{k}: {other:?}"),
            };
            assert_eq!(got, want[k].as_str().unwrap(), "{k} at {sk}");
        }
        assert!(item["pk"].as_s().unwrap().starts_with("test#"));
    }
}

#[tokio::test]
async fn resending_a_stored_batch_is_safe() {
    let a = app();
    let b = contract("upload/valid_upload.json");
    assert_eq!(post(&a, &b).await.status_code, 200);
    // The response was lost and the client sends the same batch again: the
    // head has moved, so the server says where it is (412), and nothing is
    // duplicated.
    let r = post(&a, &b).await;
    assert_eq!(r.status_code, 412);
    assert_eq!(body(&r)["high_water_seq"], 10);
    assert_eq!(a.store.items.borrow().len(), 10);
}

#[tokio::test]
async fn batches_must_follow_the_high_water_mark() {
    let a = app();
    let r = post(&a, &batch(DIARY, 3, 5)).await;
    assert_eq!(r.status_code, 412, "no head yet: must start at 1");
    assert_eq!(body(&r)["high_water_seq"], 0);
    assert!(a.store.items.borrow().is_empty());

    assert_eq!(post(&a, &batch(DIARY, 1, 5)).await.status_code, 200);
    let r = post(&a, &batch(DIARY, 7, 9)).await;
    assert_eq!(r.status_code, 412, "gap after 5");
    assert_eq!(body(&r)["high_water_seq"], 5);

    let r = post(&a, &batch(DIARY, 6, 9)).await;
    assert_eq!(r.status_code, 200);
    assert_eq!(body(&r)["high_water_seq"], 9);
}

#[tokio::test]
async fn a_second_diary_is_refused_with_409() {
    let a = app();
    assert_eq!(post(&a, &batch(DIARY, 1, 3)).await.status_code, 200);
    let r = post(&a, &batch(OTHER, 1, 3)).await;
    assert_eq!(r.status_code, 409);
    assert_eq!(body(&r)["error"], "other_diary");
    assert_eq!(a.store.items.borrow().len(), 3, "nothing stored");
}

#[tokio::test]
async fn the_head_route_reports_the_mark() {
    let a = app();
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(r.status_code, 200);
    assert_eq!(body(&r)["diary_id"], serde_json::Value::Null);
    assert_eq!(body(&r)["high_water_seq"], 0);

    post(&a, &batch(DIARY, 1, 4)).await;
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&r)["diary_id"], DIARY);
    assert_eq!(body(&r)["high_water_seq"], 4);
    assert_eq!(body(&r)["format"], "pixellift-backup");
}

#[tokio::test]
async fn stubs_are_stored_and_the_mark_passes_them() {
    let a = app();
    let r = post(&a, &contract("upload/with_stub.json")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["stubs"], 1);
    assert_eq!(body(&r)["high_water_seq"], 3);
}

/// Pages through restore and returns (events, pages).
async fn restore_all(a: &App<MemoryStore>) -> (Vec<serde_json::Value>, usize) {
    let mut after: Option<String> = None;
    let mut events = vec![];
    let mut pages = 0;
    loop {
        let r = a
            .handle(request("GET", "/v1/events", after.as_deref(), ""))
            .await;
        assert_eq!(r.status_code, 200, "{:?}", r.body);
        pages += 1;
        let b = body(&r);
        events.extend(b["events"].as_array().unwrap().iter().cloned());
        match b["next"].as_str() {
            Some(n) => after = Some(n.to_string()),
            None => return (events, pages),
        }
    }
}

#[tokio::test]
async fn restore_pages_return_every_event_with_exact_payloads() {
    let a = app();
    post(&a, &contract("upload/valid_upload.json")).await;
    let (events, pages) = restore_all(&a).await;
    assert_eq!(pages, 3, "10 events at 4 per page");
    let seqs: Vec<i64> = events.iter().map(|e| e["seq"].as_i64().unwrap()).collect();
    assert_eq!(seqs, (1..=10).collect::<Vec<_>>());

    // Payload bytes: compare the raw page text with the uploaded text.
    let r = a.handle(request("GET", "/v1/events", None, "")).await;
    let text = r.body.unwrap();
    let upload = contract("upload/valid_upload.json");
    let first_payload = upload
        .split(r#""payload":"#)
        .nth(1)
        .unwrap()
        .split(r#","schema_version""#)
        .next()
        .unwrap();
    assert!(text.contains(first_payload), "{text}");
}

#[tokio::test]
async fn restore_returns_the_golden_page() {
    let mut a = app();
    a.page_limit = 100;
    post(&a, &contract("upload/valid_upload.json")).await;
    let r = a.handle(request("GET", "/v1/events", None, "")).await;
    let got = r.body.unwrap();
    let path = format!(
        "{}/../../../contracts/restore/valid_upload.page.json",
        env!("CARGO_MANIFEST_DIR")
    );
    if std::env::var("UPDATE_CONTRACTS").is_ok() {
        std::fs::write(&path, format!("{got}\n")).unwrap();
    }
    assert_eq!(got, contract("restore/valid_upload.page.json").trim_end());
}

#[tokio::test]
async fn restore_hides_events_above_the_mark() {
    let a = app();
    post(&a, &batch(DIARY, 1, 3)).await;
    // A batch whose items were stored but whose head update never happened.
    let stray = wire::parse_upload(&batch(DIARY, 4, 5)).unwrap();
    for e in &stray.events {
        let pk = a.store.heads.borrow().keys().next().unwrap().clone();
        let item = store::event_item(&pk, DIARY, e);
        a.store
            .items
            .borrow_mut()
            .insert((pk.clone(), e.id.clone()), item);
    }
    let (events, _) = restore_all(&a).await;
    assert_eq!(events.len(), 3);
}

#[tokio::test]
async fn restore_of_an_empty_partition_is_one_empty_page() {
    let a = app();
    let r = a.handle(request("GET", "/v1/events", None, "")).await;
    assert_eq!(r.status_code, 200);
    let b = body(&r);
    assert_eq!(b["events"], json!([]));
    assert_eq!(b["next"], serde_json::Value::Null);
    assert_eq!(b["high_water_seq"], 0);
}

#[tokio::test]
async fn a_bad_page_token_is_400() {
    let r = app()
        .handle(request("GET", "/v1/events", Some("#head"), ""))
        .await;
    assert_eq!(r.status_code, 400);
    assert_eq!(body(&r)["error"], "bad_token");
}

#[tokio::test]
async fn callers_only_ever_see_their_own_partition() {
    let a = app();
    post(&a, &batch(DIARY, 1, 3)).await;
    let other = "arn:aws:sts::123456789012:assumed-role/x/other";
    let r = a
        .handle(request_as(other, "GET", "/v1/events", None, ""))
        .await;
    assert_eq!(body(&r)["events"], json!([]));
    let r = a
        .handle(request_as(other, "GET", "/v1/head", None, ""))
        .await;
    assert_eq!(body(&r)["high_water_seq"], 0);
}

#[tokio::test]
async fn the_gap_contract_is_refused_and_nothing_is_written() {
    let a = app();
    let r = post(&a, &contract("upload/gap_in_seq.json")).await;
    assert_eq!(r.status_code, 400);
    assert_eq!(body(&r)["error"], "seq_not_contiguous");
    assert!(a.store.items.borrow().is_empty());
}

#[tokio::test]
async fn unknown_routes_are_404() {
    let r = app()
        .handle(request("DELETE", "/v1/events", None, ""))
        .await;
    assert_eq!(r.status_code, 404);
}

#[tokio::test]
async fn without_an_identity_every_route_is_403() {
    let mut a = app();
    a.identity = crate::auth::IdentityMode::Off;
    for (m, p) in [
        ("POST", "/v1/events"),
        ("GET", "/v1/events"),
        ("GET", "/v1/head"),
    ] {
        let r = a.handle(request(m, p, None, "")).await;
        assert_eq!(r.status_code, 403, "{m} {p}");
    }
}

#[tokio::test]
async fn stuck_writes_are_503_and_the_mark_does_not_move() {
    let mut a = app();
    a.store.drop = vec![25, 25];
    let r = post(&a, &batch(DIARY, 1, 3)).await;
    assert_eq!(r.status_code, 503);
    assert_eq!(body(&r)["error"], "incomplete");
    assert!(a.store.heads.borrow().is_empty());
}

#[tokio::test]
async fn a_base64_body_is_refused() {
    let mut req = request("POST", "/v1/events", None, "e30=");
    req.is_base64_encoded = true;
    assert_eq!(app().handle(req).await.status_code, 415);
}

#[tokio::test]
async fn an_oversized_body_is_413() {
    let big = " ".repeat(MAX_BODY_BYTES + 1);
    assert_eq!(post(&app(), &big).await.status_code, 413);
}

/// Production mode end to end: invited role + ID token.
fn cognito_request(
    method: &str,
    path: &str,
    token: Option<&str>,
    body: &str,
) -> LambdaFunctionUrlRequest {
    let mut req = request_as(crate::auth::tests::INVITED_ARN, method, path, None, body);
    if let Some(t) = token {
        req.headers
            .insert(crate::auth::ID_TOKEN_HEADER, t.parse().unwrap());
    }
    req
}

#[tokio::test]
async fn cognito_mode_partitions_by_the_tokens_sub() {
    let mut a = app();
    a.identity = crate::auth::IdentityMode::Cognito(crate::auth::tests::config());
    let alice = crate::auth::tests::token("sub-alice", json!({}));
    let bob = crate::auth::tests::token("sub-bob", json!({}));

    let r = a
        .handle(cognito_request(
            "POST",
            "/v1/events",
            Some(&alice),
            &batch(DIARY, 1, 3),
        ))
        .await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    // Bob uses the same IAM role (CognitoIdentityCredentials) but has his own partition.
    let r = a
        .handle(cognito_request("GET", "/v1/head", Some(&bob), ""))
        .await;
    assert_eq!(body(&r)["high_water_seq"], 0);
    let r = a
        .handle(cognito_request("GET", "/v1/head", Some(&alice), ""))
        .await;
    assert_eq!(body(&r)["high_water_seq"], 3);
    assert!(
        a.store
            .items
            .borrow()
            .keys()
            .all(|(pk, _)| pk == "sub-alice")
    );
}

#[tokio::test]
async fn cognito_mode_without_a_token_is_401() {
    let mut a = app();
    a.identity = crate::auth::IdentityMode::Cognito(crate::auth::tests::config());
    let r = a.handle(cognito_request("GET", "/v1/head", None, "")).await;
    assert_eq!(r.status_code, 401);
    assert_eq!(body(&r)["error"], "id_token_missing");
}

/// A revoker that always succeeds and remembers the codes it got.
#[derive(Default)]
struct FakeApple(std::cell::RefCell<Vec<String>>);

impl crate::apple::Revoker for FakeApple {
    async fn revoke(&self, code: &str) -> Result<(), crate::apple::RevokeError> {
        self.0.borrow_mut().push(code.to_string());
        Ok(())
    }
}

async fn upload_n(a: &App<MemoryStore, impl crate::apple::Revoker>, diary: &str, n: i64) {
    let mut from = 1;
    while from <= n {
        let to = (from + 99).min(n);
        let r = a
            .handle(request("POST", "/v1/events", None, &batch(diary, from, to)))
            .await;
        assert_eq!(r.status_code, 200, "{:?}", r.body);
        from = to + 1;
    }
}

/// Account deletion (2026-12-02): the head goes first (a deletion marker),
/// then every event; another partition is untouched; a repeat is a no-op.
#[tokio::test]
async fn deleting_the_account_empties_the_partition() {
    let a = app();
    upload_n(&a, DIARY, 10).await;
    let other = "arn:aws:sts::123456789012:assumed-role/x/other";
    let r = a
        .handle(request_as(
            other,
            "POST",
            "/v1/events",
            None,
            &batch(OTHER, 1, 3),
        ))
        .await;
    assert_eq!(r.status_code, 200);

    let r = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["deleted"], 10);
    assert_eq!(body(&r)["more"], false);
    assert_eq!(body(&r)["apple_revoked"], serde_json::Value::Null);
    assert_eq!(
        a.store.items.borrow().len(),
        3,
        "only the other partition is left"
    );
    assert_eq!(a.store.heads.borrow().len(), 1);

    let head = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&head)["high_water_seq"], 0);
    let again = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(body(&again)["deleted"], 0);
    // After the hold, a new diary can be backed up.
    let later = at(
        DELETED_HOLD_MS + 1,
        request("POST", "/v1/events", None, &batch(OTHER, 1, 2)),
    );
    let r = a.handle(later).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
}

/// A batch 1 that lands after the account was deleted (another phone still
/// signed in, or one in flight) can't start the backup again: its events and
/// the device item its check created are removed, and it gets 409
/// `account_deleted`.
#[tokio::test]
async fn an_upload_after_deletion_leaves_nothing() {
    let a = app();
    upload_n(&a, DIARY, 3).await;
    let r = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);

    let late = on(
        PHONE_A,
        request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
    );
    let r = a.handle(late).await;
    assert_eq!(r.status_code, 409, "{:?}", r.body);
    assert_eq!(body(&r)["error"], "account_deleted");
    assert!(
        a.store.items.borrow().is_empty(),
        "the late events were removed"
    );
    assert!(a.store.heads.borrow().is_empty(), "no head came back");
    assert!(
        a.store.devices.borrow().is_empty(),
        "no device item came back"
    );
    let head = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&head)["high_water_seq"], 0);
}

/// Restore returns only the head's diary: events another diary's batch
/// stored here (its head check raced with this diary's first batch) are
/// skipped. Items stored before events carried a diary id still count.
#[tokio::test]
async fn restore_skips_another_diarys_events() {
    let a = app();
    post(&a, &batch(DIARY, 1, 3)).await;
    let pk = a.store.heads.borrow().keys().next().unwrap().clone();
    let stray = wire::parse_upload(&batch(OTHER, 1, 2)).unwrap();
    for e in &stray.events {
        let item = store::event_item(&pk, OTHER, e);
        a.store
            .items
            .borrow_mut()
            .insert((pk.clone(), e.id.clone()), item);
    }
    // One of this diary's events as stored before 2026-12-09: no diary id.
    let old = a
        .store
        .items
        .borrow()
        .iter()
        .find(|(_, i)| store::item_diary_id(i) == Some(DIARY))
        .map(|(k, _)| k.clone())
        .unwrap();
    a.store
        .items
        .borrow_mut()
        .get_mut(&old)
        .unwrap()
        .remove("diary_id");

    let (events, _) = restore_all(&a).await;
    assert_eq!(events.len(), 3, "only the head's diary, old items included");
}

/// A large backup is deleted over several calls, at most DELETE_LIMIT
/// events each, so one call fits the Lambda's time limit.
#[tokio::test]
async fn a_large_backup_is_deleted_over_several_calls() {
    let a = app();
    upload_n(&a, DIARY, DELETE_LIMIT as i64 + 20).await;
    let first = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(body(&first)["more"], true);
    assert_eq!(body(&first)["deleted"], DELETE_LIMIT);
    let head = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&head)["high_water_seq"], 0, "the head went first");
    let second = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(body(&second)["more"], false);
    assert_eq!(body(&second)["deleted"], 20);
    assert!(a.store.items.borrow().is_empty());
}

/// With an authorization code, Apple's grant is revoked first; without a
/// configured key the deletion still happens and says so.
#[tokio::test]
async fn deletion_revokes_apple_when_given_a_code() {
    let code = r#"{"apple_authorization_code":"c-123"}"#;
    let base = app();
    let a = App {
        store: base.store,
        identity: base.identity,
        retry: base.retry,
        page_limit: base.page_limit,
        apple: FakeApple::default(),
    };
    upload_n(&a, DIARY, 3).await;
    let r = a.handle(request("DELETE", "/v1/account", None, code)).await;
    assert_eq!(body(&r)["apple_revoked"], true);
    assert_eq!(*a.apple.0.borrow(), ["c-123"]);
    assert!(a.store.items.borrow().is_empty());

    let b = app();
    upload_n(&b, DIARY, 3).await;
    let r = b.handle(request("DELETE", "/v1/account", None, code)).await;
    assert_eq!(r.status_code, 200);
    assert_eq!(body(&r)["apple_revoked"], false, "no key configured");
    assert!(b.store.items.borrow().is_empty());

    let r = b
        .handle(request("DELETE", "/v1/account", None, "not json"))
        .await;
    assert_eq!(r.status_code, 400);
    assert_eq!(body(&r)["error"], "bad_body");
}

// One active phone per account (JBN-decisions 2026-12-02 and 2026-12-04).

const PHONE_A: &str = "aaaaaaaa-0000-4000-8000-000000000001";
const PHONE_B: &str = "bbbbbbbb-0000-4000-8000-000000000002";

fn on(device: &str, mut r: LambdaFunctionUrlRequest) -> LambdaFunctionUrlRequest {
    r.headers
        .insert(DEVICE_HEADER, HeaderValue::from_str(device).unwrap());
    r
}

fn at(epoch_ms: i64, mut r: LambdaFunctionUrlRequest) -> LambdaFunctionUrlRequest {
    r.request_context.time_epoch = epoch_ms;
    r
}

/// The first phone that backs up becomes active; another phone, and a build
/// without a device id, get 409 `device_not_active` with the last backup time.
#[tokio::test]
async fn the_first_phone_to_back_up_is_the_active_one() {
    let a = app();
    let r = a
        .handle(at(
            1_796_418_360_000,
            on(
                PHONE_A,
                request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
            ),
        ))
        .await;
    assert_eq!(r.status_code, 200);
    let d = a.store.devices.borrow().values().next().cloned().unwrap();
    assert_eq!(d.device_id, PHONE_A);
    assert_eq!(
        d.last_backup_at.as_deref(),
        Some("2026-12-04T21:06:00.000Z")
    );

    for r in [
        on(PHONE_B, request("GET", "/v1/head", None, "")),
        on(PHONE_B, request("GET", "/v1/events", None, "")),
        on(
            PHONE_B,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 4)),
        ),
        request("POST", "/v1/events", None, &batch(DIARY, 4, 4)), // a build before 16
    ] {
        let reply = a.handle(r).await;
        assert_eq!(reply.status_code, 409);
        assert_eq!(body(&reply)["error"], "device_not_active");
        assert_eq!(body(&reply)["last_backup_at"], "2026-12-04T21:06:00.000Z");
    }
    // Phone A carries on.
    let r = a
        .handle(on(
            PHONE_A,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 4)),
        ))
        .await;
    assert_eq!(r.status_code, 200);
}

/// Reading the backup (sign-in restore on a new iPhone) never claims.
#[tokio::test]
async fn reads_never_claim() {
    let a = app();
    a.handle(request("POST", "/v1/events", None, &batch(DIARY, 1, 2)))
        .await;
    for r in [
        on(PHONE_B, request("GET", "/v1/head", None, "")),
        on(PHONE_B, request("GET", "/v1/events", None, "")),
    ] {
        assert_eq!(a.handle(r).await.status_code, 200);
    }
    assert!(a.store.devices.borrow().is_empty());
}

/// Before any phone claims, builds without a device id back up as before.
#[tokio::test]
async fn builds_without_a_device_id_work_until_a_phone_claims() {
    let a = app();
    let r = a
        .handle(request("POST", "/v1/events", None, &batch(DIARY, 1, 2)))
        .await;
    assert_eq!(r.status_code, 200);
    assert!(a.store.devices.borrow().is_empty());
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(r.status_code, 200);
}

/// Take over: phone B replaces phone A at once; A is then refused.
#[tokio::test]
async fn take_over_moves_the_account_to_the_new_phone() {
    let a = app();
    a.handle(on(
        PHONE_A,
        request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
    ))
    .await;

    let ask = a
        .handle(on(PHONE_B, request("POST", "/v1/device/claim", None, "")))
        .await;
    assert_eq!(ask.status_code, 409, "without take_over, A stays active");
    assert_eq!(body(&ask)["error"], "device_not_active");

    let take = a
        .handle(at(
            5_000,
            on(
                PHONE_B,
                request("POST", "/v1/device/claim", None, r#"{"take_over":true}"#),
            ),
        ))
        .await;
    assert_eq!(take.status_code, 200);
    assert_eq!(body(&take)["active"], true);
    assert_eq!(body(&take)["claimed_at"], "1970-01-01T00:00:05.000Z");
    assert_eq!(body(&take)["last_backup_at"], serde_json::Value::Null);

    let old = a
        .handle(on(
            PHONE_A,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 4)),
        ))
        .await;
    assert_eq!(old.status_code, 409);
    let new = a
        .handle(on(PHONE_B, request("GET", "/v1/events", None, "")))
        .await;
    assert_eq!(new.status_code, 200);
    // Claiming again from the active phone is fine and keeps claimed_at.
    let again = a
        .handle(at(
            9_000,
            on(PHONE_B, request("POST", "/v1/device/claim", None, "")),
        ))
        .await;
    assert_eq!(again.status_code, 200);
    assert_eq!(body(&again)["claimed_at"], "1970-01-01T00:00:05.000Z");
}

#[tokio::test]
async fn claim_needs_a_valid_device_id_and_body() {
    let a = app();
    let r = a
        .handle(request("POST", "/v1/device/claim", None, ""))
        .await;
    assert_eq!(
        (r.status_code, body(&r)["error"].clone()),
        (400, json!("bad_device"))
    );
    let r = a
        .handle(on("not-a-uuid", request("GET", "/v1/head", None, "")))
        .await;
    assert_eq!(
        (r.status_code, body(&r)["error"].clone()),
        (400, json!("bad_device"))
    );
    let r = a
        .handle(on(
            PHONE_A,
            request("POST", "/v1/device/claim", None, "nope"),
        ))
        .await;
    assert_eq!(
        (r.status_code, body(&r)["error"].clone()),
        (400, json!("bad_body"))
    );
    // Upper case is the same id.
    a.handle(on(PHONE_A, request("POST", "/v1/device/claim", None, "")))
        .await;
    let r = a
        .handle(on(
            &PHONE_A.to_uppercase(),
            request("GET", "/v1/head", None, ""),
        ))
        .await;
    assert_eq!(r.status_code, 200);
}

/// Deleting the account works from any signed-in phone and removes the
/// active-device item too.
#[tokio::test]
async fn account_deletion_works_from_any_phone_and_clears_the_device() {
    let a = app();
    a.handle(on(
        PHONE_A,
        request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
    ))
    .await;
    let r = a
        .handle(on(PHONE_B, request("DELETE", "/v1/account", None, "")))
        .await;
    assert_eq!(r.status_code, 200);
    assert!(a.store.devices.borrow().is_empty());
    assert!(a.store.items.borrow().is_empty());
}

/// A refused upload never claims the account: the claim waits for the head
/// check, so a queued later batch (no backup, or one just deleted) leaves no
/// device item behind.
#[tokio::test]
async fn a_refused_upload_claims_nothing() {
    let a = app();
    let r = a
        .handle(on(
            PHONE_A,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 6)),
        ))
        .await;
    assert_eq!(r.status_code, 412, "{:?}", r.body);
    assert!(a.store.devices.borrow().is_empty());

    let r = a
        .handle(on(
            PHONE_A,
            request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
        ))
        .await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(
        a.store.devices.borrow().len(),
        1,
        "an accepted batch claims"
    );
}

/// Deletes DynamoDB keeps refusing (throttled) don't answer 503: the marker
/// is written, so the call answers 200 with `more` and the app sends it again
/// (it sends Apple's single-use code only once).
#[tokio::test]
async fn a_stuck_deletion_answers_more_not_503() {
    let mut a = app();
    upload_n(&a, DIARY, 3).await;
    a.store.stuck_deletes = true;
    let r = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["more"], true);
    let head = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(
        body(&head)["high_water_seq"],
        0,
        "the backup reads as deleted"
    );

    a.store.stuck_deletes = false;
    let r = a.handle(request("DELETE", "/v1/account", None, "")).await;
    assert_eq!(body(&r)["more"], false);
    assert!(a.store.items.borrow().is_empty());
}
