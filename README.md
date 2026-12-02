# PixelLift

**Import your workout program from a spreadsheet and log every set on your iPhone, offline, in a few taps.**

PixelLift reads the program you already have (an `.xlsx` file), turns it into a day-by-day plan, and walks you through each session one set at a time. Everything is saved on the phone first; an optional family backup copies it to AWS.

> **Private repository.** It must stay private: `fixtures/` holds the author's own program and third-party programs. See [License](#license).

## Overview

<p>
  <img src="docs/images/session.png" width="240" alt="Session screen: the NOW card with weight, reps, reps left and Log set">
  <img src="docs/images/all-sets.png" width="240" alt="All sets: every planned set, with what was logged">
  <img src="docs/images/records.png" width="240" alt="Records for one exercise: best weight and records">
</p>

| Feature | What it does |
| :--- | :--- |
| Spreadsheet import | Reads `.xlsx` programs in two layouts: a table (one row per exercise, with Sets and Reps columns) and one row per day with the exercises in one cell. You review and fix rows before saving. |
| Guided logging | One NOW card: the exercise, the target, weight and reps pre-filled from last time, and Log set. Undo, skip, warm-up and extra sets, and picking any set out of order. |
| Effort | An optional "How many more reps could you have done?" (0, 1, 2, 3, 4+), saved as RPE. |
| Units | kg or lb per set; each set is saved as typed and shown in your unit. |
| Personal records | Best weight and rep records per exercise, computed from your diary. |
| Activities | Cardio, recovery or other activity, logged in minutes. |
| History | Every session, with corrections and voids. Nothing is ever overwritten: the diary is append-only. |
| Backup (optional) | Sign in with Apple, then back up and restore through AWS (Lambda, DynamoDB, Cognito). Off until configured. |

How it's built: SwiftUI app → Swift package `WorkoutCore` → UniFFI → Rust crate `workout-core` (spreadsheet reader, recognizers, prescription grammar, program model). The backup backend is a separate Rust workspace deployed with Terraform.

## Installation

### Prerequisites

