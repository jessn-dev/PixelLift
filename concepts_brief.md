# Epic 1b: AWS Backup and Restore

* **Author:** Jesse Ngolab
* **Date:** 2026-11-24

**Reviewer status:** egm-design: completed · egm-codebase-details: completed · egm-zoom-out: completed · egm-comprehension: completed · egm-implementation-readiness: completed · egm-structural: completed · egm-inventive-catalyst: completed

iOS paths below are relative to `ios/WorkoutApp/WorkoutApp/`. Other paths are relative to the repo root. "RFC" means `docs/designs/workout_program_importer.md`. "Epic 1 design" means `docs/designs/epic1_import_and_offline_logging.md`. The synthesizer spot-checked these references against the code: Storage/EventStore.swift:55, :61-66, :221-237; Storage/JSON.swift:41-80, :83-96; Storage/Models.swift:7-8; Storage/Schema.swift:16, :20-23, :39-45; Domain/DiaryFile.swift:25-33, :58-68; Cargo.toml:3; scripts/checksum-inventory.sh:25, :30-33; RFC :301, :315, :322, :325-330, :339, :354-356, :370, :427-428, :446, :469-478, :502-504, :538-569. Statements about AWS behaviour come from the reviewers' memory, not from AWS documentation. They are marked "(verify)" and need checking in the M6 spike.

## Overview

Epic 1b adds a one-way backup of the phone's diary events to AWS and a restore onto a new or reset phone. The main purpose is to learn AWS end to end: IAM, a Rust Lambda, DynamoDB modelling, Cognito sign-in, CloudWatch alarms and cost control, one infrastructure-as-code (IaC) tool, and deploying from GitHub Actions. The users are the author and family members, each with their own Apple ID, on an allowlist. The design is written now. The build starts only after the Epic 1 M5 gate passes, because a change to `Storage/`, `core/`, `ffi/` or a diary-writer file restarts the 2-week clock (docs/designs/glance_log_put_down.md:421).

Since the RFC was written, Epic 1 has shipped Export my data, Restore from file into an empty store, Rebuild projections and the launch diary check. The phone's data is also in iCloud device backup (Storage/Schema.swift:20). So 1b does not fill a data-safety gap. It should be judged by what it teaches, and it must never put the local diary at risk.

All seven lenses agree that most of the decided architecture holds. They also agree on one main point: five things must be fixed before the first family member uploads, because each one sets the format of data stored in DynamoDB. Changing any of them later means migrating real data. The five are:

1. **The wire envelope.** The RFC envelope cannot rebuild a diary.
2. **The ordering field.** The sort key is a UUIDv7, and its order is not diary order.
3. **The identity source and sign-in path.** These decide the partition key permanently.
4. **A rule for which phone may write.** Without it, two diaries end up in one partition and restore fails.
5. **The upload contract.** It decides whether the cursor can skip events or get stuck.

Several RFC risks go away when the problem is stated differently. The concurrency-quota blocker and the deploy-drift guard are two of them (Analysis C4, A6).

## Analysis

### A. Findings that change the decided design

These findings adjust author decisions recorded in the RFC. Each one is backed by code or by more than one lens.

**A1. The RFC envelope cannot drive a restore (Blocker; codebase-details, structural, implementation-readiness, design, zoom-out, inventive-catalyst, comprehension).**
- The RFC envelope holds user ID, event ID, `schema_version`, event type and an opaque payload (RFC:355).
- `EventStore.restore` also needs `seq`, `created_at_utc` and `tz_offset_minutes` (Storage/EventStore.swift:226-228). Without `seq`, the events cannot even be put in order.
- The `DiaryFile.Event` shape already holds every needed field (Domain/DiaryFile.swift:25-33). Its header comment says it is "the same event shape epic 1b will upload" (:19-20).
- Proposal from all lenses: make the wire event exactly `DiaryFile.Event`, plus its own format version. Cloud restore then works like this:
  1. Download all pages.
  2. Build a `DiaryFile` from them.
  3. Run the existing `validate()` and `EventStore.restore(from:)`.

  This needs no new replay code.
- The body must not carry a user ID that the server trusts. The partition key comes only from the authenticated caller (design B1, structural M2, comprehension). Two options: drop the field, or reject the request when the field differs from the authenticated identity.

**A2. Uploading only "logged-set events and program versions" would break restore (Blocker; codebase-details).**
- G6 and the backup flow name only those two event kinds (RFC:427, :538).
- Projections, the rotation and sessions are rebuilt from all 14 event types (Storage/Events.swift:151-155), plus unknown events.
- Epic 1 already rejected sets-only storage (Epic 1 design :696-703).
- Fix: upload every `EventRecord`, including unknown events, `SetVoided` and skips.

**A3. The sort key is a UUIDv7, not a ULID, and its order is not diary order (Blocker; all lenses).**
- The RFC says "sort key = event ULID" (RFC:354, :569). The code creates `UUIDv7`: a 48-bit millisecond timestamp, then random bits, with no counter (Storage/JSON.swift:83-96).
- `append` stamps every event in a batch with the same `now` (Storage/EventStore.swift:55). That batch includes the `VersionActivated(mode: scheduled)` it inserts automatically (:61-66).
- So inside one millisecond, sort-key order is random. Replaying a restore in sort-key order could build the wrong rotation. `DiaryFile.validate` would also reject the file, because `seq` must rise strictly (Domain/DiaryFile.swift:65).
- Fix:
  - Call the field "event ID (UUIDv7, made on the phone)" everywhere. Do not convert it to a ULID.
  - Keep sort key = event ID.
  - Store `seq` as a number attribute. Restore downloads every page and sorts by `seq` before validating.
  - Do not add a secondary index (GSI), because GSIs share the free capacity.
- Case: Swift writes UUIDs in upper case. The Rust `uuid` crate prints lower case. The Lambda must store one canonical lower-case form, or a retry through a different code path creates a duplicate and fails the drill (codebase-details 4, implementation-readiness M2).

**A4. "One writer, so conflicts can't happen" (RFC:370) does not hold on real devices (Blocker; codebase-details, structural, implementation-readiness, design, zoom-out, comprehension).**

