# PixelLift backend

The Epic 1b backup backend: Rust Lambdas and Terraform. Design: [`docs/designs/epic1b_aws_backup.md`](../docs/designs/epic1b_aws_backup.md). Runbooks: [`docs/runbooks/`](../docs/runbooks/).

| Path | What it is |
| :--- | :--- |
| [`crates/backup`](crates/backup/src/lib.rs) | The backup Lambda: upload, head and restore behind an `AWS_IAM` Function URL. |
| [`crates/kill-switch`](crates/kill-switch/src/main.rs) | Sets the backup Lambda's concurrency to 0 when the calls alarm fires. |
| [`crates/auth-triggers`](crates/auth-triggers/src/lib.rs) | Cognito triggers for native Sign in with Apple. |
| [`infra/data`](infra/data/) | Terraform: the table and the Cognito pools (rarely applied). |
| [`infra/code`](infra/code/) | Terraform: the Lambdas, Function URL, alarms and permissions. |
| [`infra/spike`](infra/spike/) | The M6.1 identity spike (destroyed; kept as a record). |

## Working on it

```sh
cargo test --workspace                       # unit tests and doctests
cargo clippy --all-targets -- -D warnings
RUSTDOCFLAGS="-D warnings" cargo doc --no-deps --document-private-items --open
docker run --rm -d -p 8000:8000 --name ddb amazon/dynamodb-local
DYNAMODB_LOCAL_ENDPOINT=http://localhost:8000 cargo test --test dynamodb_local
cargo lambda build --release --arm64 --output-format zip   # zips for Terraform
```

Deploy by hand only: [`docs/runbooks/deploy.md`](../docs/runbooks/deploy.md).

## Documentation conventions

CI fails on missing docs and broken links (`RUSTDOCFLAGS=-D warnings`), and every crate has `#![warn(missing_docs)]` and `#![forbid(unsafe_code)]`.

* **Code font** for every identifier, path, header, JSON key and command: `` `X-Pixellift-Id-Token` ``, `` `seq` ``.
* **Cross-references:** link anything that gives a reader context.
    * Other items: intra-doc links, e.g. `` [`Store::advance_head`] ``.
    * The design: decisions D1-D20 and the design's sections, as GitHub links.
    * AWS and Apple documentation for any service behavior relied on.
    * The Swift counterpart of anything the app also implements.
    * The Terraform file that configures it.
* **Examples:** public functions get an `# Examples` section that runs as a doctest, unless it needs AWS.
* **`# Errors`:** what each error variant means and when it happens.
* **`# Panics`:** for any function that can panic, the exact condition, and the non-panicking alternative if there is one (e.g. `AppleKeys::new` vs `Default`). Where an index or slice can't fail, a comment says why.
* **`# Safety`:** not used: `unsafe` code is forbidden. If that ever changes, every `unsafe fn` documents its caller's obligations under `# Safety`, and every `unsafe` block has a `// SAFETY:` comment.

The root crates `core/` and `ffi/` adopt these conventions after the M5 gate passes (about 2026-12-08). Until then a comment edit there would change the checksum inventory and restart the gate. The plan, including how `ffi` handles UniFFI's generated `extern "C"` code, is in [`CHANGELOG.md`](../CHANGELOG.md) under 2026-11-27.
