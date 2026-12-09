# Epic 1b: AWS Backup and Restore

*   **Author:** Jesse Ngolab
*   **Status:** In progress (2026-12-01: all open questions decided; see "Open questions"). Earlier state (2026-11-27): The backend is deployed in `us-east-2`; the kill-switch drill and M6.1 are done; the Cognito pools and Apple sign-in triggers are live, and the backup Lambda accepts only invited family members (`identity_mode = "cognito"`). The app side (sign-in, `Backup/`) waits on the unmerged branch `feat/epic1b-app-backup` until the M5 gate passes (about 2026-12-08). Current state: "Staging", the table under "Account steps".
*   **Date:** 2026-11-24
*   **RFC:** [workout_program_importer.md](./workout_program_importer.md)
*   **Related designs:** [epic1_import_and_offline_logging.md](./epic1_import_and_offline_logging.md) (Epic 1, which this builds on). Reviewer findings: `concepts_brief.md`. Decision record: `epic1b_decisions.md` (D4-D20, answered 2026-11-24).
*   **Supersedes these RFC points** (JBN-decisions D1-D20, 2026-11-24). The RFC itself is not edited.
    1. **Wire format** (RFC:355). The upload is the existing `DiaryFile.Event`, not the five-field envelope. The envelope cannot drive a restore because it has no `seq`, time or time zone (D6).
    2. **What is uploaded** (RFC:427, :538). Every `EventRecord` is uploaded, including unknown events, `SetVoided` and skips, not only logged sets and program versions. Projections are rebuilt from all event types.
    3. **Sort key** (RFC:354, :569). The sort key is the event ID, a UUIDv7 made on the phone and stored in lower case. It is not a ULID, and its order is not diary order. `seq` is stored as a number attribute and is used only for ordering.
    4. **One writer** (RFC:370). "One writer, so conflicts can't happen" does not hold. iCloud device restore, logging before sign-in, an old phone and a shared phone can each put two diaries in one partition. A diary ID check and an Apple ID binding guard against it (D7).
    5. **Reserved concurrency 1** (RFC:502, :554). The backup Lambda is left unreserved. The kill switch sets 0, and re-enabling removes the setting (D4).
    6. **SSM "killed" flag** (RFC:339, :552). Dropped. The infrastructure code never declares concurrency, so a deploy cannot undo the kill switch (D5).
    7. **Alarm window** (RFC:335, :549). 5 minutes at about 100 calls, not 1 hour at 300-500 (D16).
    8. **Kill-switch trigger** (RFC:343, :550-551). The alarm invokes the kill-switch Lambda directly. SNS is used only for the optional email.
    9. **Batch size** (RFC:538, :540). Up to about 500 events or 1 MB per call. The Lambda splits them into `BatchWriteItem` batches of 25 (D11).
    10. **IaC tool and shared crate** (RFC:428, :241, :355). Terraform with local state, not SAM or CDK (D13). No Rust crate is shared with the app; golden JSON fixtures in `contracts/` replace it (D14).
    11. **Request signing** (RFC:350, Q19). SigV4 in Swift with CryptoKit, in a new `Backup/` folder, not Rust `aws-sigv4` through UniFFI (D12).
    12. **Cost target** (RFC:429, :501, :556). Every service shows exactly $0.00 in Cost Explorer with credits and refunds excluded, not "a $1 budget alarm" (D15).
    13. **Restore** (RFC:427, :541, Q5). Restore is in scope: in-app, paged through the Lambda, into an empty app only (D8, D20).
    14. **Staging** (RFC:501, :566-570). Backend-only slice 0 is built during the Epic 1 M5 gate (D17), deployed by hand from the laptop. The 1b TestFlight build gets its own 2-week gate from M7 (D18).
*   **Amendment, 2026-11-24 (account setup):** the account was made in AWS's Projects console, which changes several assumptions. Details are in `docs/runbooks/account-setup.md`.
    *   The project is an account (`730406059689`) in an AWS-managed organization. The author signs in with an AWS Builder ID as `AccountFullAccessRole`. There is no root user to manage, and IAM users can't get console passwords.
    *   **Region `us-east-2`**, not a free choice: an AWS-managed policy denies regional services outside the account's home region.
    *   The Free plan denied Lambda and DynamoDB outright, so the account is **pay-as-you-go** (the Paid plan, as the RFC intended). The $120 in credits don't count toward D15.
    *   **IAM Identity Center is replaced by `aws login`**: short-lived credentials from the console sign-in, and still no long-lived keys. Billing alerts and Cost Anomaly Detection are not available in this mode. The zero-spend budget and Cost Explorer remain.
    *   "Advanced features" are not activated: they can't be reversed, and Epic 1b doesn't need them.
*   **Also supersedes in the Epic 1 design:** `Meta.lastUploadedSeq` through a SchemaV2 migration (Epic 1 design :1625). 1b makes no SwiftData schema change; the upload position lives in a backup-owned file and on the server (D9).

--------------------------------------------------------------------------------

## Overview

Epic 1b adds a one-way backup of the phone's diary to AWS and a restore onto a new or reset phone. The phone is the only writer. Data comes back only when the user explicitly restores.

The main purpose is learning AWS end to end: IAM, a Rust Lambda, DynamoDB modelling, Cognito sign-in, CloudWatch alarms, cost control and one infrastructure-as-code tool. A second purpose is a portfolio project that shows AWS infrastructure, security and automation. The users are the author and family members, each with their own Apple ID, on an allowlist.

1b does not fill a data-safety gap. Epic 1 already ships Export my data, Restore from file into an empty store, Rebuild projections and the launch diary check, and the store is in iCloud device backup. So 1b is judged by what it teaches, and it must never put the local diary at risk.

## The rule above every other rule: no spending before monetization

The app earns nothing yet, so AWS must cost nothing.

1. Design and test locally first.
2. Provision nothing until its cost under D15 is checked. No service is assumed free.
3. No S3 bucket of any kind until its cost meets D15. Terraform state stays local and the Lambda zip is uploaded directly.
4. No real diary data is uploaded until the identity spike (D1-D3) has fixed the partition key.
5. Paid infrastructure comes only when it is funded.

Choosing AWS as the backend does not mean paying for AWS today.

## Glossary

*   **Diary:** the phone's `EventRecord` rows, in `seq` order.
*   **Event ID:** a UUIDv7 made on the phone. The only identity that crosses systems. Stored in lower case.
*   **`seq`:** the event's position in the diary. Used only for ordering, never as a key.
*   **Diary ID:** the event ID of the `seq` 1 event. It exists in every store and survives export and restore.
*   **Identity ID:** the Cognito identity ID. The partition key, if the spike passes (D2).
*   **Apple `sub`:** Apple's user identifier.
*   **User-pool `sub`:** the Cognito user pool's user identifier. The partition key under the spike fallback.
*   **High-water mark:** the highest `seq` up to which the server holds every event with no gap.
*   **Stub:** a server item that stands in for an event too big to store (D10).
*   **Entries waiting:** events above the high-water mark. The app says "entries", never "events" or "sets".
*   **Backup paused:** the kill switch is on.
*   **No duplicates:** one item per event ID, and each `seq` appears once in the partition.
*   **Slice 0:** the backend-only build allowed during the M5 gate (D17).
*   **Protected code:** `Storage/`, `core/`, `ffi/` and diary-writer files. Changing any of them restarts the 2-week clock (glance_log_put_down.md:421).

## Goals and non-goals

**Goals**

*   **G1.** Exercise each AWS skill end to end: IAM, a Rust Lambda (`provided.al2023`, arm64), DynamoDB modelling, Cognito sign-in, CloudWatch alarms, cost control and Terraform.
*   **G2.** One-way backup of every diary event, including unknown events, `SetVoided` and skips. Uploads are batched, retried and idempotent.
*   **G3.** Restore onto a fresh phone. Pass when the two exports are equal after removing `exportedAt`, `appVersion` and `coreVersion`, and DiaryCheck reports Match.
*   **G4.** AWS costs exactly $0.00 under D15.
*   **G5.** The kill switch stops runaway use automatically, and the drill passes as written.
*   **G6.** Only allowlisted family members get in. A refused sign-in never reaches the Lambda and never counts toward the alarm.
*   **G7.** The sign-in design does not block later App Store account deletion and Apple token revocation.
*   **G8.** 1b ships with no SwiftData schema migration. No 1b code touches protected code before the M5 gate passes.

