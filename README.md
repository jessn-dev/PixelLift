# Workout

    An iOS app (PixelLift) that imports a workout program from a spreadsheet (`.xlsx` table layout) and logs sets offline. It is built with SwiftUI on top of a Rust core library, connected through UniFFI.

*   Design: [docs/designs/epic1_import_and_offline_logging.md](docs/designs/epic1_import_and_offline_logging.md)
*   RFC: [docs/designs/workout_program_importer.md](docs/designs/workout_program_importer.md)
*   PixelLift brief (habit layer, RPG layer, name): [docs/designs/pixellift_rpg_concepts.md](docs/designs/pixellift_rpg_concepts.md)
*   Changelog: [CHANGELOG.md](CHANGELOG.md)

> **Privacy:** this repository must stay **private**. `fixtures/` holds the author's (trimmed) program and third-party programs.

## Prerequisites

*   macOS on Apple silicon. The simulator build targets only `aarch64-apple-ios-sim`.
*   Xcode 27.2 or newer, with its first-launch components installed (`sudo xcodebuild -runFirstLaunch`).
*   Rust, installed with [rustup](https://rustup.rs). `rust-toolchain.toml` pins Rust 1.100.0 and installs the iOS targets automatically.

## Layout

| Path | What it is |
| :--- | :--- |
| `core/` | Rust crate `workout-core`: the parser and program model. M1 contains only `core_version()`. |
| `ffi/` | Rust crate `workout-ffi`: UniFFI bindings, plus the `uniffi-bindgen` tool. Uses `uniffi =0.32.2`. |
| `scripts/build-xcframework.sh` | Builds Rust for iOS, generates the Swift bindings, and packages the XCFramework. |
| `ios/WorkoutCoreBindings/` | Local Swift package (product `WorkoutCore`) that the app depends on. Its XCFramework and generated Swift file are produced by the script and are not committed. |
| `docs/` | Designs, review reports, notes and archived drafts. |

## Build

```sh
cargo test --workspace            # Rust tests
scripts/build-xcframework.sh      # run after any Rust change
```

Then open the app project in Xcode and run it. The app shows the core version, for example "core 0.1.0".


