# Epic 1b decisions D4–D20

**Brief:** `concepts_brief.md` (same ids, with the reviewers' reasoning). D1–D3 are decided: spike first (see the brief). The user ID becomes the permanent backup partition key, so the spike must settle it before real diary data is uploaded.

**Overarching rule: no spending before monetization.** Design and test locally first. Don't provision AWS resources that could create charges. No remote Terraform state until its cost meets the $0.00 rule (D15). No real diary data until identity is final (D1–D3). Paid infrastructure only when it's funded.

## How to answer

Each decision has an **Answer** line. Write the option letter (for example `a`), `a, but …`, `Discuss`, or your own choice. Leave it blank and I'll ask. Tell me in chat when you're done.

"Suggested" is the option most reviewers backed, with my reason. It's a starting point, not a default; pick what fits you.

---

### D4 · Lambda concurrency on a new account

**What it means:** new AWS accounts often allow only 10 Lambda copies in total, and AWS then refuses to reserve even 1 for one function. The RFC's guardrail ("reserved concurrency 1") can't be set as written. The kill switch (setting 0) still works.

* **a)** Leave the function unreserved. The kill switch sets 0; re-enabling removes the setting.
* **b)** Ask AWS to raise the quota first, then reserve 1. Go-live waits for the quota request.
* **c)** Make concurrency a setting in the infrastructure code, so deploys work either way, and file the quota request on day 1 of M6.

**Suggested:** a. It works on day one, and the kill switch and the budget alarm still cap cost.

**Answer:** a. Leave the function unreserved; the kill switch sets 0, re-enabling removes the setting. Keep the budget alarm and other cost guardrails.

### D5 · What a deploy does while the kill switch is on

**What it means:** if the kill switch has stopped the function and you deploy a fix, the deploy must not quietly switch it back on.

* **a)** Concurrency is never set by the infrastructure code (with Terraform/OpenTofu this needs `ignore_changes`).
* **b)** A stored "killed" flag (SSM) is the single source of truth; the deploy reads it, and a check afterwards fails if it's killed but running.
* **c)** The deploy role isn't allowed to change concurrency; re-enabling is a separate, manually approved workflow.

**Suggested:** a, with the rule "the deploy succeeds, stays stopped, and the summary warns". A deploy that fails while killed would block a hotfix.

**Answer:** a. Never declare `reserved_concurrent_executions` on the Lambda (omitting it is enough, since D4 leaves it unreserved). If it is ever declared, add `lifecycle { ignore_changes = [reserved_concurrent_executions] }`. A deploy while killed succeeds, stays stopped, and the summary warns. Re-enabling is an explicit action.

### D6 · Upload format

**What it means:** what each uploaded event looks like. Restore needs every field the export file has.

* **a)** The existing export-file event (`DiaryFile.Event`: seq, id, type, version, time, time zone), with the payload stored as an exact string, so it comes back byte for byte.
* **b)** The same, but the payload stored as parsed JSON ("the same meaning", not byte-identical).

Either way, add a format name and version (for example `pixellift-backup` v1).

**Suggested:** a. Restore then reuses Epic 1's tested restore unchanged.

**Answer:** a. `DiaryFile.Event` (seq, id, type, version, time, time zone) with the payload as an exact string, plus a format name and version (`pixellift-backup` v1). Reuses Epic 1's restore unchanged.

### D7 · Stopping two diaries from mixing in one backup

**What it means:** an old phone still uploading, logging before you sign in, a shared phone with two Apple IDs, or an iCloud device restore could put two different diaries under your ID. A later restore would then fail.

* **a)** A diary ID (taken from the very first event); at first sign-in, refuse to upload if the cloud already holds a different diary.
* **b)** A server "writer number"; restoring or choosing "Use this iPhone for backup" bumps it, and an old phone gets refused.
* **c)** An install ID per phone; the server accepts only one phone at a time.

Plus, for all: the diary is bound to the first Apple ID that backs it up, so switching Apple IDs is refused.

**Suggested:** a, plus the Apple ID binding. It's the smallest rule that stops a mixed backup.

**Answer:** a, plus the Apple ID binding. Diary ID from the first event; at first sign-in, refuse to upload if the cloud holds a different diary; refuse backup if the Apple ID changes.

### D8 · Restoring onto a phone that already has data

**What it means:** Epic 1 only restores into an empty app. What should happen if you sign in on a phone that already has sessions?

* **a)** Restore only into an empty app, offered on the first-launch screen.
* **b)** a, plus a quick catch-up when the phone's diary is an exact earlier part of the backup.
* **c)** a, plus merging two diaries (needs storage changes).
* **d)** "Replace this phone's diary": automatic export, wipe, relaunch, restore.
* **e)** Refuse, and explain the export, reset and restore steps.

**Suggested:** a. Optionally b later.

**Answer:** a. Restore only into an empty app, from the first-launch screen. No merge, no automatic wipe. Option b (catch-up) is a possible later enhancement.

### D9 · Where "what's already uploaded" is remembered

**What it means:** the app needs a marker for the last event the server stored, so it only sends new ones.

