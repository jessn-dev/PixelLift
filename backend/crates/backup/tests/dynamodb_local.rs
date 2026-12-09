//! The upload and restore flows against DynamoDB Local, so the real condition
//! and key expressions are exercised without an AWS account.
//!
//! Skipped unless `DYNAMODB_LOCAL_ENDPOINT` is set:
//!
//! ```sh
//! docker run --rm -d -p 8000:8000 --name ddb amazon/dynamodb-local
//! DYNAMODB_LOCAL_ENDPOINT=http://localhost:8000 cargo test --test dynamodb_local
//! ```
//!
//! CI runs it with a DynamoDB Local service container (backend.yml).

use aws_lambda_events::lambda_function_urls::{
    LambdaFunctionUrlRequest, LambdaFunctionUrlResponse,
};
use aws_sdk_dynamodb::config::{BehaviorVersion, Credentials, Region};
use aws_sdk_dynamodb::types::{
    AttributeDefinition, KeySchemaElement, KeyType, ProvisionedThroughput, ScalarAttributeType,
};
use backup::App;
use backup::store::{DynamoStore, Retry};
use serde_json::{Value, json};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const ARN: &str = "arn:aws:sts::123456789012:assumed-role/x/dev";
const DIARY: &str = "0190a1b2-c3d4-7e5f-8a9b-000000000001";
const OTHER: &str = "0190ffff-c3d4-7e5f-8a9b-000000000001";

/// A fresh table on DynamoDB Local, or `None` when the endpoint is not set.
async fn app(test: &str) -> Option<App<DynamoStore>> {
    let Ok(endpoint) = std::env::var("DYNAMODB_LOCAL_ENDPOINT") else {
        eprintln!("DYNAMODB_LOCAL_ENDPOINT not set; skipping");
        return None;
    };
    let config = aws_sdk_dynamodb::Config::builder()
        .behavior_version(BehaviorVersion::latest())
        .region(Region::new("us-east-1"))
        .endpoint_url(endpoint)
        .credentials_provider(Credentials::new("local", "local", None, None, "test"))
        .build();
    let client = aws_sdk_dynamodb::Client::from_conf(config);
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    let table = format!("pixellift-backup-{test}-{nanos}");
    let key = |name: &str, kind: KeyType| {
        KeySchemaElement::builder()
            .attribute_name(name)
            .key_type(kind)
            .build()
            .unwrap()
    };
    let attr = |name: &str| {
        AttributeDefinition::builder()
            .attribute_name(name)
            .attribute_type(ScalarAttributeType::S)
            .build()
            .unwrap()
    };
    // Same key schema and capacity mode as backend/infra/data/main.tf.
    client
        .create_table()
        .table_name(&table)
        .key_schema(key("pk", KeyType::Hash))
        .key_schema(key("sk", KeyType::Range))
        .attribute_definitions(attr("pk"))
        .attribute_definitions(attr("sk"))
        .provisioned_throughput(
            ProvisionedThroughput::builder()
                .read_capacity_units(10)
                .write_capacity_units(10)
                .build()
                .unwrap(),
        )
        .send()
        .await
        .expect("create table on DynamoDB Local");
    Some(App {
        store: DynamoStore { client, table },
        identity: backup::auth::IdentityMode::IamCallerTest,
        retry: Retry {
            attempts: 5,
            base_delay: Duration::from_millis(20),
            max_wait: Duration::from_secs(3),
        },
        page_limit: 4,
        apple: backup::apple::NoApple,
    })
}

fn request(method: &str, path: &str, after: Option<&str>, body: &str) -> LambdaFunctionUrlRequest {
    let qs = after.map_or(json!({}), |a| json!({ "after": a }));
    serde_json::from_value(json!({
        "rawPath": path,
        "queryStringParameters": qs,
        "requestContext": {
            "requestId": "r-1",
            "timeEpoch": 0,
            "http": { "method": method, "path": path },
            "authorizer": { "iam": { "userArn": ARN } }
        },
        "body": body,
        "isBase64Encoded": false
    }))
    .unwrap()
}

fn contract(name: &str) -> String {
    let path = format!("{}/../../../contracts/{name}", env!("CARGO_MANIFEST_DIR"));
    std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{path}: {e}"))
}