Four paths lead to two diaries in one partition:
- **iCloud device restore.** The store is in Application Support, which iCloud backs up (Storage/Schema.swift:20-23). The old phone and the new phone then both append from the same `lastSeq`.
- **Logging before restoring.** A family member logs on a new phone before signing in. That phone's `seq` starts again at 1.
- **An old phone still in use.** The old phone keeps uploading after a restore onto a new phone.
- **Switching Apple IDs on a shared phone.** Person A signs out and person B signs in. A's diary is then uploaded under B's identity. That is a privacy leak inside the family (comprehension B3).

What follows:
- The keys never collide, because the event IDs differ. So nothing fails at upload time.
- The next restore fails with `seqNotRising`, or tries to merge two histories.
- 1b has no delete path, so the bad data stays in the table.
- Nothing enforces the RFC decision "one device per user" (RFC:494).

The options are under decision D7.

**A5. Identity source and sign-in path are one coupled decision, and they become permanent at the first write (Blocker; design, inventive-catalyst, implementation-readiness, codebase-details, structural, zoom-out).**
- **Why it is permanent.** The partition key is the Cognito identity ID. That ID depends on the identity pool and on the login provider. Switching from the user-pool path to direct Apple federation later, or back, gives everyone new IDs and orphans their backups. `Retain` does not prevent this.
- **Direct Apple federation cannot refresh silently** (verify the exact token lifetime):
  - Identity-pool credentials last 1 hour.
  - Each `GetCredentialsForIdentity` call needs a valid Apple identity token, and that token is short-lived.
  - Refreshing an Apple token needs a client secret signed with the team's `.p8` key. That key cannot ship on the phone.
  - So the user would see the Apple sheet on most backup sessions, not only "after long offline periods" as RFC:469 says.
  - The header fallback (RFC:322, :478) also disappears, because without a user pool there is no user-pool ID token to send.
- **Revocation does not decide between the two options.** Under either option, the app can get a fresh native authorization code at account-deletion time. A small Lambda holding the Apple key can then exchange the code and call Apple's revoke endpoint (design M1, inventive-catalyst 1). Neither option blocks the later App Store account-deletion rule.
- **Spike pass/fail rule** (design B1), to be written down before M6:
  - Pass: the Function URL event's `requestContext.authorizer.iam.cognitoIdentity` contains an identity ID, and its pool ID equals the project's pool. Partition key = that value.
  - Fail: use the fallback for the chosen sign-in path (D2).
- **A path that does not work:** making the role session name equal to the identity ID. Identity IDs contain a colon, and session names do not allow colons (verify).

**A6. A quota of 10 makes "reserved concurrency 1" impossible (Blocker against the decided guardrail; all lenses).**
- On an account with a total concurrency quota of 10, Lambda keeps a minimum unreserved pool. So any positive reservation is refused. Reserving 0, which is what the kill switch does, is still allowed (verify; RFC:325-330).
- The decided guardrail (RFC:502, :554) and the re-enable step "set concurrency back to 1" (RFC:553) then cannot run. A template that declares a reservation of 1 fails to deploy.
- The lenses disagree on the fix. See D4.

**A7. The upload contract must stop the cursor from skipping events or getting stuck (Blocker; implementation-readiness, comprehension, structural, design).**
- **Partial writes.** `BatchWriteItem` can succeed for some items and not others (`UnprocessedItems`). The cursor moves only to the highest `seq` up to which every event is stored, and never past a gap.
- **Unknown events.** The Lambda must never reject an event for its `type` or for a newer `schema_version`. A5 keeps unknown events (Epic 1 design :1026-1036, Storage/Events.swift:146, :203-206). A Lambda that rejects them would stop backup for newer app builds until the backend is redeployed.
- **Events that can never be stored.** An item over 400 KB is the likely case. It would block the cursor for good. A rule is needed (D10).
- **Request limits.** Pin the maximum events and bytes per request, the Lambda timeout and the retry budget. Proposed contract (design M6): return 200 only when every item is stored, otherwise 5xx. The client then resends the whole request, which is safe because writes are idempotent.

### B. Inventive contradictions and resolutions

**C1. Learning many services vs. a $0 bill with few moving parts.**
- Resolution: split the system into two planes (inventive-catalyst 10).
  - **Data plane:** Cognito, IAM and provisioned DynamoDB. IAM rejections and throttled provisioned capacity are not billed (verify), so this plane cannot run up a bill.
  - **Learning plane:** the Lambda, alarms, kill switch, SNS and Budgets. Losing any of it never costs data.
- The Lambda stays, as the author decided. It sits off the correctness path.

**C2. Strong per-user isolation vs. a Lambda that may not know the caller.**
- Baseline: the partition key comes only from the auth context (A1, A5).
- Inventive options (inventive-catalyst 2). Both only clear the spike blocker if the spike fails:
  - **Signed-request relay.** The phone signs the inner DynamoDB request with identity-pool credentials limited by `dynamodb:LeadingKeys = ${cognito-identity.amazonaws.com:sub}`. It also signs the outer Function URL call. The Lambda checks the envelope, then forwards the inner request unchanged, and holds no table permissions. The kill switch and the 429 drill stay the same.
  - **Streams inversion.** The phone writes directly, and a Rust Lambda on DynamoDB Streams validates after the write. This re-opens the author's write-path decision (RFC:471, :502), so it is recorded only.

**C3. A strict allowlist vs. sign-in without a user pool.**
- Group role mapping exists only with a user pool (RFC:315). With direct Apple federation there are no groups.
- **Rules-based mapping (inventive-catalyst 3, zoom-out M5, codebase-details 13):** identity-pool role mapping on the Apple `sub` claim, one rule per person, with `AmbiguousRoleResolution = Deny`.
- **Self-service step:** the app shows a short code to an Apple ID that is refused. The author adds it to the IaC list and deploys from Actions. The allowlist then becomes reviewed code instead of console state, and adding a person exercises the Actions deploy.
- **The default-role hole (design M2):** under group mapping, a user outside the group falls back to the default authenticated role. Remove that role, or make it a no-permission role, and set Deny on ambiguity.