**Non-goals**

*   Merging two diaries, multi-device sync, and real-time or two-way sync.
*   Account deletion, Apple token revocation and open sign-up. These are later App Store work, but their paths stay open.
*   Server-side parsing of domain types. The Lambda checks only the event's structure.
*   Sharing Rust types between the Lambda and `core/` or `ffi/`.
*   API Gateway, S3 (as backup storage, artifact storage or remote state, until D15 allows it), Secrets Manager, KMS customer-managed keys, VPC, a custom domain, SES and email/password sign-in.
*   Deploying infrastructure from GitHub Actions, until remote state is approved under D15.

## Architecture

```
iPhone                                   AWS (one region)
──────                                   ────────────────
Diary (SwiftData, unchanged)
  │ read-only sync reader
  ▼
Backup/ ── SigV4 (CryptoKit) ──► Lambda Function URL (auth AWS_IAM)
  │   credentials from Cognito         │ rejects unsigned and
  │   (identity pool, D1-D3)           │ non-allowlisted calls
  │                                    ▼                before the function runs
  │                               backup Lambda (Rust) ──► DynamoDB table
  │                                    │                   (provisioned, no auto scaling)
  │                                    ▼
  │                               CloudWatch: Invocations alarm (5 min, ~100)
  │                                    │ invokes directly
  │                                    ▼
  │                               kill-switch Lambda ──► sets backup Lambda
  │                                                      reserved concurrency to 0
Application Support/Backup/state.json   (optional SNS email on alarm)
```

Two planes, so a failure in one never costs data or money:

*   **Data plane:** Cognito, IAM and provisioned DynamoDB. IAM rejections are not billed, and provisioned capacity throttles instead of billing (verify). This plane cannot run up a bill.
*   **Learning plane:** the backup Lambda, alarms, the kill switch, SNS and Budgets. Losing any of it never loses data.

The app keeps working if the whole backend is deleted (RFC:378).

## Identity and sign-in (D1-D3)

**Decided: spike first.** The partition key is permanent from the first write. Changing it later orphans every backup, and `prevent_destroy` cannot help. So no real diary data is uploaded until the spike has fixed it.

The design keeps two sign-in packages open:

*   **Package A:** a Cognito user pool with Sign in with Apple, plus an identity pool. Backup runs silently using refresh tokens. If the identity ID does not reach the Lambda, the app sends the user-pool ID token in a header, and the Lambda checks it against the pool's JWKS with `aud` and `iss` pinned. Allowlist: an `invited` group with role mapping, no default role, and `AmbiguousRoleResolution = Deny`.
*   **Package B:** an identity pool that federates Apple directly. The user sees Apple's native sheet, with one Face ID tap per backup (a manual "Back up now", or right after "Finish session"). Allowlist: identity-pool rules on the Apple `sub`, one per person, kept in the infrastructure code.

**Spike (first task of M6, after the M5 gate).** Sign one request from the simulator to an echo Lambda and log the raw Function URL event.

*   **Pass:** `requestContext.authorizer.iam.cognitoIdentity` holds an identity ID, and its pool ID is the project's pool. Partition key = that identity ID. The author then picks A or B: silent backup or the native sheet.
*   **Fail:** package A with the header fallback. Partition key = the user-pool `sub`.
*   Also clear the 403 checkpoints: `lambda:InvokeFunctionUrl`, `lambda:InvokeFunction` with the `lambda:InvokedViaFunctionUrl` condition, and the identity pool's session policy (RFC:352).

**Spike result, CLI version (2026-11-24): fail. The partition key is the user-pool `sub`.**

The spike ran from the laptop, with no app change. A Lite-tier user pool and an identity pool (no guests, no classic flow) were set up, with role mapping by token and `AmbiguousRoleResolution = Deny`. Two test users (alice in `invited`, bob not) went through user-pool ID token, then `GetId`, then `GetCredentialsForIdentity`, then one SigV4 call to an echo Lambda behind an `AWS_IAM` Function URL. The stack (`backend/infra/spike`) was destroyed afterwards.

| Check | Result |
| :--- | :--- |
| `requestContext.authorizer.iam.cognitoIdentity` | **Absent.** The context holds only `accountId`, `callerId`, `principalOrgId`, `userArn` and `userId`. |
| Can the context tell two users apart? | **No.** For two different identity IDs, `userId` and `callerId` were the same: `AROA…:CognitoIdentityCredentials`. The ARN is `assumed-role/<invited role>/CognitoIdentityCredentials`. |
| Allowlist (`invited` group, role mapping, Deny) | **Works.** bob (not invited) was refused credentials; alice got the invited role. |
| 403 checkpoint | Confirmed: the caller's role needs **both** `lambda:InvokeFunctionUrl` (with `lambda:FunctionUrlAuthType = AWS_IAM`) **and** `lambda:InvokeFunction` (with `lambda:InvokedViaFunctionUrl = true`). With only the first: 403. |
| Cost | Lite tier (10,000 MAU a month free), identity pool free. |

**Decision (fail branch, as planned):**

*   **Package A:** a Cognito user pool with Sign in with Apple, plus an identity pool for the IAM credentials that sign the call.
*   **Partition key = the user-pool `sub`.** It comes from the user-pool **ID token** the app sends in a header (`X-Pixellift-Id-Token`) with every call. The Lambda verifies it: RS256 signature against the pool's JWKS (cached), `iss` = the pool's URL, `aud` = the app client id, `token_use = id`, and not expired. A missing or invalid token gets 401.
*   Both checks apply to every call. IAM (SigV4 plus the invited role) proves the caller is on the family list. The ID token proves which family member it is.
*   The slice 0 rule (`test#` plus a hash of the IAM ARN, `ALLOW_IAM_CALLER=1`) is replaced by this in M6.2, and the synthetic `test#` partitions are deleted then. *Built 2026-11-24:* `backend/crates/backup/src/auth.rs`, plus `backend/infra/data/cognito.tf` and the code stack's `identity_mode` switch (`test` until the app can sign in).
*   Still after the M5 gate: Sign in with Apple through the user pool from the app on a simulator, and the refresh-token lifetime (open question 3).

**Sign in with Apple (JBN-decision, 2026-11-24).**