fn body(r: &LambdaFunctionUrlResponse) -> Value {
    serde_json::from_str(r.body.as_deref().unwrap()).unwrap()
}

#[path = "support/batch.rs"]
mod batch_support;
use batch_support::batch;

async fn post(a: &App<DynamoStore>, b: &str) -> LambdaFunctionUrlResponse {
    a.handle(request("POST", "/v1/events", None, b)).await
}

#[tokio::test]
async fn upload_contract_on_dynamodb_local() {
    let Some(a) = app("contract").await else {
        return;
    };

    // No head: must start at 1.
    let r = post(&a, &batch(DIARY, 2, 3)).await;
    assert_eq!(
        (r.status_code, body(&r)["high_water_seq"].clone()),
        (412, json!(0))
    );

    let r = post(&a, &contract("upload/valid_upload.json")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["high_water_seq"], 10);

    // Lost response, same batch again: 412 with the mark, nothing duplicated.
    let r = post(&a, &contract("upload/valid_upload.json")).await;
    assert_eq!(
        (r.status_code, body(&r)["high_water_seq"].clone()),
        (412, json!(10))
    );

    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&r)["diary_id"], "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01");
    assert_eq!(body(&r)["high_water_seq"], 10);
}

#[tokio::test]
async fn a_second_diary_is_refused_on_dynamodb_local() {
    let Some(a) = app("diary").await else { return };
    assert_eq!(post(&a, &batch(DIARY, 1, 3)).await.status_code, 200);
    let r = post(&a, &batch(OTHER, 1, 3)).await;
    assert_eq!(r.status_code, 409);
    let r = post(&a, &batch(DIARY, 5, 6)).await;
    assert_eq!(
        (r.status_code, body(&r)["high_water_seq"].clone()),
        (412, json!(3))
    );
    assert_eq!(post(&a, &batch(DIARY, 4, 6)).await.status_code, 200);
}

#[tokio::test]
async fn a_full_batch_of_500_is_stored_on_dynamodb_local() {
    let Some(a) = app("full").await else { return };
    let r = post(&a, &batch(DIARY, 1, 500)).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["stored"], 500);
    assert_eq!(body(&r)["high_water_seq"], 500);
}

#[tokio::test]
async fn restore_matches_the_golden_page_on_dynamodb_local() {
    let Some(mut a) = app("golden").await else {
        return;
    };
    assert_eq!(
        post(&a, &contract("upload/valid_upload.json"))
            .await
            .status_code,
        200
    );
    a.page_limit = 100;
    let r = a.handle(request("GET", "/v1/events", None, "")).await;
    assert_eq!(
        r.body.unwrap(),
        contract("restore/valid_upload.page.json").trim_end()
    );
}

#[tokio::test]
async fn restore_pages_through_every_event_on_dynamodb_local() {
    let Some(a) = app("pages").await else { return };
    post(&a, &batch(DIARY, 1, 10)).await;
    let mut after: Option<String> = None;
    let mut seqs = vec![];
    let mut pages = 0;
    loop {
        let r = a
            .handle(request("GET", "/v1/events", after.as_deref(), ""))
            .await;
        assert_eq!(r.status_code, 200);
        pages += 1;
        let b = body(&r);
        seqs.extend(
            b["events"]
                .as_array()
                .unwrap()
                .iter()
                .map(|e| e["seq"].as_i64().unwrap()),
        );
        match b["next"].as_str() {
            Some(n) => after = Some(n.to_string()),
            None => break,
        }
    }
    seqs.sort();
    assert_eq!(seqs, (1..=10).collect::<Vec<_>>());
    assert!(pages >= 3, "4 per page");
}

#[tokio::test]
async fn stubs_round_trip_on_dynamodb_local() {
    let Some(a) = app("stubs").await else { return };
    let r = post(&a, &contract("upload/with_stub.json")).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    let r = a.handle(request("GET", "/v1/events", None, "")).await;
    let events = body(&r)["events"].as_array().unwrap().clone();
    let stub = events.iter().find(|e| e["seq"] == 2).unwrap();
    assert_eq!(stub["stub"], true);
    assert!(stub.get("payload").is_none());
}