**C4. The kill switch must stop spend vs. a deploy must not turn the function back on.**
- Three resolutions were proposed. The right one depends on the IaC tool (D5):
  - **(a) Leave concurrency out of the IaC** (zoom-out M4, inventive-catalyst 5). Only the kill switch and the re-enable runbook touch it. CloudFormation-based tools then leave it alone on update (verify). Terraform and OpenTofu would put back their default of -1 unless `ignore_changes` is set. This also removes the SSM "killed" check from the RFC (:339, :552).
  - **(b) One source of truth in SSM** (structural M9, implementation-readiness M8). The template reads concurrency from the SSM parameter. A post-deploy check fails if the function is marked killed but concurrency is not 0.
  - **(c) Remove the deploy role's concurrency permissions** (design M3). The OIDC role has no `PutFunctionConcurrency` or `DeleteFunctionConcurrency`. Re-enabling is a separate `workflow_dispatch` with an approval step.
- **Hazard under every option:** replacing the function, for example through a rename or a logical-ID change, creates a new function with no throttle.

**C5. "Restore only into an empty store" vs. a phone that has already logged.**

`EventStore.restore` refuses a store that has events (Storage/EventStore.swift:222), and there is no in-app wipe (Storage/Schema.swift:47-53 is for UI tests only). The proposed resolutions:
- **Do it first:** offer "Restore from backup" on the first-launch empty state, before Import (comprehension B1a, implementation-readiness M4).
- **Fast-forward restore** (comprehension B1b): allowed only when the local diary is an exact prefix of the server diary, with the same `id` at each `seq`. The phone then appends the rest. This covers the iCloud-device-restore case with no merge logic.
- **Blue-green store** (inventive-catalyst 7):
  1. Build a merged `DiaryFile`: server events, then local events renumbered from the server's highest `seq` + 1.
  2. Restore it into a new empty store at a second URL and run DiaryCheck.
  3. Switch the app to the new store.

  Both rules still hold: restore only into an empty store, and no delete path. The cost is a parameter on `StoreFactory.storeURL` (Storage/Schema.swift:21), which is a `Storage/` change.
- **Merge by renumbering in place:** recommended against by codebase-details, structural and comprehension. It changes events that were already uploaded and mixes two rotation histories.

**C6. "Push-only" vs. restore.**
- Comprehension suggests rewording: "one-way backup; the phone is the only writer; data comes back only on an explicit restore."
- Resolution (inventive-catalyst 8, zoom-out N1, design N3): the existing export file is the unit of backup. The backup and the export share one format, and restore is one code path.
- Read path options (D20):
  - an in-app paged GET through the Lambda;
  - an author-run CLI query that produces a `DiaryFile`, which the app imports through the existing Restore from file.

**C7. The client needs an upload cursor vs. the proven store must not change.**
- The Epic 1 design plans `Meta.lastUploadedSeq` through a migration stage (Epic 1 design :1625). That would be the store's first real migration; `stages` is empty today (Storage/Schema.swift:16).
- Reasons to avoid it:
  - `backupBeforeMigration` copies only `Workout.store`, not the `-wal` and `-shm` files. It also keeps a single copy that every launch overwrites (Storage/Schema.swift:39-45). Recently committed events could be missing from the backup copy.
  - An Epic 1 build cannot open a store after SchemaV2. That ends the rollback check the project relies on (CHANGELOG.md:134-136).
- Resolution: the cursor is safe to lose. Writes are idempotent, so a lost cursor causes one full re-upload and no data harm (inventive-catalyst 9, zoom-out M6). Keep it outside SwiftData, in a backup-owned state file or UserDefaults. A second option: the server keeps the high-water mark in a head item (codebase-details 7b).

**C8. Silent background backup vs. the native Apple sheet.**
- If backup runs only when the user taps "Back up now" (zoom-out M5), or right after "Finish session" while the user is holding the phone (inventive-catalyst 1A), direct Apple federation costs one Face ID tap per backup.
- Silent backup needs a user pool with refresh tokens.

**Ideal Final Result.**
- The phone pushes the same `DiaryFile.Event` records it already exports.
- IAM guarantees that each person can touch only their own partition.
- Provisioned capacity sets a physical limit on cost.
- The Lambda is a learning and validation component. Killing it or losing it never risks data or money.
- Restore means "get a `DiaryFile`, then run the existing restore."
- 1b ships with no SwiftData schema change. The app keeps working if the backend is deleted (RFC:378).

### C. Suggested patterns

- **One wire contract.** Export, upload and restore share one shape. Golden JSON fixtures, synthetic or scrubbed, live in a `contracts/` or `fixtures/` folder and are read by both the Swift tests and the Rust tests. This answers RFC Q2 (RFC:576). Codebase-details 10, structural M5, zoom-out M6 and implementation-readiness M1 all propose it.
- **A high-water mark by `seq` over the confirmed prefix.** The cursor moves only over the stretch of events the server has confirmed with no gaps.
- **Idempotent keys.** The event ID is the only identity that crosses systems. `seq` is used only for ordering.
- **A diary identity.** Two candidates:
  - `diary_id` = the `id` of the `seq`-1 event. It already exists in every store and survives export and restore (structural B2a).
  - A random ID kept in the sync state file (implementation-readiness B2a).
- **A writer epoch or head handshake.** Before its first upload, a phone proves that its event at `seq` N has the same ID as the server's. Otherwise the server returns 409 and the app shows "another phone owns this backup" (codebase-details 3a, implementation-readiness B2b).
- **Derive state rather than store it** (structural M8):
  - Pending = events with `seq` above the cursor.
  - The daily ceiling = a rolling 24-hour log of calls.
  - Paused = the last 429 plus backoff.
  - Credentials are never stored.

  One `BackupStatus` enum sits behind a pure, unit-tested reducer.
- **A read-only sync reader outside `Storage/`.** It fetches `EventRecord` rows with `seq > cursor` through `store.context`, the same way DiaryCheck does (Storage/DiaryCheck.swift:54-70). `store.revision` is the trigger for new events (Storage/EventStore.swift:29, :75).
- **Split IaC stacks** (structural M13). A stateful stack (pools, table, SSM) is retained and rarely deployed. A stateless stack (Lambdas, URL, alarms, SNS, budget) can be destroyed freely. All `Retain` resources get explicit physical names (implementation-readiness M7).

### D. Secondary trade-offs and risks (Major unless marked)