* **a)** A small backup state file in the app's Application Support folder.
* **b)** UserDefaults.
* **c)** The server is the source of truth, and a or b is just a cache.
* **d)** A new field in the database schema (breaks the rollback guarantee; the reviewers advise against it).

**Suggested:** c with a. After a restore or reinstall, the server's answer wins.

**Answer:** c with a. The server is the source of truth; the Application Support state file is only a cache of the last uploaded event. After reinstall or restore, the server wins.

### D10 · An event the server can never store

**What it means:** for example a saved program bigger than DynamoDB's 400 KB item limit. Without a rule, backup gets stuck on it forever.

* **a)** Skip it locally, carry on, and show "1 entry couldn't be backed up"; the app checks the size before sending.
* **b)** Stop and show "Backup problem".

**Suggested:** a.

**Answer:** a. Check size before sending; skip the event, carry on, show "1 entry couldn't be backed up". The event stays in the local diary.

### D11 · Batch size and the daily limit

**What it means:** your first backup sends every event so far. In batches of 25 that's many calls, which could trip the kill switch on day one.

* **a)** Up to about 500 events or 1 MB per call (the Lambda splits them into 25s); keep the 200-calls-a-day ceiling.
* **b)** a, but replace the daily ceiling with "one sync at a time, plus backoff".
* **c)** Keep 25 per call, and exempt the first backup from the ceiling.

Also: should restore calls count toward the limit and the alarm?

**Suggested:** a. Restore calls: count them (simpler, safe at your volumes).

**Answer:** a. Up to about 500 events or 1 MB per call (the Lambda splits into 25s); keep the 200-calls-a-day ceiling. Restore calls count toward the limit and the alarm.

### D12 · Where request signing lives

**What it means:** each request to AWS must be signed (SigV4). Where should that code live?

* **a)** Swift, using Apple's CryptoKit, in a new `Backup/` folder (touches no clock-protected code).
* **b)** The AWS SDK for Swift (large dependency).
* **c)** A separate Rust signer library (may still need an `ffi/` edit, which restarts the clock).

**Suggested:** a.

**Answer:** a. SigV4 in Swift with CryptoKit, in a new `Backup/` folder. No AWS SDK, no Rust signer, no clock-protected code.

### D13 · Infrastructure-as-code tool (pick one)

**What it means:** the tool that creates and updates all the AWS pieces. You wanted one to learn.

* **a)** AWS SAM: close to raw CloudFormation; AWS's own tool for serverless; Rust support through `cargo-lambda` (check it's still supported).
* **b)** AWS CDK (TypeScript): infrastructure written as code; needs Node in CI.
* **c)** OpenTofu/Terraform: works across clouds; needs a state bucket; common in jobs.

Each one needs a small S3 bucket (artifacts or state), so set an expiry on it.

**Suggested:** a for learning AWS itself (you see the CloudFormation underneath); c if transferable skills matter more.

**Answer:** c. Terraform (not OpenTofu), local state during the zero-spend phase. No S3 state bucket yet: new accounts (from July 15, 2025) get credits, not an S3 free allowance. When remote state is approved: a state bucket separate from deploy artifacts, versioning on, no blanket expiry, never expire the current state, expire only noncurrent versions, native locking with `use_lockfile = true`, no DynamoDB lock table.

### D14 · Repo layout

**What it means:** where the backend lives in the repo.

* Folder: `backend/` (the RFC's name) or `infra/`.
* A separate Cargo workspace from the app's Rust code (keeps the shared `Cargo.lock` from touching clock-protected code).
* Shared test files in `contracts/` or `fixtures/diary/`.
* Separate stacks for data (table, pools) and code (Lambda).

**Suggested:** `backend/`, separate workspace, `contracts/`, two stacks.

**Answer:** Suggested: `backend/`, separate Cargo workspace, `contracts/`, two stacks (data: table and related; code: Lambda and deploy resources).

### D15 · What "$0.00" means

* **a)** The invoice total for the first full month after M7, credits excluded.
* **b)** Cost Explorer, credits and refunds excluded, every service at $0.00.
* **c)** Cost Explorer under $0.01 a month (S3 may show fractions of a cent).

Also: turn on Cost Anomaly Detection (free) as an earlier warning?

**Suggested:** b, with anomaly detection on. (c if you'd rather not chase a fraction of a cent.)

**Answer:** b. Cost Explorer, credits and refunds excluded, every service exactly $0.00; fractional cents are not accepted. A charge covered by promotional credits is not free. Stay within Always Free allowances: DynamoDB provisioned capacity (25 GB, 25 RCU, 25 WCU; not on-demand), Lambda (1M requests, 400,000 GB-s a month), CloudWatch (10 standard alarm metrics, 5 GB logs, with log retention set), Budgets (alert-only budgets; at most 2 action-enabled). Cost Anomaly Detection on as an extra warning, not a substitute for billing checks. Any charge: find and remove or disable the resource. Validate billing before provisioning anything.

### D16 · How fast the kill switch reacts

* **a)** The RFC's 1-hour window, firing at 300–500 calls.
* **b)** A 5-minute window, firing at about 100 calls.

**Suggested:** b. It stops a runaway sooner; your normal use is far below 100 calls in 5 minutes.