/// One active phone per account: the claim, take-over and touch expressions.
#[tokio::test]
async fn one_active_phone_on_dynamodb_local() {
    let Some(a) = app("device").await else { return };
    let on = |device: &str, epoch_ms: i64, mut r: LambdaFunctionUrlRequest| {
        r.headers.insert(
            backup::DEVICE_HEADER,
            aws_lambda_events::http::HeaderValue::from_str(device).unwrap(),
        );
        r.request_context.time_epoch = epoch_ms;
        r
    };
    const A: &str = "aaaaaaaa-0000-4000-8000-000000000001";
    const B: &str = "bbbbbbbb-0000-4000-8000-000000000002";

    let r = a
        .handle(on(
            A,
            1_000,
            request("POST", "/v1/events", None, &batch(DIARY, 1, 3)),
        ))
        .await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    let r = a
        .handle(on(B, 2_000, request("GET", "/v1/head", None, "")))
        .await;
    assert_eq!(r.status_code, 409);
    assert_eq!(body(&r)["claimed_at"], "1970-01-01T00:00:01.000Z");
    assert_eq!(body(&r)["last_backup_at"], "1970-01-01T00:00:01.000Z");
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(r.status_code, 409, "no device id after a claim");

    let r = a
        .handle(on(B, 3_000, request("POST", "/v1/device/claim", None, "")))
        .await;
    assert_eq!(r.status_code, 409);
    let r = a
        .handle(on(
            B,
            4_000,
            request("POST", "/v1/device/claim", None, r#"{"take_over":true}"#),
        ))
        .await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["claimed_at"], "1970-01-01T00:00:04.000Z");
    assert_eq!(body(&r)["last_backup_at"], Value::Null);

    let r = a
        .handle(on(
            A,
            5_000,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 4)),
        ))
        .await;
    assert_eq!(r.status_code, 409);
    let r = a
        .handle(on(
            B,
            6_000,
            request("POST", "/v1/events", None, &batch(DIARY, 4, 4)),
        ))
        .await;
    assert_eq!(r.status_code, 200);
    let r = a
        .handle(on(B, 7_000, request("POST", "/v1/device/claim", None, "")))
        .await;
    assert_eq!(body(&r)["claimed_at"], "1970-01-01T00:00:04.000Z", "kept");
    assert_eq!(body(&r)["last_backup_at"], "1970-01-01T00:00:06.000Z");
}

/// Account deletion with the real expressions: the deletion marker reads as
/// no head, a batch 1 sent after the deletion leaves nothing (409
/// `account_deleted`), and after [`backup::DELETED_HOLD_MS`] a new diary
/// replaces the marker.
#[tokio::test]
async fn deletion_holds_off_late_uploads_on_dynamodb_local() {
    let Some(a) = app("delete").await else { return };
    let at = |epoch_ms: i64, mut r: LambdaFunctionUrlRequest| {
        r.request_context.time_epoch = epoch_ms;
        r
    };
    let upload = |epoch_ms: i64, b: String| at(epoch_ms, request("POST", "/v1/events", None, &b));

    let r = a.handle(upload(1_000, batch(DIARY, 1, 3))).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    let r = a
        .handle(at(2_000, request("DELETE", "/v1/account", None, "")))
        .await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    assert_eq!(body(&r)["deleted"], 3);

    let r = a.handle(upload(3_000, batch(DIARY, 1, 3))).await;
    assert_eq!(r.status_code, 409, "{:?}", r.body);
    assert_eq!(body(&r)["error"], "account_deleted");
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&r)["high_water_seq"], 0);
    // Read the table itself: a restore shows nothing without a head anyway.
    let scan = a
        .store
        .client
        .scan()
        .table_name(&a.store.table)
        .consistent_read(true)
        .send()
        .await
        .unwrap();
    let left: Vec<String> = scan
        .items()
        .iter()
        .filter_map(|i| i.get("sk").and_then(|v| v.as_s().ok()).cloned())
        .collect();
    assert_eq!(
        left,
        vec!["#head".to_string()],
        "only the deletion marker is left"
    );

    let later = 2_000 + backup::DELETED_HOLD_MS + 1;
    let r = a.handle(upload(later, batch(OTHER, 1, 2))).await;
    assert_eq!(r.status_code, 200, "{:?}", r.body);
    let r = a.handle(request("GET", "/v1/head", None, "")).await;
    assert_eq!(body(&r)["diary_id"], OTHER);
    assert_eq!(body(&r)["high_water_seq"], 2);
}