**Load, size and cost**
- **The first backfill can trip the kill switch** (zoom-out M3, design M6, implementation-readiness M3, comprehension M5).
  - A year is about 5,000 events (glance_log_put_down.md:435). At 25 events per call, that is 200 calls, equal to the daily ceiling (RFC:540).
  - Five members doing their first backup in the same hour make about 500 calls, which trips the 300-500 per hour alarm (RFC:549).
  - The 25-item limit belongs to `BatchWriteItem`, not to HTTP requests. Fix: send about 500 events or 1 MB per call, under the 6 MB Function URL limit (verify), and let the Lambda split the request into batches of 25. Steady state is then under 10 calls per device per day.
- **Item size.** `ProgramVersionSaved` carries `programJson` and `parseReportJson` (Storage/Events.swift:32-41).
  - Each KB written costs 1 WCU against about 5-25 provisioned. DynamoDB caps an item at 400 KB.
  - Measure the largest real event from a TestFlight export before choosing a cap. Keep the export out of git.
  - Cap options: gzip into a binary attribute, or skip the event and report it.
- **Free-tier traps that break a gross $0.00** (design M7, zoom-out M7, implementation-readiness M7):
  - DynamoDB auto scaling creates about 4 alarms per table, against 10 free alarms.
  - Secrets Manager costs $0.40 per secret per month. A KMS customer-managed key costs $1 per month.
  - SAM and CDK create S3 artifact buckets, and S3 is a non-goal (RFC:446). Terraform and OpenTofu need a remote state backend.
  - Log groups keep logs forever by default. Cognito Plus features cost extra.
  - Mitigations: fixed provisioned capacity with no auto scaling and no GSI; SSM SecureString for any secret; 7-14 day log retention; a cost table per service in the 1b design.
- **The worst case depends on concurrency** (design B2, at 20 ms per call; verify):
  - Concurrency 1 for about 2 hours ≈ 360k calls, $0.
  - Concurrency 10 ≈ 3.6M calls, about $0.52.
  - A raised quota with no reservation ≈ $36 per hour.

  Raising the quota without a reservation is the dangerous move. A 5-minute alarm period instead of 1 hour shortens an incident to about 10 minutes (design M3).

**Data fidelity and restore safety**
- **"Kept byte for byte" holds in storage but not on the export path.**
  - Export decodes payloads into `JSONValue`, where numbers become `Double`, and re-encodes them with sorted keys (Storage/JSON.swift:41-80).
  - The test named `unknownEventsAreAcceptedAndKeptByteForByte` compares parsed values, not bytes (WorkoutAppTests/DiaryFileTests.swift:36-46). A5 claims bytes (Epic 1 design :1030).
  - Payloads written today are already canonical, so the practical risk is low.
  - Options are under D6.
- **Restore can write partway.**
  - `restore` saves the events first (Storage/EventStore.swift:231) and then runs `rebuild()` (:236). `rebuild()`'s rollback cannot undo that save.
  - A known-type payload that fails to decode leaves a store with events but no projections. That store is then non-empty, so restore stays blocked (codebase-details 9).
  - Mitigation outside `Storage/`: dry-run `DiaryEvent.decode` on every downloaded event before calling `restore`, then run `DiaryCheck`.
- **Restore must be checkable.** The server returns a count, the highest `seq`, and a SHA-256 over the `seq|id` lines. The client compares them and runs DiaryCheck (codebase-details E3).
- **Precise test definitions:**
  - "Same history" = the two exports are equal after removing the `exportedAt`, `appVersion` and `coreVersion` fields. Dates compare at millisecond precision (Storage/JSON.swift:9). DiaryCheck must report Match.
  - "No duplicates" = the server's item count for the partition equals the local event count, and each `seq` appears exactly once (implementation-readiness N1).
- **Cursor after restore** (comprehension M5, structural M7, design M9):
  - After a cloud restore, set the cursor to the restored highest `seq`.
  - After a restore from file while signed in, the cursor stays at 0, so those events upload.

**M5 clock and repo layout**
- **A shared Cargo workspace gets around the clock rule** (structural M5, codebase-details 11, implementation-readiness M6).
  - Adding Lambda crates to the root workspace (Cargo.toml:3) changes the shared `Cargo.lock`. That can move the `serde` or `serde_json` versions that `core` compiles against, without any hashed file changing.
  - The inventory hashes only `*.swift` files and the `.rs` files in `core/` and `ffi/` (scripts/checksum-inventory.sh:30-33).
  - Its writer list comes from `grep 'store.append('` (:25). That misses writers that call `store.restore` or `store.rebuild`. For example, SettingsView.swift writes but is missing from the build 5 list (CHANGELOG.md:23-30).
  - Fix:
    - Put the backend in a separate `backend/` workspace with its own lockfile and `rust-toolchain.toml`.
    - Add `Cargo.lock`, `Cargo.toml` and `rust-toolchain.toml` to the inventory.
    - Grep for `store.restore(` and `store.rebuild(` as well.
- **A shared envelope crate has no home outside the clock.** The diary events are Swift types. The FFI exposes only parser calls. So the "envelope crate shared with the app" (RFC:241, :355, :428) would need edits in `core/` or `ffi/`. Golden fixtures replace it. `encode_events` over FFI is recommended against for the same reason.
- **Where the signer lives** (D12). Rust `aws-sigv4` through UniFFI touches `ffi/`. A Swift CryptoKit signer of about 150 lines, tested against AWS's SigV4 test vectors, lives entirely in a new `Backup/` folder. Cognito `GetId` and `GetCredentialsForIdentity` are unsigned JSON POSTs (verify).
- **Files 1b will touch** (codebase-details C, implementation-readiness M6):
  - New folders: `Backup/` (client, credentials, scheduler, state, restore assembly), `Features/Backup/`, `backend/` and an IaC folder.
  - The sync trigger goes in `WorkoutAppApp.swift`, which is not protected.
  - A Settings entry edits SettingsView.swift, which is a confirmed writer file.
  - Any raw-bytes restore entry edits `EventStore.swift`.
  - The 1b plan should list its exact file set as one reviewed change.