*   **Native sheet with Face ID**, in the beta and at release (`ASAuthorizationAppleIDProvider` through SwiftUI's `SignInWithAppleButton`). Not Cognito's hosted web sign-in.
*   **Sign-up uses the Apple email.** The app requests the `email` scope, so Apple returns the user's address or a Hide My Email relay. The email is stored as a user-pool attribute for account contact only. The allowlist stays the `invited` group, never the email.
*   **How the native token reaches the user pool:** Cognito custom authentication with Lambda triggers (Define, Create and Verify Auth Challenge). The app sends Apple's identity token as the challenge answer. The verify trigger checks it against Apple's JWKS: `iss = https://appleid.apple.com`, `aud` = the app's bundle ID, expiry, and the nonce the app set. The first sign-in creates the user (username = Apple's stable `sub`). The pool then issues ID and refresh tokens, and backup stays silent afterwards.
*   To check before building: that the Lite tier allows custom-auth triggers, and that the trigger Lambdas stay within D15.
*   The launch sign-in screen (author's mockup) appears at launch, with "Continue offline" during the beta. This changes the rule "no sign-in sheet the user did not ask for". Open question: App Store rule 5.1.1(v).

Under every outcome:

*   The partition key comes only from the authenticated caller. The request body carries no user ID the server trusts.
*   Guest identities and the basic (classic) flow are off.
*   The callable role allows only `lambda:InvokeFunctionUrl` on the one function, with `lambda:FunctionUrlAuthType = AWS_IAM`.
*   The allowlist is never keyed on email. Hide My Email produces relay addresses.
*   Cognito stays on a tier with a free allowance for this user count; no Plus features (verify).

## Data model

One DynamoDB table, explicitly named, with `prevent_destroy`.

*   **Capacity:** provisioned, no auto scaling, no secondary index. The always-free allowance is 25 read and 25 write units per region across all tables. Start at 10 and 10, so a later table never breaks the allowance. Auto scaling would also add about 4 alarms against the 10 free ones.
*   **Partition key `pk`:** the identity from D2.
*   **Sort key `sk`:** the event ID in lower case, or `#head` for the head item.

**Event item** (D6). Field names are snake_case, as in the export file.

| Attribute | Type | Meaning |
| :--- | :--- | :--- |
| `pk` | S | Identity (D2). |
| `sk` | S | Event ID, lower case. Swift writes upper case and the Rust `uuid` crate writes lower case, so the Lambda stores one form, or a retry creates a duplicate. |
| `diary_id` | S | The diary the event was uploaded for (2026-12-09, JBN-decision: review item 3, option B). Restore skips an item whose `diary_id` differs from the head's, so a batch whose head check raced with another diary's first batch never mixes into a restore. Items stored before 2026-12-09 have none and are restored. |
| `seq` | N | Diary order. |
| `type` | S | Event type, stored as sent. The Lambda never rejects an unknown type. |
| `schema_version` | N | Never rejected for being newer than the Lambda knows. |
| `created_at_utc` | S | As in the export file (millisecond precision). |
| `tz_offset_minutes` | N | As in the export file. |
| `payload` | S | The payload as an exact string, so it comes back byte for byte. Never stored as a map (`M`). |
| `stub` | BOOL | Present and true only on a stub (D10). A stub has no `payload`. |

**Head item** (`sk = #head`), one per partition:

| Attribute | Meaning |
| :--- | :--- |
| `diary_id` | The diary this partition holds (D7). Set by the first upload, which must start at `seq` 1. |
| `high_water_seq` | The high-water mark. The server's answer is the source of truth (D9). |
| `format` / `format_version` | `pixellift-backup` / 1 (D6). The app ships as PixelLift because the name PixelGrind was taken on the App Store. |

After an account deletion the head item is a **deletion marker** holding only `deleted_at` (2026-12-09, same decision). It reads as no head. For 24 hours (`DELETED_HOLD_MS`, JBN-decision 2026-12-09; longer than the 1-hour credentials a phone still signed in to the deleted account holds) no upload can create a new head over it, so a batch in flight during the deletion can't bring the backup back. After that, a first batch replaces it. A batch 1 during the hold is refused (409 `account_deleted`) after one strongly consistent `GetItem` of the marker, before it writes events or claims the device. If the deletion lands while a batch is being written, the batch removes what it wrote and its device item, and gets the same 409.

**Wire format.** A request or a downloaded page is `{format, format_version, diary_id, events: [...]}`. Each event is a `DiaryFile.Event` (Domain/DiaryFile.swift:25-33). Restore builds a `DiaryFile` from the pages and runs the existing `validate()` and `EventStore.restore(from:)`, so there is no new replay code.

## Backend API

One Rust Lambda behind one Function URL with auth `AWS_IAM`. Paths are versioned from the start, so `DELETE /v1/account` (2026-12-02) was an addition, not a change.

**`POST /v1/events`: upload** (D11)

*   Body: up to about 500 events or 1 MB, with contiguous `seq` values starting at the client's high-water mark + 1.
*   The Lambda checks structure only: required fields present, `seq` contiguous, the request's `diary_id` equals the head's. It splits the events into `BatchWriteItem` batches of 25 and retries `UnprocessedItems` with backoff inside its own time limit. Writes are plain overwrites; event IDs make retries safe.
*   After every item is stored, it moves the head with a conditional update: set `high_water_seq` to the request's last `seq` only if the current value is at least the first `seq` minus 1. The high-water mark therefore never passes a gap.
*   Responses:
    *   **200:** every item stored. Returns `high_water_seq`.
    *   **409:** the partition already holds a different diary (D7). Nothing is stored.
    *   **409 `account_deleted`** (2026-12-09): the account was deleted while the batch was being stored, or less than 24 hours ago. The Lambda removes the events it just wrote and the device item, so nothing outlives the deletion. The app treats it like any other 409 (a backup problem); a phone that deleted the account is signed out by then.
    *   **412:** the request does not start at the server's high-water mark + 1, for example because the head is missing and the request does not start at `seq` 1. Returns the server's `high_water_seq`. The client moves to it and resends.
    *   **5xx:** not every item was stored. The client resends the whole request later. That is safe because writes are idempotent.
*   Limits to pin in slice 0: the Lambda timeout, memory (start at 128 MB), and the 6 MB Function URL payload limit (verify).

**`GET /v1/head`:** returns `diary_id` and `high_water_seq`. Used at sign-in (D7) and before the first upload.

**`GET /v1/events?after=<token>`: restore** (D20)

*   Returns one page of items in sort-key order, under the 6 MB response limit and within the read capacity.
*   The page token is opaque and holds only the sort key. The Lambda always sets the partition key to the caller's identity, so nobody can read another person's data.

<a id="account-deletion"></a>**`DELETE /v1/account`: account deletion** (built 2026-12-02; App Store Review Guideline 5.1.1(v))

*   Body: optional `{"apple_authorization_code": "…"}`, from a Sign in with Apple the app runs just before deleting.
*   With a code, the Lambda first revokes Apple's grant (`backend/crates/backup/src/apple.rs`): it signs a 5-minute ES256 client secret with the team's Sign in with Apple key, swaps the code for a refresh token at `appleid.apple.com/auth/token`, and revokes it at `/auth/revoke`. The key's PEM is an SSM `SecureString` (`/pixellift/apple-signin-key`, free), read on first use. A failed revocation (no key yet, Apple down) doesn't stop the deletion: the reply says `apple_revoked: false` and the app tells the lifter to remove PixelLift under Settings › Apple ID › Sign in with Apple.
*   It replaces the head with the deletion marker first (an `UpdateItem`, which the role already has; see "Data model"), so the backup reads as empty at once, a restore never sees part of it, and no upload in flight can start it again. Then it deletes the device item and up to 500 events per call with `BatchWriteItem` delete requests (the role's existing `BatchWriteItem`; still no `PutItem`, `DeleteItem` or `Scan`). The partition key comes from the caller, as on every route, so a caller can only delete their own backup.
*   Responses: **200** `{deleted, more, apple_revoked}`; the app repeats the call while `more` is true (a one-year diary is about 10 calls). **400** `bad_body`. Once the deletion marker is written, a call that runs out of time (5 seconds, `DELETE_TIME_BUDGET`, JBN-decision 2026-12-09) or has items DynamoDB didn't process answers **200** with `more: true` instead of 503 (2026-12-09): the app sends Apple's single-use code only once, and a 503 said nothing was deleted. Deleting is idempotent.
*   The app then deletes the Cognito user itself with Cognito's `DeleteUser` and a freshly refreshed access token (no backend permission needed), and signs out. The identity pool's identity id is left: it holds no personal data. The diary on the phone stays.
*   Code: `backend/crates/backup/src/lib.rs` (`delete_account`), `store.rs` (`delete_batch`, `delete_all`), `apple.rs`; app: `Backup/AccountDeletion.swift`, `Features/Settings/DeleteAccountButton.swift`. Runbook: `docs/runbooks/account-deletion.md`.

**Observability.** The client sends a batch ID and its first and last `seq`. The Lambda writes one JSON log line per call at INFO: request ID, batch ID, a hash of the identity, item count, unprocessed count and outcome. Nothing else at INFO. Log groups keep 7 days.

## App client (after the M5 gate)

Everything lives in new folders, `Backup/` and `Features/Backup/`, outside protected code where possible.

*   **Sync reader.** Read-only. Fetches `EventRecord` rows with `seq` above the high-water mark through `store.context`, as DiaryCheck does (Storage/DiaryCheck.swift:54-70). `store.revision` signals new events.
*   **Signer** (D12). About 150 lines of Swift with CryptoKit, tested against AWS's SigV4 test vectors. No AWS SDK and no Rust signer. Clock skew over about 5 minutes causes 403.
*   **State file** (D9). `Application Support/Backup/state.json` holds the bound identity, the diary ID and the last high-water mark the server confirmed. It is only a cache. Losing it costs one full re-upload and no data. After a reinstall or restore, the server's head wins.
*   **Upload loop.** At most one sync in flight. It runs on app foreground or a network change, with backoff, under a ceiling of 200 calls per device per day. Restore calls count toward the ceiling and the alarm (D11). First backup: a year is about 5,000 events, so about 10 calls.
*   **Oversized events** (D10). The client checks each event's size before sending. An event over the cap is sent as a stub (event ID, `seq`, type, `stub: true`, no payload). Backup carries on, the high-water mark can pass it, and the status shows "1 entry couldn't be backed up". The event stays in the local diary. The cap sits safely under DynamoDB's 400 KB item limit; measure the largest real `ProgramVersionSaved` from a TestFlight export (kept out of git) before fixing it.
*   **Diary guard** (D7). At first sign-in the app reads `/v1/head`. If the cloud holds a different diary ID, upload is refused. The diary is also bound to the first identity that backs it up. If a different Apple ID signs in, backup is refused and nothing is uploaded under the new identity.
*   **Status.** One `BackupStatus` enum behind a pure, unit-tested reducer. Each state has one meaning and one user action:
    *   Backed up (time)
    *   Waiting for network (N entries)
    *   Paused by the app owner: the kill switch. Shown after a lasting 429, which means 429 on every attempt for at least 2 hours across at least 3 tries.
    *   Sign in again
    *   Not on the family list (code)
    *   Daily limit reached
    *   Backup problem (code)
    *   N entries couldn't be backed up
*   **Never during logging.** No sign-in sheet the user did not ask for, never during a session, and the session screen never shows backup state.
*   **Export stays available** in every backup state.
*   **Sign-out** stops backup and keeps all local data.
*   **Logging.** A new `Log.backup` category (the `sync` category in RFC:300 does not exist).

## Restore (D8, D20)

*   **Only into an empty app.** Offered as "Restore from backup" on the first-launch empty state, before Import. `EventStore.restore` already refuses a store with events. No merging, and no automatic wipe or replace. A catch-up restore (D8 b) is a possible later addition.
*   **Steps:**
    1. Download every page.
    2. Sort by `seq`. Check that `seq` runs from 1 to the head's `high_water_seq` with each value exactly once.
    3. If any item is a stub, stop. Explain that the backup is incomplete and that Restore from file is the way to get every entry back (see open question 2).
    4. Dry-run `DiaryEvent.decode` on every event. `restore` saves the events before `rebuild()`, and a failed rebuild would leave a store that is non-empty and has no projections.
    5. Build a `DiaryFile`, run `validate()`, then `EventStore.restore(from:)`, then DiaryCheck.
    6. Show a summary, then ask for the same `RESTORE` confirmation that Restore from file uses.
    7. Write the state file: bound identity, diary ID and high-water mark = the restored highest `seq`.
*   **Restore from file while signed in** leaves the cursor at 0, so those events upload. The diary guard still applies.

## Cost guardrail

**Kill switch** (D4, D5, D16)

*   The backup Lambda has no reserved concurrency. New accounts often have a total quota of 10, and AWS then refuses any positive reservation. Reserving 0 still works.
*   The infrastructure code never declares `reserved_concurrent_executions` on the backup Lambda, and the function has `lifecycle { ignore_changes = [reserved_concurrent_executions] }`. *Corrected 2026-11-24 at the first plan:* leaving the attribute out is **not** enough. The AWS provider defaults it to -1 (unreserved), so without `ignore_changes` the next apply after a kill would re-enable the function. A deploy while killed succeeds, the function stays stopped, and the deploy summary warns.
*   Hazard: renaming the function or changing its resource address creates a new function with no throttle. Treat either as a guardrail change and re-run the drill.
*   **Alarm:** `Invocations` on the backup Lambda, sum over 5 minutes, at or above about 100. `treat_missing_data = "notBreaching"`, because the metric has no data while the app is idle.
*   **Action:** the alarm invokes a separate kill-switch Lambda directly. No SNS in this path.
*   The kill-switch Lambda is independent of the backup Lambda, so it still runs when the backup Lambda is stopped. Its role allows `lambda:PutFunctionConcurrency` on the backup Lambda's ARN only, plus its own logs.
*   Its invoke permission is limited to the one alarm in this account:

    ```hcl
    resource "aws_lambda_permission" "alarm_invokes_kill_switch" {
      statement_id   = "AllowBackupCallsAlarm"
      action         = "lambda:InvokeFunction"
      function_name  = aws_lambda_function.kill_switch.function_name
      principal      = "lambda.alarms.cloudwatch.amazonaws.com"
      source_arn     = aws_cloudwatch_metric_alarm.backup_calls.arn
      source_account = data.aws_caller_identity.current.account_id
    }
    ```

*   Alarm actions run on state transitions, not continuously while in ALARM. Recovery:
    1. The alarm enters ALARM.
    2. CloudWatch invokes the kill-switch Lambda.
    3. The kill switch sets the backup Lambda's reserved concurrency to 0.
    4. Investigate the cause before restoring service.
    5. Remove the setting by hand: `aws lambda delete-function-concurrency --function-name <backup>`.
    6. Check that the alarm is back in OK. Removing the setting does not reset the alarm; the metric evaluation does. Throttled calls are not counted in `Invocations`, so the alarm usually returns to OK while the function is stopped.
    7. The next transition into ALARM invokes the kill switch again.

    The operating steps go in `docs/runbooks/kill-switch.md`, not here.

**Alarm budget** (10 free standard alarm metrics):

| # | Alarm | Why |
| :--- | :--- | :--- |
| 1 | Backup Lambda `Invocations`, 5 min, ~100 | The kill switch. |
| 2 | Backup Lambda `Errors` | Backup is failing. |
| 3 | Kill-switch Lambda `Errors` | The kill switch itself failed silently. |
| 4 | Backup Lambda `Throttles` | Calls arriving while killed; `Invocations` does not count them. |
| 5 | Function URL `Url4xxCount` | Signing or allowlist trouble, or probing. |
| 6 | Log group `IncomingBytes` | Log ingestion is a cost path the kill switch does not cover. |

Four stay spare. No composite alarms, no anomaly-detection alarms, and no DynamoDB auto scaling.

**Notification.** An optional SNS email when alarm 1, 2 or 3 fires. The first 1,000 email notifications a month are free; confirm that applies to the account and region first, and confirm the subscription.

**$0.00** (D15)

*   Cost Explorer, credits and refunds excluded, every service exactly $0.00. Fractions of a cent fail. A charge paid by promotional credits is not free.
*   Stay within Always Free allowances:

| Service | Always Free allowance relied on | Rule |
| :--- | :--- | :--- |
| DynamoDB | 25 GB, 25 provisioned read and 25 write units | Provisioned mode only, never on-demand. No auto scaling, no secondary index. |
| Lambda | 1M requests and 400,000 GB-s a month | Both functions together. |
| CloudWatch | 10 standard alarm metrics, 5 GB of logs | 6 alarms used, 7-day log retention, JSON logs. |
| Budgets | Budgets without actions | Alert-only budgets, at most 2 with actions. |
| SNS | 1,000 email notifications a month (verify for the account) | Email only. |
| Cognito | Free allowance for small user counts (verify the tier) | No Plus features. |
| S3 | None for accounts created from 2025-07-15; new accounts get credits instead | Not used. |

*   A zero-spend budget alerts at the first cent (verify how the template treats credits). Cost Anomaly Detection is on as an extra warning, not a replacement for checking Cost Explorer.
*   Any charge: find the resource, then remove or disable it.
*   No Secrets Manager and no customer-managed KMS keys. Any future secret, such as the Apple `.p8` key for revocation, goes in an SSM SecureString.

## Infrastructure as code (D13, D14)

**Tool:** Terraform, with its version pinned in `required_version`. Chosen because the author already uses Terraform on GCP and Azure, and the skill transfers across clouds.

**State.** Local during the zero-spend phase.

*   State files are git-ignored and backed up with the laptop. Losing the data stack's state is recoverable with `import`, because every retained resource has an explicit name.
*   The table, the user pool and the identity pool have `lifecycle { prevent_destroy = true }`, the Terraform counterpart of the RFC's `Retain`.
*   When remote state is approved under D15: a state bucket separate from any artifacts, versioning on, no blanket expiry, the current state never expired, only noncurrent versions expired, native locking with `use_lockfile = true`, and no DynamoDB lock table:

    ```hcl
    terraform {
      backend "s3" {
        bucket       = "YOUR-STATE-BUCKET"
        key          = "pixellift/terraform.tfstate"
        region       = "YOUR-AWS-REGION"
        use_lockfile = true
      }
    }
    ```

**Lambda artifacts.** Built locally and uploaded directly with `filename` and `source_code_hash`. The direct-upload limit is about 50 MB zipped. No artifact bucket.

**Layout:**

```
backend/                 separate Cargo workspace, own Cargo.lock and rust-toolchain.toml
  crates/backup/         upload, head and restore handler
  crates/kill-switch/    sets concurrency to 0
  infra/data/            stack: table, Cognito pools, identity-pool roles (rarely applied)
  infra/code/            stack: both Lambdas, Function URL, alarms, SNS, budgets
contracts/               golden DiaryFile.Event fixtures, synthetic or scrubbed
docs/runbooks/           deploy, kill switch, drill, re-enable
```

*   The backend is a separate Cargo workspace. Adding its crates to the root workspace (Cargo.toml:3) would change the shared `Cargo.lock`, and that can move the `serde` versions `core` compiles against without changing any hashed file.
*   `contracts/` fixtures are read by both the Swift tests and the Rust tests. They cover an event type the Lambda has never seen, upper- and lower-case IDs, a partial `BatchWriteItem` result and an oversized event.

**Build risk.** Cross-compiling for arm64 Linux from the Mac with `cargo lambda` uses zig, which may fail on `aws-lc-rs`. Fallbacks: build `rustls` with `ring`, or build inside a local container. Neither costs AWS money. *Checked 2026-11-24: `cargo lambda build --release --arm64` (cargo-lambda 1.9.2, zig 0.17.1) builds both functions with `aws-lc-rs`; each zip is about 4.5 MB.*

## Deploy and CI

**Deploy by hand from the laptop.**

*   Credentials come from `aws login` (the Builder ID console sign-in, short-lived; see the account-setup amendment). No long-lived access keys and no IAM users.
*   No `terraform apply` from GitHub Actions. There is no OIDC role yet.
*   **Signed test request:** `curl --aws-sigv4 "aws:amz:<region>:lambda"` with the session's credentials and `x-amz-security-token`, against a synthetic diary only.

**CI (`.github/workflows/backend.yml`)**

*   Triggered by `backend/**` and `contracts/**`.
*   Runs `cargo fmt --check`, `cargo clippy`, `cargo test`, `terraform fmt -check`, and `terraform validate` after `init -backend=false`.
*   Holds no AWS credentials and has no `id-token: write`.
*   Runs on GitHub-hosted Linux, preferably `ubuntu-24.04-arm`. Check that private repos can use it and how it counts against free minutes.
*   `ci.yml` gets `paths-ignore` for the backend paths, so backend commits don't queue the self-hosted Mac jobs.
*   Reconsider a CI deploy only after remote state is approved. It would then need OIDC with `StringEquals` on `aud` and `sub = repo:<owner>/<repo>:environment:<env>`, a required reviewer, and `cancel-in-progress: false`.

## Staging

**Now, during the M5 gate: slice 0** (D17). Backend only. No iOS or protected app code changes, so the 2-week clock keeps running. No real diary data and no production backup uploads until D1-D3 is resolved. AWS provisioning must meet D15.

*   [x] Create the AWS account (2026-11-24): pay-as-you-go, home region `us-east-2`, Builder ID with MFA, the zero-spend budget, Cost Explorer, and the laptop's `pixellift` profile through `aws login`. Identity Center, billing alerts and Cost Anomaly Detection are not available (amendment above).
*   [x] `backend/` workspace, `contracts/` fixtures, `backend.yml` CI with no deploy (2026-11-24).
*   [x] Terraform definitions for both stacks, local state (2026-11-24; validated, not applied).
*   [x] DynamoDB table, provisioned, within Always Free (2026-11-24, `us-east-2`).
*   [x] Rust backup Lambda behind an `AWS_IAM` Function URL, deployed from a local zip (2026-11-24).
*   [x] Alarms 1-6, the kill-switch Lambda invoked directly by alarm 1, its scoped permission and role (2026-11-24).
*   [ ] Optional SNS email.
*   [x] Runbooks: account setup, deploy, kill switch and re-enable, drill (`docs/runbooks/`, 2026-11-24).
*   [x] A signed test request from the laptop with a synthetic diary (2026-11-24: 200, resend 412, head and restore OK).
*   [x] Kill-switch tests (2026-11-24 drill, all passed; results in `docs/runbooks/drill.md`):
    *   [x] An idle period does not trigger the kill switch.
    *   [x] Full cycle: ALARM, concurrency 0, recovery, OK, then a second breach invokes the kill switch again.
    *   [x] `aws cloudwatch set-alarm-state --state-value ALARM` tests the alarm-to-kill-switch path without real traffic.
*   [ ] Every service still shows $0.00.

Also during the gate, none of which touch protected code:

*   [x] Measure the largest real `ProgramVersionSaved` and fix the stub cap (2026-11-24, see "Stub cap" below).

**Stub cap (measured 2026-11-24).** The payload was rebuilt from the source spreadsheets with the core's own `parse_spreadsheet` and `build_program`, in a scratch crate outside the repo, so protected code was not touched. This is the same payload the Review screen saves when no row is edited. Only the author's program parses with today's recognizer; the LiftVault files and the old `.ods` files report "unsupported layout".

| Source | Payload | `program_json` | `parse_report_json` | Days |
| :--- | ---: | ---: | ---: | ---: |
| The author's 12-week program (`.xlsx`, full and trimmed) | 14.1 KB | 11.4 KB | 0.5 KB | 3 |
| `broken_program.xlsx` (test fixture) | 7.1 KB | 4.1 KB | 1.8 KB | 2 |

*   **Decided:** the cap stays at 350 KB (`MAX_PAYLOAD_BYTES`), about 25 times the largest real payload. A 7-day program with three times as many rows would still be about 100 KB.
*   **Check later:** an edited program in a real TestFlight export can be somewhat larger. Re-measure if a future recognizer accepts much bigger files.
*   **Capacity note for M6.2:** one write unit covers 1 KB, so a 14 KB event uses 14 of the table's 10 write units per second. This relies on DynamoDB burst capacity (up to 300 seconds of unused capacity). A first backup of about 5,000 small events needs about 5,000 write units, so it takes several minutes at 10 per second. Throttled batches come back as unprocessed items or a throughput error. The Lambda then returns 503 or 500, and the client's backoff resends. Check this in the M6.2 one-year upload test before raising capacity (still within the 25 free units).
*   [x] Extend `scripts/checksum-inventory.sh` to cover `Cargo.lock`, `Cargo.toml`, `rust-toolchain.toml`, `store.restore(` and `store.rebuild(` (2026-11-24).

**Done early, backend only (2026-11-24).** The server half of M6.2 and M6.5 needs no AWS account and no app change, so it is built and tested against DynamoDB Local (Docker; CI uses a service container):

*   `POST /v1/events`: head read, diary guard (409 `other_diary`), "next batch" rule (412 `not_next` with `high_water_seq`), stubs, and the conditional head update. When the condition fails, the Lambda re-reads the head: a batch already covered by the mark answers 200, anything else 409 or 412.
*   `GET /v1/head`: `diary_id` and `high_water_seq`. An empty partition answers 200 with `diary_id: null` and `high_water_seq: 0`, so the client needs no 404 case.
*   `GET /v1/events?after=<token>`: pages of up to 100 items (DynamoDB also stops a page at 1 MB). The token is the last sort key; clients treat it as opaque. Events above the high-water mark are left out: they belong to a batch whose head update never happened, and that client resends it. So a restore sees exactly `seq` 1 to `high_water_seq`.
*   A resend of a batch that was already stored answers 412 with the new mark, not 200. The client moves its cursor to the mark, as for any 412.
*   The Lambda role gains `GetItem`, `UpdateItem` and `Query` on the table. Still no `Scan` or `DeleteItem`.
*   Still to do for M6.2 and M6.5 after the AWS account exists: the signed one-year upload test, the capacity check (see "Stub cap"), and everything on the app side.

**Account steps** (the account exists since 2026-11-24; state on 2026-11-27):

| Step | State | Where |
| :--- | :--- | :--- |
| Account, sign-in, zero-spend budget, Cost Explorer | Done 2026-11-24 | `docs/runbooks/account-setup.md` |
| Region | Done: `us-east-2`, the account's home region (see the amendment above) | `terraform.tfvars.example` in both stacks (copy to the git-ignored `terraform.tfvars`) |
| Apply the data and code stacks | Done 2026-11-24 | `backend/infra/`, `backend/scripts/deploy-code.sh`, `docs/runbooks/deploy.md` |
| Signed test request, head and restore calls | Done 2026-11-24 (smoke test) | `backend/scripts/signed-call.sh` |
| Kill-switch tests (idle, alarm path, full cycle, deploy while killed) | Done 2026-11-24, all passed | `docs/runbooks/drill.md`, "Results" |
| $0.00 check in Cost Explorer | Done 2026-11-29: November 1-29, grouped by Service, Charge type excluding Credit (Refund isn't offered: the account has none): total $0.00 across all 10 services (S3, Secrets Manager, Glue, KMS, Lambda, Cognito, DynamoDB, SNS, SQS, CloudWatch). Cost Explorer shows cents, so sub-cent usage can't be seen | `docs/runbooks/account-setup.md` step 4 |
| M6.1 identity spike (Cognito pools, echo Lambda, 403 checkpoints) | Done from the CLI 2026-11-24 | Fail branch: package A, partition key = user-pool `sub` (see "Spike result"); spike stack destroyed |
| Cognito pools in the data stack | Done 2026-11-24 | `backend/infra/data/cognito.tf` |
| Apple sign-in triggers (pre sign-up, custom auth) | Done 2026-11-24; the pool has no users yet | `backend/crates/auth-triggers`, `backend/infra/code/auth_triggers.tf` |
| M6.2 one-year signed upload and capacity check | **Open**: needs a signed-in device. Since `identity_mode = "cognito"`, a CLI call without a family member's ID token is refused, and a synthetic diary would bind the author's account (D7). The first backup from the author's iPhone is the practical check. **Done 2026-12-02 (practical check):** the author's backfill from TestFlight build 12 finished: 65 events, `high_water_seq` 65, all alarms `OK`, no Lambda errors. The one-year volume (about 5,000 events) and the capacity check are still untested | Server code and DynamoDB Local tests done |
| M6.3 drill with command-line traffic | Done 2026-11-24 (the kill-switch tests above) | `docs/runbooks/drill.md` |
| Backup Lambda switched to `identity_mode = "cognito"` | Done 2026-11-27, after the author's first Sign in with Apple and joining `invited`. A CLI call now gets 403 `not_invited`; the 11 synthetic `test#` items are deleted | `backend/infra/code/terraform.tfvars`, `docs/runbooks/deploy.md` "Identity mode" |
| App backup turned on (`BackupConfig.current`) | Done 2026-11-29 (JBN-decision): the endpoint is set, and uploading also needs the user's "Back up this iPhone" switch, off by default, so a simulator's test diary never backs up first (D7) | `Backup/BackupClient.swift`, `Backup/BackupController.swift` |
| M6.4 app upload (sync triggers, status, Back up now) | Built 2026-11-29: `BackupController` syncs at launch, on becoming active, 5 s after a diary change, when the network returns and on Back up now, with `BackupBackoff` retries; the status is shown in Profile. **Exit check passed 2026-12-02:** "Back up this iPhone" turned on with TestFlight build 12 on the author's iPhone, and the backfill finished (author's report) | `Backup/BackupController.swift`, `Features/Profile/ProfileView.swift`, `WorkoutAppApp.swift` |
| M6.5 restore (Restore from backup) | Built 2026-11-29: Settings › My data › Restore from backup downloads and checks every page (`RestorePlanner`), then uses the RESTORE confirmation and `EventStore.restore(from:)`. Restore works on the same iPhone: on 2026-12-02 (build 12), Log out backed up and erased the diary, and signing in again restored it (author's report). **Exit check (G3) passed 2026-12-02:** signing in on a second device restored the same history (author's report, build 12). **Known gap found the same day:** a restore copies the diary's event IDs, so both devices hold the same diary ID and both back up to one partition; see "Two devices after a restore" under Open questions | `Features/Settings/SettingsView.swift` |

**After the M5 gate passes**

1. **M6.1 Identity spike.** *CLI part done 2026-11-24: partition key = user-pool `sub`, package A (see "Spike result").* The Cognito pools and the Apple triggers are live (2026-11-24). The app's sign-in screen and Cognito client are built on `feat/epic1b-app-backup`. The author signed in with Apple on 2026-11-27, joined `invited`, and the backup Lambda switched to `identity_mode = "cognito"` the same day. M6.1 is done.
2. **M6.2 Upload contract.** Head, conditional high-water mark, 409 and 412, stubs. Exit: a signed command-line upload of a synthetic one-year diary is idempotent, and no alarm fires at the production threshold.
3. **M6.3 Drill with command-line traffic.** Lower the threshold to 10, confirm concurrency reaches 0 and calls get 429, confirm the email, re-enable, confirm the alarm re-arms, run a deploy and confirm it does not re-enable the function, put the threshold back.
4. **M6.4 App upload.** `Backup/`, the sync reader, signer, state file, upload loop, status, diary guard, sign-in. Exit: backfill completes and the drill passes with the app.
5. **M6.5 Restore.** Paged fetch, checks, dry-run decode, restore, DiaryCheck, state file. Exit: the "same history" check (G3) passes on a second device.
6. **M7 TestFlight with backup** (to be checked on 2027-01-01, JBN-decision 2026-12-02). First, review project spend limits as an extra hard cap (account-setup runbook). Then the production drill and one calendar month meeting D15. A new 2-week real-use gate starts here (D18): sync and restore write the diary, so they get their own real-world check.

The exact file set for M6.4 and M6.5 is listed as one reviewed change before work starts. Known edits: the sync trigger in `WorkoutAppApp.swift`, a Settings entry in SettingsView.swift (a writer file), and any raw-bytes restore entry in `EventStore.swift`.

## Alternatives

Rejected by the author in the RFC and not reopened: Swift only with CloudKit, backup inside Epic 1, two-way sync, the phone writing to DynamoDB directly (kept as a fallback), the padded single Lambda, Function URL auth `NONE`, sign-in without Cognito, API Gateway, on-demand DynamoDB, the AWS Free plan, and Budgets alone as the cost cap.

Rejected in the D4-D20 decisions:

*   **Raising the concurrency quota and reserving 1** (D4 b). Go-live would wait for AWS, and the kill switch already caps cost. Raising the quota without a reservation is worse: it raises the worst case to about $36 an hour (verify).
*   **SSM "killed" flag, or a deploy role without concurrency permissions** (D5 b, c). More moving parts than leaving concurrency out of the code.
*   **Payload as parsed JSON** (D6 b). Only "the same meaning", not byte-identical.
*   **Writer epoch or install ID** (D7 b, c). More state than a diary ID check needs.
*   **Fast-forward, blue-green merge, replace, or refuse** (D8 b-e). Merge needs `Storage/` changes. Fast-forward stays a possible later addition.
*   **`Meta.lastUploadedSeq` in SwiftData** (D9 d). The store's first migration would end the rollback check, and the pre-migration backup misses the `-wal` and `-shm` files.
*   **Stop on an unstorable event** (D10 b). One event would block backup for good.
*   **Rust `aws-sigv4` through UniFFI, or the AWS SDK for Swift** (D12 b, c). Touches `ffi/`, or adds a large dependency.
*   **SAM or CDK** (D13 a, b). Both need an S3 artifact bucket, and Terraform builds on existing experience.
*   **Restore through a CLI export and AirDrop** (D20 b). Covers "restore onto a fresh phone" only by hand.
*   **Infrastructure deploys from GitHub Actions in slice 0.** Needs remote state, which needs S3, which D15 rules out for now.
*   **Sort key = `seq`.** A second phone's `seq` 1 would overwrite the first phone's history.
*   **Converting event IDs to ULIDs.** Creates a second identity for every event.
*   **A shared envelope crate in `core/` or `ffi/`.** Puts the wire format in protected code. Golden fixtures replace it.

## Open questions

All seven are decided (JBN-decisions 2026-12-01, except question 1). Three rules guide them: never lose workout history; offline logging always works, with or without an account or AWS; AWS stays at $0.00 until monetization.

1. ~~**Sign-in package A or B.**~~ Decided 2026-11-24 by the spike: **A** (the fail branch).
2. ~~**Restoring an incomplete backup.**~~ **Decided: never.** A backup with even one stub is not restored, and there is no "restore anyway" button. A missing `ProgramVersionSaved` could break the rebuild of later events, and a partial diary can look complete. The refusal already gives the number of missing entries and points to Restore from file (`BackupRestoreError.incomplete` in `Backup/RestorePlanner.swift`). Revisit only if the event model can rebuild a diary with gaps safely.
3. ~~**Refresh-token lifetime.**~~ **Decided: 90 days** (`refresh_token_validity` in `backend/infra/data/cognito.tf`; Cognito's default is 30; applied 2026-12-02). Set in Cognito, not in the app. Tokens stay in the Keychain and refresh while valid. When the refresh token expires or is revoked, the app shows "Sign in again". It never interrupts a workout to ask, and logging and export never need a sign-in.
    *   **Refresh-token rotation is deferred.** It is offered only on Cognito's Essentials and Plus plans, and the pool is on Lite (D15). Rotation also needs the app to call `GetTokensFromRefreshToken`, because `REFRESH_TOKEN_AUTH` is refused when rotation is on (`Backup/Auth/CognitoAuthClient.swift` uses `REFRESH_TOKEN_AUTH`). Revisit with the App Store release, after checking that Essentials costs $0.00 at the family's user count.
4. ~~**Distribution.**~~ **Decided: TestFlight first, App Store later**, as separate milestones:

    | | Family beta (Epic 1b, TestFlight) | Public release (App Store) |
    | :--- | :--- | :--- |
    | Sign in with Apple, offline logging, backup, restore | Yes | Yes |
    | Public registration | No | A later decision |
    | Family allowlist (`invited`) | Yes | Revisit before public availability |
    | In-app account deletion (Cognito user and backup partition) | Required before any build goes to Apple review | Yes |
    | Apple token revocation | Required before any build goes to Apple review | Yes |
    | Privacy policy in the app, and what is uploaded and why | Required before any build goes to Apple review | Yes |

    *   TestFlight isn't exempt from the App Review Guidelines. Guideline 5.1.1(v) requires in-app account deletion once an app can create accounts, so deletion, Apple token revocation and the privacy policy can't simply wait until the App Store. Any build sent to Beta App Review (external testers) or App Review must have them. Builds for internal testers only aren't reviewed.
    *   The backend API stays versioned (`/v1/`), so a delete endpoint can be added without redesigning backup.
    *   **Timing (JBN-decision 2026-12-01):** every family tester is an internal TestFlight tester, so no build goes to Apple review yet. Account deletion, Apple token revocation and the privacy policy wait until the first build that will be reviewed: inviting an external tester or submitting to the App Store. When built: Delete account confirms with Apple, then `/v1/account` deletes the partition's backup items, swaps Apple's code for a token and revokes it, and deletes the Cognito user. The Apple key lives in SSM Parameter Store (free), not Secrets Manager. The diary on the phone stays.
    *   **Built 2026-12-02** (code; the backend route is deployed since 2026-12-05 on JBN's request, without the Apple key, so Apple's grant is not revoked yet): `DELETE /v1/account` ("Backend API"), Settings › Account › Delete account, Settings › About › Privacy, `docs/privacy-policy.md`, and the app's privacy manifest (`PrivacyInfo.xcprivacy`). Left before a reviewed build: create the Sign in with Apple key and store it (`docs/runbooks/account-deletion.md`) and deploy again with its key id, test deletion with a throwaway account, host the privacy policy at a public URL for App Store Connect, and answer App Store Connect's privacy questions to match the manifest. **JBN-decision 2026-12-02:** these four wait for the public beta release. For the URL, the repository goes public then and the policy is served by GitHub Pages (free for public repositories); before that switch, check the history for secrets (none are tracked today: Terraform state, `terraform.tfvars` and keys are git-ignored).
5. ~~**Rollback drill.**~~ **Decided: redeploy the previous known-good commit from the laptop**, not a Lambda alias. It reuses the manual deploy and local Terraform state, needs no S3 bucket or alias, and tests the recovery that would really be used. Drill steps:
    1. Record the deployed commit and Lambda version.
    2. Deploy a known-good earlier commit (`backend/scripts/deploy-code.sh`).
    3. Check the Function URL with a signed request, then the head, upload and restore calls.
    4. Redeploy the commit from step 1, and check that the app talks to it.
    *   The drill rolls back code only. It never rolls back the DynamoDB table, deletes data, or reverses an incompatible data-model change.
6. ~~**Family testers.**~~ **Decided: one tester list is the source of truth.** It is a git-ignored file, because it holds personal email addresses. Each tester has one row: a short ID, the Cognito `sub`, the TestFlight email, the TestFlight group (Family) and the alarm email, if any. The list drives three places: the TestFlight group, the Cognito `invited` group, and the SNS alarm subscriptions.
    *   Adding or removing a tester starts in the list, then updates all three places. Never change just one.
    *   Check that the three places match the list before each family beta build.
    *   A small script and a checklist are enough; no provisioning service. The backup partition key stays the Cognito `sub`, never an email (Apple's Hide My Email relays change).
7. ~~**Public launch without "Continue offline".**~~ **Decided: "Continue offline" stays on the launch screen permanently**, including at public launch. Workout logging doesn't need an account, so rule 5.1.1(v) requires it to work without one. Backup is an optional extra.
    *   No account is needed to log, finish a workout or export.
    *   Signing in later never replaces or erases the diary on the phone.
    *   No internet and backup failures never block logging or finishing a workout.
    *   The sign-in screen says backup can be turned on any time in Settings.

8. ~~**Two devices after a restore.**~~ Found 2026-12-02. **Decided (JBN-decision 2026-12-02): A + C**, app only.
    *   **The problem.** The diary ID is the ID of the event at `seq` 1, and a restore copies event IDs, so a restored device holds the same diary ID as the original. Both pass the diary guard (D7) and back up to one partition. If both log after the restore, each makes a different event with the same `seq`. The first upload wins. The second used to get 412, move its cursor past its own unsent entries, show "Backed up", and let Log out erase them.
    *   **A, detect and stop** (`BackupEngine.check(mark:)`). Before trusting the server's mark (on a 412, or on the first sync with a fresh state file), the engine compares the server's entry at `seq == mark` with its own entry at that `seq`. Two forks differ at every `seq` after the fork, so one entry is enough. Same event ID: a lost reply, carry on. Different, or missing on this phone: status "Another device backs up this diary" (`BackupStatus.otherDevice`), `otherDeviceAt` is saved in the state file, and backup makes no more calls. Log out can't erase (only "Backed up" allows it). Erasing the diary deletes the state file and clears it.
    *   **C, backup stays off after a sign-in restore.** The sign-in screen says how many entries were restored, that "Back up this iPhone" is off, and to turn it on in More › Profile and backup if this is now the iPhone they log on.
    *   **Cost.** Finding the server's entry reads restore pages until it appears (about one call per 100 entries; usually near the end, because pages are ordered by event ID). It runs only on a 412 and on a first sync, at most 200 calls a day (D11). A one-year diary (about 5,000 entries) costs about 50 calls. Together with a 50-call restore in the same 5 minutes, that reaches the kill-switch threshold (100 calls in 5 minutes). This is fine at today's sizes; revisit before diaries get that big.
    *   **Not covered:** merging the two histories, or choosing which device wins. A device stopped this way keeps every entry on the phone. Export it, or log out keeping workouts, until a later design adds a way back.
    *   **Follow-up rule (JBN-decision 2026-12-02): one active phone per account.** Status: rule **Decided**; three API choices **Decided** (JBN-decisions 2026-12-04), the rest of the API **Decided** as built (JBN-decisions 2026-12-04, D1 to D4: keep as live; confirmed after it shipped in TestFlight build 16); implementation **shipped in TestFlight build 16 (2026-12-05); backend deployed 2026-12-05T01:10Z**. JBN asked to build it before the M7 check ("finish up 3-8", 2026-12-04), which overrides the earlier "after M7" order: shipping it changes `BackupController.swift` and `AccountSwitch.swift`, so the build that carries it restarts the M7 2-week clock. The backend part is **deployed** (2026-12-05T01:10Z). Against an older backend the app carries on as before: the server ignores the device header, and a 404 from the claim counts as "active".
        *   **No merging, ever.** Two histories are never combined.
        *   **First to save wins (FIFO).** The phone whose entries reached the server first owns the account's history. A later phone's different entries are never uploaded: if phone A saved first and phone B then logs out and backs up, B is refused and A's history stands. (A already does this.)
        *   **One active phone.** An account can't be active on two phones at the same time. When phone B signs in while phone A is the active phone, B is blocked and shown: "This account is active on another iPhone (last backup <time>). Take over? That iPhone stops backing up, and its entries not backed up stay only on it." B chooses Cancel or Take over. Without the tap, A stays active. A lost or broken phone never locks the account, because Take over works at once.
        *   **The old phone after a takeover.** Its status says "Signed in on another iPhone". Backup stops and makes no more calls, Log out can't erase, and its entries not backed up stay on it (Export, or Log out keeping workouts).
        *   **API.** Every part is **Decided**: three choices before it was built and the other four (D1 to D4, "keep as live") after, all JBN-decisions on 2026-12-04. It adds no AWS service and no IAM action (`GetItem` and conditional `UpdateItem` were already allowed), so the $0 rule holds.
            *   **Device ID (Decided: Keychain, choice A of three).** A random lower-case UUID in the Keychain, "this device only" (`DeviceID`; the other choices were the backup state file and `identifierForVendor`). It survives reinstalling the app on the same iPhone and never moves to another iPhone. Sent on every backup call as `X-Pixellift-Device`.
            *   **Server item (Decided, D1: keep as live; no phone name is stored):** `#device` in the user's partition: `device_id`, `claimed_at`, `last_backup_at` (set after each stored batch, only while that device is still active). Account deletion removes it with the partition, from any phone.
            *   **Who is served (Decided).** Once a phone has claimed, `POST /v1/events`, `GET /v1/head` and `GET /v1/events` serve only that phone; any other gets 409 `device_not_active` with `claimed_at` and `last_backup_at`. A build without the header (build 15 and older) is refused too once any phone has claimed (**Decided**: choice A, refuse after a claim). Before any claim, the first phone to **upload** with the header claims ("first to save wins"); builds without it are served as before. Since 2026-12-09 the upload claims only after its head check passes (diary and next batch), so a refused batch never leaves a `#device` item, for example in a partition just deleted.
            *   **Reads never claim (Decided, D2).** Signing in and restoring on phone B doesn't stop phone A: the restore's reads check but don't claim. If A is active, the restore gets 409 and B shows the Take over question. This keeps rule C (backup stays off after a sign-in restore): B affects A only when B backs up or taps Take over.
            *   **`POST /v1/device/claim` (Decided, D3: immediate, no waiting period)** with `{"take_over": bool}`. Without `take_over` it claims only when no phone is active or the caller already is (else 409). With it, the caller replaces the active phone at once and `last_backup_at` is cleared.
            *   **Cancel at sign-in (Decided: choice A).** B stays signed in, nothing is restored, and backup stays off. When B turns backup on, its first upload gets 409, the status says "Signed in on another iPhone", and Profile and backup shows "Take over backup on this iPhone".
            *   **The stop (Decided, D4: no polling).** Take over never deletes the old phone's diary: it stops syncing and keeps every entry. A 409 saves `activeElsewhere` in the state file; backup then makes no calls until Take over clears it (`BackupController.claim(takeOver:)`). Log out can't erase, because only "Backed up" allows it.
            *   **Cost in calls (D11).** One claim call per Take over; no extra call on a normal sync. The server adds one strongly consistent `GetItem` (and one `UpdateItem` after each stored batch) per call.
            *   **Tests.** Backend: `backup` unit tests (first upload claims, reads never claim, no header refused after a claim, take over, deletion clears the item) and `one_active_phone_on_dynamodb_local` for the real condition expressions. App: `OneActivePhoneTests`.

**Order of the follow-up work** (from the decisions above):

1. **Before the next family beta build:** apply the 90-day refresh token (data stack; done 2026-12-02); fill in the tester list and run `backend/scripts/check-testers.sh` (list, script and steps added 2026-12-01: `docs/runbooks/family-testers.md`); run the rollback drill (written 2026-12-01: `docs/runbooks/drill.md`, "Rollback drill").
2. **Before any build goes to Apple review** (not yet: every tester is internal, 2026-12-01): in-app account deletion (Cognito user and backup partition), Apple token revocation, a privacy policy in the app, and a check that the app works fully without signing in. **Code built 2026-12-02** (see open question 4); the no-sign-in check is the UI suite, which runs every test signed out (`-skip-sign-in`). Left, deferred to the public beta release (JBN-decision 2026-12-02): the Apple key, deploy, a throwaway-account test, and a public privacy policy URL (GitHub Pages, once the repository is public).
3. ~~**After the M7 check (2027-01-01):** build the one-active-phone rule.~~ Built 2026-12-04 on JBN's request ("finish up 3-8"), ahead of the M7 check; shipped in TestFlight build 16 (2026-12-05), which restarts the M7 2-week clock; backend deployed 2026-12-05T01:10Z on JBN's request.
4. **Before the public App Store launch:** decide on public registration and the allowlist, test the account lifecycle and the deletion of backup data, and run a full backup, restore and rollback exercise.

## References

*   RFC: [workout_program_importer.md](./workout_program_importer.md). It holds the original 1b guardrail and alternatives.
*   Epic 1 design: [epic1_import_and_offline_logging.md](./epic1_import_and_offline_logging.md). Export, Restore from file and the event store that 1b reuses.
*   Reviewer brief: `concepts_brief.md`. Findings A1-A7 and the code references behind them.
*   Decision record: `epic1b_decisions.md`. D4-D20 with the author's answers.
