//! Backup Lambda entry point. Configuration comes from the environment:
//!
//! * `TABLE_NAME`: the DynamoDB table.
//! * `ALLOW_IAM_CALLER`: `1` in slice 0 only (see `caller.rs`).

use aws_lambda_events::lambda_function_urls::{
    LambdaFunctionUrlRequest, LambdaFunctionUrlResponse,
};
use backup::store::{DynamoStore, Retry};
use backup::{App, PAGE_LIMIT};
use lambda_runtime::{Error, LambdaEvent, service_fn};

#[tokio::main]
async fn main() -> Result<(), Error> {
    lambda_runtime::tracing::init_default_subscriber();

    let table = std::env::var("TABLE_NAME").map_err(|_| "TABLE_NAME is not set")?;
    let allow_iam_caller = std::env::var("ALLOW_IAM_CALLER").as_deref() == Ok("1");
    let config = aws_config::load_from_env().await;
    let app = App {
        store: DynamoStore {
            client: aws_sdk_dynamodb::Client::new(&config),
            table,
        },
        allow_iam_caller,
        retry: Retry::LAMBDA,
        page_limit: PAGE_LIMIT,
    };
    let app = &app;

    lambda_runtime::run(service_fn(
        move |event: LambdaEvent<LambdaFunctionUrlRequest>| async move {
            Ok::<LambdaFunctionUrlResponse, Error>(app.handle(event.payload).await)
        },
    ))
    .await
}