**CI/CD and deploy**
- Add a separate `backend.yml` with paths `backend/**`, the IaC folder and `contracts/**`. Run it on GitHub-hosted Linux, preferably `ubuntu-24.04-arm` for a native arm64 build. Check that private repos can use that runner and how it counts against free minutes.
- Do not run AWS deploys on the self-hosted Mac. It holds the App Store Connect key flow and sleeps (docs/ci.md:23; .github/workflows/release.yml:46-47).
- Add `paths-ignore` for backend paths to `ci.yml`. It has no paths filter today (.github/workflows/ci.yml:6-15), so every backend commit would queue the Mac jobs.
- **OIDC trust:**
  - Use `StringEquals` on `aud` and on `sub = repo:jessn-dev/PixelLift:environment:<aws env>`, with a required reviewer.
  - Use no wildcards, and give no `pull_request` workflow `id-token: write`.
  - An environment changes the `sub` format, so a condition based on the branch ref silently never matches (implementation-readiness M10).
- The deploy job uses `cancel-in-progress: false`. Do not copy ci.yml:17-19, which cancels runs in progress and could cut a stack update off halfway.
- Cross-compiling with zig can fail on `aws-lc-rs` (verify). A native arm64 runner avoids this.

**Kill switch operations**
- The alarm action can invoke the kill-switch Lambda directly (verify). Keep SNS only for the email (RFC:343).
- **Re-arming the alarm:** if re-enable skips `SetAlarmState OK`, the alarm stays in ALARM and never fires again. The re-enable script must fail if the alarm is not OK afterwards.
- **The drill:** it lowers the threshold to 10, so it must put the threshold back. It runs on the live function and pauses everyone, so tell the family or use a separate stage. A second stage doubles the alarm count and competes for the quota (implementation-readiness N2).
- **Runbooks:** script the drill, re-enable and status as `workflow_dispatch` jobs. Put the operating steps in `docs/runbooks/`, not in the design (structural M9, M10; comprehension M7; codebase-details E5).
- Add alarms on `Throttles` and `Url4xxCount` (RFC:340). Also alarm on log `IncomingBytes`, because log ingestion is a cost path the kill switch does not cover. Stay at 10 alarms or fewer, with no composite alarms.

**User experience (comprehension)**
- **Fixed status list.** Each state has one meaning and one user action: Backed up (time), Waiting for network (N entries), Paused by the app owner, Sign in again, Not on the family list (code), Daily limit reached, Backup problem (code).
  - Reserve "paused" for the kill switch.
  - Define "lasting 429" so the drill is testable. Example: 429 on every attempt for at least 2 hours across at least 3 tries.
  - Count "entries", not "events" or "sets".
- **Never during logging.** Never show a sign-in sheet the user did not ask for, and never during a session. The session screen never shows backup state.
- **Export stays available** in every backup state.
- **Inviting a person** means keeping three lists in step: the TestFlight "Family" group, the Cognito allowlist, and the alarm email list. Use one checklist or script.
  - Never key the allowlist on email. Hide My Email produces relay addresses the author cannot recognise.
  - The Epic 1 design mentions one external tester (Epic 1 design :490), while the concept says "internal Family group". Settle which.
- **Sign-out** stops backup and keeps all local data. "Delete my backup" is later account-deletion work.
- **Naming.** Use "Restore from file" and "Restore from backup", with the same `RESTORE` confirmation (Epic 1 design :467-472). Show a summary before confirming.

**Observability (codebase-details E)**
- **Correlation IDs.** The client sends a batch ID plus the first and last `seq`. The Lambda logs one JSON line per call: request ID, batch ID, a hash of the identity ID, the item count, the unprocessed count and the outcome.
- **Logging level.** WARN-only logging (RFC:342) hides successful calls. Keep one INFO summary line per call.
- **Client logging.** Add a `Log.backup` category; the `sync` category listed at RFC:300 does not exist (Support/Log.swift:5-17).

**Later App Store work (structural M12)**
- **Versioned API.** Use `/v1/...` paths from the start, so a later `DELETE /v1/account` is an addition, not a change.
- **Apple authorization code.** Keep the path to the native Apple authorization code open. Store any future `.p8` key in an SSM SecureString, because Secrets Manager is a non-goal (RFC:446).
- **Identity drift.** Switching sign-in paths later changes every partition key. Record this as a known migration cost.
- **Per-identity limits.** Open sign-up would let one user's abuse pause everyone. Keep a per-identity limit point in the Lambda, even though 1b does not enforce it.

**Documentation (Nit unless noted)**
- **Major (structural M10).** Write `docs/designs/epic1b_aws_backup.md` with a header that links the RFC and lists which RFC points it supersedes. Follow the Epic 1 design's pattern (Epic 1 design :7-16, :1024). Do not edit the RFC.
- **Doc drift to fix:**
  - CHANGELOG.md:7 and glance_log_put_down.md:427 say there is no git yet. The repo exists, and `git diff` could now prove the clock rule.
  - docs/ci.md:20 says to install the runner as a service. CHANGELOG.md:16 says it moved to the foreground.
  - docs/ci.md:27 says the App Manager role is enough. The release flow needs Admin.
  - Epic 1 design :413 calls `EventStore` an actor. It is a main-actor `@Observable` class.
  - Epic 1 design :466 uses camelCase field names. The wire format is snake_case.
  - Epic 1 design :468 says every `schemaVersion` must be known. A5 and DiaryFile.swift:57 accept newer versions.

## Goals vs. Non-Goals

**Goals**
- **G1.** Exercise every listed AWS skill end to end: IAM, a Rust Lambda (`provided.al2023` arm64), DynamoDB modelling, Cognito sign-in, CloudWatch alarms and cost control, one IaC tool, and deploying from GitHub Actions through OIDC.
- **G2.** One-way backup of every diary event, including unknown events, `SetVoided` and skips. Uploads are batched, retried and idempotent.
- **G3.** Restore onto a fresh phone. Pass when the exports match (after removing the `exportedAt`, `appVersion` and `coreVersion` fields) and DiaryCheck reports Match.
- **G4.** The AWS bill is $0.00, under a definition the author chooses (D15).
- **G5.** The kill-switch drill passes as written. It needs a testable meaning of "backup paused", and re-enable wording that works at a quota of 10.
- **G6.** Access only for the family allowlist. A refused sign-in never reaches the Lambda and never counts toward the alarm.
- **G7.** The 1b sign-in design does not block the later App Store account-deletion and Apple-token-revocation work.
- **G8 (proposed by several lenses).** 1b ships with no SwiftData schema migration, and no 1b code touches a protected path before the M5 gate passes.

