# CI and release pipelines

Three GitHub Actions workflows live in `.github/workflows/`.

| Workflow | When it runs | Where | What it does |
| --- | --- | --- | --- |
| `ci.yml` | every push to `main`, every pull request, by hand; skipped when a change touches only `backend/` or `contracts/` | Rust job on GitHub's Linux runners; iOS jobs on the self-hosted Mac | `cargo fmt --check`, `cargo clippy -D warnings`, `cargo test`; builds the Rust xcframework; iOS unit tests; checks the Release build has no `.xlsx` fixtures; UI tests on pushes to `main` and on manual runs of `main` |
| `backend.yml` | pushes to `main` and pull requests that touch `backend/`, `contracts/` or the workflow itself; by hand | GitHub's Linux runners only | `cargo fmt --check`, `cargo clippy -D warnings`, `cargo test` (with a DynamoDB Local service container), `cargo doc` with `RUSTDOCFLAGS=-D warnings` (missing docs and broken links fail), `terraform fmt -check` and `terraform validate` for both stacks. It holds no AWS credentials and never deploys: deploys are manual ([runbooks/deploy.md](runbooks/deploy.md)) |
| `release.yml` | by hand only (Actions › Release to TestFlight › Run workflow) | self-hosted Mac | unit-test gate, Release archive (build number = run number), export and upload to TestFlight, the E6 checksum inventory as an artifact |

The M5 release gate was dropped on 2026-11-29 (author's decision), so an upload no longer starts a 2-week clock. The `inventory.md` artifact is kept as a record of what each build contains; paste it into that build's CHANGELOG entry (E6).

## One-time setup

### 1. The self-hosted Mac runner

The iOS jobs ask for a runner with the labels `self-hosted`, `macOS`, `ARM64`. GitHub adds these labels to a Mac runner automatically.

1. On GitHub: the repository › **Settings** › **Actions** › **Runners** › **New self-hosted runner** › **macOS**, architecture **ARM64**.
2. Run the commands GitHub shows, in a folder outside the repository (for example `~/actions-runner`). Accept the default labels.
3. Install it as a service so it starts at login: `./svc.sh install` then `./svc.sh start` in that folder.
4. The Mac needs the same tools you build with: Xcode 27.2 with the iOS 27.2 simulator runtime and the "iPhone 18 Pro Max" simulator, and `rustup` (the toolchain in `rust-toolchain.toml`, including the iOS targets, installs on first use).

Jobs wait in the queue while the Mac is off or asleep.

### 2. App Store Connect API key (for `release.yml`)

1. App Store Connect › **Users and Access** › **Integrations** › **App Store Connect API** › **Team Keys** › **+**. Name it "CI", role **App Manager** (or Admin), and download `AuthKey_<id>.p8`. Apple lets you download it only once.
2. On GitHub: the repository › **Settings** › **Secrets and variables** › **Actions** › **New repository secret**, three times:
   * `ASC_KEY_ID`: the key ID
   * `ASC_ISSUER_ID`: the issuer ID shown above the keys list
   * `ASC_KEY_P8`: the whole contents of the `.p8` file, including the `BEGIN`/`END` lines
3. Optional: **Settings** › **Environments** › **New environment** `testflight`, with yourself as a required reviewer, so every upload waits for your approval.

### 3. The app record

App Store Connect › **Apps** › **+** › **New App**, bundle ID `io.github.jessn-dev.WorkoutApp`. The store name can be a placeholder until release.

## Notes

* Signing is automatic with team `YV77HKFXAP`. The API key lets `xcodebuild` create the distribution certificate and profile on the runner.
* `ios/ExportOptions.plist` uploads straight to App Store Connect (`destination: upload`) and includes debug symbols.
* The workflows never put secrets or the `notes` input into script text; they pass them as environment variables.
* Test results (`.xcresult`) are kept as artifacts for 7 days when a test job fails; release artifacts (inventory, dSYMs) for 90 days.