**Answer:** b. 5-minute window, firing at about 100 calls. Enforced automatically in slice 0: the alarm invokes a separate kill-switch Lambda directly (no SNS in the path), which sets the backup Lambda's reserved concurrency to 0.

Kill-switch implementation requirements:

- The alarm invokes the kill-switch Lambda directly.
- `aws_lambda_permission` for the kill-switch Lambda, limited to the one alarm in this account:

  ```hcl
  principal      = "lambda.alarms.cloudwatch.amazonaws.com"
  action         = "lambda:InvokeFunction"
  source_arn     = aws_cloudwatch_metric_alarm.backup_calls.arn
  source_account = data.aws_caller_identity.current.account_id
  ```

- `treat_missing_data = "notBreaching"`, because the invocation metric has no data while the app is idle.
- The kill switch only changes concurrency on the backup Lambda.

Recovery and re-arming (alarm actions run on state transitions, not continuously while in ALARM):

1. The alarm enters ALARM.
2. CloudWatch invokes the kill-switch Lambda.
3. The kill switch sets the backup Lambda's reserved concurrency to 0.
4. Investigate the cause before restoring service.
5. Manually remove the concurrency setting.
6. Wait for the alarm to return to OK. Removing the concurrency setting does not reset the alarm; the metric evaluation has to.
7. The next transition into ALARM invokes the kill switch again.

Tests:

- [ ] An idle period does not trigger the kill switch (missing-data behaviour).
- [ ] Full cycle: ALARM, concurrency 0, recovery, OK, then a second breach invokes the kill switch again (re-arming).

### D17 · Build the AWS backend during the M5 gate?

**What it means:** "slice 0" is backend only: the IaC stack, a table, a Rust Lambda behind an IAM-gated URL, an error alarm with email, the budget, and a GitHub Actions deploy with a signed test call. It touches no app code, so it wouldn't restart the 2-week clock.

* **a)** Keep "design now, build later" for everything.
* **b)** Build slice 0 during the gate; all app changes wait until after it.

**Suggested:** b. You start learning AWS now at no clock cost.

**Answer:** b, revised scope. Backend-only slice 0 during the M5 gate, without the GitHub Actions deploy. Deploy rules: manual deploys from the laptop, local state, no `terraform apply` from GitHub Actions; CI may run format, validate, tests and build checks only. Reconsider a CI deploy once remote state is approved under D15. M5 protection unchanged: no iOS or protected app code changes, so the 2-week clock keeps running; no real diary data or production backup uploads until D1–D3 is resolved.

Slice 0 checklist:

- [ ] Terraform definitions, local state.
- [ ] DynamoDB table in provisioned mode, within Always Free (25 GB, 25 RCU, 25 WCU).
- [ ] Rust backup Lambda behind an IAM-authenticated Function URL (no separate URL charge).
- [ ] Build the Lambda ZIP locally and deploy it directly with `filename` and `source_code_hash` (direct-upload limit about 50 MB).
- [ ] No S3 bucket of any kind: no deploy-artifact bucket, no remote-state bucket.
- [ ] D16 CloudWatch alarm on the backup Lambda's invocation count (5 minutes, about 100 calls).
- [ ] Separate kill-switch Lambda, invoked directly by the alarm.
- [ ] Kill-switch IAM permission: set reserved concurrency to 0 on the backup Lambda only.
- [ ] Kill-switch Lambda independent of the backup Lambda, so it still runs after the backup Lambda is stopped.
- [ ] D5 still applies: never declare `reserved_concurrent_executions` on the backup Lambda.
- [ ] Manual recovery procedure: investigate the alarm, then remove the concurrency setting.
- [ ] Optional SNS email when the alarm fires (first 1,000 emails a month free); confirm it applies to the account and region first.
- [ ] Alert-only AWS Budgets.
- [ ] Local deploy procedure and a signed test request.
- [ ] Verify every service still shows $0.00 under D15.

### D18 · Does the 1b TestFlight build get its own 2-week gate?

**What it means:** sync and restore write to the diary, so 1b changes clock-protected code.

* **a)** Yes: a new 2-week real-use gate starting at M7.
* **b)** No.

**Suggested:** a.

**Answer:** a. A new 2-week real-use gate starting at M7.

### D19 · Where the 1b design is written

* **a)** A new `docs/designs/epic1b_aws_backup.md` that lists which RFC points it replaces; the RFC stays as it was.
* **b)** Edit the RFC in place.

**Suggested:** a.

**Answer:** a. New `docs/designs/epic1b_aws_backup.md` listing the RFC points it replaces; the RFC stays unchanged.

### D20 · How restore reads the backup

* **a)** In the app: paged downloads through the Lambda (the Lambda always limits you to your own data).
* **b)** You run a command-line query that produces an export file, then AirDrop it and use the existing "Restore from file" (no new read path in the app).

**Suggested:** a. Your success test is "restore onto a fresh phone", which b only covers by hand.

**Answer:** a. In-app paged downloads through the Lambda (limited to the signed-in user's own data), reusing the existing restore where possible. Test restore onto a fresh phone.