**Non-Goals**
- **Out of scope:**
  - Merging two diaries, multi-device sync, and real-time or two-way sync.
  - Account deletion, Apple token revocation and open sign-up. These are later App Store work, but their paths stay open.
  - Server-side parsing of domain types. The Lambda checks only the envelope's structure.
  - Sharing Rust types between the Lambda and `core/` or `ffi/`.
- **Services not used:** API Gateway, S3 as backup storage, Secrets Manager, KMS customer-managed keys, VPC, a custom domain, SES and email/password sign-in. Whether S3 is allowed for IaC artifacts or state is open (D13).
- **Not a reason for 1b:** filling a data-safety gap. Export, Restore from file and iCloud device backup already cover that.

## Alternatives Weighed

**Rejected by the author (recorded in the RFC; not re-opened)**
- **Swift only with CloudKit.** Rejected by author: it defeats the goals of learning Rust and AWS (RFC:451).
- **AWS backup inside Epic 1.** Rejected by author: moved to Epic 1b (RFC:458).
- **Full two-way sync.** Rejected: one user on one phone has no conflicts (RFC:457). A4 shows the one-writer assumption needs a guard, but not two-way sync.
- **The phone writes to DynamoDB directly.** Rejected by author: keep the Lambda with the full guardrail, for the Lambda learning goal. Kept as a fallback (RFC:471-476). Inventive-catalyst's relay and Streams variants (C2) are recorded only.
- **Padded single Lambda.** Rejected by author in favour of the full guardrail (RFC:477).
- **Function URL with auth `NONE`, checking the token inside the Lambda.** Rejected: every forged request still runs and bills the function (RFC:467). The same reason rules out developer-authenticated identities through a token-vending endpoint (design M1c).
- **Sign in with no Cognito, checking Apple's token in the Lambda.** Rejected: it needs auth `NONE` (RFC:470).
- **API Gateway.** Rejected: free for 12 months only (RFC:465).
- **On-demand DynamoDB.** Rejected: the always-free capacity applies to provisioned mode only (RFC:466).
- **AWS Free plan.** Rejected: the account closes after 6 months (RFC:464).
- **Budgets alone as the cost cap.** Rejected: billing data lags, and Budgets does not stop charges (RFC:468).

**Recommended against by the lenses in this brainstorm (the author has not decided)**
- **Uploading the export file to S3 as one object per snapshot** (zoom-out N1). It is the simplest option, but it drops the DynamoDB skill, S3 is not always-free, and S3 is a non-goal. Recommended instead: DynamoDB event items in the `DiaryFile.Event` shape.
- **Converting event IDs to ULIDs.** It would create a second identity for each event and change the wire format (A3).
- **Sort key = `seq`.** With plain overwrites, a second phone's `seq` 1 would overwrite the first phone's history (zoom-out M1b, inventive-catalyst 6, implementation-readiness B1b). Codebase-details 3c keeps it as an option only with conditional `PutItem`, which drops `BatchWriteItem`.
- **Merging restore by renumbering `seq` in place.** It changes events already uploaded, needs `EventRecord` updates, and mixes two rotations (C5).
- **`encode_events` over FFI, or a shared envelope crate in `core/` or `ffi/`.** It puts the wire format inside clock-protected code (D-section, M5 clock).
- **Lambda crates in the root Cargo workspace.** The shared lockfile can change the shipped binary without changing a hashed file.
- **Rust `aws-sigv4` exported through `ffi/`.** It puts AWS concerns into the shipped xcframework and touches a protected path. A separate signer crate in its own xcframework is still an option (D12).
- **A Lambda-side allowlist table as the only gate.** Calls from people not on the allowlist would still run and bill the function, and could trip the kill switch (design M2).
- **Allowlisting by email, or a pre-sign-up trigger keyed on email.** Hide My Email relay addresses defeat it (comprehension B2b).
- **AWS deploys from the self-hosted Mac.** Deploy rights would sit on the release machine, and jobs queue while the Mac sleeps.
- **DynamoDB auto scaling, composite alarms and anomaly-detection alarms.** Each breaks the 10-free-alarm budget.
- **Raising the account concurrency quota without also setting a reservation.** It raises the worst case to about $36 per hour (design B2).
- **Re-enabling backup automatically after a single 429.** A single 429 can be ordinary throttling when two family members sync at once (comprehension M1).
- **The Lambda-alias rollback drill (RFC:570).** Zoom-out calls it extra ceremony at this scale and proposes re-running the deploy at the previous commit. Implementation-readiness keeps it in M7. Open.

## Key Decisions & Staging for Next Steps

### Open decisions

D1-D3 are one coupled decision. Implementation-readiness and structural ask that they be recorded together.

> **Resolved by author (2026-11-24): D1-D3 = (c), spike first.** The design keeps both sign-in packages open: (A) user pool + identity pool with silent backup and the ID-token header fallback, and (B) identity pool federating Apple directly with the native sheet and one Face ID tap per backup. The first M6 task is the spike (sign one request from the simulator and log the raw Function URL event). Pass rule as in A5. Then: if the identity ID arrives, the author picks A or B on silent backup versus the native sheet; if it does not, A (header fallback). The allowlist follows the package: an `invited` group for A, identity-pool rules on the Apple `sub` in IaC for B. The partition key is fixed at the first write either way.

**D1. Sign-in path.**
- (a) **User pool plus identity pool, as in the RFC.**
  - Silent refresh works (refresh tokens can be set far beyond 30 days; verify), and the ID-token header fallback works.
  - Costs: a web sheet, plus a Services ID, key and domain.
  - `identity_provider=SignInWithApple` skips Cognito's own page.
  - Design recommends this option.
- (b) **Identity pool federating Apple directly, with a manual "Back up now" or a backup right after "Finish session".**
  - The native sheet and fewer parts.
  - Costs: one Face ID tap per backup, and no ID-token fallback.
  - Zoom-out recommends this option.
- (c) **Decide after the spike** using inventive-catalyst's table:
  - If the spike passes, (b) works.
  - If it fails and silent backup is wanted, (a).
  - If it fails and the native sheet is wanted, use the relay in C2.

