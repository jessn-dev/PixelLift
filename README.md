# Workout

An iOS app, **PixelLift**, that imports a workout program from a spreadsheet (`.xlsx` table layout) and logs sets offline. It is built with SwiftUI on top of a Rust core library, connected through UniFFI. Epic 1b adds an optional AWS backup: Rust Lambdas, DynamoDB and Cognito, deployed with Terraform.

*   Design, Epic 1 (import and offline logging): [docs/designs/epic1_import_and_offline_logging.md](docs/designs/epic1_import_and_offline_logging.md)
*   Design, Epic 1b (AWS backup and restore): [docs/designs/epic1b_aws_backup.md](docs/designs/epic1b_aws_backup.md), decisions in [epic1b_decisions.md](epic1b_decisions.md)
*   Glance, Log, Put Down pass: [docs/designs/glance_log_put_down.md](docs/designs/glance_log_put_down.md)
*   RFC: [docs/designs/workout_program_importer.md](docs/designs/workout_program_importer.md)
*   PixelLift brief (habit layer, RPG layer, name): [docs/designs/pixellift_rpg_concepts.md](docs/designs/pixellift_rpg_concepts.md)
*   CI and TestFlight: [docs/ci.md](docs/ci.md). AWS runbooks: [docs/runbooks/](docs/runbooks/)
*   Changelog (read first when resuming): [CHANGELOG.md](CHANGELOG.md)

> **Privacy:** this repository must stay **private**. `fixtures/` holds the author's (trimmed) program and third-party programs.

## Status (2026-11-27)

*   **Epic 1:** on TestFlight. The M5 release gate (2 weeks of real use) started 2026-11-24T01:36Z and ends about 2026-12-08. Until then, `core/`, `ffi/`, `ios/WorkoutApp/WorkoutApp/Storage/` and the writer files are frozen on `main`: any edit changes the checksum inventory and restarts the clock.
*   **Epic 1b:** the backend is deployed in `us-east-2` (backup, kill-switch and Apple sign-in Lambdas, the table, Cognito). The app side is on the unmerged branch `feat/epic1b-app-backup` until the gate passes.

## Prerequisites

*   macOS on Apple silicon. The simulator build targets only `aarch64-apple-ios-sim`.
*   Xcode 27.2 or newer, with its first-launch components installed (`sudo xcodebuild -runFirstLaunch`).
*   Rust, installed with [rustup](https://rustup.rs). `rust-toolchain.toml` pins Rust 1.100.0 and installs the iOS targets automatically.
*   For the backend only: [`cargo-lambda`](https://www.cargo-lambda.info) (with `zig`), Docker for DynamoDB Local, Terraform 1.17.2 and the AWS CLI. See [backend/README.md](backend/README.md).

## Layout

| Path | What it is |
| :--- | :--- |
| `core/` | Rust crate `workout-core`: the stateless `.xlsx` reader, recognizer, parser, program model and program JSON codec. |
| `ffi/` | Rust crate `workout-ffi`: UniFFI bindings over `workout-core`, plus the `uniffi-bindgen` tool. Uses `uniffi =0.32.2`. |
| `ios/WorkoutApp/` | The SwiftUI app (`Core`, `Domain`, `Storage`, `Features`, `Support`), its unit tests and UI tests. |
| `ios/WorkoutCoreBindings/` | Local Swift package (product `WorkoutCore`) that the app depends on. Its XCFramework and generated Swift file are produced by the script and are not committed. |
| `backend/` | Epic 1b: a separate Rust workspace for the Lambdas, and Terraform in `backend/infra/`. See [backend/README.md](backend/README.md). |
| `contracts/` | Golden JSON shared by the app and the backend (upload and restore). See [contracts/README.md](contracts/README.md). |
| `scripts/` | `build-xcframework.sh` (Rust to XCFramework and Swift bindings), `checksum-inventory.sh` (the M5 checksum inventory), fixture and icon helpers. |
| `fixtures/` | Program spreadsheets for tests. See [fixtures/README.md](fixtures/README.md). |
| `docs/` | Designs, runbooks, review reports, notes and archived drafts. |
| `.github/workflows/` | `ci.yml` (app), `backend.yml` (backend), `release.yml` (TestFlight). See [docs/ci.md](docs/ci.md). |

## Build

```sh
cargo test --workspace            # core and ffi tests
scripts/build-xcframework.sh      # run after any change in core/ or ffi/
```

Then open `ios/WorkoutApp/WorkoutApp.xcodeproj` in Xcode and run the `WorkoutApp` scheme on the iPhone 18 Pro Max simulator (iOS 27.2). The generic simulator destination fails, because the XCFramework has no `x86_64` slice.

Backend commands are in [backend/README.md](backend/README.md).

## Documentation

Rust code is documented with rustdoc, following the conventions in [backend/README.md](backend/README.md#documentation-conventions): code font for identifiers, many cross-references, runnable examples, and `# Errors`, `# Panics` and `# Safety` sections. CI enforces them for `backend/`.

`core/` and `ffi/` get the same treatment **after the M5 gate passes** (about 2026-12-08), because even a comment edit changes their checksums and restarts the gate. The plan is in [CHANGELOG.md](CHANGELOG.md) under 2026-11-27, "Decided".