| Tool | Version | Notes |
| :--- | :--- | :--- |
| macOS on Apple silicon | | The simulator build targets only `aarch64-apple-ios-sim`. |
| Xcode | 27.2 or newer | Run `sudo xcodebuild -runFirstLaunch` once. |
| Rust | 1.100.0 | Install [rustup](https://rustup.rs); `rust-toolchain.toml` pins the version and adds the iOS targets. |
| Backend only | | [`cargo-lambda`](https://www.cargo-lambda.info) with `zig`, Docker, Terraform 1.17.2, the AWS CLI. See [backend/README.md](backend/README.md). |

### Set up

```sh
git clone https://github.com/jessn-dev/PixelLift.git
cd PixelLift
cargo test --workspace            # builds and tests core/ and ffi/
scripts/build-xcframework.sh      # builds the Rust XCFramework and Swift bindings
open ios/WorkoutApp/WorkoutApp.xcodeproj
```

In Xcode, pick the `WorkoutApp` scheme and the **iPhone 18 Pro Max** simulator (iOS 27.2), then press ⌘R. The generic simulator destination fails: the XCFramework has no `x86_64` slice.

Run `scripts/build-xcframework.sh` again after any change in `core/` or `ffi/`, then Clean Build Folder (⇧⌘K) in Xcode.

## Usage

### In the app

1. **Import:** tap **+** → **Import program** and pick an `.xlsx` file, or open one from Mail, Messages or Files. Fix any row marked Unsure, then save.
2. **Train:** on Home, tap **Start**. Check the weight and reps, optionally tap how many reps you had left, and tap **Log set**.
3. **Out of order:** All sets → tap any pending set. After it's logged, NOW continues with that exercise.
4. **Add:** the **Add** button logs an exercise that isn't in the program, or an activity in minutes.
5. **Review:** the **History** tab → a session → **Records** → an exercise, to see its best weight and records.

### Development commands

```sh
cargo test --workspace                                     # Rust tests (core, ffi)
cargo clippy --workspace --all-targets -- -D warnings      # Rust lints
RUSTDOCFLAGS="-D warnings" cargo doc --workspace --no-deps --open   # Rust API docs
xcodebuild test -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp \
  -destination "platform=iOS Simulator,name=iPhone 18 Pro Max" \
  -only-testing:WorkoutAppTests                            # iOS unit tests
xcodebuild test -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp \
  -destination "platform=iOS Simulator,name=iPhone 18 Pro Max" \
  -only-testing:WorkoutAppUITests \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 240   # UI tests
```

## Configuration

### Launch arguments (Xcode: Product → Scheme → Edit Scheme → Arguments)

| Argument | Effect |
| :--- | :--- |
| `-reset-store` | Starts with an empty diary. |
| `-in-memory-store` | Keeps the diary in memory only; nothing is written to disk. |
| `-skip-sign-in` | Skips the launch sign-in screen. UI tests use it. |
| `-show-sign-in` | Always shows the sign-in screen. |
| `-weightUnit kg` or `-weightUnit lb` | Sets the app's weight unit. |
| `-debug-import <fixture>` | Debug builds only: imports a bundled fixture program at launch, for example `personal_program`. |
| `-enable-diary-check` | Runs the diary integrity check even when tests or `-reset-store` would skip it. |

### Backup

Backup is off until `BackupConfig.current` in [`ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift`](ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift) is set. The backend lives in `us-east-2`; deploy it by hand with the [deploy runbook](docs/runbooks/deploy.md). Terraform variables go in git-ignored `terraform.tfvars` files; copy `terraform.tfvars.example` in each `backend/infra/` folder.

### Release

CI runs on every pull request (Rust on Linux; iOS on GitHub's hosted Mac runners). TestFlight uploads are manual. See [docs/ci.md](docs/ci.md).

## Project layout

| Path | What it is |
| :--- | :--- |
| `core/` | Rust crate `workout-core`: the `.xlsx` reader, recognizers, prescription grammar, program model and JSON codec. |
| `ffi/` | Rust crate `workout-ffi`: UniFFI bindings over `workout-core`. |
| `ios/WorkoutApp/` | The SwiftUI app (`Core`, `Domain`, `Storage`, `Features`, `Backup`, `Support`) and its tests. |
| `ios/WorkoutCoreBindings/` | Local Swift package `WorkoutCore`. Its XCFramework and generated Swift come from the script and aren't committed. |
| `backend/` | The backup Lambdas and Terraform. See [backend/README.md](backend/README.md). |
| `contracts/` | Golden JSON shared by the app and the backend. See [contracts/README.md](contracts/README.md). |
| `scripts/` | XCFramework build, checksum inventory, fixture and icon helpers. |
| `fixtures/` | Program spreadsheets for tests. See [fixtures/README.md](fixtures/README.md). |
| `docs/` | Designs, runbooks, reviews and notes. |

## Documentation

| Topic | Where |
| :--- | :--- |
| What changed, and why | [CHANGELOG.md](CHANGELOG.md) |
| Import and offline logging | [docs/designs/epic1_import_and_offline_logging.md](docs/designs/epic1_import_and_offline_logging.md) |
| Universal import | [docs/designs/universal_import_direction.md](docs/designs/universal_import_direction.md), [phase 1](docs/designs/import_phase1_packed_day_rows.md) |
| The session screen | [docs/designs/glance_log_put_down.md](docs/designs/glance_log_put_down.md) |
| Effort, units and records | [effort_aware_set_suggestions.md](docs/designs/effort_aware_set_suggestions.md), [per_set_weight_unit.md](docs/designs/per_set_weight_unit.md), [personal_records_v0.md](docs/designs/personal_records_v0.md) |
| Backup and restore | [docs/designs/epic1b_aws_backup.md](docs/designs/epic1b_aws_backup.md), [decisions](epic1b_decisions.md), [runbooks](docs/runbooks/) |
| CI and TestFlight | [docs/ci.md](docs/ci.md) |
| Rust doc conventions | [backend/README.md](backend/README.md#documentation-conventions) |

## Contributing

This is a private project. If you've been given access:

* **Report a bug:** open a GitHub issue with steps and a screenshot, or send TestFlight feedback from the app (take a screenshot, then Share Beta Feedback).
* **Change code:** branch from `main`, keep each pull request to one change, and add an entry to [CHANGELOG.md](CHANGELOG.md). CI must pass before merging.
* **Before pushing:** run `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, and the iOS unit tests.

## License

Copyright © 2026 Jesse Ngolab. All rights reserved. No license is granted to copy, change or distribute this code. See [LICENSE](LICENSE).