Codebase-details, implementation-readiness and structural lay out the trade-offs without picking.

**D2. Partition-key source and spike fallback.**
- (a) Identity ID from the request context. Needs the spike to pass.
- (b) A user-pool ID token in a header, checked against the pool's JWKS with `aud` and `iss` pinned. Partition key = the user-pool `sub`. This option needs a user pool.
- (c) The phone calls `GetOpenIdToken` and sends the Cognito-signed JWT, whose `sub` is the identity ID (zoom-out; verify).
- (d) The signed-request relay with `LeadingKeys` (inventive-catalyst).

Under every option, the body's user ID is dropped or must match the authenticated identity.

**D3. Allowlist mechanism.**
- (a) Group role mapping, with no default role and Deny on ambiguity. Needs a user pool.
- (b) A pre-sign-up trigger that reads an SSM list of Apple `sub` values, plus the allowed identity IDs listed in the role trust policy. Design recommends this pair as defence in depth.
- (c) Identity-pool rules on the Apple `sub`, kept in IaC, plus an in-app refusal code that the author adds and deploys. Zoom-out, inventive-catalyst and comprehension recommend this.

**D4. Concurrency at a quota of 10.**
- (a) Leave the function unreserved. The kill switch sets 0, and re-enable calls `DeleteFunctionConcurrency`. Zoom-out, inventive-catalyst and codebase-details recommend this.
- (b) Raise the quota through Service Quotas and set a reservation of 1 in the same ordered change, and block go-live until both are done. Design recommends this, with (a) plus a 5-minute alarm as the fallback.
- (c) Make concurrency an IaC parameter, so the deploy works in both states. File the quota request on day 1 of M6 (implementation-readiness B4).

Under every option, the drill's re-enable wording must match the state it runs in.

**D5. Who owns the kill-switch state during a deploy.**
- (a) It is never declared in IaC. With Terraform or OpenTofu, `ignore_changes` is mandatory.
- (b) SSM is the single source of truth. The template reads it, and a check after each deploy fails if the function is killed but concurrency is not 0.
- (c) The deploy role has no concurrency permissions, and re-enabling is a separate approved workflow.

What a deploy does while killed: comprehension recommends "the deploy succeeds, concurrency stays 0, and the summary warns". A deploy that fails would block a hotfix.

**D6. Wire format and payload encoding.**
- (a) `DiaryFile.Event` with the payload as a raw string or base64. DynamoDB stores it as an `S` or `B` attribute, never `M`. This keeps payloads exactly byte for byte. Codebase-details, structural and implementation-readiness recommend it.
- (b) Keep `JSONValue`, and correct A5's wording to "semantically equal".

Also add a format version, for example `{format: "pixellift-backup", format_version: 1, events: [...]}`, and decide whether each item carries a `layout_version`.

**D7. Which phone may write (multi-writer guard).**
- (a) A `diary_id` taken from the `seq`-1 event's `id`, plus a "head" check at first sign-in that refuses uploads when the cloud already holds a different diary.
- (b) A server writer-epoch item. A restore or "Use this iPhone for backup" bumps the epoch. A stale writer gets 409.
- (c) An install ID on every envelope, kept in a file excluded from backup or in the Keychain with ThisDeviceOnly. The Lambda refuses a second install ID.

Positions:
- Structural: (a).
- Implementation-readiness: (b) plus a refusal when the histories differ.
- Codebase-details: a head handshake plus (c).
- Comprehension and design: one active device, through (c).

Separately, bind the diary to the first identity that backs it up, so switching Apple IDs is refused (comprehension B3a).

**D8. Restore entry point and a phone that is not empty.**
- (a) Restore into an empty store only, offered on the first-launch empty state.
- (b) (a) plus a fast-forward restore when the local diary is an exact prefix of the server diary.
- (c) (a) plus the blue-green store merge. This needs a `Storage/` change.
- (d) "Replace this phone's diary": write an automatic export, delete the store, relaunch, then restore.
- (e) Refuse, and explain the export, reset and restore steps.

Most lenses recommend (a), or (a) plus (b).

**D9. Where the upload cursor lives.**
- (a) A backup-owned state file, for example `Application Support/Backup/state.json`, keyed by `diary_id` or identity.
- (b) UserDefaults.
- (c) A server head item as the source of truth, with (a) or (b) as a cache.
- (d) `Meta.lastUploadedSeq` with SchemaV2, as the Epic 1 design planned. This gives up the rollback check and needs the WAL-copy fix first.

The lenses recommend against (d).

**D10. Events the Lambda permanently rejects.**
- (a) Mark the event skipped locally, continue, and show "1 entry couldn't be backed up". Check the size limit on the client. Comprehension and implementation-readiness recommend this.
- (b) Stop and show "Backup problem".

**D11. Call size, the daily ceiling and backfill.**
- (a) About 500 events or 1 MB per call, split by the Lambda. Keep the 200-call ceiling.
- (b) (a), with the daily ceiling replaced by "one sync in flight, plus backoff". Zoom-out recommends this.
- (c) Keep 25 events per call, and exempt backfill from the ceiling.

Also decide whether restore calls count toward the ceiling and the alarm.

**D12. Where the SigV4 signer lives.**
- (a) Swift CryptoKit in `Backup/`. It touches no clock-protected path. Codebase-details, structural, zoom-out and design recommend it.
- (b) The AWS SDK for Swift. Heavy.
- (c) A separate Rust signer crate in its own xcframework, outside `core/` and `ffi/`. Codebase-details notes that linking it may still need an `ffi/` edit.

Separately, decide the refresh-token lifetime if D1(a) is chosen.

**D13. IaC tool.**
- (a) SAM with `rust-cargolambda` (verify that it is still a beta feature). Close to raw CloudFormation.
- (b) CDK in TypeScript with `cargo-lambda-cdk`. Needs Node in CI. Scope the bootstrap execution policy.
- (c) OpenTofu or Terraform with S3 state, uploading the zip directly. Needs `ignore_changes` for D5.

Implementation-readiness recommends (a) or (b). Every option needs S3 for artifacts or state, so allow it explicitly with a lifecycle expiry, or define $0 to tolerate fractions of a cent.

**D14. Repo layout.**
- Name the backend folder `backend/`, which the RFC already uses (RFC:301), or `infra/`.
- Keep it as a separate Cargo workspace.
- Put the fixtures in `contracts/` or `fixtures/diary/`.
- Split the stateful and stateless stacks.

**D15. What "$0.00" means.**
- (a) The invoice total for the first full calendar month after M7, credits excluded.
- (b) Cost Explorer, unblended, credits and refunds excluded, every service line at $0.00. Design recommends this.
- (c) Cost Explorer below $0.01 a month. Zoom-out recommends this, because S3 artifacts may show fractions of a cent.

Separately, decide whether to turn on Cost Anomaly Detection (free) as an earlier signal.

**D16. Kill-switch alarm period.**
- The RFC's 1-hour period with 300-500 calls.
- A 5-minute period with about 100 calls (design M3).

**D17. Build the backend during the M5 gate?** Zoom-out and inventive-catalyst point out that "slice 0" touches no protected path. Slice 0 is: the IaC stack, a table, a Rust Lambda behind an `AWS_IAM` Function URL, an `Errors` alarm with email, the budget, and an OIDC deploy workflow with a signed smoke test. Building it now would restart nothing.
- (a) Keep "design now, build later" for everything.
- (b) Build slice 0 during the gate, and keep all app changes for after it.

**D18. Does the 1b TestFlight build get its own 2-week gate?** Restore and sync write the diary, and 1b will touch `Storage/` or writer files. Implementation-readiness recommends yes, starting at M7.

**D19. Documentation.**
- (a) A new `docs/designs/epic1b_aws_backup.md` with a "Supersedes these RFC points" header. The RFC stays frozen. Structural recommends this.
- (b) Edit the RFC in place.

**D20. Restore read path.**
- (a) An in-app paged GET through the Lambda. The page token is opaque and holds only the sort key; the Lambda always forces the partition key to the caller's identity.
- (b) The author runs a CLI query that produces a `DiaryFile`, sent by AirDrop. This uses the existing Restore from file and adds no read path to the app.

### Where the lenses disagree (author decides)

- **Sign-in path (D1).** Design: user pool. Zoom-out: direct federation with manual backup. Others: decide after the spike.
- **Concurrency (D4).** Design: raise the quota and reserve 1 together. Zoom-out, inventive-catalyst and codebase-details: unreserved, with re-enable meaning delete the reservation.
- **Kill-switch ownership (D5).** Three different mechanisms: no IaC ownership, SSM as the single truth, or a deploy role without permissions.
- **Multi-writer guard (D7).** `diary_id` with a head check, a writer epoch, or an install ID.
- **Cursor (D9).** A state file, UserDefaults, or a server head item.
- **$0 definition (D15).** The invoice, or Cost Explorer at $0.00, or Cost Explorer below $0.01.
- **Alias rollback drill.** Keep it (implementation-readiness) or replace it with redeploying the previous commit (zoom-out).

### Staging

**Now, during the M5 gate.** None of these touch a protected path.
1. Write `docs/designs/epic1b_aws_backup.md` (D19), with a glossary:
   - **Identity ID:** the Cognito identity ID, used as the partition key.
   - **Apple `sub`:** Apple's user identifier.
   - **User-pool `sub`:** the user pool's user identifier.
   - **Event ID:** UUIDv7.
   - **`seq`:** ordering only.
   - **Entries waiting:** events not yet confirmed by the server.
   - **Backup paused:** the kill switch is on.
   - **No duplicates:** one item per event ID, and each `seq` appears once.
2. Settle D1-D3 together, and write down the spike pass/fail rule (A5).
3. Measure the largest real `ProgramVersionSaved` from a TestFlight export, kept out of git (D-section, item size).
4. Fix the doc drift listed in Analysis D.
5. Optional, decided under D17: extend `scripts/checksum-inventory.sh` to cover `Cargo.lock`, `Cargo.toml`, `rust-toolchain.toml`, `store.restore(` and `store.rebuild(`. Also, if chosen, build backend slice 0.

**After the M5 gate passes** (merged from implementation-readiness and zoom-out). Each step leaves a stable, testable system.
1. **M6.0 Preconditions.**
   - Record the M5 exit.
   - Create the AWS account on the Paid plan with root MFA, an Identity Center admin and the $1 budget excluding credits.
   - File the concurrency quota request.
   - Decide D13.
2. **M6.1 IaC skeleton.**
   - The OIDC provider, an environment-scoped deploy role, empty stacks deployed from Actions, the separate `backend/` workspace and its CI job.
   - Exit: a deploy from `main` succeeds, and a PR cannot assume the role.
3. **M6.2 Identity spike.**
   - Sign in, sign one request to an echo Lambda, and log the raw event.
   - Clear the 403 checkpoints: `lambda:InvokeFunctionUrl`, `lambda:InvokeFunction` with `InvokedViaFunctionUrl`, and the identity pool's session policy (RFC:352).
   - Freeze the partition-key rule.
4. **M6.3 Table and upload Lambda.**
   - The table is retained and explicitly named.
   - Envelope checks are structural only.
   - Golden-fixture tests cover: an event type the Lambda has never seen, upper and lower case IDs, partial success and a large item.
   - Exit: a signed command-line upload of a synthetic one-year diary is idempotent, and no alarm fires at the production threshold.
5. **M6.4 Guardrail, before any app client exists.**
   - Alarms, the kill-switch Lambda, SNS email (confirm the subscription), the D5 mechanism, and the scripted drill and re-enable workflows.
   - Exit: the full drill passes with command-line traffic.
6. **M6.5 App upload.**
   - The `Backup/` module, a read-only sync reader, the cursor (D9), batching (D11), backoff, the status list, the multi-writer guard (D7) and backfill pacing.
   - Exit: backfill completes, and the drill passes with the app.
7. **M6.6 Restore.**
   - Paged fetch (D20), sort by `seq`, dry-run decode, `validate()`, `EventStore.restore`, DiaryCheck, the server digest comparison, and setting the cursor.
   - Exit: the "same history" check passes on a second device.
8. **M7 TestFlight with backup.**
   - The production drill, the rollback drill (if kept), and one calendar month meeting the D15 definition.
   - The 1b gate starts here if D18 is yes.
