# Changelog

All notable changes to this project are recorded here, newest first.

* The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Entries are grouped by date while Epic 1 is in progress.
* Version numbers start when the first TestFlight build ships.
* The code lives in the private GitHub repository `jessn-dev/PixelLift` (first commit 2026-11-23). Git keeps the line-by-line history; this file stays the readable one.
* How to add an entry: put it under **Unreleased**, in the section for today's date, under one of **Added**, **Changed**, **Removed**, **Fixed** or **Decided**. **Decided** records design decisions that change no file.

## Unreleased (Epic 1 in progress)

### 2026-12-09

* **Backend deployed** (from `main` at `357a728`): the backup and auth-triggers Lambdas carry the fixes below marked "not deployed" (deletion marker and 24-hour hold, claim after the head check, 5-second delete budget, Apple key cooldown, `seq` overflow checks). Plan: 2 functions updated, nothing added or destroyed; IAM unchanged. Check: unsigned-identity call gets 403 `not_invited`, as expected in `cognito` mode.

Fixes from a second code review (flaky logic and flaky tests). Nothing here is released, and the backend changes are not deployed. Releasing these restarts the M7 two-week check: `GuidedSetView`, `HomeView`, `HistoryView`, `ReviewView` and `SettingsView` change.

#### Fixed

* **Core:**
    * A name with a non-ASCII character next to `&` or `,` (`Farmer’s walk`, `45° incline`, `Développé couché & Soulevé de terre`) could crash the exercise splitter. It now compares bytes, never slicing inside a character.
    * CSV: a quote inside an unquoted field (`5" box jump`) is text. It used to start a quoted field and swallow the rest of the row.
* **Backend (not deployed):**
    * Restore reads events with consistent reads, so a restore right after a backup can't miss the newest batch.
    * The batch retry stops when its waiting budget (3 seconds in Lambda) is spent, instead of running past the function's timeout.
    * Claiming a device returns the device it wrote (`ReturnValues ALL_NEW`); the reply no longer reads it again, which another phone could change in between.
    * Sign in with Apple: when fetching Apple's keys fails, the cached keys are used, so a short Apple outage doesn't stop sign-in. A clock change can no longer make the cache look young forever.
    * **Upload and delete races** (review item 3, JBN-decision 2026-12-09: option B, targeted fixes). Each event item now stores its `diary_id`, and restore skips items of another diary, so a batch whose head check raced with a new diary can't make every restore fail. Delete account replaces the head with a deletion marker (`deleted_at`) instead of removing it: for 24 hours (`DELETED_HOLD_MS`) no upload can create a new head, and an upload that finds the account deleted removes the events and device item it wrote and gets 409 `account_deleted`. So a batch in flight, or another phone still signed in, can't bring a deleted backup back. The marker is written with `UpdateItem`, so the Lambda's permissions don't change. Older event items without a `diary_id` restore as before. Tested in memory and against DynamoDB Local; `docs/designs/epic1b_aws_backup.md` updated.
* **App:**
    * Greeting: the day number uses the Gregorian calendar, so a Japanese, Buddhist, Hebrew or Islamic phone calendar gets the same message as everyone else on that date. A negative seed no longer gives a negative index.
    * Backup: Sync now ignores a result that comes back after sign-out or an account switch. The final backup before Log out stops backup only when Log out can go ahead. Making this iPhone the active device goes through the backup engine, so a sync saving its state can't undo it. Turning backup on starts one backup, not two.
    * Sign-in: tokens refreshed for an account that has since signed out are thrown away; only "signed out" counts as signed out, and a network error during refresh is reported as one. When signing in to an empty diary, backup is switched off before the screens show signed in, so it can't start while the restore writes the diary.
    * Delete account: backup is stopped and waited for before the account is deleted; sign-out happens when the result alert closes, not underneath it.
    * Home: an action from a notification or shortcut is handled even when it arrives before the screen appears. The week, greeting and next day reload when the app comes back and at midnight.
    * History: the planned-set totals reload on every diary change, not only when the number of sessions changes (an erase and restore with the same count left the old totals).
    * Finish during the 700 ms lock after logging a set waits for the lock instead of doing nothing.
    * Shared files are imported one at a time: taking the oldest no longer deletes the others still waiting.
    * Web import: HTML entities decode in a fixed order with `&amp;` last, so `&amp;times;` reads `&times;` every time (a dictionary's order used to decide).
    * Readiness: the session's answer is read from its earliest set that has one, not from whichever set a dictionary returned first (progression and the set card).
    * Import review: changing sheets quickly can't leave an older sheet's rows on screen. Diary check: an older check finishing late can't overwrite a newer result.
    * XP preview: each session's date and week come from the zone it was logged in, like the week rings, not the phone's current zone.
    * The copy taken before a store migration includes the SQLite `-wal` and `-shm` files, which can hold recent writes.
    * Restore: if rebuilding the screens fails after the entries are saved, the diary is emptied again, so the next restore attempt isn't refused as "not empty".
    * Skip warm-ups saves all skipped warm-ups in one write.
* **Tests:**
    * UI tests wait for Log set to be enabled before and after each tap, and for the Finish confirmation before tapping it (`logSet()` and `finishWorkout()` in `UITestSupport.swift`).
    * `-reset-store` also clears the app's saved settings, so one UI test's choices don't carry into the next. Launch arguments such as `-weightUnit` still apply.
    * The warm-up UI test types through `enter(_:in:)` and scrolls rows into view. The import review test waits for each row.
    * The daily backup limit test uses one fixed clock and calendar, so it can't fail across midnight. XP tests use a Gregorian calendar in a fixed zone instead of the phone's.
    * New tests: non-ASCII exercise names, a quote inside a CSV field, the retry budget, other phone calendars for the greeting, taking one shared file, escaped HTML entities, and sessions logged in other zones.

* **Third review** (later the same day):
    * Core: the diagnostics bundle's draft holds only the selected sheets. An unselected text-only sheet ("Notes") used to come in as program notes, and an empty sheet list picked a different sheet for the bundle than for its draft. Set counts and rest times from the lifter's text can no longer overflow (an RPE list's total, `x 0 sets`, minutes to seconds, a set count past `i32::MAX`). Recognizer warnings carry their row id. Split superset counts characters, as the app does, so names like `Développé écarté` split at the right member.
    * Backend (not deployed): an upload claims the account for its iPhone only after its head check passes, so a refused batch, such as one queued after a deletion, leaves no device item. Delete account shares one 5-second budget between Apple's revocation and every page's retries, then stops with `more` instead of hitting the Lambda's 10 seconds. Sign in with Apple waits for Apple at most once a minute after a failed key fetch (two 3-second waits passed Cognito's 5 seconds). An upload whose last `seq` would pass `i64::MAX` is refused instead of panicking.
    * Home: an action picked on another tab (+ › Start free session, Start next) loads the diary first. It used to start a second session beside an open one, or say "Load a program first". A date change or a return to the app while a pushed screen covered Home reloads it when that screen closes, and the header reads the reload's time.
    * Backup: waiting for a running sync awaits it instead of checking every 200 ms. A cancelled wait spun on the main thread. Back up now waits for a sync another trigger started while it counted entries, so it no longer reports the old status. A sync refused just before Take over landed runs again instead of showing "another iPhone is active" with no retry.
    * Import: changing sheets saves the draft only when that change is still the newest, so a slow earlier one can't overwrite it on disk, and switching back to the shown sheet drops a change still running. One import runs at a time: file, text, web page and photo imports check `busy`, and a web import no longer clears it partway.
    * Delete account: the sign-out after a deletion no longer depends on the button. It used to be lost when the lifter switched tabs while "Deleting account…" showed. "Back up this iPhone" is switched off only once the backup is deleted. After a failure that deleted nothing it stays on, and backup starts again.
    * Settings › Sign in: Close is hidden while signing in and restoring. Closing then left the sign-in running underneath and lost its alerts.
    * Profile: Back up now and Take over stay disabled from the tap, not only once the card shows.
    * A free session's start is saved with its first set, warm-up skip or activity in one write, so a failed save can't leave an empty open session.
    * History and the week rings count planned working sets only: planned warm-ups were in "of N" but never in the sets logged.
    * Share extension: every shared item is tried, and one that fails to load is skipped. Two shares in the same second are imported in the order they were shared. Recent exercises and lift history break same-time ties by name and session, not by dictionary order.
    * Tests: `logSet()` waits for the set card to move on before waiting for Log set to unlock, and the session logging tests use it. The writer and warm-up UI tests wait for new rows. New tests cover the diagnostics bundle, overflowing counts, the character split, a refused upload claiming nothing, Take over during a sync (it fails without the fix), same-second shares, and working-set totals.

* **Fourth review** (later the same day):
    * Backend (not deployed): a batch whose last `seq` is `i64::MAX` is checked without overflowing, and a head at `i64::MAX` has no next batch. Delete account answers 200 with `more` instead of 503 once its deletion marker is written, also when the time budget or DynamoDB leaves items: the app sends Apple's single-use code only once, and a 503 said nothing was deleted. A batch 1 during the 24-hour hold is refused before it writes or claims anything, and one cut short by a deletion removes what it wrote. Sign in with Apple waits out its one-minute cooldown only when it has cached keys: a cold start whose first key fetch failed refused every sign-in for a minute.
    * Core: saving a reviewed program keeps the import's recognizer and photo warnings for rows the lifter didn't edit (the save never runs them again), and an acknowledged added row is matched by its new id. A row with a recognizer warning shows as unsure.
    * Skipped sets: History counts done sets only (skipping 6 of 10 showed "10 of 10" and a full ring). Last time's weight comes from the newest done set, and a skip no longer stops the program weight from being offered.
    * Correct on a skipped planned warm-up uses that warm-up's target, not the working set at its index or "no longer available".
    * Delete account: leaving More after a deletion finished there signs out.
    * Review: Discard and Save stop a sheet change still running, so it can't write the draft back or swap the rows.
    * Session: Skip warm-ups on a picked exercise goes on to its working sets instead of back to an earlier unfinished exercise.
    * Backup signing pins the Gregorian calendar. The POSIX locale already gave it, so this changes nothing on a phone.
    * Tests: `seq` at `i64::MAX`, photo warnings kept on save, a stuck deletion answering `more`, and skipped sets never standing in for done ones.
    * After the merge (backend, not deployed): a batch the deletion cut short is removed whatever stopped its write, not only when DynamoDB left items unprocessed. The head read is one shared helper (`DynamoStore::head_item`). The delete time budget is 5 seconds (JBN-decision, see Decided).

#### Changed

* Duplicated code removed: Settings uses `AccountSwitch.appVersion`, and the import's two "sheet not imported" report entries share one push.

#### Decided

* **Backend races, review item 3** (JBN-decision 2026-12-09): option B, targeted fixes (diary id on event items, a deletion marker on the head), over leaving them as known limits (A) or DynamoDB transactions (C, which would need batches under 100 events and about twice the write cost). Hold length 24 hours and delete time budget 5 seconds per call: JBN-decisions 2026-12-09 (proposed as 24 hours and 7 seconds; 5 seconds leaves half the Lambda's 10 seconds for the last page and the reply, at the cost of a few more calls for a large diary).

#### Open

* **Take over during an upload** (the claim part of review item 3, not covered by option B): if phone B takes over while phone A's batch is between its device check and its write, A's batch still lands. B restored without it, so B's next batch gets 412 at A's mark, and B's own entries at those `seq` numbers would not be backed up. It needs a take-over within the same fraction of a second as an upload. Fixing it means checking the device in the head update (or a transaction). Not changed.

### 2026-12-08

Built on JBN's request ("build 6-8"), ahead of the M7 check on 2027-01-01 that the three designs named. None of it is released. Releasing any of it restarts the M7 two-week check, because `GuidedSetView` and `ProgramDetailView` change.

#### Added

* **Program reset** (`docs/designs/program_reset.md`, R1 to R4 A and the two follow-up decisions):
    * The program screen has "Start over at Day 1" for the active program, with a confirmation: "Your next workout will start at Cycle 1, Day 1. Your workout history will not be deleted."
    * It writes the same `VersionActivated` (mode `startOver`) as "Make active, start at Day 1". The rotation now restarts the cycle count too (Cycle 1), and a switch scheduled for another version stays pending.
    * The button is greyed out while a workout is open, with "Finish or end your current workout before restarting this program."
* **Warm-up sets in programs** (`docs/designs/warm_up_sets.md`, W1 to W5 and the three requirements):
    * Program text: `Squat - warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg`. The core marks warm-up groups (`warm_up` on a set group; older programs read unchanged) and writes them back first. A warm-up has reps or a time and an optional weight only.
    * Workout: planned warm-ups come first on the set card ("Warm-up 1 of 2"), log as warm-ups, never count as sets, and have "Skip warm-ups". Warm-ups have their own numbering, so a working set's "Last time" never reads a warm-up.
    * Weight: the last planned warm-up of the exercise at the same position, else the program's. A warm-up added from the menu is never read as a planned one.
    * Write a program: a "Warm-up sets" section with its own rows.
* **Automated progression** (`docs/designs/automated_progression.md`, Q1 B, Q2 to Q6 A, rules 1 to 6):
    * Tap an exercise on the program screen to choose None, Linear, Top set or Rep total, the step (default 2.5 kg or 5 lb, any multiple of 0.5) and an optional deload (off by default; 10% after 3 missed workouts). The sheet shows the rule as a sentence and a preview ("Next time: 102.5 kg if every set reaches 10 reps").
    * The rule is kept in the diary as a new `ProgressionRuleSet` entry per program and exercise; the newest wins and None clears it. Older builds keep it as an unknown entry. The program never changes.
    * During a workout, set 1 of an exercise with a rule shows the rule's result with its reason in place of the heavier suggestion, and "Use 100" restores last time's weight. An increase needs an RPE on every set read; pain or Low readiness holds it back. A Low readiness workout isn't a miss; a pain-flagged workout neither counts nor ends the deload streak.
* Tests: rotation and projector tests for the reset, unit tests for warm-ups (plan, identity, matching by position, corrections) and progression (each rule, the deload table, pain and readiness, the diary entry), and UI tests for all three.

#### Changed

* **Duplicated code removed** (no behaviour change):
    * Core: the two header-table recognizers share the header search, the banner and header rows, cell text and the confidence count (`core/src/recognize/table.rs`, new). The program grammar and the fallback recognizer share the split at a trailing weight number.
    * Backend: `write_all` and `delete_all` share one batch-and-retry loop, `write_batch` and `delete_batch` share the `BatchWriteItem` call, and the three conditional updates share their "condition failed" handling. Not deployed.
    * App: `AuthState` reads the stored tokens in one place, the backup client's two GET calls share their request and status check, and the exercise lists share one name filter.
    * Tests: the backup event generator is one file used by the unit and DynamoDB Local tests; UI tests share launching, the debug program, relaunch and resume, and writing a program (`WorkoutAppUITests/App/UITestSupport.swift`).
    * Left as is: the two JWT test helpers. They sign different claims with different rules in two crates, and sharing them would need a new test-only crate.

### 2026-12-07

#### Decided

* **Warm-up sets in programs** (JBN-decisions W1 A, W2 B, W3 A, W4 A, W5 A; `docs/designs/warm_up_sets.md`, new):
    * Syntax: `Squat - warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg`.
    * Weight: the program's the first time, then the lifter's history.
    * Workout: planned warm-ups first on the set card, logged as warm-ups, with "Skip warm-ups".
    * Write a program: a "Warm-up sets" section with its own rows.
    * When: after the M7 check on 2027-01-01, with program reset and automated progression.
* **Three implementation requirements** (JBN, 2026-12-07): warm-ups stay distinguishable from working sets everywhere; a previous warm-up weight is matched by exercise and warm-up position; changing a planned warm-up never changes a logged warm-up or history.

### 2026-12-06

#### Decided

* **A weight per set in program text** (JBN-decision, option A of three): a weight list after `@` or `at`, like the RPE list: `Squat - 3 x 5 @ 100, 105, 110 kg`, `Bench - 3sets 8,6,4 @ 60, 70, 80 kg`. One weight stays `@ 100 kg`. Rejected: parts joined by `+` (B; `+` already means a drop set) and `5@100` inside the reps list (C). Recorded in `docs/designs/universal_import_direction.md`, decision 7.
* **Item 12 not built:** a Rust tool that recomputes the golden diary numbers would be a second copy of the rules, which the 2026-12-02 JBN-decision rules out ("No script computes them"). Dropped from the work list.

#### Added

* **Core grammar:** `@ 100, 105, 110 kg` gives each working set its own load (`core/src/grammar/prescription.rs`). One working group splits into one set per weight; a different set count is a warning and the list wins. Groups that are already one per set (a reps or RPE list) take the weights in order; a count mismatch there is an error ("3 weights for 2 set groups; write one weight per set"). Drop sets get none. A reps list without `@` is never read as weights. Four new tests.
* **Write a program:** each set row has its own weight field (`writerSetWeight-N`); Add set copies the last row's reps and weight. Equal weights write `@ 100 kg` as before, different ones write the list. Some sets with a weight and some without shows "Add a weight to every set, or leave them all empty." Drafts saved by build 17 (one weight per exercise) load with that weight on every set. Four new unit tests; the UI test types three weights.
* **`docs/runbooks/one-active-phone-test.md`:** a by-hand test of Take over on two iPhones (item 3), with expected screens and log outcomes per step.
* **`docs/runbooks/public-beta.md`:** the checklist for the first external TestFlight build: three open questions for JBN (beta before the M7 gate, backup for external testers, a privacy contact address), nine steps with owner and status, and draft notes for Beta App Review. Store assets left out on request.

#### Changed

* **`backend/scripts/signed-call.sh`** (item 4): a POST to a route (`POST /v1/device/claim '{"take_over":false}'`, or `@file`) sends that body (default `{}`), where it used to read the route as a file path. `PIXELLIFT_DEVICE` sends `X-Pixellift-Device`; a claim without it gets a new random id, printed. Checked live: HTTP 403 `not_invited`, the expected answer in `cognito` mode. `docs/runbooks/deploy.md` shows the claim call.

No writer file changed: the M7 gate still runs from build 16.

### 2026-12-04

#### Released: TestFlight build 17 (version 1.0, commit `ae93e0d`)

* Uploaded by `release.yml` run #17 (2026-12-05T05:13Z) on the GitHub-hosted `xcode-27` runner.
* Contains PR #65: the "Write a program" form (option B) and the fix for its Link tab; the automated progression design (Proposed, no code).
* **The M7 gate does not restart.** The nine confirmed writer files have the same checksums as in build 16; only `ImportTextView.swift`, `WorkoutAppApp.swift` and the new form, draft and test files changed. The gate still runs from build 16 and can pass from 2026-12-19.
* E6 checksum inventory for this build:

#### TestFlight build 17 (2026-12-05T05:13Z)

Write a program: a form with days, exercises and one row per set (Programs › New program › Write your own)

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
c25105876a89b85b02dc6d721191af946f8c085219c68d5b1905aa2677b4f2fe  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
4b119b11020467dc05872e458023cc1cbf034670be4303c13f1d109d1cf93d09  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
0a25bea4eb0d093a38edd90074dcf7da7d230e5de0035f5ab32551f25628241f  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
fb6cf27531ca3f0e371ef335625c08c3c039f8fb8247a4b239b4e2c4cc8ba78a  core/src/lib.rs
703ffa888ac69127a334c3dba038c859fe0a4e56894259917ce1b13d5bded26e  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
b48f5935b6297757725d43c9216a3ed659bccc1619f255465e3a22ab9fc3c3e7  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
c4cef231cc9f6e2bbb0f90c9ee1bf7b562cb0a53ed39336a0bc32c041376ee8e  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
7e0d10422596bf65237ad3f8b15b010d0e3ebd86b4c346988eaa04423141bf6d  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
484c8f6cd4e397d1c767b73c3bf7ea0cdc6d733a92381c5f7c0993c9489242d7  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
8dc215b7bd3fa87d1b54edf982313dc646f049a3973717b945ee348a3ed70427  ffi/src/lib.rs
3a9beb27a023bcb0a6e23f793c4ed0127fdc6b30ef1abc300ef8b2968a83897e  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
d5d7ca7a8f8ddfbc4f2c6945f88aad68ee56f4d322d0af25f6e8c340330ba33f  ios/WorkoutApp/WorkoutApp/Backup/AccountDeletion.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
f27db82a527429f542e882b1e0ad5fa348043a7a7b96ad7fdb344e4a0d6c3a1d  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
a5c6a932db8330a6cb722f336c930f7a4bf63e2fa56e0c7dace0a9ccb619b55e  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
29ea2db10573f345d5b67145226033ed62a321dd9d84015e4df2ba52126feaa0  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
f3989ceb58f336173bd265366d1f452b8a875fa07daa4088541e5083432914b4  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
83012988fe03fc3de44f08dfea51e7027ab10853eba47fda6a8ed7e3c8941aeb  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
0a980a8f7a4a658deeee1f8e6f43a7c339498a17af0973fc2f6e82e7514dec4d  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
4fa13ad509e934998503863921c9339bda30e1b21622dd4da703901cfeadd44f  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6799bda3e94d5152e432c2585ccde1d19cb57012e64fcb9030fecc7c1c6da296  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
b8b8235f1ae0d9ffbebf8fd581da119a4563ac5bff2e312f904a0915274fc56f  ios/WorkoutApp/WorkoutApp/Backup/DeviceID.swift
8ce0a627a6074d5a44949dfa1cb5d449e3c19b489bc4c688a69965dbdf6ec866  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
aa1511df725bb758d72c7465f9bc7a897f17b636f677709c0e5a56721db0a0b4  ios/WorkoutApp/WorkoutApp/Backup/TakeOver.swift
ef165576cff9bb9dbeba9c50f6557dfc85370568cfdc3312d7b07b466a7b7664  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
b7e299b6e48996e9178db99ef10891fa72f55fd4e8af4183550dea2f44d61714  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
388bcbe7beb0b5912095eff251899590ca0d17aced01b232a78b6a5acd4c0127  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
dcccf78392069e2a907271044cc31871e5cb971a1ea45a73c9b70b2f8bc9c72c  ios/WorkoutApp/WorkoutApp/Domain/PickMemory.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
cc2dbb763d8f4b7fe7dac7821a8bdb70280cf33c430e7c26ced0a1e2d61376c1  ios/WorkoutApp/WorkoutApp/Domain/ProgramDraft.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
44a12179dcea55dab8124fe869573cbaf40e6faa17ca54d135dc7d45fc0211cc  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
201b8bd1ca1395e3d78baad7b3af62f8f01768c32845e039cd461239e960fbb1  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
ee2277494f996ed0c52f97caf68d11c0836bbff1caea019f292d739b29869175  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
f48e8cfc759dc5e403756e2ab9a9db395c912b7c303ad7cbd1b09581de2451ec  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
b08069f5e0f7cc8de776785056e31dc7c383605b8082678d34b97190e0590d8f  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
8abb2e1d25ec2b37e9d783c2226e799c17f2f7e15a6f63cb1be588e7e498324f  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
806fad4ae59f6b5851d77e886fa167993266115e12543a32f66d59cfadc75f29  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
c7ab13189a5d6fc6c23049dcc644e80e12a19aecdaff0c23c63cfe5bbd0ef9a5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
73d296fd412ce143044aceddbb70079b1a3b8d559389abec8b6744e1b51ca815  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
d76d19b97c19419c5d845b4d549f2958c1bc32f7e6b8206ca440d250ceb1fed2  ios/WorkoutApp/WorkoutApp/Features/Import/ProgramWriterView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
11835ca1a41d2e3494568bf10b171001e0e07d56da248b82d9918773ba17b357  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
756c5131438f4b817f3778a5f6d979142a1a7aa5d59f7d1f1f41ed803d11b759  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
e58de0398574e77cefb2af6b1394d36732d9c098d5e920ba13d76d99f416a3d6  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
8604329068c0632b964afb8a7194ffe18eb299287b646bdc7fb135e53bb0efb2  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
345b29233fc18ffbf94a65a424da641bfc66d15652a3fd01d21ebdbf4b76fa1f  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
659b64bc1e4d6b45d1e153ae5e1c34e82c99447146d3e825a44f082b47c20d02  ios/WorkoutApp/WorkoutApp/Features/Settings/DeleteAccountButton.swift
729d4e02f35bcef844e2bcc91300a0f214630fdd9bef664a90e578496d73da0d  ios/WorkoutApp/WorkoutApp/Features/Settings/PrivacyView.swift
98a81d0c96eb415413b647daa85aee0bec865bdd56cb56d85be946aeee5b3844  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
11c3af62a75115314d302b6b4f1bdc18f2c83a1a75740d874b5da27728b44714  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
cecd41b220484587b9ed510ce81a5dc9fa747f9e2c2215d59c44799ee56bca95  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
2c9be0cb02221f409550c2a386cbfffd86d54e14cf2a3a0d29e86d4a261b54bc  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
89d6afbdec1a4c46baaf799450d5fa71320803c8bfff2e628282c6b92ce4b247  ios/WorkoutApp/WorkoutAppTests/Backup/AccountDeletionTests.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
3735bb2c1b946535501c5e64c7c01fd4a318353020f6eaf708837d6fbe4b4c9b  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
f53dc8ee993888dfcfa58fe3180e7c2b07e8fb3d69ebd55d9f8cdd81cdc036dd  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
8938512ea61bd550a72f138c4b6af11fe8b7bd9c01c3ce4fbe114b43b47bb22d  ios/WorkoutApp/WorkoutAppTests/Backup/OneActivePhoneTests.swift
30bba22833e8176e818d0c020bead658017d45fab8549c497a8b981453265a29  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
797c778dd5a36bc30ccc0c07a326f842cd19db77b06b749a35991ea7660d15b7  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
e8c7fa14f116bf4ce0a8b31e2bc6229f7d286fe4808effbf58ea7b06417d3adb  ios/WorkoutApp/WorkoutAppTests/Domain/PickMemoryTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
ed19e6ed1004e3f459f00ad33f42b71602378d01428e83043f705d36873f33b5  ios/WorkoutApp/WorkoutAppTests/Domain/ProgramDraftTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
81ca0cb2acff75e550557bf7dac8b2398d31c8d7dba70e66acf74b2cd2ff8306  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
a5e0321e034837c68262d23b0fbbeb92b6e753fb7a9ce6cc04009466bb4f78b6  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
4d2bf5f17b812b8aa2218717cd988b0dff9b92693242ddd8953389653986150d  ios/WorkoutApp/WorkoutAppTests/Domain/WeekStatsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
4202748aa222d7929da540ace80f99c4d6e5ce3dd58f225775116859093c6f0d  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
9989eb1e4c4bf44b8914ab929f90b60a84074e0378659a0c7872a43f9478853a  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ProgramWriterUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
f6f8e2bebff0ab543157a8574c29907223c2368cc9b64e6fca773260858d4079  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

#### Released: TestFlight build 16 (version 1.0, commit `f929939`)

* Uploaded by `release.yml` run #16 (2026-12-05T00:22Z) on the GitHub-hosted `xcode-27` runner.
* Contains PR #63: items 3 to 8 (daily message on Home; each entry's own offset decides its week; free sessions count as gym sessions; one working-set rule in the session screen; Home week bars; one active phone per account with Take over). **The M7 2-week real-use gate restarts from this build**; it can pass from 2026-12-19.
* The one-active-phone parts marked Proposed in [epic1b_aws_backup.md](docs/designs/epic1b_aws_backup.md) shipped before JBN confirmed them; they stay Proposed.
* E6 checksum inventory for this build:

#### TestFlight build 16 (2026-12-05T00:22Z)

One active phone per account (Take over); daily message on Home; WeekStats, gym-session, working-set and WeekBar fixes

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
c25105876a89b85b02dc6d721191af946f8c085219c68d5b1905aa2677b4f2fe  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
4b119b11020467dc05872e458023cc1cbf034670be4303c13f1d109d1cf93d09  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
0a25bea4eb0d093a38edd90074dcf7da7d230e5de0035f5ab32551f25628241f  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
fb6cf27531ca3f0e371ef335625c08c3c039f8fb8247a4b239b4e2c4cc8ba78a  core/src/lib.rs
703ffa888ac69127a334c3dba038c859fe0a4e56894259917ce1b13d5bded26e  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
b48f5935b6297757725d43c9216a3ed659bccc1619f255465e3a22ab9fc3c3e7  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
c4cef231cc9f6e2bbb0f90c9ee1bf7b562cb0a53ed39336a0bc32c041376ee8e  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
7e0d10422596bf65237ad3f8b15b010d0e3ebd86b4c346988eaa04423141bf6d  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
484c8f6cd4e397d1c767b73c3bf7ea0cdc6d733a92381c5f7c0993c9489242d7  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
8dc215b7bd3fa87d1b54edf982313dc646f049a3973717b945ee348a3ed70427  ffi/src/lib.rs
3a9beb27a023bcb0a6e23f793c4ed0127fdc6b30ef1abc300ef8b2968a83897e  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
d5d7ca7a8f8ddfbc4f2c6945f88aad68ee56f4d322d0af25f6e8c340330ba33f  ios/WorkoutApp/WorkoutApp/Backup/AccountDeletion.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
f27db82a527429f542e882b1e0ad5fa348043a7a7b96ad7fdb344e4a0d6c3a1d  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
a5c6a932db8330a6cb722f336c930f7a4bf63e2fa56e0c7dace0a9ccb619b55e  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
29ea2db10573f345d5b67145226033ed62a321dd9d84015e4df2ba52126feaa0  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
f3989ceb58f336173bd265366d1f452b8a875fa07daa4088541e5083432914b4  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
83012988fe03fc3de44f08dfea51e7027ab10853eba47fda6a8ed7e3c8941aeb  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
0a980a8f7a4a658deeee1f8e6f43a7c339498a17af0973fc2f6e82e7514dec4d  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
4fa13ad509e934998503863921c9339bda30e1b21622dd4da703901cfeadd44f  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6799bda3e94d5152e432c2585ccde1d19cb57012e64fcb9030fecc7c1c6da296  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
b8b8235f1ae0d9ffbebf8fd581da119a4563ac5bff2e312f904a0915274fc56f  ios/WorkoutApp/WorkoutApp/Backup/DeviceID.swift
8ce0a627a6074d5a44949dfa1cb5d449e3c19b489bc4c688a69965dbdf6ec866  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
aa1511df725bb758d72c7465f9bc7a897f17b636f677709c0e5a56721db0a0b4  ios/WorkoutApp/WorkoutApp/Backup/TakeOver.swift
ef165576cff9bb9dbeba9c50f6557dfc85370568cfdc3312d7b07b466a7b7664  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
b7e299b6e48996e9178db99ef10891fa72f55fd4e8af4183550dea2f44d61714  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
388bcbe7beb0b5912095eff251899590ca0d17aced01b232a78b6a5acd4c0127  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
dcccf78392069e2a907271044cc31871e5cb971a1ea45a73c9b70b2f8bc9c72c  ios/WorkoutApp/WorkoutApp/Domain/PickMemory.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
44a12179dcea55dab8124fe869573cbaf40e6faa17ca54d135dc7d45fc0211cc  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
201b8bd1ca1395e3d78baad7b3af62f8f01768c32845e039cd461239e960fbb1  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
ee2277494f996ed0c52f97caf68d11c0836bbff1caea019f292d739b29869175  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
f48e8cfc759dc5e403756e2ab9a9db395c912b7c303ad7cbd1b09581de2451ec  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
b08069f5e0f7cc8de776785056e31dc7c383605b8082678d34b97190e0590d8f  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
8abb2e1d25ec2b37e9d783c2226e799c17f2f7e15a6f63cb1be588e7e498324f  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
806fad4ae59f6b5851d77e886fa167993266115e12543a32f66d59cfadc75f29  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
c7ab13189a5d6fc6c23049dcc644e80e12a19aecdaff0c23c63cfe5bbd0ef9a5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
be62adb26610232c1d33033bb3ce242b6ef90ebab3a824bc268902b989a27dd5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
11835ca1a41d2e3494568bf10b171001e0e07d56da248b82d9918773ba17b357  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
756c5131438f4b817f3778a5f6d979142a1a7aa5d59f7d1f1f41ed803d11b759  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
e58de0398574e77cefb2af6b1394d36732d9c098d5e920ba13d76d99f416a3d6  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
8604329068c0632b964afb8a7194ffe18eb299287b646bdc7fb135e53bb0efb2  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
345b29233fc18ffbf94a65a424da641bfc66d15652a3fd01d21ebdbf4b76fa1f  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
659b64bc1e4d6b45d1e153ae5e1c34e82c99447146d3e825a44f082b47c20d02  ios/WorkoutApp/WorkoutApp/Features/Settings/DeleteAccountButton.swift
729d4e02f35bcef844e2bcc91300a0f214630fdd9bef664a90e578496d73da0d  ios/WorkoutApp/WorkoutApp/Features/Settings/PrivacyView.swift
98a81d0c96eb415413b647daa85aee0bec865bdd56cb56d85be946aeee5b3844  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
11c3af62a75115314d302b6b4f1bdc18f2c83a1a75740d874b5da27728b44714  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
cecd41b220484587b9ed510ce81a5dc9fa747f9e2c2215d59c44799ee56bca95  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
1b5bc1752dacddf36ae788de2ff5629cbc312a89711dd3d2d7ea4176b7d3537d  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
89d6afbdec1a4c46baaf799450d5fa71320803c8bfff2e628282c6b92ce4b247  ios/WorkoutApp/WorkoutAppTests/Backup/AccountDeletionTests.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
3735bb2c1b946535501c5e64c7c01fd4a318353020f6eaf708837d6fbe4b4c9b  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
f53dc8ee993888dfcfa58fe3180e7c2b07e8fb3d69ebd55d9f8cdd81cdc036dd  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
8938512ea61bd550a72f138c4b6af11fe8b7bd9c01c3ce4fbe114b43b47bb22d  ios/WorkoutApp/WorkoutAppTests/Backup/OneActivePhoneTests.swift
30bba22833e8176e818d0c020bead658017d45fab8549c497a8b981453265a29  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
797c778dd5a36bc30ccc0c07a326f842cd19db77b06b749a35991ea7660d15b7  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
e8c7fa14f116bf4ce0a8b31e2bc6229f7d286fe4808effbf58ea7b06417d3adb  ios/WorkoutApp/WorkoutAppTests/Domain/PickMemoryTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
81ca0cb2acff75e550557bf7dac8b2398d31c8d7dba70e66acf74b2cd2ff8306  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
a5e0321e034837c68262d23b0fbbeb92b6e753fb7a9ce6cc04009466bb4f78b6  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
4d2bf5f17b812b8aa2218717cd988b0dff9b92693242ddd8953389653986150d  ios/WorkoutApp/WorkoutAppTests/Domain/WeekStatsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
4202748aa222d7929da540ace80f99c4d6e5ce3dd58f225775116859093c6f0d  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
f6f8e2bebff0ab543157a8574c29907223c2368cc9b64e6fca773260858d4079  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

#### Released: TestFlight build 15 (version 1.0, commit `50a5135`)

* Uploaded by `release.yml` run #15 (2026-12-04T22:51Z) on the GitHub-hosted `xcode-27` runner.
* Contains PR #62: NOW carries on from a picked set after a relaunch (option C), and the force-quit UI test fix. **The M7 2-week real-use gate restarts from this build** (JBN-decision 2026-12-04); it can pass from 2026-12-18.
* Does not contain items 3 to 8 (built later the same day, not shipped).
* E6 checksum inventory for this build:

#### TestFlight build 15 (2026-12-04T22:51Z)

Build 15: NOW carries on from a picked set after a relaunch (option C). M7 gate restarts here.

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
c25105876a89b85b02dc6d721191af946f8c085219c68d5b1905aa2677b4f2fe  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
4b119b11020467dc05872e458023cc1cbf034670be4303c13f1d109d1cf93d09  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
0a25bea4eb0d093a38edd90074dcf7da7d230e5de0035f5ab32551f25628241f  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
fb6cf27531ca3f0e371ef335625c08c3c039f8fb8247a4b239b4e2c4cc8ba78a  core/src/lib.rs
703ffa888ac69127a334c3dba038c859fe0a4e56894259917ce1b13d5bded26e  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
b48f5935b6297757725d43c9216a3ed659bccc1619f255465e3a22ab9fc3c3e7  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
c4cef231cc9f6e2bbb0f90c9ee1bf7b562cb0a53ed39336a0bc32c041376ee8e  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
7e0d10422596bf65237ad3f8b15b010d0e3ebd86b4c346988eaa04423141bf6d  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
484c8f6cd4e397d1c767b73c3bf7ea0cdc6d733a92381c5f7c0993c9489242d7  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
8dc215b7bd3fa87d1b54edf982313dc646f049a3973717b945ee348a3ed70427  ffi/src/lib.rs
3a9beb27a023bcb0a6e23f793c4ed0127fdc6b30ef1abc300ef8b2968a83897e  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
d5d7ca7a8f8ddfbc4f2c6945f88aad68ee56f4d322d0af25f6e8c340330ba33f  ios/WorkoutApp/WorkoutApp/Backup/AccountDeletion.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
f27db82a527429f542e882b1e0ad5fa348043a7a7b96ad7fdb344e4a0d6c3a1d  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
a5c6a932db8330a6cb722f336c930f7a4bf63e2fa56e0c7dace0a9ccb619b55e  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
4b8bea7ebc5ef66a1f464fc08cf3eaed63f0669493158d86c6b80cdfd4743210  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
1bf298a65efe895e0c6ca3360c2eca564ba1c42d446ba96434928498f75f18f6  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
260964e7ca1420eb27cd5bcc92f05d18821d4733f4ae996e3dfcfec6dd130c58  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
d28f2025aec51209eb8dfaa17a394dac9d76de4a617552aaac8fce35f234abc2  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
dc3fef2eaee7b391df00242d143beadbb4a2d77743db9c08c746113eb8ddcb14  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6185004e8556b97446483efea224d23f8bd467817a0f5afb7ac738f401941510  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
43d256ef904f02035e17f8819d5f6deb3454b44c2df63f190acd1d6d11d5dc98  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
ef165576cff9bb9dbeba9c50f6557dfc85370568cfdc3312d7b07b466a7b7664  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
b7e299b6e48996e9178db99ef10891fa72f55fd4e8af4183550dea2f44d61714  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
388bcbe7beb0b5912095eff251899590ca0d17aced01b232a78b6a5acd4c0127  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
dcccf78392069e2a907271044cc31871e5cb971a1ea45a73c9b70b2f8bc9c72c  ios/WorkoutApp/WorkoutApp/Domain/PickMemory.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
44a12179dcea55dab8124fe869573cbaf40e6faa17ca54d135dc7d45fc0211cc  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
201b8bd1ca1395e3d78baad7b3af62f8f01768c32845e039cd461239e960fbb1  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
ee2277494f996ed0c52f97caf68d11c0836bbff1caea019f292d739b29869175  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
f48e8cfc759dc5e403756e2ab9a9db395c912b7c303ad7cbd1b09581de2451ec  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
78cf55af5a2d892c57da9a9ec5713961c0488f00faa71d72f72acbe5b04129e5  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
c9e316fb6d1f4ec7f60096d1a09a0c5e9ec14aead8eecdff3c56639f9f73e041  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
0bcc8527c57bb7920a3cad020f48f4960d81c312e64955729bd37ead828a0068  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
c7ab13189a5d6fc6c23049dcc644e80e12a19aecdaff0c23c63cfe5bbd0ef9a5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
be62adb26610232c1d33033bb3ce242b6ef90ebab3a824bc268902b989a27dd5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
11835ca1a41d2e3494568bf10b171001e0e07d56da248b82d9918773ba17b357  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
b64af0884593a6cef890cf67caa654280a6244c33599d2971db2cd60c5f2d7fd  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
803e6f2034c4beba1d38d576f6939e76a50b61273f5404c30f2db22e94ae3d06  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
8604329068c0632b964afb8a7194ffe18eb299287b646bdc7fb135e53bb0efb2  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
345b29233fc18ffbf94a65a424da641bfc66d15652a3fd01d21ebdbf4b76fa1f  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
659b64bc1e4d6b45d1e153ae5e1c34e82c99447146d3e825a44f082b47c20d02  ios/WorkoutApp/WorkoutApp/Features/Settings/DeleteAccountButton.swift
729d4e02f35bcef844e2bcc91300a0f214630fdd9bef664a90e578496d73da0d  ios/WorkoutApp/WorkoutApp/Features/Settings/PrivacyView.swift
98a81d0c96eb415413b647daa85aee0bec865bdd56cb56d85be946aeee5b3844  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
4613a200326655c71b2dd93553ac188439909260f0c89696d46938e746bd315e  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
55a55cfde5c914ebb1dd62bd0619c8a3217804bff36eb035f61896deb673747d  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
1b5bc1752dacddf36ae788de2ff5629cbc312a89711dd3d2d7ea4176b7d3537d  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
89d6afbdec1a4c46baaf799450d5fa71320803c8bfff2e628282c6b92ce4b247  ios/WorkoutApp/WorkoutAppTests/Backup/AccountDeletionTests.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
4b8319739020795c0ed7af13a0ef94657111cc177894caec5f169d75429aed34  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
f53dc8ee993888dfcfa58fe3180e7c2b07e8fb3d69ebd55d9f8cdd81cdc036dd  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
30bba22833e8176e818d0c020bead658017d45fab8549c497a8b981453265a29  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
797c778dd5a36bc30ccc0c07a326f842cd19db77b06b749a35991ea7660d15b7  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
e8c7fa14f116bf4ce0a8b31e2bc6229f7d286fe4808effbf58ea7b06417d3adb  ios/WorkoutApp/WorkoutAppTests/Domain/PickMemoryTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
81ca0cb2acff75e550557bf7dac8b2398d31c8d7dba70e66acf74b2cd2ff8306  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
64e59f360f2750988b3cb474a4d0d7a4bbd4affcb2daed2567d9cef058a02af3  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
4202748aa222d7929da540ace80f99c4d6e5ce3dd58f225775116859093c6f0d  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
f6f8e2bebff0ab543157a8574c29907223c2368cc9b64e6fca773260858d4079  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

#### Released: TestFlight build 14 (version 1.0, commit `2e0bb1d`)

* Uploaded by `release.yml` run #14 (2026-12-04T21:06Z) on the GitHub-hosted `xcode-27` runner.
* Contains PR #61: CI simulator fix, plate "−" taps, restore screen cover, delete account 404 message. **The M7 2-week real-use gate restarts from this build** (JBN-decision 2026-12-04); it can pass from 2026-12-18.
* The first main CI run on iPhone 18 Pro Max passed 14 of 15 UI tests (the 4 that failed on every run now pass). `testLoggedSetsSurviveAForceQuit` failed once there (Log set tapped, the chip didn't move within 5 s) and passes locally; see Fixed.
* E6 checksum inventory for this build:

#### TestFlight build 14 (2026-12-04T21:06Z)

Build 14: CI device fix, plate minus taps, restore screen cover, delete account 404 message. M7 gate restarts here.

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
c25105876a89b85b02dc6d721191af946f8c085219c68d5b1905aa2677b4f2fe  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
4b119b11020467dc05872e458023cc1cbf034670be4303c13f1d109d1cf93d09  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
0a25bea4eb0d093a38edd90074dcf7da7d230e5de0035f5ab32551f25628241f  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
fb6cf27531ca3f0e371ef335625c08c3c039f8fb8247a4b239b4e2c4cc8ba78a  core/src/lib.rs
703ffa888ac69127a334c3dba038c859fe0a4e56894259917ce1b13d5bded26e  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
b48f5935b6297757725d43c9216a3ed659bccc1619f255465e3a22ab9fc3c3e7  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
c4cef231cc9f6e2bbb0f90c9ee1bf7b562cb0a53ed39336a0bc32c041376ee8e  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
7e0d10422596bf65237ad3f8b15b010d0e3ebd86b4c346988eaa04423141bf6d  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
484c8f6cd4e397d1c767b73c3bf7ea0cdc6d733a92381c5f7c0993c9489242d7  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
8dc215b7bd3fa87d1b54edf982313dc646f049a3973717b945ee348a3ed70427  ffi/src/lib.rs
3a9beb27a023bcb0a6e23f793c4ed0127fdc6b30ef1abc300ef8b2968a83897e  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
d5d7ca7a8f8ddfbc4f2c6945f88aad68ee56f4d322d0af25f6e8c340330ba33f  ios/WorkoutApp/WorkoutApp/Backup/AccountDeletion.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
f27db82a527429f542e882b1e0ad5fa348043a7a7b96ad7fdb344e4a0d6c3a1d  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
a5c6a932db8330a6cb722f336c930f7a4bf63e2fa56e0c7dace0a9ccb619b55e  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
4b8bea7ebc5ef66a1f464fc08cf3eaed63f0669493158d86c6b80cdfd4743210  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
1bf298a65efe895e0c6ca3360c2eca564ba1c42d446ba96434928498f75f18f6  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
260964e7ca1420eb27cd5bcc92f05d18821d4733f4ae996e3dfcfec6dd130c58  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
d28f2025aec51209eb8dfaa17a394dac9d76de4a617552aaac8fce35f234abc2  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
dc3fef2eaee7b391df00242d143beadbb4a2d77743db9c08c746113eb8ddcb14  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6185004e8556b97446483efea224d23f8bd467817a0f5afb7ac738f401941510  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
43d256ef904f02035e17f8819d5f6deb3454b44c2df63f190acd1d6d11d5dc98  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
ef165576cff9bb9dbeba9c50f6557dfc85370568cfdc3312d7b07b466a7b7664  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
b7e299b6e48996e9178db99ef10891fa72f55fd4e8af4183550dea2f44d61714  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
388bcbe7beb0b5912095eff251899590ca0d17aced01b232a78b6a5acd4c0127  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
44a12179dcea55dab8124fe869573cbaf40e6faa17ca54d135dc7d45fc0211cc  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
201b8bd1ca1395e3d78baad7b3af62f8f01768c32845e039cd461239e960fbb1  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
ee2277494f996ed0c52f97caf68d11c0836bbff1caea019f292d739b29869175  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
f48e8cfc759dc5e403756e2ab9a9db395c912b7c303ad7cbd1b09581de2451ec  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
78cf55af5a2d892c57da9a9ec5713961c0488f00faa71d72f72acbe5b04129e5  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
c9e316fb6d1f4ec7f60096d1a09a0c5e9ec14aead8eecdff3c56639f9f73e041  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
0bcc8527c57bb7920a3cad020f48f4960d81c312e64955729bd37ead828a0068  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
c7ab13189a5d6fc6c23049dcc644e80e12a19aecdaff0c23c63cfe5bbd0ef9a5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
be62adb26610232c1d33033bb3ce242b6ef90ebab3a824bc268902b989a27dd5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
11835ca1a41d2e3494568bf10b171001e0e07d56da248b82d9918773ba17b357  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
b64af0884593a6cef890cf67caa654280a6244c33599d2971db2cd60c5f2d7fd  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
3f0931b203727e2f86c5ab6b4e48d4ba9e1f780a9f7dc4ebf00078f9c240ed14  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
8604329068c0632b964afb8a7194ffe18eb299287b646bdc7fb135e53bb0efb2  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
345b29233fc18ffbf94a65a424da641bfc66d15652a3fd01d21ebdbf4b76fa1f  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
659b64bc1e4d6b45d1e153ae5e1c34e82c99447146d3e825a44f082b47c20d02  ios/WorkoutApp/WorkoutApp/Features/Settings/DeleteAccountButton.swift
729d4e02f35bcef844e2bcc91300a0f214630fdd9bef664a90e578496d73da0d  ios/WorkoutApp/WorkoutApp/Features/Settings/PrivacyView.swift
98a81d0c96eb415413b647daa85aee0bec865bdd56cb56d85be946aeee5b3844  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
4613a200326655c71b2dd93553ac188439909260f0c89696d46938e746bd315e  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
55a55cfde5c914ebb1dd62bd0619c8a3217804bff36eb035f61896deb673747d  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
1b5bc1752dacddf36ae788de2ff5629cbc312a89711dd3d2d7ea4176b7d3537d  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
89d6afbdec1a4c46baaf799450d5fa71320803c8bfff2e628282c6b92ce4b247  ios/WorkoutApp/WorkoutAppTests/Backup/AccountDeletionTests.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
4b8319739020795c0ed7af13a0ef94657111cc177894caec5f169d75429aed34  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
f53dc8ee993888dfcfa58fe3180e7c2b07e8fb3d69ebd55d9f8cdd81cdc036dd  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
30bba22833e8176e818d0c020bead658017d45fab8549c497a8b981453265a29  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
797c778dd5a36bc30ccc0c07a326f842cd19db77b06b749a35991ea7660d15b7  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
81ca0cb2acff75e550557bf7dac8b2398d31c8d7dba70e66acf74b2cd2ff8306  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
64e59f360f2750988b3cb474a4d0d7a4bbd4affcb2daed2567d9cef058a02af3  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
a699879e6b5d3b337734979626a681dfd7f9df4571e768b408cd56f75fe6236b  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
b2bb29222fe66f1fc2031ca0e30bf171188a0be7a424ae881c10b6535f4288e2  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

#### Decided

* **JBN-decision (2026-12-04): build 15 ships the NOW fix below, which changes `GuidedSetView` (a writer file), so the M7 2-week gate restarts again from build 15.** It can pass 14 days after that upload (about 2026-12-18).
* **JBN-decision (2026-12-04): NOW keeps carrying on from a picked set after a relaunch (option C).** The picked set is saved per session on the iPhone. Option B ("always continue after the last set done") was built and then dropped, because it is Alternative K, which brief D5 rejected: when the bench is taken and the lifter does the pulldowns first, Resume must still open Bench set 1. Recorded in the glance pass design next to the NOW precedence.
* **JBN-decision (2026-12-04): the M7 2-week real-use gate restarts** from the TestFlight build that carries the fixes below. Builds 12 and 13 no longer count toward it. The gate can pass 14 days after that build's upload; M7 is still checked on 2027-01-01.
* **JBN-decision (2026-12-04): build the remaining code items 3 to 8 now ("finish up 3-8"),** ahead of the M7 check. This overrides the "after G-M7" order in the R0b rules, the golden diaries and the Epic 1b design for these items. Shipping them restarts the M7 2-week clock again (items 5, 6 and 8 change writer files); to keep the M7 check on 2027-01-01, the last safe ship date is about 2026-12-18. Not committed, shipped or deployed yet.
* **JBN-decisions (2026-12-04): one active phone per account, three API choices.** (A) A build without a device ID (build 15 and older) is refused once any phone has claimed. (A) Cancel on phone B keeps it signed in, with no restore and backup off; Take over is offered later in Profile and backup. (A) The device ID lives in the Keychain. The rest of the API is **Proposed** (built this way, for JBN to confirm): see the Epic 1b design, open question 8.
* **JBN-decision (2026-12-04): deploy the backend now, including `DELETE /v1/account` (option A).** This ends the 2026-12-02 deferral for the route only. The Sign in with Apple key, the deletion test and the privacy policy URL still wait for the public beta, so a deletion now removes the backup and the Cognito user but leaves Apple's grant, and the app tells the lifter to remove PixelLift under Settings › their name › Sign in with Apple.
* **JBN-decision (2026-12-04): "Write your own" becomes a program form (option B),** with another lifting app's template pages as the reference: days, exercises, one row per set. It writes the program text the core already reads and opens the normal review, so storage, review and Save are unchanged. Editing a saved program in place (option C) was not chosen; it would change `ProgramDetailView`, a writer file, and restart the M7 gate.
* **JBN-decision (2026-12-04): automated progression gets a design first (option D),** not code. The design is Proposed with six open questions; see Added.
* **JBN-decisions (2026-12-04): program reset, R1 to R4, all option A.** "Start over at Day 1" on the active program's screen, with the confirmation "Start program over?" (Cancel / Start over), sets the next workout to Cycle 1, Day 1. It reuses `VersionActivated` with mode `startOver`, which also sets the cycle to 1 (so switching programs no longer carries the cycle number over). History never changes. Built after the M7 check, 2027-01-01. Design: [program_reset.md](docs/designs/program_reset.md); two details stay Open (a reset during an unfinished session; a version switch already scheduled).
* **JBN-decisions (2026-12-04): automated progression, Q1 B and Q2 to Q6 A.** A rule needs an RPE on every set, as Heavier v1 (a missing RPE means no increase); its result is a pre-fill only and the program never changes; rules are kept as a diary event per program and exercise name; each rule has its own step; a deload is optional, off by default, and only a suggestion; a workout started with Low readiness doesn't count as a miss; pain stops an increase. Built after 2027-01-01. Open: whether a pain-flagged workout counts toward the deload streak. Design: [automated_progression.md](docs/designs/automated_progression.md); the effort design notes the two non-goals this supersedes.
* **JBN-decisions (2026-12-04): one active phone, D1 to D4, keep as live.** The server keeps the active phone's random ID, claim time and last-backup time, and no phone name; reads never claim; Take over is immediate; the old phone stops backup calls until Take over and keeps every diary entry. These confirm what shipped in build 16, so nothing changes in the code. [epic1b_aws_backup.md](docs/designs/epic1b_aws_backup.md) now marks every part Decided.
* **JBN-decisions (2026-12-04): the three details left Open.** (1) A pain-flagged workout is left out of the deload streak: it neither adds a miss nor resets the streak, and isn't judged for progression ([automated_progression.md](docs/designs/automated_progression.md), rule 6). (2) "Start over at Day 1" is greyed out while a workout is active, with "Finish or end your current workout before restarting this program." (3) A version switch already scheduled stays pending after a reset and starts at the end of the restarted Cycle 1; a reset never activates it at once ([program_reset.md](docs/designs/program_reset.md)). Both designs now have no Open questions.

#### Fixed

* **UI tests on CI failed on every main run since 2026-12-02. They were not flaky.** The shared setup action took the last iPhone simulator in the list, which on the hosted image is "iPhone Duo", a foldable with a 466 × 678 pt inner screen. On it, the Session back button moves into a side toolbar, the All sets sheet doesn't close on a swipe, and All sets stays off screen. Four tests failed every time: `testUndoRestoresSetAndKeepsOtherDraft`, `testHomeShowsUpdatedNumbersAfterSession`, `testSkippedSetIsPassedOverAndCounted` and `testBrokenProgramNeedsFixesBeforeSaving`. `.github/actions/setup-xcode` now picks iPhone 18 Pro Max (the local test phone), else another Pro Max, else any iPhone that is not a foldable. All four pass on iPhone 18 Pro Max.
* **The plate "−" button took no taps** (TestFlight feedback, build 12). With the plain button style only drawn pixels take taps, and the minus glyph is 1.7 pt tall. Both stepper buttons in `PlatePanel.swift` now take taps across their whole 36 × 32 pt cell. New UI test `testPlateMinusTakesTapsAcrossItsWholeArea` taps near the top edge; it fails without the fix (tap area 1.67 pt). No phone has this fix until the next TestFlight build.
* **The sign-in restore screen drew "Restoring your workouts…" on top of "Welcome back"** (TestFlight feedback, build 13), with the Sign in button still showing. `LaunchGate.swift` now covers the screen while signing in and restoring, with a card that says "Signing in…" or "Restoring your workouts…" and asks to keep PixelLift open.
* **Delete account showed "The server refused the request (404 not_found)"** on build 13. The deployed backend has no `DELETE /v1/account` yet (the deploy waits for the public beta, JBN-decision 2026-12-02). The alert now says deletion isn't switched on in this test build and that nothing was deleted. Deletion itself still needs the backend deploy. New unit test `a404SaysDeletionIsNotOnYet`; 193 unit tests pass.
* **After a picked set and a relaunch, NOW went back to the first set passed over** (TestFlight feedback, build 9: after squat set 1, NOW showed bench press set 3). The pick lived only in the session screen's memory. New `Domain/PickMemory.swift` saves it per session; `GuidedSetView` reads it back on the first reload, saves every change, and forgets it on Finish. New tests: `PickMemoryTests` (2) and UI test `testPickedSetContinuesAfterRelaunch`, which fails without the fix ("Barbell bench press" instead of "Barbell squat"). 195 unit tests and all 10 session UI tests pass. Not in build 14.
* **`testLoggedSetsSurviveAForceQuit` failed on the hosted runner** (main CI after PR #61): the chip didn't reach "Set 2 of 3" within 5 s of the first tap on a fresh store. The test now waits for Log set to be enabled before each tap and allows 15 s for the chip. Passes twice locally.

#### Shipped in TestFlight build 16 (items 3 to 8)

* **Backend deployed 2026-12-05T01:10Z** from main `f929939` with `scripts/deploy-code.sh` steps by hand (tests, `cargo lambda build`, `terraform plan`, `terraform apply`): 0 added, 6 changed, 0 destroyed. New code for the backup, auth-triggers and kill-switch Lambdas; the backup role gains the `AppleKey` statement (`ssm:GetParameter` on `/pixellift/apple-signin-key`, not created yet). Smoke test: unsigned calls get 403, a signed CLI call gets 403 `not_invited` (`cognito` mode), the kill switch is off. The deploy also brings `DELETE /v1/account` live (see Decided).
* **Item 3, daily message on Home.** The header shows `Greeting.dailyMessage()` under the greeting (`homeDailyMessage`).
* **Item 4, each entry's own offset decides its week and date (Q-G8).** `WeekStats` now puts sessions, sets and activities in the local week, and on the local date, of the place they were logged, from each diary record's `tzOffsetMinutes` (new `EntryZones`, `LocalDay`, `WeekStats.weekStart`/`localDay`). Gym sessions count at most one per local date. New tests in `WeekStatsTests`, including the G8a case (logged at +08:00, phone now at −07:00).
* **Item 5, free sessions count as gym sessions (R0b-Q4 Option B).** `WeekStats.isGymSession` drops the program-day condition: a finished session with at least 3 working sets counts. The Home rings and the XP preview change together.
* **Item 6, one "working set" rule in the session screen.** `GuidedSetView` used three local copies of the working-set test; they now call `SetProgress.isWorking`.
* **Item 7, the Home week bars** count working sets only, per local date of each set's own offset, and label days in the given time zone.
* **Item 8, one active phone per account (open question 8 follow-up).**
  * **Backend** (`backend/crates/backup`): a `#device` item per partition; header `X-Pixellift-Device`; new `POST /v1/device/claim` (`take_over`); 409 `device_not_active` with `claimed_at` and `last_backup_at` for any other phone on the three backup routes. The first upload with the header claims, and reads never claim. Account deletion works from any phone and removes the item. No new AWS service or IAM action. Tests: 64 unit, 7 doc and 7 DynamoDB Local tests pass, including `one_active_phone_on_dynamodb_local`. **Not deployed**: until `terraform apply`, the server ignores the header and the app carries on as before.
  * **App:** new `DeviceID` (Keychain) and `TakeOver`; `BackupClient` sends the header and gets `claim(takeOver:)`; new `BackupReply.deviceNotActive`, `SyncResult`/`BackupStatus.notActiveDevice` ("Signed in on another iPhone") and `BackupState.activeElsewhere`, which stops backup with no calls until Take over. The sign-in restore asks "Take over?" when another iPhone is active (Take over restores; Cancel stays signed in with backup off). Profile and backup shows "Take over backup on this iPhone". Log out can't erase while stopped. New `OneActivePhoneTests` (9); 207 unit tests pass.

#### Added (shipped in TestFlight build 17)

* **Write a program** (Programs › New program › Write your own; option B). New `ProgramWriterView` and `ExerciseWriterView` (`Features/Import/ProgramWriterView.swift`) and `ProgramDraft` (`Domain/ProgramDraft.swift`): a program name, kg or lb, days with an optional name, exercises with one row per set (reps like `5` or `8-10`, or a time like `30 sec`), "Add set" copying the last reps, every set to failure, a drop set after the last set, and one weight per exercise. Each exercise shows its program line (`Back squat - 4 x 5 @ 100 kg`) and how the core reads it, using the core's own `previewPrescription`. "Next" opens the review as a new program. The form is kept on this iPhone until the review opens, so closing it by accident loses nothing; `-reset-store` clears it. `ProgramsView` (a writer file) is unchanged: its `ImportTextView(newProgram: true)` now shows the form, so the M7 gate does not restart. Per-set weights and warm-up sets are left out because the program text can't say them yet. Tests: `ProgramDraftTests` (5, including that the core reads every line with no problems) and `ProgramWriterUITests` (form to review to Save).
* **Design: [automated_progression.md](docs/designs/automated_progression.md)** (Proposed, option D). Rule types linear, top set and rep total, an optional deload, and a per-rule step, as a pre-fill like Heavier v1 rather than a write-back into the program. Open questions Q1 to Q6: progression without RPE (the effort design rejected it), pre-fill vs new program versions (My Programs is Locked), where the rule is kept, per-exercise step, deload, and when to build.

#### Fixed (shipped in TestFlight build 17)

* **"Write a program" looked like "Import text or link" and its Link tab saved to the wrong program.** "Write your own" opened the importer with a new title, so it showed the Text and Link tabs and an Import button. On the Link tab, the page was saved as a new version of the active program instead of a new program, because `importWebPage` has no `asNewProgram`. The form above replaces that screen, and "Import text or link" keeps its two tabs.

### 2026-12-03

#### Released: TestFlight build 13 (version 1.0, commit `14f77cd`)

* Uploaded by `release.yml` run #13 (2026-12-03T03:31Z) on the GitHub-hosted `xcode-27` runner. Unit-test gate, archive, signing and upload all passed.
* **JBN-decision (2026-12-02):** the repository is now **public**, and build 13 is released before Epic 1b is finished. Both override the earlier rules (private until the public beta; no TestFlight until the epic is done). Being public also ended the Actions billing block that stopped CI on PR #59.
* Contains PRs #51-#59: two-device backup safety (#51); import of AMRAP / to failure, max reps in a time, "3 x 5+", distances, table PDFs, sheet weights, 5/3/1+ (#52, #53); Delete account and Privacy screens (#54; deletion fails until the backend is deployed); one rule each for week, gym session and working set (#55); the greeting picked once per day (#59).
* #51 changes backup and restore, so this build is the version the M7 2-week real-use check should watch.
* E6 checksum inventory for this build:

#### TestFlight build 13 (2026-12-03T03:31Z)

PRs #51-#59: two-device backup safety (#51); import AMRAP/to failure, max reps in time, 5+, distances, table PDFs, sheet weights, 5/3/1+ (#52, #53); Delete account and Privacy screens (#54, backend not deployed); one rule each for week/gym session/working set (#55); daily greeting (#59).

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
c25105876a89b85b02dc6d721191af946f8c085219c68d5b1905aa2677b4f2fe  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
4b119b11020467dc05872e458023cc1cbf034670be4303c13f1d109d1cf93d09  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
0a25bea4eb0d093a38edd90074dcf7da7d230e5de0035f5ab32551f25628241f  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
fb6cf27531ca3f0e371ef335625c08c3c039f8fb8247a4b239b4e2c4cc8ba78a  core/src/lib.rs
703ffa888ac69127a334c3dba038c859fe0a4e56894259917ce1b13d5bded26e  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
b48f5935b6297757725d43c9216a3ed659bccc1619f255465e3a22ab9fc3c3e7  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
c4cef231cc9f6e2bbb0f90c9ee1bf7b562cb0a53ed39336a0bc32c041376ee8e  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
7e0d10422596bf65237ad3f8b15b010d0e3ebd86b4c346988eaa04423141bf6d  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
484c8f6cd4e397d1c767b73c3bf7ea0cdc6d733a92381c5f7c0993c9489242d7  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
8dc215b7bd3fa87d1b54edf982313dc646f049a3973717b945ee348a3ed70427  ffi/src/lib.rs
3a9beb27a023bcb0a6e23f793c4ed0127fdc6b30ef1abc300ef8b2968a83897e  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
69cd7d572c42ca32c2ab46155a8a9f25cfe447e06d12a3018b080c4b7f295013  ios/WorkoutApp/WorkoutApp/Backup/AccountDeletion.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
f27db82a527429f542e882b1e0ad5fa348043a7a7b96ad7fdb344e4a0d6c3a1d  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
a5c6a932db8330a6cb722f336c930f7a4bf63e2fa56e0c7dace0a9ccb619b55e  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
4b8bea7ebc5ef66a1f464fc08cf3eaed63f0669493158d86c6b80cdfd4743210  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
1bf298a65efe895e0c6ca3360c2eca564ba1c42d446ba96434928498f75f18f6  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
260964e7ca1420eb27cd5bcc92f05d18821d4733f4ae996e3dfcfec6dd130c58  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
d28f2025aec51209eb8dfaa17a394dac9d76de4a617552aaac8fce35f234abc2  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
dc3fef2eaee7b391df00242d143beadbb4a2d77743db9c08c746113eb8ddcb14  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6185004e8556b97446483efea224d23f8bd467817a0f5afb7ac738f401941510  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
43d256ef904f02035e17f8819d5f6deb3454b44c2df63f190acd1d6d11d5dc98  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
ef165576cff9bb9dbeba9c50f6557dfc85370568cfdc3312d7b07b466a7b7664  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
b7e299b6e48996e9178db99ef10891fa72f55fd4e8af4183550dea2f44d61714  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
388bcbe7beb0b5912095eff251899590ca0d17aced01b232a78b6a5acd4c0127  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
44a12179dcea55dab8124fe869573cbaf40e6faa17ca54d135dc7d45fc0211cc  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
201b8bd1ca1395e3d78baad7b3af62f8f01768c32845e039cd461239e960fbb1  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
ee2277494f996ed0c52f97caf68d11c0836bbff1caea019f292d739b29869175  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
f48e8cfc759dc5e403756e2ab9a9db395c912b7c303ad7cbd1b09581de2451ec  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
78cf55af5a2d892c57da9a9ec5713961c0488f00faa71d72f72acbe5b04129e5  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
c9e316fb6d1f4ec7f60096d1a09a0c5e9ec14aead8eecdff3c56639f9f73e041  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
0bcc8527c57bb7920a3cad020f48f4960d81c312e64955729bd37ead828a0068  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
c7ab13189a5d6fc6c23049dcc644e80e12a19aecdaff0c23c63cfe5bbd0ef9a5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
be62adb26610232c1d33033bb3ce242b6ef90ebab3a824bc268902b989a27dd5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
11835ca1a41d2e3494568bf10b171001e0e07d56da248b82d9918773ba17b357  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
b64af0884593a6cef890cf67caa654280a6244c33599d2971db2cd60c5f2d7fd  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
3f0931b203727e2f86c5ab6b4e48d4ba9e1f780a9f7dc4ebf00078f9c240ed14  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
a6b32922392c6267886338b2fca7bffc6a8960677beb519d22948985c1b2f257  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
345b29233fc18ffbf94a65a424da641bfc66d15652a3fd01d21ebdbf4b76fa1f  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
659b64bc1e4d6b45d1e153ae5e1c34e82c99447146d3e825a44f082b47c20d02  ios/WorkoutApp/WorkoutApp/Features/Settings/DeleteAccountButton.swift
729d4e02f35bcef844e2bcc91300a0f214630fdd9bef664a90e578496d73da0d  ios/WorkoutApp/WorkoutApp/Features/Settings/PrivacyView.swift
98a81d0c96eb415413b647daa85aee0bec865bdd56cb56d85be946aeee5b3844  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
4613a200326655c71b2dd93553ac188439909260f0c89696d46938e746bd315e  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
a9361b4b35827aef7f440d5cc471cc920a08fd7a959b95520975709e2127e9aa  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
1b5bc1752dacddf36ae788de2ff5629cbc312a89711dd3d2d7ea4176b7d3537d  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
019b745c0a1541f9a0113a85bc560a8770e8238380028cff6b7a133ba33975c9  ios/WorkoutApp/WorkoutAppTests/Backup/AccountDeletionTests.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
4b8319739020795c0ed7af13a0ef94657111cc177894caec5f169d75429aed34  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
f53dc8ee993888dfcfa58fe3180e7c2b07e8fb3d69ebd55d9f8cdd81cdc036dd  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
30bba22833e8176e818d0c020bead658017d45fab8549c497a8b981453265a29  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
797c778dd5a36bc30ccc0c07a326f842cd19db77b06b749a35991ea7660d15b7  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
81ca0cb2acff75e550557bf7dac8b2398d31c8d7dba70e66acf74b2cd2ff8306  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
64e59f360f2750988b3cb474a4d0d7a4bbd4affcb2daed2567d9cef058a02af3  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
a699879e6b5d3b337734979626a681dfd7f9df4571e768b408cd56f75fe6236b  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
b36b52d3ce656fb62bee62b94ca80d94283ac7a8c9a3f514986306adfff62c6b  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

### 2026-12-02

#### Added (User Profile proposal; 2026-12-02)

* **`docs/designs/user_profile.md`:** a proposal for a UserProfile with a username, an avatar and public RPG information. All Proposed. It lists four conflicts (the brief's no-social non-goal, derived state against a stored snapshot, Apple Guideline 1.2 for user content, honour-based data) and six decisions, UP-Q1 to UP-Q6, each with an example and options. Recommendations: invite-only friends, first name rather than a unique handle, the character sprite as the avatar, vitality and Legacy hidden, a snapshot published by the phone, after R2. Code is Blocked: G-M7; anything other users see is Blocked: public beta.

#### Changed (Home greeting: daily, plus a daily fitness message; 2026-12-02)

* **`Domain/Greeting.swift`:** the greeting is now picked once per local day instead of once per launch. The next build shows this with no Home change.
* **Daily fitness message:** 30 encouraging lines (never shaming, never medical advice), one per local day, changing at midnight. No line repeats until all 30 have been shown. The day number is built from the local year, month and day, because `Calendar.ordinality(of: .day, in: .era)` ignores the calendar's time zone (a new test caught this). 2 new tests; 192 unit tests pass.
* **JBN-decision:** the message goes on Home after the M7 check (2027-01-01), because `HomeView.swift` is frozen until then. Until it's wired in, it doesn't show.
* **Missing name on build 12 (JBN-decision, no code):** Apple shares the full name only on the first Sign in with Apple, and the author first signed in on build 9, before the app asked for it. Fix: iPhone Settings → Sign in with Apple → PixelLift → Stop Using, then Log out and sign in again so Apple offers the name.

#### Decided (golden diaries and R0b-Q1 to Q8; 2026-12-02)

* **JBN-decision:** the author accepted parameter set R, the common setup, golden diaries G1 to G14 as written, and Q-G1 to Q-G10 as recommended.
* **R0b-Q1 to Q8 decided:** vitality target P/2 not rounded; window N = 6; a partly paused or game-off week is left out; free sessions count (and Saturday no longer excluded); 10 XP per missed session counted against P; the deduction never lowers the level or goes below 0, with no debt; Starter on leaving Squire, Advanced level 20, Master level 35; no deload rule.
* **Rules from the golden diaries:** only gym sessions earn per-session XP; a pause ends at 00:00 on `until_date`; the quota is paid in paused or game-off weeks; game-off days are left out of a comeback gap; sessions while the game is off earn XP; only a correction revives a Dead character; Starter appears at the weekly review after the 8th session; each event's own offset decides its week; pauses over 21 days are capped; corrections stand in for backfill.
* **Requirements recorded** (injury protection, no XP farming, deterministic corrections, final death, no program-switch manipulation, gradual recovery, history kept): each maps to an existing decided rule and golden diary. Injury protection is covered by D4; no recovery mode is added.
* **Still open:** R0b-Q9 (preview level at opt-in), Q10 (success-test baseline), new Q11 (confirm the XP, quota, level-curve, comeback, padding and state-band numbers the diaries already use), and the Beat, activity, class and notification numbers. All code stays Blocked: G-M7.
* Amendment 1 updated: XP deduction, vitality target and N, deload and tier thresholds marked decided; Open questions 1, 3, 4 and 5 answered; the backfill test reworded.

#### Added (Epic 2 E2.0.5: golden diary specs draft; 2026-12-02)

* **`docs/designs/pixellift_golden_diaries.md`:** 14 golden diaries (G1 to G14) with hand-worked expected values. They cover steady users, one empty week, six empty weeks and the XP floor, return after a break, pause and game-off, a mid-week program switch, time zones and DST, corrections and Legacy, undo, the single-penalty property, rules version 0 against `XPPreview`, the partial first week, free sessions and a user who never trains. All values use parameter set R (R0b recommendations plus the author's XP proposal) and stay Proposed. They become JSON fixtures in E2.1 (Blocked: G-M7).
* **Ten new open questions (Q-G1 to Q-G10)** came out of working the numbers. Examples: whether non-gym sessions earn Finish and Work XP, whether a pause's `until_date` is paused, whether training revives a Dead character, and whether week membership uses each event's own offset (Swift's `WeekStats` uses the phone's zone today).

#### Changed (RPG review answers: D5 status and the author's XP proposal; 2026-12-02)

* **D5 status corrected:** the amendment had marked the whole XP deduction as Proposed. The author's answers mark the principle as Decided (JBN-decision): a shortfall costs XP as well as vitality. The amendment's Supersedes row S2 and its XP deduction section now say so. The deduction stays not in force until R0b confirms the values.
* **Author's proposal recorded, not decided:** 10 XP per missed session, the balance never below 0 XP, never lowers the level, no XP debt. It is written in the amendment and in R0b-Q5 (as Option D) and R0b-Q6 (as Option A). R0b-Q5 now also asks whether a missed session counts against P or against the vitality target, with a worked example.
* The rest of the answers (D1 to D4, D6, D7, R8, R12) match the amendment as written; no other change.

#### Added (Epic 2 E2.0.4: R0b rules spec draft; 2026-12-02)

* **`docs/designs/pixellift_r0b_rules.md`:** rules v1 for the scorer and the notification planner: shared definitions (week, P per week, gym session, counted weeks, journey), quota, the XP table and level curve, the XP deduction, vitality, comeback, job tiers, class numbers, notifications, deload, the success test, the move from the XP preview, the order of evaluation and the golden diaries it needs. Every number is Proposed. Ten decisions (R0b-Q1 to Q10) each have a worked example, options and a recommendation.
* **`tools/rpg-vitality-sim`:** adds an unrounded P/2 target (`Target::HalfExact`) and a test for it. At 50% adherence it lifts P = 3 from 75 (Wounded) to 83 and P = 5 from 83 to 90.

#### Decided (one active phone per account; 2026-12-02)

* **JBN-decision:** no merging of two histories; the first phone to save wins (FIFO); an account can't be active on two phones at once. A second phone signing in is blocked and offered a confirmed **Take over**; the old phone then stops backing up and keeps its unsent entries. Written in the Epic 1b design, open question 8. The rule is Decided; building it is Blocked by the M7 gate, because it changes diary-writer files.

#### Changed (one copy of each rule; Python for fixtures only; 2026-12-02)

* **JBN-decision:** Python is allowed only for generating test fixtures, and no script may hold a second copy of an app rule. Written in `scripts/README.md`.
* **Vitality sim moved to Rust:** `scripts/rpg-vitality-sim.py` became `tools/rpg-vitality-sim/`, a standalone crate outside the root workspace with 6 unit tests and doctests. It prints the same 60 table rows as the Python version. CI's Rust job now formats, lints and tests it.
* **Spike removed:** `backend/infra/spike/` (the M6.1 echo Lambda and its Terraform; the stack was destroyed on 2026-11-24 and its state holds 0 resources). The record stays in the Epic 1b design and in git history (`02a23a3`).
* **Swift: one copy of each rule** (no behaviour change; 190 unit tests pass):
    * **"Week":** `WeekStats.weekInterval(containing:timeZone:)` is the one local ISO week. `XPPreview` now calls it.
    * **"Gym session":** `WeekStats.isGymSession` is the one rule: finished, program day, at least 3 working sets. The Home rings and the XP preview both call it.
    * **"Working set":** `SetProgress.isWorking` is the one rule: done, not voided, not a warm-up. The workout summary, records, estimated 1RM and recent exercises now call it.
* **Effort report removed:** `scripts/effort-report.py` copied five app rules (working set, corrections and voids, kg/lb, step size, heavier suggestion). JBN-decision: delete now; rebuild on the app's own code when Effort-Aware v1 has tuning data.
* **Left for after the M7 gate:** copies in the protected writer files `GuidedSetView.swift` (three copies of the working-set rule) and `HomeView.swift` (its own ISO-week calendar for the week bars). Editing those files restarts the 2-week clock.

#### Added (Epic 2: PixelLift RPG started, documents only; 2026-12-02)

No app, `core/` or `ffi/` code changed. The build waits for the Epic 1b M7 gate (check 2027-01-01).

* **RPG spec review:** EGM review (stages 5-8) of `docs/PixelLift_RPG_Design_Specification.pdf`. Reports, the review doc and the author's answers are in `docs/reviews/rpg_spec/`.
* **`docs/designs/pixellift_rpg_amendment_1.md`:** amends the RPG brief instead of a second spec. It covers vitality from weekly shortfall, journeys and Legacy (death derived, final only at the next journey), job tiers derived from training, Pause plus user-managed alternative training, game off and on, the Character tab with Legacy inside, and v1 art scope (8 facing directions). It has a Supersedes table and four statuses: Decided, Proposed, Open, Blocked by a gate. The XP deduction and cutting attributes stay Proposed.
* **`docs/designs/epic2_pixellift_rpg.md`:** the work plan. Gates G-M7, G-1b, G-R0b and G-SUCCESS; milestones E2.0 (documents, now) to E2.4 (permanent-death release); first R0b findings.
* **Epic 1 design, round 4 amendments:** A15 `GameEnabled` is now written on every switch-on; new A16 `GameDisabled` and A17 `JourneyStarted`. Specified only; built in E2.1.
* **`tools/rpg-vitality-sim/`:** a standalone Rust crate that simulates the proposed vitality rule, run with `cargo run --manifest-path tools/rpg-vitality-sim/Cargo.toml`. It started as a Python script and was ported the same day, with identical output. First results:
    * death takes exactly N empty weeks on every program;
    * a target of ceil(P/2) keeps 75% adherence Healthy, while a target of P leaves it Wounded for good;
    * a new journey must start with a full window.

#### Added (Epic 1b: account deletion, privacy; 2026-12-02)

Needed before any build goes to Apple review (Guideline 5.1.1(v); open question 4). Built, not yet deployed or used on a phone. Every family tester is internal, so no build needs it yet.

* **Settings › Account › Delete account:** confirms, asks Apple to confirm, deletes the backup and the sign-in, and removes PixelLift from Sign in with Apple. Your workouts stay on the iPhone. If a step fails, nothing after it runs and "Try again" starts over. If Apple's grant can't be revoked, the account is still deleted and the alert says how to remove PixelLift under Settings › your name › Sign in with Apple.
* **Backend `DELETE /v1/account`:** revokes Apple's grant with the fresh authorization code (an ES256 client secret signed with the team's Sign in with Apple key, read from SSM), deletes the head first and then up to 500 events per call; the app repeats it while `more` is true. It uses the role's existing `BatchWriteItem` (still no `DeleteItem` or `Scan`) and only the caller's own partition. The app deletes the Cognito user with Cognito's own `DeleteUser`.
* **Settings › About › Privacy** and `docs/privacy-policy.md`: what stays on the iPhone, what Sign in with Apple and backup store and where (AWS, Ohio), no ads or tracking, 7-day call logs without workout content, how to delete.
* **Privacy manifest** (`PrivacyInfo.xcprivacy`): no tracking; fitness data, user ID, email and name, linked to the account, for app functionality only; required-reason APIs UserDefaults (CA92.1) and file timestamps (C617.1).
* The "works fully without signing in" check is the UI suite: every UI test runs signed out (`-skip-sign-in`).
* Terraform: `ssm:GetParameter` on `/pixellift/apple-signin-key`, and `APPLE_*` settings once `apple_key_id` is set. Runbook: `docs/runbooks/account-deletion.md` (create the key, store it, deploy, test).
* Left before a reviewed build, deferred to the public beta release (JBN-decision 2026-12-02): create the Apple key, deploy, test with an account you can lose, and publish the privacy policy (the repository goes public then, so GitHub Pages serves it for free), pick a contact address, and answer App Store Connect's privacy questions to match the manifest.
* Code: `backend/crates/backup/src/apple.rs`, `lib.rs` (`delete_account`), `store.rs` (`delete_batch`, `delete_all`), `main.rs`, `backend/infra/code/lambdas.tf`, `variables.tf`; app: `Backup/AccountDeletion.swift`, `BackupClient.deleteAccount`, `CognitoSession.deleteUser`, `Features/Settings/DeleteAccountButton.swift`, `PrivacyView.swift`, `PrivacyInfo.xcprivacy`. Tests: backend 91 (3 new handler tests, the client-secret test), iOS 190 (`AccountDeletionTests`).

#### Added (import: table PDFs, weights as notes, 5,3,1+, distance flags; 2026-12-02)

* **Table PDFs:** the app reads a PDF's text two ways: in the order the PDF stores it, and rebuilt line by line from where each piece sits on the page. The core keeps whichever finds more exercises (`parse_pdf_text`). A table PDF that stores each column whole now keeps each name beside its reps and sets. On the sample PDFs, exercises read went from 11 to 27 (3-day strength program), 1 to 17 (6-week functional training) and 25 to 31 (upper/lower 4-day).
* **PDF tables:** `6 - 12` (spaces around the dash), sets and reps in one cell (`Bench Press | 3 6 - 12`), `8e-10e` (reps on each side), a header with reps before sets (`Exercise | # of Reps | # of Sets`), and a timed target in the reps column (`Front Plank | 20-30 sec | 2-3`).
* **Weights (JBN-decision B, 2026-12-02):** a weight in kg or lb after the sets and reps (`Squat 3 x 5 @ 100 kg`, `Row 5 x 5 60kg`, `Deadlift 1 x 5 at 225 lbs`, `Press 3 x 8 @ 40-45 kg`) is now part of the prescription. The first time you log that lift, the weight field starts at the sheet's weight (the low end of a range), converted to your kg/lb setting, with the caption "From your program". After that your own history and the heavier suggestion lead. A percentage (`Bench 3x5 @ 75%`) reads as 3 × 5 with "Weight: 75%" as the slot's note. Before, a line with a weight wasn't read as an exercise at all. Canonical text: `3sets 5 reps @ 100 kg`. Programs saved before this read as before (the weight is optional in the saved program). Spreadsheet weight columns are unchanged.
* **`5,3,1+`:** reads as one set of 5, one of 3, then one set to failure shown as "To failure · at least 1".
* **Photos:** a distance longer than a marathon (42.2 km) is flagged to check against the photo, beside sets, reps and seconds.

#### Fixed

* A distance or AMRAP line with no set count (allowed since #52) needs a name that starts with a capital letter and doesn't end in a joining word (`for`, `every`, `the`, …). Sentence pieces such as "you are on the last 400 m" and "6 x 4 Min AMRAP" stay notes.
* Code: `core/src/recognize/fallback.rs` (`tight_ranges`, `sets_and_reps_in`, `column_order`, `target_only`, `split_weight`, `names_an_exercise`), `core/src/lib.rs` (`parse_pdf_text`), `core/src/grammar/prescription.rs` (`Body::List` with `+`), `core/src/reader/ocr.rs` (`MAX_METERS`), `core/src/model.rs` (`Load`, `LoadUnit`, `SetGroup.load`), `core/src/grammar/prescription.rs` (`trailing_load`), `core/src/grammar/canonical.rs` (`load_text`), `ffi/src/lib.rs` (`parse_pdf_text`), `ffi/src/types.rs` (`Load`), `SetSequence.programWeight`, `GuidedSetView` (`.program` weight source), `TextExtractor.pdfLayoutText`, `ImportFlow`, `CoreBridge.parsePDFText`. Tests: `reads_pdf_tables`, `weights_after_the_prescription`, `weights_round_trip`, `TargetTextTests.programWeightFirstTimeOnly`, `a_list_ending_in_plus`, `implausible_numbers_are_named`, `a_pdf_is_read_the_way_that_finds_more`. 114 Rust tests and 184 iOS unit tests pass.

#### Added (import: to failure, max reps in a time, 5+, distances, Guidelines sheets; JBN-decisions, 2026-12-02)

* **As many reps as possible:** `3 x AMRAP`, `3 sets to failure`, `3 x max reps`, `3 sets reps to failure` and `as many reps as possible` import as to-failure sets ("To failure" on the session card). A time-capped circuit such as `AMRAP 20 min: …` isn't a set target and stays a note.
* **Max reps in a time:** `max reps in 60 sec` and `reps in 60 secs` import as to-failure sets, with "in 60 sec" shown on the card ("To failure · in 60 sec"). You log the reps you got.
* **`N+` sets:** `3 x 5+` imports as 2 sets of 5, then 1 set to failure shown as "To failure · at least 5".
* **Distances:** `4 x 20 m`, `3 x 40 yd`, `120 ft`, `3 sets 30-40 meters`, `5 km`, `1 mile` import as distance targets ("Target 20 m"). You log them as weight × reps (reps: 1, or the number of trips). `m` is meters; minutes are `min`.
* A distance or to-failure line needs no set count (`Yoke walk 120 ft`, `Push-ups to failure`); a bare number still doesn't count.
* **Guidelines sheets:** a text-only sheet beside the program (at most 40 rows, no exercise found, a letter in every cell) imports as program notes, one per row. A line starting "Warm up" or "Rest" is kept as a warm-up or rest rule. The review report says "Sheet 'Guidelines' imported as program notes". Number sheets such as 1RM calculators are left out.
* Canonical text: `3sets amrap`, `4sets 20 m`, `120 ft`. Labeled forms (`3 x 5+`, `max reps in 60 sec`) keep their original text, which reads back the same.
* Code: `core/src/grammar/prescription.rs`, `core/src/grammar/canonical.rs`, `core/src/recognize/fallback.rs`, `core/src/lib.rs` (`is_text_only`), `core/src/assemble.rs` (`note_rows_from_sheet`), `Domain/SetSequence.swift` (`failureLabel`). Tests: grammar and canonical unit tests, `core/tests/text_lines.rs`, `core/tests/packed_day_rows.rs`, `TargetTextTests.failureLabels`. 109 Rust tests and 183 iOS unit tests pass.
* **Programs:** nothing to build. Templates, "Write your own" and the featured-lift picker shipped in #41; keeping the original file and editing in place were decided against (`docs/designs/programs_and_versions.md`).

#### Fixed (two devices backing up one restored diary; JBN-decision A + C, 2026-12-02)

* **The problem:** a restore copies the diary's event IDs, so a second device signed in with the same account held the same diary and backed up to the same place. If both logged after the restore, the second device's backup skipped its own new entries (a 412 moved its cursor past them), still said "Backed up", and Log out there would have erased them.
* **Detect and stop (A):** before trusting the server's mark (on a 412, or on the first sync with a fresh state file), the backup compares the server's entry at that mark with this phone's. If they differ, or this phone doesn't have it, the status says **"Another device backs up this diary"**, backup stops and makes no more calls, and Log out won't erase. A lost reply (the same entry) carries on as before. Code: `BackupEngine.check(mark:)`, `BackupStatus.otherDevice`, `BackupState.otherDeviceAt` (optional, so older state files still load).
* **Backup off after a sign-in restore (C):** signing in on an empty iPhone still restores the backup, but "Back up this iPhone" stays off. An alert says how many entries were restored and to turn backup on in More › Profile and backup if this is now the iPhone you log on.
* **Cost:** finding the server's entry reads restore pages (about one call per 100 entries), only on a 412 or a first sync. Fine at today's sizes; at about 5,000 entries, a restore plus this check could reach the kill-switch threshold (100 calls in 5 minutes).
* **Not covered:** merging two histories or choosing a winner. The stopped device keeps every entry on the phone.
* Tests: `BackupEngineTests.aSecondDeviceThatForkedStopsAtThe412`, `aForkedDeviceWithAFreshStateFileStopsAtTheHead`, `aDeviceBehindTheServerIsAnotherDevice`, `BackupStateFileTests.anOlderFileStillLoads`. 182 unit tests pass.

#### Decided (M7 waits until 2027-01-01; JBN-decision, 2026-12-02)

* M7 (review the project spend limits, the production drill, a calendar month at $0.00, the 2-week real-use gate) is checked on 2027-01-01.

#### Verified (M6.5: restore on a second device)

* **M6.5 exit check (G3) passed:** signing in on a second device restored the same history (author's report, TestFlight build 12).
* **Gap found and fixed the same day:** see "Fixed (two devices backing up one restored diary)" above.

#### Changed (refresh token 90 days, applied)

* Applied the data stack: the Cognito app client's refresh token now lasts 90 days (`refresh_token_validity`, plan: 1 change in place, nothing else). Tokens issued before today keep their 30-day expiry; the next sign-in gets a 90-day token.

#### Verified (backup and restore on TestFlight build 12, author's iPhone)

* **M6.4 exit check passed:** with "Back up this iPhone" turned on, the backfill of the author's diary finished. This is also the practical check for M6.2 (the first real upload).
* **Checked from the CLI (2026-12-02):** all 7 alarms `OK` with no state change in the last 48 hours; the backup Lambda has no concurrency reservation (kill switch not tripped); no errors in its logs in the last 24 hours. The table holds one partition with 66 items: 65 events plus the head, `high_water_seq` 65.
* **M6.2 capacity is not exercised:** 65 events is far from a one-year diary (about 5,000 events), so the throttling and backoff path under a large first backup is still untested.
* **Log out and sign in again:** Log out backed up and erased the diary, and signing in restored it on the same iPhone.
* Still open for Epic 1b: M6.5's exit check (G3, the same history on a second device), then M7.

#### Released: TestFlight build 12 (version 1.0, commit `10e4b85`)

* Uploaded by `release.yml` run #12 (2026-12-02T02:47Z), the first build from a GitHub-hosted runner (`xcode-27`, Xcode 27.2). The build number is the run number: run #10 was cancelled (it was queued on the laptop runner) and run #11 was an export-only check, so the build after 9 is 12.
* Contains everything merged since build 9: Log out backs up and erases, sign-in restores, the Apple name, the Home greeting, the backup progress card; plate entry; the Athletic Blue redesign; My Programs, the new tab bar, the History calendar, estimated 1RM; the Add exercise sheet (recent and program exercises); the + menu as a sheet; web, photo and text imports find the exercise in each line; named backup errors.
* Checked in the export-only run #11: signed with Apple Distribution (team `YV77HKFXAP`); the app has Sign in with Apple and the App Group, the share extension has the App Group.
* E6 checksum inventory for this build:

#### TestFlight build 12 (2026-12-02T02:47Z)

Build 10: Log out backs up and erases, sign-in restores, Apple name, greeting, backup progress card; plate entry; Athletic Blue redesign; My Programs + tab bar + History calendar; Add exercise sheet; + menu sheet; web/photo/text import finds exercises per line; named backup errors. First build from a GitHub-hosted runner.

Confirmed writer/builder files (`store.append(`, `store.restore(`, `store.rebuild(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift`

<details><summary>Checksum inventory</summary>

```text
d9dcbaaa6069b33287bdd1a5cca782e2c16f466b49600f478ac456a31912431d  Cargo.lock
24b8a6bcf4632801398aeeb1c6389e022a5a9f1e650e101dd43f9dfe3619aedf  Cargo.toml
ae842caede5bd64c3c79840057bf6ac68b689b1a929ebd8589985c309fa5b9a3  core/src/assemble.rs
407deeef3a675815520b902fad5685852aec6b79c645f73d8ac9775e58568b98  core/src/codec.rs
bf374ca5320bbcf15a52ccd5a4d8a51250e4b51c76ca265a003305bd05a7e832  core/src/diagnostics.rs
96a0fb4c067d2dc4ff8d8d744961b9e33b84a281d98c2290962b2244bd7b2b22  core/src/error.rs
d7a2cc8419bb32750d45214255ebedac9a8ec84e0cd74284e39f5a2321b162db  core/src/grammar/canonical.rs
8f0b0a01d50f5c867ebb6bd1986fa2b1b50c44fb7d389431392ac4a971c727d6  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
4340fec347f323380894ff599a250192d40677c5e2119d1097e923728d85b221  core/src/grammar/prescription.rs
3e087ba8f52f1b5ae25097ffd13459a5bf11c38b2b32beee3aec58b7b597e8cf  core/src/grid.rs
c6a9e95f0027315857a45f358c22d47fc51b07d33c6ff94bf43de98fd0b57613  core/src/lib.rs
361875bec9ad90a4abb0935d57fc8531ebfe2cdd740daa7b8277bd0b8ee4ac68  core/src/model.rs
82549467febad4be5c656eb628b63c48cc28aa6a243b39a99475297586cf4b78  core/src/preview.rs
08c84ce4483406bd518b105f1d9688f8e9fdad00099e0bc5a05bc4f712b204b4  core/src/reader/mod.rs
d3eb1b16deda8d03623874ed731699a1f2a3b5e39bf0a753d65e1924390630cd  core/src/reader/ocr.rs
459049c5207b4040abbbc2b2c2c61d7423c19fa4802f5fde5d2a7f1f4dbdf2d9  core/src/reader/text.rs
9f5175b92dc318a2cab19e18fc15193c3551187acb473eebec500dc304ec9704  core/src/recognize/fallback.rs
e6ae9a0f272af87076c6a1bbcbb3b07b4b36d13cd15b545eb185b99d64837cc9  core/src/recognize/header_table.rs
b3ca8a22082884aaae174cfc0f237d908d33ff8b4769a67695de0aa8ac1326aa  core/src/recognize/mod.rs
7a15bae0ddd3d3de547933b0dde2aff9e4ba676bf9e764226d7d38757f889b1b  core/src/recognize/packed_day_rows.rs
e348f66f4d96583ac00e085026767052fa44911571c6d056181ec6122d92cfc8  core/src/report.rs
e99aa51f52caa47dfd96de451a84bb44fe36f9e74e4415f3d32afb9f266d19e7  core/src/rewrite.rs
a24088c90c3985f3e76a5070247135a207a3bab3b78b70ef058256ce4421e0f2  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
23a90720350aaa1cc9206f7074975eb1a2249299fe9c27b35022f097ddbd329d  core/tests/csv_import.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
528d6ab7bdca0a5e9f3d02661d9366e0b8bb7d86c93bd723469e5ce83faa85d2  core/tests/packed_day_rows.rs
3d445a81eeba566ccaee342423c73abe74945128cf63f0244bfbb05c39038749  core/tests/personal_xlsx.rs
ade0d1ddc1ce6dc629f7a9b02ad95e7d96f0ad885384a08e452d22374131ba63  core/tests/text_lines.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
a69b16128cd0ed831e3d15700f21c777b69b3a8ecacf1e8d7b4a7c17e9cae316  ffi/src/lib.rs
d4ceea3080ca718e3a423653f764c656f166ba07c8b8ee022dc54d0736c4874c  ffi/src/types.rs
f007b5d4a891a5da675afbae2910336e2a6bc022d808b7befec4b923f66d1ab9  ios/WorkoutApp/PixelLiftShare/ShareViewController.swift
b84033ac97e28aeb6dfd885b5a97716a115cfd75f2ccc0bc2514a3d8c1d6b91f  ios/WorkoutApp/WorkoutApp/Backup/Auth/AppAuth.swift
1bb31ca23cac14439c4624c841fdb1d7d42a720d3e338b9d16c404dd30e5b1b2  ios/WorkoutApp/WorkoutApp/Backup/Auth/AuthState.swift
a247693a79f79a8d257c6adccef292dfeef41078aec82e1b0e8f08e64ce4c982  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoAuthClient.swift
7cf3126694b8cd6032ec9e04570d44485a2921997d4783c393ecf671651317a6  ios/WorkoutApp/WorkoutApp/Backup/Auth/CognitoSession.swift
a3da63575715ace1f3211e037c5c7d4de800e8957c4e1d11c56eb10d65ddf396  ios/WorkoutApp/WorkoutApp/Backup/BackupClient.swift
4e07e551e8edbaf037f60e69b51c1e5556523e411677a99003d806063d923a63  ios/WorkoutApp/WorkoutApp/Backup/BackupController.swift
77fd6cb0747d094d37b058b3953e89a7e49f443f8163ad41e1177b034143baba  ios/WorkoutApp/WorkoutApp/Backup/BackupEngine.swift
a43e736a1f6f2ea1b12a57cc6e14c076c8a73f367cd0eaa4d0c64760cdd9e4fe  ios/WorkoutApp/WorkoutApp/Backup/BackupStateFile.swift
49d738f954a21d41425fc1848438174d933e92bfa47185439f78142f13bba356  ios/WorkoutApp/WorkoutApp/Backup/BackupStatus.swift
6185004e8556b97446483efea224d23f8bd467817a0f5afb7ac738f401941510  ios/WorkoutApp/WorkoutApp/Backup/BackupWire.swift
43d256ef904f02035e17f8819d5f6deb3454b44c2df63f190acd1d6d11d5dc98  ios/WorkoutApp/WorkoutApp/Backup/RestorePlanner.swift
913a452d413d9ea2b2103f6bec2673ee4b245224582544b8f3477f964616b378  ios/WorkoutApp/WorkoutApp/Backup/SigV4Signer.swift
80a2f4ff07457d16e2cfd63f8b8c1ca28b1c347871ad618538d357ad471cd6db  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
50a46d3403de141299c4ab9e5f2a98bc3fa19ee789fee267ce07e0b79da1c07c  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
ac044e07cf33047ab5ed815eb558c626724ed93d0b33c86960ccf67224f13f5d  ios/WorkoutApp/WorkoutApp/Domain/Greeting.swift
f2f6d5d9a5899758bee62120f196d56498b3081606e31713f77a9a366dd1e512  ios/WorkoutApp/WorkoutApp/Domain/HeavierSuggestion.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
14e5a99494e624551aa7747148203f8c6f309db194869e27e8edad3adff4e8e7  ios/WorkoutApp/WorkoutApp/Domain/PersonalRecords.swift
ab70047e2b3a52ccd7309e48094c9e32cad08bfee67522eda39935cf0cfe7bff  ios/WorkoutApp/WorkoutApp/Domain/Plates.swift
99baff691d9fcdab23425648b10fe4a94f4b0209bfdcfa11b10e48a11a9298fb  ios/WorkoutApp/WorkoutApp/Domain/ProgramTemplates.swift
48b8a497c67be30ff748439403de67fb2b034d409cd339daa8699b379a588dcd  ios/WorkoutApp/WorkoutApp/Domain/RecentExercises.swift
93771e5b01f099eb26a11ec21f365bec12485173b74f49fb9989e55f5d1ff324  ios/WorkoutApp/WorkoutApp/Domain/RepsLeft.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
8b7158ad37cc372e33e8f4e82a31392bba230fd92cb998a516fcda808bcdfe9a  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
77fc7c7bd23dd84a64c60bd05f4d88a730d43135bc8134248151ecd6994ae517  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
ccd581c4c9d7889032b072791c6f708719ac8403fa723b5325aa689a70d5efdf  ios/WorkoutApp/WorkoutApp/Domain/Strength.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
0a8d2af55c5f07c8436faae6cd6e361d57812bb29d571bc3e2f009c34896bb7a  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
2a1131baa465011760c7f741efc288511d180b42e90341aed5a7539196cf506f  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
09c0275a7f4aca2937052a0e80c2770eab94219975c163c22f56e48db51d6361  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
8f1f927da1f3750bf47079cfdcf4fd4fbcd7339a4c95907377d89bb450d09be0  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
d69dd0188966a059b20114fec929edb057072714ddaeed488f656a972845fc8c  ios/WorkoutApp/WorkoutApp/Features/History/ExerciseRecordsView.swift
bea42b178e30dabf31fe530b94b071a5f1366678ba4e006cf6490ffd61fe78da  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
c6e7e6193917d93a1b1cb3eadff6c04a6b30d7d7b5d70f77a2772e6b99a65532  ios/WorkoutApp/WorkoutApp/Features/History/TrainingCalendar.swift
0bcc8527c57bb7920a3cad020f48f4960d81c312e64955729bd37ead828a0068  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
f691733c323284376c3a34795cf35b81da38163a3fb9a253a2061046ea7668ea  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
58d5e38af545249f2a26ed884be4aaa11616a78dd89dfe4e75811f41ec024f35  ios/WorkoutApp/WorkoutApp/Features/Home/StartActionsSheet.swift
433e6f0c911fb66758b61966345ad43c38c29af981bb76f147daed01b7bea62d  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
be62adb26610232c1d33033bb3ce242b6ef90ebab3a824bc268902b989a27dd5  ios/WorkoutApp/WorkoutApp/Features/Import/ImportTextView.swift
90b8785be103851ab24c02f2d5fa7bc48ad90e84434670e7d48766b748524cd0  ios/WorkoutApp/WorkoutApp/Features/Import/SharedInbox.swift
cd8b3f3b3555d325cfd1561379aff9f87437fa233980af9a9e3ebf4e712ccdbd  ios/WorkoutApp/WorkoutApp/Features/Import/TextExtractor.swift
6958e7554b9c733f6b75c11c6b4ad48f4bdc44d8b93da7615fbf526229e50242  ios/WorkoutApp/WorkoutApp/Features/Profile/BackupCard.swift
b64af0884593a6cef890cf67caa654280a6244c33599d2971db2cd60c5f2d7fd  ios/WorkoutApp/WorkoutApp/Features/Profile/ProfileView.swift
8b50fad43ac2442be16d61bbf4b98dab3c7bcfac4857c728359d767fdb2c7705  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
6d4d544df81e553e80823d425a64a52975416dd93e491ae545e25d40e902bb90  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramsView.swift
2afab9c7898c2cbabf5b538652d6c3b71a62005764dd1b8e9c35ef7b05775696  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
08d757f2f5c3210917a4861f65904a36dec87e913d71053a170fdef683600194  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
0e275d101e095350582bf49299749a3e7fcdf0ebf7cccb081b223f3b725b96a8  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
74686e580098e7e992657256ade7ae7f836bb428b6fa8d7b47fe3b6eb6fff688  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
7af1c615dba4465a5704babd92e6212c5463937e78e4d91d6c06367ee6a47170  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
a6b32922392c6267886338b2fca7bffc6a8960677beb519d22948985c1b2f257  ios/WorkoutApp/WorkoutApp/Features/Session/PlatePanel.swift
763eb20b4c08bf4f5ca3860ead37d9081c05ae4951d911c0f83765a6c664e5cb  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
f0c71b4d59d17b8687eaf1522d53ed3f79b72ef22cd567e6d10d2a23fbc5cdfc  ios/WorkoutApp/WorkoutApp/Features/Session/WorkoutCompleteView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
036e513c15f313f471495ac3984a2ae101c797c393418fa1f7f182b439fb4b63  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
fa5e72e31dbd13ec8ba413c39e036fcf419c235958b2555c0289839d8893b535  ios/WorkoutApp/WorkoutApp/Features/SignIn/AccountSwitch.swift
622eeaac5086a104a508f0903ad392efc72f6553e50081e9c882f675f5a329c9  ios/WorkoutApp/WorkoutApp/Features/SignIn/LaunchGate.swift
23890fa28f77b5aa8ea53aadf7e7166a878bc0576f6c3ee0ccceb2e3d2ce6e92  ios/WorkoutApp/WorkoutApp/Features/SignIn/PixelWordmark.swift
bcf2f3ea507c2d4bb9d1a2f72179538f2af8f887cc0ff6ee2a52c17ecf271543  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInGate.swift
a7b564db116ec7ea819fc62e5c78c2d3c27ba35814ade3e9b246451d185b6921  ios/WorkoutApp/WorkoutApp/Features/SignIn/SignInView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
f2efab3b3cf894c0478b89353d357a3dbab40aed235d5f9de90401f4cf0f99cf  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
82180104f5b49724f683e0e6c5de6c33f4571b3ec8528190479548b88947ed29  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
bd11d69ca90e6ab7f50b0b3ef668611305376e3490041010a801ac1d5566936b  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
6275a65c5c73bc161572cff15a8d325ddb7cc75dd51ad8975151dd50e940d2cc  ios/WorkoutApp/WorkoutApp/Support/Log.swift
dc5d9a87368f0abe58b919d7badab2f2537448c0e2243f6de4d9f1162489b0f9  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
1b5bc1752dacddf36ae788de2ff5629cbc312a89711dd3d2d7ea4176b7d3537d  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
38de2b56d6ed78c9d4ba9ff877f497fd8fdc51e860bc72bb53c3a18c59160d3a  ios/WorkoutApp/WorkoutAppTests/Backup/BackupControllerTests.swift
8ea47f278a5835642cf0e6dde6ca30cc041685b586b9a2873fae61b746a47a26  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTestSupport.swift
62c979527b763a43a442139c88bb1411b87f54ef2786f74804a4642f5f6a9e22  ios/WorkoutApp/WorkoutAppTests/Backup/BackupTests.swift
e1aad01da93bbde10e9d31480a86ca61bafee33285ec9bed4f7b58b43fb36674  ios/WorkoutApp/WorkoutAppTests/Backup/CognitoAuthTests.swift
dcd9f23eb415dc8faa7b9c86f877990b7d5a97a9b56f53237588e805c005f650  ios/WorkoutApp/WorkoutAppTests/Core/CoreBridgeTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/Domain/DiaryFileTests.swift
00f8ff10290d1e61173429b600ff54cfb672fa3d31145d39a04d1a1c41c4ebff  ios/WorkoutApp/WorkoutAppTests/Domain/GreetingTests.swift
10d513765734a664583e73a255087e72a20ad0e5c2c1b02f446a8531e4c8df55  ios/WorkoutApp/WorkoutAppTests/Domain/HeavierSuggestionTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/Domain/HomeFocusTests.swift
39632543f8e48229acda4090f79f56002196e1e582fafd982bdc1140c2b1916d  ios/WorkoutApp/WorkoutAppTests/Domain/PersonalRecordsTests.swift
c8d3933080666ef31498a8840d6b6cd824f21faaf00292c9ee40b8a4481e062d  ios/WorkoutApp/WorkoutAppTests/Domain/PlatesTests.swift
eb389dae2abffd863d952cf0918e7101afb6b9a54f7387c5fda5c2c4669037a9  ios/WorkoutApp/WorkoutAppTests/Domain/RecentExercisesTests.swift
bf11274489338ef3919c2fccb179e2d16de972cce90b30fa6eebca756dd8148d  ios/WorkoutApp/WorkoutAppTests/Domain/ReviewRowsTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/Domain/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/Domain/SessionLogicTests.swift
c6443bb1ea4933c7f2a375e47a4686d35087932bad120191fba7a6b3ced998c1  ios/WorkoutApp/WorkoutAppTests/Domain/SetProgressTests.swift
679a7e2196ba7c6ad819ba8e00f18b734267b3feb911b5e15da9f1eddd5bc354  ios/WorkoutApp/WorkoutAppTests/Domain/StrengthTests.swift
235de33ea64c26d1efa70a7f14280b7c0db7db8b045c3d042c3ee8dc0405147a  ios/WorkoutApp/WorkoutAppTests/Domain/TargetTextTests.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/Domain/UndoHoldTests.swift
64e59f360f2750988b3cb474a4d0d7a4bbd4affcb2daed2567d9cef058a02af3  ios/WorkoutApp/WorkoutAppTests/Domain/UnitsTests.swift
e8dadb85896ebc7746274968a1737a42112a4a5b61ec3eca53979aae5a17b516  ios/WorkoutApp/WorkoutAppTests/Features/Import/SharedInboxTests.swift
1b01ac665cdcaaf9ee04b2d9b0a3bd7fee051a3abf779a29cb583d7ca8555c9e  ios/WorkoutApp/WorkoutAppTests/Features/Import/TextExtractorTests.swift
bf13c27640822dec7e86ec8450303b4a1b051aed575b734bb7b4a7816bd0a6eb  ios/WorkoutApp/WorkoutAppTests/Features/Session/EffortTests.swift
b487d87357a602b9e9dafa794e2704e22d650056bc3bea8d3bf8697f5b79527e  ios/WorkoutApp/WorkoutAppTests/Features/Session/PerSetUnitTests.swift
cec0ae1160c4b0a5523d19a3c60e6e48bd628114d757291bec3c76df25f36cf5  ios/WorkoutApp/WorkoutAppTests/Features/Session/WorkoutSummaryTests.swift
3d34ba506d48e9687e3cd6c3fba786e74bbafece5aa57bc5f3431b77ace711a0  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/AccountSwitchTests.swift
727e4927c572be4322149f65a08c97dbb7a875abd0a9ddfc1e8286e46afdaf72  ios/WorkoutApp/WorkoutAppTests/Features/SignIn/SignInGateTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/Storage/DiaryCheckTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/Storage/EventStoreTests.swift
64ae22eeb921b01ba0a847054469b0321d948c52c3cba6ebe3937550a0ab0dac  ios/WorkoutApp/WorkoutAppTests/Storage/ImportStorageTests.swift
e58f136aa381fceb51d22ab92d91d7805a51365a8993f1b8f2be871e4bec553b  ios/WorkoutApp/WorkoutAppTests/Storage/MigrationTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/Storage/ProjectorTests.swift
85e2c19ab9ba2d92518fb5f15b4b68ac18a293739e30e86ff25f6718b41da4f4  ios/WorkoutApp/WorkoutAppTests/Support/TestSupport.swift
083a330b9d3c5a2192406e60468cfee5343338803df17a7c7c49edbe55eeb9ef  ios/WorkoutApp/WorkoutAppTests/Support/ThemeTests.swift
a699879e6b5d3b337734979626a681dfd7f9df4571e768b408cd56f75fe6236b  ios/WorkoutApp/WorkoutAppUITests/App/WorkoutAppUITests.swift
ecfad69e4df596871d93aa5a50d9e465d875a0a7e318048bb8626ebe6fc4cc29  ios/WorkoutApp/WorkoutAppUITests/Features/Import/ImportReviewUITests.swift
a913929c51991ccb7bfebf0ba14d56240e801ecd66f7670ec629586104fd6ff3  ios/WorkoutApp/WorkoutAppUITests/Features/Session/AddExerciseUITests.swift
b36b52d3ce656fb62bee62b94ca80d94283ac7a8c9a3f514986306adfff62c6b  ios/WorkoutApp/WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift
67a7f255694c23bf996599eec07512a7716594286e9bf97977ca4bd36c8bc570  rust-toolchain.toml
```

</details>

### 2026-12-01

#### Changed (all CI and releases run on GitHub-hosted runners; JBN-decision, 2026-12-01)

* The repository stays private (option C), and the laptop's self-hosted runner is retired. `ci.yml` iOS jobs and `release.yml` run on GitHub's `xcode-27` image (macOS 27, arm64).
* `.github/actions/setup-xcode` (shared) picks the newest installed Xcode at or above 27.2 and an available iPhone simulator with iOS 27. The hard-coded "iPhone 18 Pro Max, OS=27.2" destination is gone.
* Saving minutes (private repository: a macOS minute counts as 10): docs-only and Markdown-only changes now also skip the Mac jobs; the Rust build is cached; UI tests still run only on pushes to `main` and manual runs, now with per-test time limits (240 s); every Mac job stops after 60 minutes.
* Signing is unchanged (unsigned archive, ad hoc entitlements, Apple's cloud-managed certificate through the App Store Connect key). `docs/ci.md` updated.

#### Added (family tester list and rollback drill)

* **Family tester list:** `backend/testers.tsv` (git-ignored; template `backend/testers.example.tsv`) is the one list behind the TestFlight group, the Cognito `invited` group and the alarm emails. `backend/scripts/check-testers.sh` compares it with `invited` and the alarm subscriptions (exit 1 on a difference) and prints the TestFlight emails to check by hand. Steps to add or remove a tester: `docs/runbooks/family-testers.md`.
* **Rollback drill:** `docs/runbooks/drill.md`, "Rollback drill": redeploy a known-good commit, check, go forward again. Code only, never the table. Not run yet.

#### Decided (Epic 1b open questions; JBN-decisions, 2026-12-01)

* All seven Epic 1b open questions are closed (`docs/designs/epic1b_aws_backup.md`, "Open questions"):
    * **Incomplete backup:** never restored. There is no partial restore. The existing refusal names the missing entries and points to Restore from file.
    * **Refresh token:** 90 days (`backend/infra/data/cognito.tf`; not applied yet). Rotation is deferred: Cognito Lite doesn't offer it, and the app would have to switch to `GetTokensFromRefreshToken`.
    * **Distribution:** TestFlight first, the App Store later. Any build sent to Apple review (Beta App Review or App Review) needs in-app account deletion, Apple token revocation and a privacy policy, because the app can create accounts (guideline 5.1.1(v)).
    * **Rollback drill:** redeploy the previous known-good commit from the laptop. Code only, never the table or its data.
    * **Family testers:** one git-ignored tester list drives the TestFlight group, the Cognito `invited` group and the alarm emails. The three are checked against it before each family build.
    * **Continue offline:** stays on the launch screen permanently, public launch included.
    * **Account deletion timing:** every family tester is an internal TestFlight tester, so no build is reviewed by Apple yet. Account deletion, Apple token revocation and the privacy policy wait until the first reviewed build (an external tester or the App Store).

#### Changed (Log out backs up and erases; sign-in restores; Apple name; JBN-decisions, 2026-12-01)

* **Log out** (More › Account, Profile): asks "Log out of PixelLift?", then backs up every entry (even with "Back up this iPhone" off), erases the diary, unfinished imports, shared items, the backup state and every setting from this iPhone, and shows the sign-in screen ("Welcome back").
    * Nothing is erased unless the backup confirms every entry (`AccountSwitch.mayErase`: only "Backed up" counts). Otherwise an alert says why and offers **Try again**, **Log out, keep workouts on this iPhone**, or **Cancel**.
    * `EventStore.eraseAll()` deletes every entry, the `seq` counter and every projection. `BackupController.finalBackup(store:)` runs the one backup before erasing.
* **Sign in** on an iPhone with no entries downloads the account's backup and restores it ("Restoring your workouts…"), then turns on "Back up this iPhone". An account without a backup starts empty. If the download fails, sign-in still finishes, nothing changes, and the alert points to More › My data › Restore from backup.
* **Apple name:** sign-in now asks Apple for the name as well as the email. The name is saved on the Cognito account (`name` attribute: in SignUp, or `UpdateUserAttributes` for an existing account), so the ID token carries it on every sign-in. Profile and More show the name; the email line still says "Hide My Email address" for a relay address.
    * Apple sends the name only the first time an Apple ID signs in to the app. An Apple ID that already signed in gets it after iPhone Settings › your name › Sign-In & Security › Sign in with Apple › PixelLift › Stop Using, then signing in again.
* **Backup progress card** (Profile): turning on "Back up this iPhone" or tapping **Back up now** shows a card over the screen: a spinner with "Saving N entries" (or "Checking your backup"), then a check with "Backed up · N entries saved", "Already backed up · Nothing new since 6:04 PM" when nothing differed, or a warning with the reason and **Try again**. A haptic marks the result. Code: `Features/Profile/BackupCard.swift`, `BackupController.backUpNow()`; test: `BackupCardTests`.
* **Home greeting:** with a name, a message picked at random once per launch plus the first name ("Ready to lift, Jesse?", "Good morning, Jesse"); without one, the time of day as before. Code: `Domain/Greeting.swift`; test: `GreetingTests`.
* **Backup fix (AWS, no code):** the two accounts that signed in on build 9 (2026-11-30) weren't in the `invited` group, so the identity pool refused them credentials, shown as "Backup problem (client_error)". Both were added to `invited` (JBN-decision, 2026-12-01).
* Code: `Features/SignIn/AccountSwitch.swift`. Tests: `AccountSwitchTests` (only a full backup allows erasing; erase leaves an empty store) and `CognitoAuthTests.theAppleNameIsSavedOnTheAccount`. 178 unit tests and 14 UI tests pass.

#### Fixed (web, photo and text import: find the exercise in each line)

* Imports from web pages, photos and typed text were refused as "layout wasn't recognized" unless each line used a dash, a tab or wide gaps between the name and the sets × reps. The line-by-line reader (`core/src/recognize/fallback.rs`) now looks for the exercise inside each line:
    * Single spaces and list numbers: `Squat 4 x 6-8`, `1. Bench press 3x10`, `Row (3 x 12)`.
    * Common wordings: `3 sets of 8-12 reps`, `3 sets x 10 reps`, `3 sets, 5 reps`, `Sets: 3, Reps: 10`, `10 reps x 3 sets`.
    * Photographed tables: `Bench Press 3 10` (sets, then reps).
    * A name alone on its line, followed by its prescription on the next line, or by sets and then reps on two lines.
* Lines without an exercise (headings, page text) stay as notes, so nothing is dropped. The review still asks you to check every row.
* Not read yet: "to failure" and AMRAP (the prescription grammar has no form for them), so those lines stay as notes.
* Test: `core/tests/text_lines.rs`. 100 Rust tests pass.

#### Fixed (backup error codes)

* "Backup problem (client_error)" hid which step failed. Errors thrown on the phone now map to a clear status: credentials refused by the identity pool show "Not on the family list (not_invited)", a lost session shows "Sign in again", and anything else shows a short code naming the cause (`cognito_<type>`, `bad_reply`, `network_<code>`). Test: `BackupThrownErrorTests`. 172 unit tests pass.

#### Changed (Add exercise: program exercises; JBN-decision, 2026-12-01)

* The Add exercise sheet also lists the active program's exercises under **In your program**, in program order, each with where it first appears and its target ("Day 1 – Upper · Target 5–8 reps"). Exercises already under Recent aren't repeated there. Typing filters both lists.
* Tapping a program exercise fills its name and kind (Weight × reps or Time). The first set stays empty, so nothing is logged until reps or seconds are typed.
* Any other exercise can still be typed. A typed name that matches a program exercise apart from case is saved with the program's spelling.
* Code: `ProgramExercises` in `Domain/RecentExercises.swift`. Test: `RecentExercisesTests.programExercisesInOrderWithoutRecentOnes`. 171 unit tests pass.

#### Changed (+ menu as a bottom sheet; JBN-decision, 2026-12-01)

* The **+** button opens a bottom sheet (`Features/Home/StartActionsSheet.swift`) instead of the system dialog. It's sized to its rows and has a drag indicator. Swipe down or tap outside to close it. At the largest text sizes it opens full height and scrolls.
* Two groups of rows, each with an icon and a chevron:
    * **Workout:** Start free session, Log activity.
    * **Import workout:** Import program, Import text or link, Import from photo.
* **Removed from the menu:** Resume workout and Start next day. Home's Today card has **Resume workout** and its Next card has **Start**.
* Colors: Deep Blue background (opaque), card-colored groups with the Dark Cyan border, Pale Cyan titles. Cyan is used only for the icons.
* The chosen action runs after the sheet has closed, so its own sheet or picker opens normally. The actions, their destinations and workout state are unchanged.

#### Fixed (form sheets used the system gray)

* Log activity, Import text or link, Correct set, Edit row, Export diagnostics, All sets and the exercise Records page now show card-colored rows on the theme background, like the Add exercise sheet.
* Secondary text in History and Records (dates, "was …" lines, the edit pencil, the reps-left caption) uses Soft Cyan instead of the system gray.
* Segmented pickers (Cardio/Recovery/Other, lb/kg, Text/Link and others) have a Deep Blue track, Soft Cyan labels and a Dark Cyan selected segment with Pale Cyan text. The appearance is set once at launch (`Theme.applySegmentedControlAppearance()`). `ThemeTests` checks the new pairs.

#### Changed (Add exercise sheet; JBN-decision, 2026-12-01: options A, B and C)

* **Recent exercises** (`Domain/RecentExercises.swift`): the sheet lists exercises logged before, most recent first, with their last working set ("Last: 30 lb × 12", "Last: 45 sec"). Typing the name filters the list. Tapping an entry fills the name, its kind and its last set. A typed name that matches one apart from case ("dumbbell curl") is saved with the existing spelling, so records and the estimated-1RM chart don't split.
* **Weight × reps or Time, chosen upfront:** a two-way choice replaces the "Timed (seconds)" switch.
* **First set in the sheet:** weight with lb/kg (blank for bodyweight) and reps, or seconds. With reps or seconds filled in, the button reads **Log set** and logs that set in the same step, in the unit chosen there, which then stays the exercise's unit for the session. Left empty, **Add** works as before. A weight that isn't a number is refused with the same message as the main screen.
* The sheet uses the theme's card surface.
* **Tests:** `RecentExercisesTests` (order, last working set, warm-ups and skipped sets ignored, filter, existing spelling) and `AddExerciseUITests` (first set logged from the sheet, a timed plank, and the recent list in the next session). 184 tests pass.

#### Changed (wording)

* Decisions recorded in the code and docs as "author's decision" (and its variants) now read "JBN-decision": 91 places in 47 files (6 found later, where the tag was "(author)" or split across two lines).
* The last 8 "author's mockup / design / wording / plan" comments now read "JBN's …".

#### Added (My Programs, navigation, calendar, strength; JBN-decisions in `docs/recomendationsv1.docx`)

* **My Programs** (`Features/Program/ProgramsView.swift`):
    * Every saved program is listed, and one is active at a time. **Make active** starts it at Day 1. Switching never erases history, because each session keeps the version it was logged against (the diary already keys programs and versions; only the screens are new).
    * **New program:** start from a template, write your own (typed text), or import a file. These save as a new program.
    * **Saving an import while a program is active** asks "New version of <program>" or "New program".
    * Each program has its own detail screen.
* **Templates** (`Domain/ProgramTemplates.swift`): Full Body 3-day, Upper/Lower 4-day, Push/Pull/Legs 6-day, and 5×5 Strength. They're original and generic, open in the review screen as editable copies, and save as new programs. A test checks that each one imports with every row clean.
* **Tab bar:** Home / History / **+** / Programs / More.
    * More is the former Settings screen: account, units, data and the diary check. Profile and backup are its first row ("Profile and backup").
    * The **+** actions are unchanged. An import started from Programs opens its review on Home, and failures show there too.
* **Calendar in History** (`TrainingCalendar`):
    * A month grid built from the completed-workout records. Days you trained have a dot.
    * Tapping a day lists that day's sessions (several per day are supported).
    * It shows "N training days this month". There are no rest-day or future-workout markers, because programs have no dates.
* **Estimated 1RM** (`Domain/Strength.swift`):
    * Epley formula, weight × (1 + reps ÷ 30), from each session's best qualifying set: done, not a warm-up, not voided, with a weight and 1-12 reps.
    * History is kept per session.
    * An exercise's page (History › session › Records) shows the latest value, the 3-month change, a chart, and the estimated-1RM record, kept apart from the weight and rep records.
* **Home:**
    * A Strength card with three featured lifts: estimated 1RM, 3-month change, and a tap through to the history. **Edit** picks up to 3 lifts; the default is the three most-used lifts.
    * This week also shows training days this month.
* **Smaller changes:**
    * Typed text and templates don't show the "layout wasn't recognized" notice.
    * More and Profile rows use the theme's card surface.
    * The Program link in Settings moved to the Programs tab.
* **Locked, not building now** (JBN-decision, 2026-12-01; `docs/designs/programs_and_versions.md`):
    * Program names come from the file or template name. Renaming isn't supported yet.
    * Editing a program means importing a new version. Earlier versions and past workouts are never rewritten.
    * The original file isn't kept: only its name, SHA-256 fingerprint, import date and format (from the extension).
* **Tests:**
    * New unit tests: `StrengthTests` (Epley, qualifying sets, per-session history and change, featured lifts, templates import cleanly, switching programs keeps history). 167 unit tests pass.
    * UI tests: the second-import test now answers "New version". The UI suite passes.

#### Changed (redesign: Athletic Blue; JBN-decisions)

* **Palette** (`Support/Theme.swift`, `Palette`): the gecdesigns "Athletic Blue" colors turned around for the dark interface.
    * Deep Blue `#061826` is the background, and Pale Cyan `#F0FDFF` and Soft Cyan `#A7E8F2` are the text colors.
    * Vibrant Cyan `#01BAEF` is for actions, selection and progress.
    * Dark Cyan `#0B4F6C` is for borders and raised or selected elements.
    * Status colors: green `#30D158`, orange `#FF9F0A`, red `#FF6961`.
* **The two contrast risks are fixed:**
    * Cards use a darker surface (`#083449`), so cyan labels on cards are 5.8:1 instead of 3.95:1. Dark Cyan stays for borders and selected elements, with Pale or Soft Cyan text on it.
    * Bright buttons and chips use Deep Blue text: 7.95:1 on cyan, where white was 2.27:1. A disabled button is Dark Cyan with Soft Cyan text (6.6:1).
* **`ThemeTests`** checks every text-on-background pair against WCAG AA (4.5:1 for text, 3:1 for large text and controls), and keeps the two known failing pairs out of use.
* **Components:** cards are solid with a thin Dark Cyan border instead of frosted glass, so contrast is the same everywhere. Primary and secondary buttons, chips, steppers and the plate panel use the theme colors; no white or black is hard-coded. The pixel wordmark is Pale Cyan and Vibrant Cyan.
* **The reps-left meaning** shows under the buttons once one is chosen: "2 = Challenging, could have done 2 more reps".
* **History rows** have a progress ring and "20 / 21 sets" (planned sets for a program day, working sets for a free session). The ring is green with a check when complete.
* **Home:**
    * The Today card shows the workout, cycle and day, an "N of M sets" progress bar, and **Resume workout**.
    * This week shows bars of working sets per day, Monday first, with today highlighted.
* **Workout Complete:** after Finish, a screen shows sets, volume (in your unit, kg sets converted exactly), minutes, and any records set today, with a small pixel trophy. **Done** returns home. An empty free session still just leaves.
* **Not built (needs decisions first):** a strength trend, Programs › Discover, a past-workouts calendar, and the navigation change.
* **Tests:** 161 iOS unit tests (`ThemeTests`, `WorkoutSummaryTests`) and the UI suite pass. The UI tests tap **Done** on Workout Complete.

### 2026-11-30

#### Added (plate entry for barbell lifts; author's design)

* **Plates panel:** under the weight field, the lifter picks the bar and counts plates on one side; both sides follow.
    * Bar presets: lb 45 / 35 / 25 / 15 (Olympic, women's, EZ curl, technique); kg 20 / 15 / 10 / 7; or a custom weight.
    * Plates: lb 45, 35, 25, 10, 5, 2.5; kg 25, 20, 15, 10, 5, 2.5, 1.25.
    * The total goes into the weight field, which stays editable: plate entry is never required. For example, a 45 lb bar with one 45 on each side is 135 lb.
* **Load sides independently:** a switch shows separate Left and Right counts, with an uneven-loading warning (for example "left 70 lb, right 55 lb", total 170 lb). Your choice is never changed. Turning it off asks whether to copy the left or the right side to both.
* **Which exercises:** shown by default for likely barbell lifts (bench press, squat, deadlift, overhead press, barbell row, RDL, hip thrust). Never by default for dumbbell, cable, machine, Smith machine or pulldown exercises. A **Plates** / **Hide plates** button shows or hides it for any exercise. The choice and the bar weight are remembered per exercise across sessions (`PlateSettings`).
* **Saved with the set:** `Performed.plates` (bar, unit, plates per side) is saved when the plates still add up to the logged weight. Typing a different total drops them. History shows "45 lb bar · 45 per side". A correction keeps the plates unless the weight changes. The field is optional and left out of the JSON when empty, so older payloads and builds are unaffected.

#### Fixed (author's feedback on build 9)

* **Warm-ups in History** read as "set 1". They now show "warm-up 1", "warm-up 2", and a "·" separates the set from its values.
* **Empty sessions aren't saved:** a free session is written to the diary only when its first set or activity is logged, so leaving or finishing an empty one saves nothing. History also hides empty sessions, including ones from older builds.
* **Tests:** `PlatesTests` (135 lb, independent 170 lb with the uneven warning, copy-side, the barbell guess, remembered settings, saved data). 156 iOS unit tests pass. One UI test updated for the new History label; the UI suite passes.

#### Fixed (release signing)

* **Entitlements kept on TestFlight builds:** the release archive is unsigned, so the export signed the app without Sign in with Apple or the App Group. A dry run on 2026-11-30 showed it. That would have broken sign-in and sharing on TestFlight.
* **The fix:** `release.yml` now signs the extension and the app ad hoc with their entitlements files before export, with no keychain needed, and fails if either entitlement is missing. The export keeps them when it signs with the distribution certificate.
* **Checked:** a second dry run shows the exported app (Apple Distribution) with `applesignin` and the App Group, and the extension with the App Group. Build 9 was uploaded from this branch.

#### Fixed (sharing from any browser)

* The share extension isn't tied to Safari. It appears in the share sheet of any app that shares a link or text: Chrome, Firefox, Edge, Brave, Messages, Notes.
* Some browsers share a page as text: just its link, or a title and the link. A short shared text (at most 3 lines and 500 characters) holding exactly one web link is now imported as that link, not as text with no exercises (`SharedInbox.resolve`). A longer text, such as a pasted program, stays text.
* **Tests:** `SharedInboxTests` covers a bare link, a title with a link, text around a link, a program (stays text), two links (stays text) and a non-web link. 150 iOS unit tests pass.

#### Added (Safari share extension, Universal Import phase 6)

* **`PixelLiftShare`**, a share extension embedded in the app and shown as "PixelLift" in the share sheet. It's offered for a page link or selected text.
    * It saves the item to the App Group inbox (`group.io.github.jessn-dev.WorkoutApp`, on both targets) and says "Sent the link to PixelLift · Open PixelLift to review the import." An extension can't open its app.
    * When the app becomes active, it imports the item: a link is fetched with the web-page limits, and text is read line by line.
* The target was added through Xcode (the project uses the `project.xcproj` format). The template's storyboard is replaced by a SwiftUI view.
* **Checked end to end in the simulator:** Safari › page menu › Share › PixelLift saved the link. Opening PixelLift fetched it, and showed the expected message for a page with no workout (example.com). The one-off UI test isn't committed: it drives Safari and depends on the network.
* **App Group:** it's registered on the developer team the first time a device or TestFlight build is signed with automatic signing.
* **Tests:** `SharedInboxTests` checks that the App Group folder is reachable. iOS unit tests pass.

### 2026-11-29

#### Added (photo checks; the share inbox)

* **Misread digits in photos** (`core/src/reader/ocr.rs`): in text recognized from a photo or scan, letters inside number words are read as the digits they're often mistaken for (`O`→0, `l`/`I`/`|`→1, `S`→5, `B`→8): "3xl2" becomes "3x12", and "1O" becomes "10". Words like "Sets" or "3sets" are left alone. The row is marked to check, with "read '3xl2' as '3x12'; check it against the photo."
* **Odd numbers flagged:** a photo row with more than 10 sets, more than 50 reps, or a timed set over an hour is marked to check, for example "4 × 68". Pasted text and PDFs aren't changed.
* **Share inbox** (`Features/Import/SharedInbox.swift`): links and text shared from Safari are saved by the share extension in the App Group container, and the app imports them when it becomes active. The extension target itself is still to come: adding it needs Xcode, which is waiting for the author's approval.
* **Tests:** 96 Rust tests pass (misread fixes, odd numbers, photo text end to end). 148 iOS unit tests pass (`SharedInboxTests`).

#### Added (Universal Import phases 4-6: PDFs, photos, text and links; JBN-decision: the iPhone extracts, the core reads)

* **Core `parse_text`:** text becomes a one-sheet grid (one row per line, with columns split on tabs, ` | ` or wide gaps) and goes through the same recognizers and fallback. It's exported through the FFI with `TextSource` (`pdf`, `photo`, `text`, `web`).
* **PDFs:** a text PDF is read through PDFKit's text layer. A scanned PDF goes through Vision text recognition, up to 20 pages.
* **Photos:** **Photo** on the import card (photo library), or an image file from the picker. Vision reads it on the device, offline, and the pieces are put back into lines and columns.
* **Text or link:** a new screen, from the import card or the **+** menu.
    * **Text:** paste a program.
    * **Link:** fetches a public page once, with no cookies, a 15-second limit and at most 2 MB, HTML or plain text only, then reads its visible text. Pages behind a login get a message to paste the text instead.
* **Docs:** the limits and the not-yet list are in `docs/designs/universal_import_direction.md`. Not built yet: a Safari share extension, and plausibility flags for recognized numbers.
* **Tests:** Rust `parse_text` (a doctest, column splitting, limits, pasted text end to end). iOS `TextExtractorTests`: routing, HTML to text, line grouping, a generated PDF, Vision on a rendered image, refusing non-web addresses, and pasted text through the core. 146 iOS unit tests pass.

#### Added (Universal Import phase 3, part one; Effort measuring tool)

* **CSV files:** comma, semicolon or tab separated, with quoted fields, `""` for a quote, and line breaks inside quotes. A CSV goes through the same recognizers and fallback as a spreadsheet. The import picker offers CSV and TSV.
* **Legacy `.xls`:** detected by its file signature and read by `calamine`. The picker offers it. There's no `.xls` fixture yet; a real file is needed to check it.
* **Grammar:**
    * `3x5 @ RPE 8` (or `7-8`) sets the RPE target for every set.
    * `6 reps @ RPE 6, 7, 8 (1 set each)` and `6 reps @ RPE 6, 7, then RPE 8 x 2 sets` become one group per RPE value.
    * `20-30 secs x 4 sets` reads with the set count after the target.
    * A trailing note in brackets (`(hold at the top)`) becomes the group's label. `(15reps)` stays part of a drop set.
    * The canonical writer keeps `@ rpe N`. RPE lists and labels keep their original text, which parses again to the same groups.
* **Fallback:** `Week N` headings name the days that follow ("Week 2 · Day 1").
* **Gate:** the Barbell Medicine Strongman fixture, refused before, now imports with its weeks and RPE sets. Distance carries (`120 ft x 4 sets`), "reps in 60 secs" and AMRAP lines stay marked for review.
* **`scripts/effort-report.py`** (Effort-Aware §8): from a diary export, prints per week the working sets, the share with reps left, pain per 100 sets, readiness answers, and recomputed heavier suggestions (as suggested, edited, restored). It also says whether the v1 data gate is met. Standard library only.
* **Tests:** 87 Rust tests pass (new: RPE lists, trailing sets, bracket notes, the RPE canonical round trip, week headings, CSV reading, `.xls` detection, CSV import end to end).
#### Fixed (flaky UI tests)

* **Relaunch tests:** after `app.terminate()`, the tests wait for the app to stop before launching again. Launching too early could kill the test run ("signal kill").
* **Typing helper:** if the keyboard misses the first tap, the helper taps again. It clears a field with delete keys instead of a double tap, which didn't always select the text.
* **Checked:** two full UI runs, both 13 of 13.

#### Checked

* **D15 cost check:** Cost Explorer, 2026-11-01 to 2026-11-29, grouped by Service, with Charge type excluding Credit. Refund isn't offered because the account has none. The total is $0.00 across all 10 services, so D15 ($0.00 per service, credits excluded) is met. Recorded in `docs/designs/epic1b_aws_backup.md`.
* **Tests on `main` after the merges:** 76 Rust tests pass, and 150 of 152 iOS tests. The two failures were relaunch UI tests (a keyboard that didn't appear, and a simulator "signal kill"); both passed when re-run.

#### Added (Effort-Aware v1, `docs/designs/effort_aware_set_suggestions.md` §4-§6; JBN-decision to build now)

* **Readiness check:** "How do you feel today? Low · Normal · High · Skip" above the NOW card when a planned session starts. It never blocks logging, and it disappears after a choice or the first logged set. It's saved on the session's first set (`SetLogged.readiness`). Only Low changes anything: it holds back heavier suggestions.
* **Heavier suggestion** (`Domain/HeavierSuggestion.swift`, a pure rule): set 1 of an exercise is pre-filled one step up (5 lb or 2.5 kg) when all of these hold:
    * The target is a rep range.
    * Last time, every working set reached the top of the range at the same weight.
    * Every one of those sets had 2+ reps left (or met the program's target).
    * Readiness isn't Low.
    * There's no pain flag today or last time.

  The card shows the reason, and **Use 135** restores last time's weight. A typed weight always wins, and Log counts as accepting.
* **Pain toggle:** next to the reps-left choices. It's saved as `Performed.pain` only when on, and corrections keep it (and can change it). It turns off heavier suggestions for that exercise today and next time, with a neutral note: "If pain continues, stop the exercise and get advice." History rows show "· pain".
* **Data:** both new fields are optional and left out when empty, so existing payloads, older builds and the backup contract are unaffected.
* **Tests:** `HeavierSuggestionTests` (CUJs 3-5, every condition, kg step) and `EffortTests` (pain draft, empty fields not encoded).
#### Added (Epic 1b: backup turned on, M6.4 and M6.5; JBN-decision)

* **Backup endpoint:** `BackupConfig.current` is the deployed Function URL in `us-east-2` (the code stack's `backup_url`).
* **"Back up this iPhone":** a switch in Profile, off by default. The first device that backs up binds the account to its diary (D7), so the simulator's test diary must never back up first. Turn it on on the iPhone you train with.
* **`BackupController` (M6.4):**
    * Syncs at launch, when the app becomes active, 5 seconds after a diary change, when the network comes back, and on **Back up now**.
    * Failed syncs retry with `BackupBackoff` (30 s doubling to 1 h). "Sign in again", "Not on the family list" and "Daily limit reached" wait for the user.
    * Profile shows the status and the last backup time. The session screen never shows backup state.
* **Restore from backup (M6.5):** Settings › My data, when signed in and the diary is empty. It downloads and checks every page (`RestorePlanner`), then uses the same RESTORE confirmation and restore as Restore from file.
* **Still open:** M6.2's one-year upload and capacity check, and the M6.4 and M6.5 exit checks (a backfill from your iPhone, then the same history on a second device). They need a signed-in device.
* **Tests:** `BackupControllerTests` (off by default, needs sign-in, turning off stops, the endpoint). 133 unit tests pass.
#### Added (Universal Import phase 2: the fallback for unknown layouts)

* **`FallbackRecognizer`** (`core/src/recognize/fallback.rs`) runs when no recognizer accepts a sheet. It reads the sheet line by line:
    * A day heading starts a day, including `Day 1 | Squat | 3 | 12` on one row.
    * An exercise is a name beside a prescription (`3x5`), a name beside sets and reps (`Bench | 4 | 8-10`, `Bench | Power | 2-4 | 3-5`, where the text between becomes the exercise's note), or a packed cell as in phase 1.
    * Every other row is kept as a note. A heading with no exercises under it ("Day 4 - OFF") is kept as a note too.
    * Exercises before any heading go in "Day 1".
* **Review screen:** it says the layout wasn't recognized and asks to check every row. The parse report has the same line.
* **Still refused:** only a sheet where the fallback finds no exercise. The message now says PixelLift couldn't find any exercises, and names the layouts it reads best.
* **Grammar:** set ranges (`2-4sets 3-5 reps`, `2-4 sets 6-12`), which the canonical writer already produced. A rep range alone (`12-15 reps`) is still not a set count.
* **Gate (phase 2):** "8 Week Mass Building" (27 exercises) and "Power Muscle Burn" (22), both refused before, now import with every row clean and nothing lost. "Barbell Medicine Free Strongman" is still refused: its prescriptions ("6 reps @ RPE 6, 7, 8 (1 set each)") aren't read yet.
* **Tests:** 6 fallback unit tests, the gate test, and set-range grammar tests. 76 Rust tests pass.
* **Flaky UI test fixed:** `testCorrectFinishedSetSurvivesRelaunch` clears the reps field with delete keys instead of a double tap, which didn't always select the text.

#### Documentation (`core/` and `ffi/` rustdoc, the plan from 2026-11-27)

* **Every public item is documented:** all 253 items in `workout-core` and all 212 in `workout-ffi`, to the conventions in `backend/README.md`. `ffi` mirror types copy the core docs. UniFFI copies them into the generated Swift file.
* **`# Errors` sections** on every `CoreResult` function and every exported FFI function.
* **Doc examples:** 9 new doctests (`Src::cell`, `SetGroup::new`, `Qty::exact`, `Sheet::new`, `sha256_hex`, `FileKind::as_str`, `parse_exercise_cell`, `parse_prescription`, `preview_prescription`), built from small in-memory values, not fixture files.
* **Lints:** `#![warn(missing_docs)]` and `#![forbid(unsafe_code)]` in both crates. `forbid` accepts the UniFFI scaffolding, so no scoped allow was needed. The `ffi` crate docs state the FFI contract.
* **Panics audit:** all indexing is guarded by length checks. One `expect` in `rewrite.rs` was removed, and the one `unreachable!` in `canonical.rs` now says why it can't be reached.
* **CI:** the Rust job runs `cargo doc` with `RUSTDOCFLAGS=-D warnings`.
* **Checks:** `cargo test --workspace` (69 pass, including the doctests), clippy, `scripts/build-xcframework.sh` and the iOS unit tests pass. Behavior is unchanged.
#### Decided

* **The M5 release gate is dropped** (JBN-decision). No path is frozen any more, and a TestFlight upload no longer starts a 2-week clock. The release workflow still writes the checksum inventory as a record of each build (`docs/ci.md`, `release.yml`, `scripts/checksum-inventory.sh`).

#### Changed

* **Unsupported-layout message:** it now explains both supported layouts: the header table (Day, Exercise, Sets, Reps) and one row per day with the exercises in one cell ("Day 1 | Squats – 3 × 12"). `CoreBridgeTests` checks both.

#### Documentation

* **`README.md` rewritten:**
    * A one-line pitch, and an overview with three screenshots (`docs/images/`) and a feature table.
    * Installation (prerequisites table and exact setup commands), usage (in the app, and development commands) and configuration (launch arguments, backup, release).
    * The project layout, a documentation index, contributing and license.
    * The stale gate status section is removed.
    * Every command was run on 2026-11-29: `cargo test --workspace` (60 pass), `cargo clippy`, `scripts/build-xcframework.sh`, and the iOS unit-test `xcodebuild` command.
* **`LICENSE`:** all rights reserved (JBN-decision). Third-party fixtures belong to their owners.

#### Changed (JBN-decisions)

* **Effort as reps left:**
    * The NOW card asks "How many more reps could you have done?", with the choices 0, 1, 2, 3 and 4+, instead of RPE 6–10.
    * The saved value is still RPE (10 − reps left; 4+ is RPE 6), so the data and the design's v1 don't change (`Domain/RepsLeft.swift`).
    * "From last time", Last logged, History rows and the correction sheet show "2 reps left".
    * A program's RPE target reads "Aim: about 2 reps left".
    * The design is amended (`docs/designs/effort_aware_set_suggestions.md`).
* **One Add button:**
    * "Add exercise" and "Add activity" are merged into one Add button that opens a short menu: "Add exercise" (log sets: weight, reps or seconds) and "Add activity" (cardio, recovery or other, in minutes).
    * The two stay separate entry types: exercises count toward sets logged and records, activities don't.

#### Fixed (TestFlight feedback from 2026-11-23)

* **Keyboard after logging:** the number pad closes when a set is saved. This was already fixed on `main` today, along with the Done bar removal.
* **"." logged as 0 lb:**
    * `Weight(text:)` now needs at least one digit and at most one decimal point. "." used to parse as 0.
    * Log refuses a weight that isn't a number, with "“.” isn't a weight. Enter a number like 135 or 52.5, or leave it blank.", instead of saving 0 or dropping the weight.
* **NOW jumped back after a picked set:**
    * After logging a set picked in All sets, NOW goes to the next pending set after it, not back to the first set passed over (`SetSequence.pendingAfter`). For example: log incline dumbbell press set 1, and NOW shows set 2, not barbell squat set 1.
    * The Next line follows the same order. At the end of the plan, both fall back to the sets passed over.
* **All sets shows what was logged:** a done set's row shows its values ("135 lb × 5", "45 sec") in place of the target.

#### Merged (before the M5 gate, by the JBN-decision)

* PR #20 (Epic 1b app side: backup client, Sign in with Apple, launch sign-in), PR #21 (Universal Import phase 1) and PR #22 (RPE, per-set kg/lb, personal records) merged to `main`.
* The gate freeze ends early. The 2-week clock may need to restart with the next TestFlight build.
* On `main`: the app builds; 125 unit tests and 12 UI tests pass.

#### Changed

* **Session screen:** the keyboard's Done bar is removed (JBN-decision). With a hardware keyboard it floated over Finish session. The number pad now closes on scroll, on a tap outside a field, or when a set is saved. The UI test helper closes it with a tap outside the fields. The UI suite passes 11 of 11.

### 2026-11-28

#### Added (built on the branch `feat/logging-v0`; merged to `main` on 2026-11-29 (PR #22), before the M5 gate, by the JBN-decision)

* **Effort-Aware v0** (`docs/designs/effort_aware_set_suggestions.md`):
    * Optional RPE choices 6-10 on the NOW card. Tapping the chosen one again clears it, and skipping costs no tap.
    * Log saves `Performed.rpe`, and Retry and Undo carry it.
    * Last logged, "From last time" and History rows show the RPE.
    * A program's `Intensity::Rpe` shows as "Target RPE 8 · ≈ 2 reps left" (`PlannedSet.targetRPE`).
    * History's Correct keeps or edits the RPE. Before, a correction wrote `rpe: nil` and erased it.
    * RPE is read from the diary (`EventStore.rpe(for:)`: the `SetLogged`, replaced by its latest `SetCorrected`). The `SetView` projection and the SwiftData schema don't change.
* **Per-set kg/lb switch** (`docs/designs/per_set_weight_unit.md`, decisions 1A, 2A and 3A):
    * A kg/lb switch on the weight field, held per exercise for the rest of the session.
    * The pre-fill uses last time's own unit.
    * Log saves the weight as typed, with its unit.
    * Other screens show the app unit with the original in brackets, for example "132.5 lb (60 kg)", keeping the nearest-0.5 display.
    * Undo restores in the original unit.
    * History's Correct shows and saves in the set's own unit, and has a switch.
    * `Weight.kilograms` gives exact kilograms for comparisons.
* **Personal Records v0** (`docs/designs/personal_records_v0.md`, v0.2 and the author's two answers):
    * `PersonalRecords.summary` is computed from the diary on every read, with nothing stored.
    * A weight record needs more than 0.5 kg over the best so far. A rep record needs more reps than any earlier set within 0.5 kg (inclusive). Both use exact kg.
    * Eligible sets are done, not voided, not a warm-up, with a weight and reps.
    * The first session is the reference. Comparison is by exact exercise name.
    * `ExerciseRecordsView` is opened from a new "Records" section in a session's History detail (author confirmed 2026-11-29).
    * The best weight from the first session is labeled "First recorded session" (author's wording), not as a record.
* **Layout:** the NOW card is taller now (kg/lb switch, RPE choices).
    * The switch sits in the Weight label row.
    * After a set is saved, the view scrolls back to the top, so Last logged and Undo are visible.
* **Tests:**
    * 13 new unit tests: `EffortTests`, `PerSetUnitTests`, `PersonalRecordsTests`. All 125 iOS unit tests pass.
    * The UI suite passes 11 of 11 on this branch and on the base branch.
    * Two UI tests now scroll up to All sets or Undo when the taller card pushes them out of view.
#### Added (Universal Import phase 1, on the branch `feat/import-phase1-packed-day-rows`; merged to `main` on 2026-11-29 (PR #21), before the M5 gate, by the JBN-decision)

* **`PackedDayRowRecognizer`** (`core/src/recognize/packed_day_rows.rs`): one row per day, with the day's exercises packed in one cell.
    * Cells are split on the raw text at the last spaced separator whose right side parses. "Push-ups" and "T-bar" stay whole.
    * The day key and focus become "Day N · Focus".
    * Other columns, and lines without numbers, become program notes prefixed with the day.
    * A day with no exercise lines (a rest day) becomes one note.
    * Lines that don't parse are kept as unsure rows.
    * The new `ColumnRole::PackedExercises` and `DayTitle`. Registered after `HeaderTableRecognizer`, and their accept rules can't overlap.
* **Grammar:** `3 × 12`, `3 x 12`, `3x12` (a digit must follow), and `each leg` / `each side` / `per side` / `each arm`, which set the existing `SetGroup.per_side`. The canonical text writes "3sets 10 reps per side".
* **Sheet ranking** gives its +1000 to any sheet that a registered recognizer accepts.
* **Fixture:** `fixtures/packed_day_rows/packed_day_rows.xlsx`, from `scripts/make-packed-day-rows-fixture.py`. It's synthetic, deterministic, and has no dependencies.
* **Tests:** `core/tests/packed_day_rows.rs` (5), including an overlap check across all 6 fixtures, plus unit tests for the line splitter and the one-bout rule.
* **The tester's real `12_day_workout_program.xlsx`** now imports as 11 workout days with 49 exercises, every row clean. The rest day is kept as a note.
* **One continuous bout is one set** (JBN-decision, 2026-11-28): "Brisk walking – 20 min" becomes 1 set of 20 minutes.
    * Only for a pure duration with no set count.
    * Names that suggest intervals or rounds (interval, circuit, EMOM, AMRAP, Tabata, HIIT…) stay unsure.
    * Explicit sets are kept.
    * Only in the packed-row recognizer.
* **Checks:** all existing tests pass unchanged, clippy is clean, the XCFramework builds, and the iOS unit tests pass (68 of 68).

#### Added (Universal Import: review, direction and phase 1 design; documentation only)

* **Universal Import PRD** (pasted by the author) saved as `docs/Universal Import/universal_import_prd.md`, and reviewed with EGM stages 5-8, using the Epic 1 design and the importer RFC as background.
    * The reports are in `docs/reviews/universal_import/`. Verdict: the direction is right, but split and re-scope. Most of the pipeline already exists, and the tester's file needs one recognizer.
    * The author answered Q1-Q10 (all recommended options, plus CSV considered and websites as a later phase), and added the principle "format-independent, not template-dependent".
* **`docs/designs/universal_import_direction.md`:** the principle, ten decisions and six phases:
    * the decisions: deterministic recognizers with no AI; the existing program model; nothing silently discarded; the original file not kept; scheduling, progression and records out of import
    * the phases: 1, packed day rows; 2, an editable-text fallback; 3, more spreadsheet layouts plus `.xls` and CSV; 4, text PDF; 5, scans and photos with on-device OCR; 6, websites
* **`docs/designs/import_phase1_packed_day_rows.md`:** a `PackedDayRowRecognizer` for one row per day with exercises packed in a cell (the tester's `12_day_workout_program.xlsx`).
    * Cells are split on the raw text, at the last spaced separator whose right side parses.
    * The grammar gains `N × M` and per-side phrases. It was checked on 2026-11-28 that today these fail, while "20 min" already parses.
    * Sheet ranking goes through the registry, and nothing is dropped.
    * Gated on a synthetic fixture, with no change to existing snapshots and no recognizer overlap.
    * Built on a branch. Planned to merge after the M5 gate; merged early on 2026-11-29 (PR #21).

#### Fixed (TestFlight feedback)

* **Import of an unsupported layout now says which layout works.** An external tester's `12_day_workout_program.xlsx` (one row per day, with all of a day's exercises in one cell) was refused with "This file's layout isn't supported yet. Support is planned." The new message: "...PixelLift reads a table with a header row (Day, Exercise, Sets, Reps) and one exercise per row, for example: Day 1 | Squats | 3 | 12. Other layouts are planned."
    * The parser still refuses that layout (`UnsupportedLayout`, `core/src/lib.rs:63`). Support for other layouts is planned for a later epic.
    * Changed: `Core/CoreBridge.swift` only, with a new `CoreBridgeTests` case. It's not a protected path or a writer file, so the M5 clock keeps running.
    * The tester sees the new text after the next TestFlight upload.

#### Added (designs and reviews; documentation only, no code)

* **Personal records v0.2, amended with the author's answers to the two remaining notes:**
    * Eligibility now also excludes warm-up and voided sets, as "From last time" does.
    * A new weight record needs more than 0.5 kg over the previous best after normalizing to kg (exactly 0.5 kg doesn't qualify), so a 220.5 lb set no longer beats 100 kg.
    * No open review points remain.
* **`docs/designs/per_set_weight_unit.md`** (accepted, JBN-decisions 1A, 2A, 3A): a `kg | lb` switch on the set card's weight field, so a set can be typed in the other unit without changing the app setting.
    * The set is saved as typed, with its unit, using the existing `Performed.unit`: no schema change. Switching never changes an existing saved weight or historical record.
    * Other screens show the app's unit with the original in brackets, for example "132.5 lb (60 kg)", keeping today's nearest-0.5 rounding.
    * The switch holds for that exercise for the rest of the session. The pre-fill uses last time's unit.
    * Comparisons such as records use exact kg.
    * Ships after the M5 gate, because `GuidedSetView.swift` and `HistoryView.swift` are writer files.
* **Adaptive Training PRD review.** The PDF was converted to `docs/Adaptive Training/adaptive_training_prd.md` and reviewed with EGM, stages 5-8 (Stage 9 was skipped: there's no implementation plan).
    * The reports are in `docs/reviews/adaptive_training/`. Verdict: not ready; re-scope and split. The engine had no starting load, and the PRD duplicated the diary and reversed three glance-pass non-goals.
    * The author's answers are in `review_answers.md`: needs B, C and D, not A, and the scope is phased.
* **`docs/designs/effort_aware_set_suggestions.md`**, written from those answers.
    * **v0:** optional RPE choices 6-10 on the NOW card, writing the existing `Performed.rpe`, with no schema change. It also fixes History corrections, which currently write `rpe: nil`.
    * **v1:** gated on at least 3 weeks and at least 50 working sets with RPE. A skippable readiness check, a one-step "heavier" pre-fill (top of the rep range on every set at RPE 8 or below; Log counts as acceptance), and a required pain flag that holds for that session and the next one with the exercise.
    * The "go lighter" rule was dropped. Spreadsheet mode was split out. It supersedes `glance_log_put_down.md:88` for v1 only. Everything ships after the M5 gate.
* **PR & Performance Progression PRD review.** The PDF was converted to `docs/PR Progression/pr_progression_prd.md` and reviewed with stages 5-8, with the effort-aware design and the Adaptive review as background.
    * The reports are in `docs/reviews/pr_progression/`. Verdict: not ready; re-scope. It duplicated the decided PixelLift "beat" rule, stored PR events beside the diary (contradicting itself on immutability), and re-specified the suggestions the effort-aware design owns.
* **`docs/designs/personal_records_v0.md`**, the author's short design, converted from `PixelLift_Personal_Records_v0_Design.pdf`.
    * Weight and rep records only (Q1: A and B), computed from the diary with no stored PR events, shown after Finish and in a record list per exercise. No in-workout pop-up, dashboard or recommendations. Ships after the M5 gate.
    * Six open points from checking it against the accepted answers are in `docs/reviews/pr_progression/review_answers.md`:
        * comparability by exercise name
        * per exercise vs. per set position
        * a 0.5 kg same-load tolerance
        * first-session handling
        * eligibility wording
        * ship right after M5 vs. with the game skin
* **Personal records v0.2** (the author's revision, `PixelLift_Personal_Records_v0_2_Revised.pdf`) replaces v0.1 in `docs/designs/personal_records_v0.md`. It resolves all six gaps:
    * comparability by exact exercise name
    * records per exercise, with beats staying per set position
    * a 0.5 kg tolerance (inclusive) for rep records
    * the first session counts as a reference only
    * eligibility is done sets with a weight
    * a standalone record view ships right after M5, with no dependency on the unbuilt after-Finish summary

    Two notes remain in `review_answers.md`: exclude warm-up and voided sets in the eligibility wording, and add a tolerance to weight records (220.5 lb converts to 100.02 kg, a phantom record over 100 kg).

### 2026-11-27

#### Changed (Epic 1b live: backup accepts only invited family members)

* **First real Sign in with Apple** on the simulator (author, 14:27 CST): the user was created in `pixellift-family`, `CONFIRMED` and enabled, with a Hide My Email address. The Profile tab appeared. The author is in the `invited` group (role `pixellift-invited`).
* **The backup Lambda switched to `identity_mode = "cognito"`**, kept in the git-ignored `backend/infra/code/terraform.tfvars` so a later deploy can't fall back to `test`. The apply changed 3 Lambdas, with no adds or destroys:
    * `ALLOW_IAM_CALLER` removed; `COGNITO_ISSUER`, `COGNITO_CLIENT_ID`, `COGNITO_JWKS` and `INVITED_ROLE_NAME` added.
    * The code merged from PR #11 deployed to all three Lambdas.
    * Both IAM policies compared equal before and after. A follow-up plan shows no changes, and the backup Lambda has no reserved concurrency.
* **Checked:** `scripts/signed-call.sh GET /v1/head` now gets `HTTP 403` `{"error":"not_invited",...}`.
* **The 11 synthetic `test#` items are deleted** (one partition: 10 events and the head). The table is empty.
* **Backup from the app stays off:** `BackupConfig.current` stays `nil` on the app branch, so the simulator's test diary is never uploaded (author's instruction).
* Docs: `docs/runbooks/deploy.md` gains an "Identity mode" section, and its smoke test is marked as `test`-mode only. `docs/runbooks/drill.md` notes that 403s still count toward the alarm. The design's account-steps table marks the switch done and M6.1 complete.

#### Decided

* **`core/` and `ffi/` get rustdoc after the M5 gate passes** (about 2026-12-08), not now. Both crates are in the checksum inventory, so even a comment-only edit would restart the 2-week gate. Planned as one docs-only pull request, the first `core/`/`ffi/` change after the gate:
    * Every public item in `workout-core` and `workout-ffi` is documented to the conventions in [`backend/README.md`](backend/README.md#documentation-conventions): code font, cross-references (the Epic 1 design entries, the RFC, the Swift callers in `ios/WorkoutApp/`), `# Errors` for every `CoreResult` function, and `# Examples` as doctests built from small in-memory grids rather than fixture files.
    * A `# Panics` audit, mainly of indexing in `grid.rs` and `reader/`. Each possible panic is documented or removed, as was done for the backend in PR #11.
    * **Unsafe:** `core` gets `#![forbid(unsafe_code)]`. `ffi` uses `uniffi::setup_scaffolding!` and `#[uniffi::export]`, which generate `extern "C"` code. If `forbid` rejects that generated code, `ffi` uses `#![deny(unsafe_code)]` with an allow scoped to the scaffolding, and its crate docs state the FFI contract the Swift side relies on.
    * `#![warn(missing_docs)]` in both crates, and a `cargo doc` step with `RUSTDOCFLAGS=-D warnings` in the Rust job of `ci.yml`.
    * **Check that behavior is unchanged:** `cargo test --workspace` and `scripts/build-xcframework.sh` pass. UniFFI copies doc comments into the generated Swift file, so that file changes. Nothing else in the build output should.

#### Changed (documentation brought up to date)

* `README.md`: a status section (the M5 gate and the frozen paths; Epic 1b deployed, app side on its branch), `backend/`, `contracts/`, the workflows and scripts in the layout table, the backend prerequisites, the simulator to build on, and a documentation section. Replaced the stale "M1 contains only `core_version()`" and "the app shows the core version".
* `docs/ci.md`: describes three workflows, adding `backend.yml` (fmt, clippy, tests with DynamoDB Local, rustdoc with warnings as errors, Terraform validate; never deploys). `ci.yml` is skipped for backend-only changes. UI tests run on pushes to `main` and on manual runs of `main`.
* `docs/designs/epic1b_aws_backup.md`: status "Proposed" became "In progress". The "Waiting for the AWS account" table became "Account steps" with the state on 2026-11-27. Done: the region, both stacks, the smoke test, the drill (M6.3), the spike, the Cognito pools and the Apple triggers. Open: the $0.00 Cost Explorer check, the M6.2 one-year upload, and switching to `identity_mode = "cognito"`.
* `backend/README.md`: notes that `core/` and `ffi/` adopt its documentation conventions after the gate, pointing to the plan above.
* `backend/infra/{data,code}/terraform.tfvars.example`: `region = "us-east-2"` instead of a placeholder. The account's home region is the only one allowed.

#### Fixed (on the branch `feat/epic1b-app-backup`, merged to `main` on 2026-11-29 (PR #20), before the M5 gate, by the JBN-decision)

* The launch sign-in screen didn't show in Xcode runs after UI tests had run on the same simulator. `-reset-store` saved `signIn.continuedOffline = true` so that test relaunches would open on Home, and that flag stayed for later normal launches. Now nothing is saved: UI tests pass `-skip-sign-in` on every launch, `SignInGate.isEnabled` honors it, and a unit test checks that skipping saves nothing. 111 unit tests pass. The UI suite wasn't re-run, because the author was testing on the simulator.
* The author's Xcode run had also installed a stale build without the sign-in code. A fresh build showed "Log your first set".

### 2026-11-26

#### Fixed (on the branch `feat/epic1b-app-backup`, merged to `main` on 2026-11-29 (PR #20), before the M5 gate, by the JBN-decision)

* `DiaryCheckUITests.testLaunchCheckShowsMatchInSettings` scrolls Settings until `diaryCheckStatus` appears. The new Account section had pushed the diary check below the fold, and the list does not build rows that are off screen. The full UI suite (11 tests) passes on the CI simulator, iPhone 18 Pro Max with iOS 27.2.
* In the first full run, `testCorrectFinishedSetSurvivesRelaunch` (the keyboard did not appear) and `testUndoRestoresSetAndKeepsOtherDraft` (killed) failed. Both passed unchanged in two later runs, so they are recorded as flaky, not as fixed.

### 2026-11-24 (TestFlight)

#### Added (Epic 1b app sign-in through Cognito, on the branch `feat/epic1b-app-backup`, merged to `main` on 2026-11-29 (PR #20), before the M5 gate, by the JBN-decision)

* The Sign in with Apple capability: `WorkoutApp.entitlements` (`com.apple.developer.applesignin`), set on the app target. The author enabled it on app ID `io.github.jessn-dev.WorkoutApp`.
* `Backup/Auth/`:
    * `CognitoAuthClient`: unsigned JSON calls for the public app client. `SignUp` with the Apple token and nonce (an existing user is fine), `CUSTOM_AUTH` and `RespondToAuthChallenge` with the Apple token as the answer, `REFRESH_TOKEN_AUTH`, then `GetId` and `GetCredentialsForIdentity`.
    * `CognitoSession`: tokens in the Keychain (this device only, after first unlock). The ID token refreshes with less than 5 minutes left. A dead refresh token signs out. Identity-pool credentials are cached.
    * `AppAuth`: the app's one session.
* The launch sign-in screen now signs in for real. The Apple sheet's token creates the user the first time, then signs in through the pool's triggers. Errors offer "Try again" or "Continue offline".
* Backup calls carry `X-Pixellift-Id-Token`, which is covered by the SigV4 signature. Backup itself stays off until the backup Lambda's `identity_mode` is `cognito` and `BackupConfig.current` is set.
* 8 new tests against a scripted Cognito. All 108 unit tests pass.

#### Added (Epic 1b launch sign-in screen, on the branch `feat/epic1b-app-backup`, merged to `main` on 2026-11-29 (PR #20), before the M5 gate, by the JBN-decision)

* `Features/SignIn/`: the launch sign-in screen from the author's mockup.
    * "Log your first set" with **Sign up with Apple** on a phone that never signed in. "Welcome back" with **Sign in with Apple** on one that did. A link switches between the two.
    * The PixelLift wordmark is drawn in code (`PixelWordmark`). The bench art is the author's sprite with the old "PixelGrind" text cropped off (`SignInHero`).
    * **Continue offline** shows during the beta only (`BetaFlags.showsContinueOffline`). The author plans to move it to Settings at public launch. Open question: App Store rule 5.1.1(v) forbids requiring an account for features that don't need one.
    * Backup sign-in is a placeholder: a successful Apple sign-in explains that backup isn't on yet and opens the app.
    * UI tests skip the screen (`-reset-store`). `-show-sign-in` forces it.
* Decided (JBN-decision, 2026-11-24): the sign-in screen appears at launch. This changes the design's "no sign-in screen the user did not ask for" rule.
* Tests reorganized to mirror the app:
    * Unit tests: `Core/`, `Domain/`, `Storage/`, `Features/SignIn/`, `Backup/`, `Support/`.
    * UI tests: `App/`, `Features/Import/`, `Features/Session/`.
    * `ImportTests.swift` split three ways.
* All 99 unit tests and 11 UI tests pass.

#### Added (Epic 1b app side, on the branch `feat/epic1b-app-backup`, merged to `main` on 2026-11-29 (PR #20), before the M5 gate, by the JBN-decision)

* `WorkoutApp/Backup/`, all new files. No protected or writer file is changed, and none of them calls `store.append(`, `store.restore(` or `store.rebuild(`.
    * `SigV4Signer`: CryptoKit SigV4 (D12). It matches botocore's vectors, including AWS's published `get-vanilla` signature.
    * `BackupBatchBuilder`: batches of at most 500 events and 1 MB. Payload bytes are spliced in unchanged. A payload over 350 KB, or one that is not JSON, goes as a stub (D10).
    * `BackupClient`: the head, upload and restore-page calls.
    * `BackupConfig` and `BackupCredentialsProvider` are placeholders: the endpoint comes after the first deploy, and Cognito after the M6.1 spike.
    * `BackupEngine`: one sync at a time. It applies the diary guard and the identity binding (D7), follows 412s to the server's mark (D9), and applies the 200-calls-a-day ceiling (D11).
    * `BackupStatus` and its pure reducer: "Paused by the app owner" only after 429s for at least 2 hours across at least 3 tries.
    * `BackupStateFile`: `Application Support/Backup/state.json`.
    * `RestorePlanner`: downloads every page, checks `seq` 1 to the mark, refuses stubs, dry-run decodes, and builds the `DiaryFile` that Restore from file uses.
    * `Log.backup`: a new log category.
* 26 Swift tests in `WorkoutAppTests/Backup/`. With them, all 93 unit tests pass.
* Not done yet:
    * Sync triggers in `WorkoutAppApp.swift`, the Settings row and the restore entry point. These touch app and writer files, so they wait for the M5 gate.
    * The Cognito credentials provider waits for the M6.1 spike.
    * `BackupConfig.current` waits for the first deploy.

#### Changed (Epic 1b contracts)

* `contracts/upload/*` now use the app's real payload shapes: `ProgramVersionSaved` with a `program_json` string, `SetLogged` with `performed`, `SetVoided` with `target_event_id`, and so on. The Swift restore dry-runs `DiaryEvent.decode` on every event, so made-up payloads would be refused. `contracts/generate.py` regenerates the files. The restore page is regenerated with `UPDATE_CONTRACTS=1 cargo test`.

#### Decided (Epic 1b: AWS account setup)

* The AWS account was created on 2026-11-24, earlier than the "create it last" plan. It is in AWS's Projects console, which changed several plans. Recorded as a design amendment and in `docs/runbooks/account-setup.md`.
    * The first project ("Happy Path", Free plan) denied Lambda and DynamoDB. The author upgraded to **pay-as-you-go** and made a new project, "PixelLift", account `730406059689`.
    * Region **`us-east-2`**: AWS denies regional services outside the account's home region. `us-east-1` was the plan until that showed up.
    * Sign-in is the AWS Builder ID as `AccountFullAccessRole`. The laptop uses `aws login` (short-lived credentials), not IAM Identity Center, which needs "advanced features". Those were not activated: they can't be reversed. No IAM users exist; a trial `pixellift-admin` user was deleted.
    * Billing alerts and Cost Anomaly Detection are not available in this mode. The zero-spend budget `pixellift-zero-spend` and Cost Explorer are on.

#### Fixed (Epic 1b kill switch)

* `backend/infra/code/lambdas.tf`: the backup Lambda now has `lifecycle { ignore_changes = [reserved_concurrent_executions] }`. The first plan showed the AWS provider defaults the attribute to -1. Without this, the next apply after the kill switch set 0 would have re-enabled the function (D5). The design's "leaving it out is enough" is corrected.

#### Added (Epic 1b first deploy)

* Data stack applied in `us-east-2`: table `pixellift-backup` (provisioned 10/10, deletion protection on, PITR off).
* Code stack applied: 16 resources (both Lambdas, the `AWS_IAM` Function URL, alarms 1-6, the kill-switch permission, roles, log groups). No SNS email.
* Post-deploy checks passed:
    * An unsigned call gets 403.
    * The signed synthetic upload gets 200 (`high_water_seq` 10). The resend gets 412 with mark 10.
    * The head and the restore page return all 10 events. The table holds 11 items (10 events and the head).
    * Log lines are JSON with a hashed identity.
    * The backup Lambda has no reserved concurrency, and a fresh `terraform plan` shows no changes.
    * Alarms start in `INSUFFICIENT_DATA`, as expected right after creation.

#### Changed (backend documentation)

* Every public item in `backup` and `auth-triggers` now has a doc comment.
    * Code font for identifiers, and intra-doc links between items.
    * Links to the design, the decisions, AWS and Apple documentation, the Terraform files and the Swift counterparts.
    * `# Errors` and `# Panics` sections.
    * 10 runnable examples (doctests), including the backup handler end to end and a refused Apple sign-up.
* `#![forbid(unsafe_code)]` and `#![warn(missing_docs)]` in every crate. There was no `unsafe` code.
* Panics removed or documented.
    * `write_all`'s backoff now saturates instead of overflowing (an overflow could panic with a large retry count).
    * `AppleKeys::new()` returns the HTTP client error, and the Lambda uses it. `Default` documents its panic.
    * The SHA-256 slices in `caller.rs` are documented as unable to panic.
* `backend.yml` fails on missing docs or broken links (`cargo doc` with `RUSTDOCFLAGS=-D warnings`).
* `backend/README.md`: layout, commands and the documentation conventions.
* `core/` and `ffi/` are not documented yet: they are protected for the M5 gate, and even comment edits would restart the 2-week clock.

#### Added (Epic 1b: Sign in with Apple triggers, backend only)

* `backend/crates/auth-triggers`: one Lambda for the user pool's pre sign-up, define, create and verify auth challenge triggers.
    * It verifies Apple identity tokens: RS256 against Apple's keys (fetched over HTTPS, cached an hour), `iss`, `aud` = bundle ID, expiry, and `nonce` = SHA-256 of the app's raw nonce.
    * **Sign-up** (first time): username = Apple `sub`, token and nonce in `clientMetadata`. Any email must match the token's. Confirmed automatically, and the email is marked verified when Apple says so.
    * **Sign-in**: one custom challenge, answered with a fresh Apple token for the same `sub`. At most 3 attempts, and password sign-in fails.
    * 14 tests sign fake Apple tokens with a test-only key.
* Terraform:
    * Code stack: `auth_triggers.tf` (the Lambda, its role, log group, a permission for the family pool only, and alarm 7).
    * Data stack: `auth_triggers_enabled` attaches the triggers, allows Apple-only self sign-up and adds `ALLOW_CUSTOM_AUTH`.
    * Rollout order: data with the switch off (outputs only), then the code stack, then data with the switch on.
* Being in `invited` still decides who can back up.
* **Applied 2026-11-24.**
    * Code stack: 6 added, 2 changed. The trigger Lambda is Active.
    * Data stack: 2 changed. Triggers attached, Apple-only self sign-up on, `ALLOW_CUSTOM_AUTH` on the app client.
    * Live check: a sign-up with no token was refused ("Sign up with Apple only"), and one with a fake token too ("Apple sign-in could not be verified"). The pool still has 0 users.

#### Added (Epic 1b: Cognito pools applied)

* Data stack applied: user pool `pixellift-family` (Lite tier, deletion protection on), app client `pixellift-ios`, group `invited`, identity pool `pixellift_family` (no guests, no classic flow, ambiguous = Deny), and roles `pixellift-invited` and `pixellift-no-access`.
* Code stack applied: the invited role may call the backup URL (`InvokeFunctionUrl` + `InvokeFunction` via URL). Both Lambdas were redeployed with the `auth.rs` code. `identity_mode` stays `test`, so the Lambda still uses slice 0's rule until the app can sign in.
* Checks: an unsigned call gets 403, and a signed head call gets 200. The backup Lambda has no reserved concurrency, and both stacks show no drift.

#### Decided (Epic 1b: Sign in with Apple)

* Native Face ID sheet in the beta and at release, not the hosted web sign-in.
* Sign-up requests the Apple **email** scope (the real address or a Hide My Email relay). It is stored for contact only; the allowlist stays the `invited` group.
* The Apple token reaches the user pool through Cognito custom-auth Lambda triggers that verify it against Apple's keys (issuer, bundle ID, expiry, nonce). To check first: the Lite tier allows these triggers, and they stay at $0.00.

#### Added (Epic 1b: family identity, backend only)

* `backend/crates/backup/src/auth.rs`: in production mode, each call must come from the `pixellift-invited` role **and** carry a user-pool ID token in `X-Pixellift-Id-Token`.
    * The token is verified locally: RS256 against the pool's JWKS (baked in at deploy time), `iss`, `aud`, `token_use = id`, expiry with 60 s leeway.
    * Partition key = the token's `sub`. Errors: 403 `not_invited`; 401 `id_token_missing`, `id_token_invalid`, `id_token_expired` or `id_token_unknown_key`.
    * Slice 0's `test#` rule stays available as a mode.
    * 10 new tests sign fake tokens with a test-only RSA key (`src/testdata/`). 54 unit tests pass.
* `backend/infra/data/cognito.tf`: the family user pool and identity pool.
    * User pool `pixellift-family`: Lite tier, deletion protection, `prevent_destroy`, no password sign-up.
    * App client `pixellift-ios`: no secret, refresh-token flow, 60-minute ID token, 30-day refresh token.
    * The `invited` group maps to role `pixellift-invited`. Identity pool: no guests, no classic flow, ambiguous = Deny, and a default role that allows nothing.
    * Sign in with Apple is not configured yet.
* `backend/infra/code`: `identity_mode` (`test` by default, or `cognito`). In `cognito` mode the Lambda gets the issuer, client ID, invited role name and the JWKS (fetched with the `http` provider). The invited role gets `InvokeFunctionUrl` + `InvokeFunction` (via URL) on the backup Lambda only.
* Not applied yet: plans only.

#### Decided (Epic 1b M6.1 identity spike, CLI version)

* The spike ran from the laptop with a disposable stack (`backend/infra/spike`): a Lite-tier user pool, an identity pool, and an echo Lambda behind an `AWS_IAM` Function URL. No app change.
* **Result: fail.** `requestContext.authorizer.iam.cognitoIdentity` is absent. Two different identities show the same `userId` (`…:CognitoIdentityCredentials`), so IAM alone can't tell family members apart.
* **Decision:** package A. The partition key is the **user-pool `sub`**, taken from an ID token the app sends in `X-Pixellift-Id-Token`, which the Lambda verifies (JWKS, `iss`, `aud`, `token_use`, expiry). IAM still proves the caller is invited.
* The allowlist works: a user outside `invited` is refused credentials (`AmbiguousRoleResolution = Deny`).
* 403 checkpoint: the caller role needs `lambda:InvokeFunctionUrl` **and** `lambda:InvokeFunction` (with `lambda:InvokedViaFunctionUrl`).
* The spike stack was destroyed afterwards. Left for after the M5 gate: Sign in with Apple from the app, and the refresh-token lifetime.

#### Verified (Epic 1b kill-switch drill, 2026-11-24)

* Every test in `docs/runbooks/drill.md` passed in `us-east-2`.
    * A forced alarm stopped the Lambda in about 1 second. A real breach (13 calls against a threshold of 10) stopped it about 90 seconds later. Calls while stopped get HTTP 429.
    * A deploy while stopped changed nothing (`ignore_changes` fix).
    * After recovery, a second breach stopped the Lambda again, so the kill switch re-arms.
    * The threshold is back to 100, and all alarms are `OK`.
* Lesson recorded in the runbooks: after a real breach, alarm 1 takes about 14 minutes to return to `OK`, because CloudWatch keeps using the last datapoint. The re-arm test must wait for `OK`.
* Still to check: Cost Explorer shows $0.00 for every service once its data arrives (up to 24 hours).

* App-side work (M6.4, the app half of M6.5) still waits for the M5 gate. M6.4 edits `SettingsView.swift`, a writer file, which would restart the 2-week clock (D17, G8).

#### Added (Epic 1b: server half of M6.2 and M6.5, backend only; the M5 clock is not affected)

* Backup Lambda, upload contract:
    * `POST /v1/events` reads the head and refuses a second diary with 409 `other_diary`.
    * A batch that doesn't start at `high_water_seq + 1` gets 412 `not_next` with the server's mark.
    * Stubs are stored with `stub = true` and no payload.
    * The head moves with one conditional update, so the mark never passes a gap or moves back.
    * A batch from `seq` 1 must name its first event as the diary.
* `GET /v1/head`: the diary id and high-water mark. An empty partition answers `null` and 0.
* `GET /v1/events?after=<token>`: restore pages of up to 100 items, with payload bytes unchanged. Events above the mark are left out.
* Tests:
    * The handler tests run against an in-memory store with the same conditions.
    * `tests/dynamodb_local.rs` runs the same flows against DynamoDB Local in Docker: the real condition and key expressions, and a full 500-event batch.
    * 44 unit tests, 6 DynamoDB Local tests and 2 kill-switch tests pass.
* `contracts/upload/with_stub.json` and `contracts/restore/valid_upload.page.json`: the golden restore page for the Swift tests.
* `backend.yml`: a DynamoDB Local service container, so CI runs the integration tests.
* The backup Lambda role gains `dynamodb:GetItem`, `UpdateItem` and `Query`.
* `docs/runbooks/deploy.md`: the post-deploy checks now expect 412 on a resend, and cover the head and restore routes.

#### Verified (M3 gate)

* The last hand check passed: a full session logged on the iPhone in airplane mode. M3 is done.

#### Added (Epic 1b slice 0, backend only; no app or protected code changed, so the M5 clock keeps running)

* `backend/`: a separate Cargo workspace with its own `Cargo.lock` and `rust-toolchain.toml` (D14). The root `Cargo.lock` is unchanged.
    * `crates/backup`: the backup Lambda. It serves `POST /v1/events`:
        * Checks structure only: format `pixellift-backup` v1, 1-500 contiguous events, UUID event IDs stored in lower case, no repeated ID.
        * Never rejects an unknown event type or a newer schema version.
        * Keeps the payload as the exact bytes sent.
        * Body limit 1 MB. Provisional payload cap 350 KB.
        * Writes in `BatchWriteItem` batches of 25, retrying unprocessed items with backoff. Returns 503 when items are still unprocessed, so the client resends.
        * Writes one JSON log line per call, with a hashed identity.
        * Head, 409/412 and stubs wait for M6.2. Restore waits for M6.5.
    * Slice 0 identity rule (temporary, until the M6.1 spike): with `ALLOW_IAM_CALLER=1`, the partition is `test#` plus a hash of the caller's IAM ARN. Only synthetic diaries go there.
    * `crates/kill-switch`: sets the backup Lambda's reserved concurrency to 0 when invoked (D4, D16).
    * 28 Rust tests pass. Clippy is clean.
    * The arm64 cross-build with `cargo lambda` and zig works with `aws-lc-rs`, so that design risk is closed. Each zip is about 4.5 MB.
* `backend/infra/data` (Terraform): the `pixellift-backup` table. Provisioned 10/10, no auto scaling, no index, no PITR, deletion protection and `prevent_destroy`.
* `backend/infra/code` (Terraform):
    * Both Lambdas: `provided.al2023`, arm64, 128 MB, 10 s, JSON logs with 7-day retention, least-privilege roles.
    * The backup Lambda declares no `reserved_concurrent_executions` (D5).
    * A Function URL with auth `AWS_IAM`.
    * Alarms 1-6. Alarm 1 (5 min, 100 calls) invokes the kill switch directly, through a permission limited to that alarm.
    * An optional SNS email.
    * Both stacks pass `terraform validate`. Provider locks cover macOS arm64 and Linux. Nothing is applied yet.
* `contracts/upload/`: synthetic golden fixtures (a valid upload, its expected DynamoDB items, and a seq gap) read by the Rust tests (D14).
* `.github/workflows/backend.yml`: fmt, clippy, tests and Terraform validate on GitHub-hosted Linux. No AWS credentials, no deploy (D17).
* `docs/runbooks/`: account setup, deploy, kill switch and re-enable, drill.
* `backend/scripts/deploy-code.sh` builds, tests and applies the code stack. It warns if the kill switch has stopped the function. `backend/scripts/signed-call.sh` sends a SigV4-signed request with the SSO session.
* Local tools installed: Terraform 1.17.2, AWS CLI 2.42.3, cargo-lambda 1.9.2.

#### Changed

* `.github/workflows/ci.yml`: `paths-ignore` for `backend/**` and `contracts/**`, so backend-only commits don't queue the self-hosted Mac jobs.
* `scripts/checksum-inventory.sh`: also hashes the root `Cargo.toml`, `Cargo.lock` and `rust-toolchain.toml`. Writer files are now files that call `store.append(`, `store.restore(` or `store.rebuild(`.
    * This adds `Features/Settings/SettingsView.swift` to the confirmed writer list.
    * Compared with build 5, these are new lines, not changes to protected files.
* `.gitignore`: Terraform state, plans, `.terraform/` and `terraform.tfvars`.
* `docs/designs/epic1b_aws_backup.md`: finished slice 0 items ticked. The cross-build risk is marked as checked.

#### Decided (Epic 1b stub cap)

* The largest real `ProgramVersionSaved` payload is 14.1 KB: the author's 3-day program, rebuilt with the core's own import in a scratch crate outside the repo. The stub cap stays at 350 KB, about 25 times that. The measurement table is in the design under "Stub cap".
* Capacity note for M6.2: a 14 KB event uses more than the table's 10 write units per second. It relies on burst capacity, and a first backup takes several minutes. This gets checked in the one-year upload test.

#### Added (Adaptive Training docs; docs only, the M5 clock is not affected)

* `docs/Adaptive Training/`: the Adaptive Training PRD (PDF), its decision tree, and mockups of the daily effort, expanded exercise, recommendation, performance history and spreadsheet overview screens. The files keep the earlier PixelGrind name.

#### Added (Epic 1b design; docs only, the M5 clock is not affected)

* `docs/designs/epic1b_aws_backup.md`: the Epic 1b AWS backup and restore design. It lists the RFC points it supersedes; the RFC is not edited.
* `concepts_brief.md`: the seven-lens review brief behind the design.
* `epic1b_decisions.md`: decisions D4-D20 with the author's answers.

#### Decided (Epic 1b, D1-D20)

* D1-D3: identity spike first. No real diary data is uploaded until it fixes the partition key.
* No AWS spending before monetization: every service exactly $0.00 in Cost Explorer, credits and refunds excluded (D15). No S3 for now, so Terraform state stays local and the Lambda zip is uploaded directly.
* Terraform (D13). Backend-only slice 0 may be built during the M5 gate, deployed by hand from the laptop, with no deploy from GitHub Actions (D17).
* The kill switch is automatic: a 5-minute alarm at about 100 calls invokes a separate kill-switch Lambda that sets the backup Lambda's concurrency to 0 (D4, D5, D16).
* The backup format is `pixellift-backup` v1. The app is PixelLift because the name PixelGrind was taken on the App Store.

#### Changed

* `docs/designs/epic1_import_and_offline_logging.md`: links the Epic 1b design, and item 47 no longer plans `Meta.lastUploadedSeq` (1b makes no SwiftData schema change, D9).

#### Released: TestFlight build 5 (version 1.0, commit `5119d41`)

* First build uploaded to TestFlight by `release.yml` run #5. **The M5 2-week clock starts here.** Runs #1-#4 uploaded nothing: #1-#3 failed at the archive signing step (`errSecInternalComponent`, the runner as a background service could not use the signing key), #4 failed at export (`Cloud signing permission error`, the API key had the App Manager role). Fixes: the runner runs in the foreground in the login session, and the API key is an Admin key (the App Manager key was revoked).
* E6 checksum inventory for this build (compare the next build against it; a change to `Storage/`, `core/`, `ffi/` or a confirmed writer file restarts the clock):

#### TestFlight build 5 (2026-11-24T01:36Z)

First TestFlight build: glance pass, PixelLift name and icon.

Confirmed writer/builder files (`store.append(`):

* `ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift`
* `ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`

<details><summary>Checksum inventory</summary>

```text
99f14befd466ccaddf8e5337de9d2336cfb121971d934437699eaea95daffdda  core/src/assemble.rs
37742c7e385dcb26213e2cc32ea57e43b0596f4908e1ff5cd860fcf7611c6147  core/src/codec.rs
bd10a3c673c7e6e2b1cafdae4d359f9e202fbd2d82ae105b49e354bfe09517c0  core/src/diagnostics.rs
529afd0bd87bd0bfd2cf9be75102e107a1f519fb8b0c7414960c263db6d0c403  core/src/error.rs
fad6ac6e110ff375a5aa159cc0bf877b0b5625bb3753fb601ab3f3bae8d61794  core/src/grammar/canonical.rs
1e6db508db8ea665afad407273012cc919cb2fe4015fea5d3f29074983b26c9a  core/src/grammar/exercise.rs
a93ca930c77d52c30bb9fe2ee54313c84bda34ea91182f5cf73cbc45e873d30e  core/src/grammar/mod.rs
47c1a20732cf244b26bb44c4d6a4dda1118af92472b2d89efa3c8a0112264f43  core/src/grammar/prescription.rs
243b456719d1001f79d62384d9fa231ee4bc9c756c83e355ee49bd688b8b409c  core/src/grid.rs
3ee6c42abc6ec8c7ea02b89ca54311b0259ae0023b23b0e65a8561571a5da51e  core/src/lib.rs
bb55355d967a9a1e621d3717b949b31b540ddfeeaea426e45fa85d006fef8fa9  core/src/model.rs
7380f761e48cd6cdad5c6920bd2133832620cc4717143ad54b92e350dad11404  core/src/preview.rs
3769ab960a3f760a3372d76a242282e0c7616d0b06c800c49391671e4ef6310d  core/src/reader/mod.rs
d502de09e6f016a1456868464327edb2f989a4ed78d1f397cb382ee61e624aea  core/src/recognize/header_table.rs
dbed19cb83c522ad6a27743b27d5d5902ef07193226284173accae39c33ef15e  core/src/recognize/mod.rs
3c58176fe6827d4f1d9130e233192904c49dad8731ed9b5c05ca2ea7e91cc1ae  core/src/report.rs
b14d430355ea0395bfbb3b7cdf0d98608654497918d6f78502f2dff05a29fed4  core/src/rewrite.rs
fd9a6693381fc6d5973149121fb5c5ddc08af78da7ddf08260e11e29e50ae4ae  core/src/sheet_score.rs
82896b200911de64a4e609c295ae28b5e4ffabe749f1ac793edad91ba34584ee  core/tests/codec.rs
9a4c343d743dd276130c31b41afdfa053b2230112f728051d544078ea962ee26  core/tests/common/mod.rs
632ad3ac4be020878e8868a3ca0aab183e9399609213d4a31916d037c9e9c32e  core/tests/limits.rs
3e4248355a81e0b2cb3d8bb5c3986dc74d7f8016e8d8766e3754d6caffa89d6e  core/tests/personal_xlsx.rs
ca65809d13946b3709554474eab6861fc29b9f4597030995a835adac8ad22922  ffi/src/bin/uniffi-bindgen.rs
0cbe5c8e847d11bc8cf5b51fe6d901535e65b158af08ac0ad70b1996a068818b  ffi/src/lib.rs
8f9f40f48722d989d35c6c6fc8faeef21c93b3baf95cda5da3fa0d777e94af5b  ffi/src/types.rs
a3c2f58cb0b52333e8ef8eb819a134e916428a7332b410d296a04d57ae05395a  ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift
06d2a217e53fb2a5cc6d44550d6868fa55351f8ef139d158b92ecc6c41b77513  ios/WorkoutApp/WorkoutApp/Domain/DayLabel.swift
1da84025c07ebda7513c10c5425a7bb127c83b5848e186b92a514b5ac909933f  ios/WorkoutApp/WorkoutApp/Domain/DiaryFile.swift
6afd0a57d57e2115fcda34ad6ed4af33e9c9082788b200213112b19d63f286f6  ios/WorkoutApp/WorkoutApp/Domain/DraftBook.swift
a4f73b6191bbaf73d4fd085332601624abe04f35a7daaae9fffabe5b3a80655b  ios/WorkoutApp/WorkoutApp/Domain/HomeFocus.swift
54537d864863a2324433f422a88712b3e88619b51884b6af63cbbabd45d7832b  ios/WorkoutApp/WorkoutApp/Domain/ReviewRows.swift
cfd52e01088206d90865ab77aff359ae4aabfeba42e4ac1b06089910d0bea266  ios/WorkoutApp/WorkoutApp/Domain/Rotation.swift
8b7158ad37cc372e33e8f4e82a31392bba230fd92cb998a516fcda808bcdfe9a  ios/WorkoutApp/WorkoutApp/Domain/SetProgress.swift
83f1174fe42949d493fa7b8c473b51183a34cbe2a0e313c6cf7478c1ebe0dd54  ios/WorkoutApp/WorkoutApp/Domain/SetSequence.swift
7587baba7514c62e92108ae40f00096b0e2b78080d27b892efac0021354507f8  ios/WorkoutApp/WorkoutApp/Domain/UndoHold.swift
4d3ed1ce11803ac07498f6b3f0b45a94743584c07e6550111db3441ebf656c04  ios/WorkoutApp/WorkoutApp/Domain/Units.swift
e15d3565db13bbf641a2d64d3b2cf8e948876cc550511a752e4bec5f36e078da  ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift
bf675ccb43dd401fc6669556a5ef2c6b3ac849ba0c1aa342ccf314bc92abb471  ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift
4ac0711477d4273274b8ea4aa9b93e4d37625dc3a14eea6da26c3f2657be5b4d  ios/WorkoutApp/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift
7735180d4f00f460ef226025a837ff072a609bf893e651861595fbd08ab9a1a7  ios/WorkoutApp/WorkoutApp/Features/History/HistoryView.swift
f4917bf01d084606bf1d37096b60792093b5fe63bb5b95a4cd50cd29ee5298eb  ios/WorkoutApp/WorkoutApp/Features/Home/HomeView.swift
b68e2a58474ccfb4c057e19e354f1c56c8bcd2599067c4bad34cda9c4f451499  ios/WorkoutApp/WorkoutApp/Features/Home/RootView.swift
adef358e07fce077fea764c30d619f3fd23ab0fa92a4578c21ef304864bdda15  ios/WorkoutApp/WorkoutApp/Features/Import/ImportFlow.swift
85d6a12b8e476ae9af705b029dc14cec1cd438ef301e8348acb330f6fa73c60a  ios/WorkoutApp/WorkoutApp/Features/Program/ProgramDetailView.swift
73eab86e07c41e780b41a8e595ccd13454f3852059ea26484688202a7cecb299  ios/WorkoutApp/WorkoutApp/Features/Review/ReviewView.swift
35599f8c1575a7e36233584198d8d0416bba4e5f7470569bbbf66ba84005e6f2  ios/WorkoutApp/WorkoutApp/Features/Review/RowEditorView.swift
dcbe43c206fd53a2e9bd6e47cc6f55f79383005ba39655e554f42ede6b744c70  ios/WorkoutApp/WorkoutApp/Features/Review/VersionSwitchView.swift
bb902bfb58bba9e38e29c3e188374613f0ff07e979e4fdd5ca9d8e8daa7bbaaf  ios/WorkoutApp/WorkoutApp/Features/Session/AddActivityView.swift
dc73b6482cf438bd092794446000e7dc1067eb9bb9bd2097b602c82aa08e6024  ios/WorkoutApp/WorkoutApp/Features/Session/AddExerciseView.swift
dafdf17d6b5cf6a456453e518bc4116ac2c30b40915eb9ad073521dffe062776  ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift
9eda7916d1f203026fa086d24bfac23b7f9a396ecf4409604c27155fc25b9431  ios/WorkoutApp/WorkoutApp/Features/Session/SessionListView.swift
ec07c087321b31785b79a76b8eadd54d400d29ca04ac98d3b38ce7767bbfbe2c  ios/WorkoutApp/WorkoutApp/Features/Settings/DebugFixtureLoader.swift
98308e9f4a874fbb0756ac87dac74475289e7f4e78548c951c7eb6c360a4daef  ios/WorkoutApp/WorkoutApp/Features/Settings/SettingsView.swift
1bb6c97624adb8dbf0129cc9725af1c851969788b498f2f8f119dcdf9ae925c7  ios/WorkoutApp/WorkoutApp/Storage/DiaryCheck.swift
81efbcca6551545758d3956b67394e23912599efe0322145ed121c8ff5167d59  ios/WorkoutApp/WorkoutApp/Storage/EventStore.swift
529a3848e2d9551a1582e8b51a336d0e73b4cb4401ad40aa15c7df3ecbabffcf  ios/WorkoutApp/WorkoutApp/Storage/Events.swift
9eca102072aa6382bdf0b6e0295c5ea08bdfc138fd9659ea83562941131ba428  ios/WorkoutApp/WorkoutApp/Storage/ImportDraftStore.swift
1a60b50678f51f2b087d1bbc5c1c6570d49f7d24203d2969b2bbebbf39d967b4  ios/WorkoutApp/WorkoutApp/Storage/ImportInbox.swift
59424d90a66f844730476dae84d9194b572e359a4fd9dfde1689af53a2e2480e  ios/WorkoutApp/WorkoutApp/Storage/JSON.swift
e47d614b4eb189e220d12888abd59a97c1bce7f2499e8d93e43f573683d2ffa0  ios/WorkoutApp/WorkoutApp/Storage/Models.swift
8c3feda45b704d4db4ef6091f7c6dec08e3640376d2f956851112bb952a70d65  ios/WorkoutApp/WorkoutApp/Storage/Projector.swift
f09e4e82d02d11a60f225183c9b3dcf182853e350b7f0d4fc3439a8f9174f48d  ios/WorkoutApp/WorkoutApp/Storage/Schema.swift
7617b0c4aa2af37f1c51b937290eb4c9e95b8c0e159eeb2b6d3773d26b8d6001  ios/WorkoutApp/WorkoutApp/Support/DiaryCheckStatus.swift
ee0db82bfcf6e8286e54f938dca453ff8f53f1bcdb202c2d6b7e3d7468e2969c  ios/WorkoutApp/WorkoutApp/Support/Log.swift
c318d7e94205248d7b38749980d1d1b759c21eb3ab4575b80553658ec6444e90  ios/WorkoutApp/WorkoutApp/Support/Theme.swift
0d61e60b386b9b80648acb591998bb48cfee5818d2155191cc49efc292a93a98  ios/WorkoutApp/WorkoutApp/WorkoutAppApp.swift
071d7f19bf08fc162fc14b753854e7c865f1a58e83040d558885ea0cce26fa41  ios/WorkoutApp/WorkoutAppTests/CoreBridgeTests.swift
c8f511ce9f087dc8b97f546c48e4907c3b7d8677bd73b44fb5e36043f78b2b62  ios/WorkoutApp/WorkoutAppTests/DiaryCheckTests.swift
c67a3b1a0642ba7cfffc6128d24b28b3e34818d2b00dee8e57d60da32f93d479  ios/WorkoutApp/WorkoutAppTests/DiaryFileTests.swift
e61b6f8bd83e0805e8014b8afe25f2ea6f7f3910b350073bebdb623de2f6a900  ios/WorkoutApp/WorkoutAppTests/EventStoreTests.swift
9da6f9cd22b6730ee1deeb3c657d683373caeef12abb23e849dacf1d7f815682  ios/WorkoutApp/WorkoutAppTests/HomeFocusTests.swift
24b64f1267d3451d754f070a9831bf706c689a94f30b33736721b57f53d37b3e  ios/WorkoutApp/WorkoutAppTests/ImportTests.swift
5c757c1943e253233b4206fbc730bc56f6a4d08fb68ffb67f4090628ae99b87e  ios/WorkoutApp/WorkoutAppTests/ProjectorTests.swift
c20b8bb337a2dacdc6e866db2d233d9c94c0bee8e95ddfe16ce2d84379623af4  ios/WorkoutApp/WorkoutAppTests/RotationTests.swift
c07121f8087df2d45d89065fc3257ba9b4db6082faf4ed7acc5c7dc10638596b  ios/WorkoutApp/WorkoutAppTests/SessionLogicTests.swift
81e0be52228cadcf7331eb2a180e491e2e5c5ab9973d0ff963a0bb5d006d6497  ios/WorkoutApp/WorkoutAppTests/SetProgressTests.swift
235de33ea64c26d1efa70a7f14280b7c0db7db8b045c3d042c3ee8dc0405147a  ios/WorkoutApp/WorkoutAppTests/TargetTextTests.swift
1913face422dbfd4999563e4c10a940904acd4dfb6dd61917a716e151b1e89fe  ios/WorkoutApp/WorkoutAppTests/TestSupport.swift
5a5e53b1205048f135279daae9f8cf07b1c5a873eca5f902df22fdfdf74bf034  ios/WorkoutApp/WorkoutAppTests/UndoHoldTests.swift
45d6c9a87fea8b00a8682f2053e4bac45ca23457b8fe76cc8734a513206e0c54  ios/WorkoutApp/WorkoutAppTests/UnitsTests.swift
93355e238458d11c554db9ab22f69acd8d4542835be51af86490241d7e948401  ios/WorkoutApp/WorkoutAppUITests/ImportReviewUITests.swift
e4d4059375a635d6247769ac66ae32d296904b909db57143a53986e666989b55  ios/WorkoutApp/WorkoutAppUITests/SessionLoggingUITests.swift
0300ba999f111f0409976bba27f06e158a7f3c42c5bf86d3f10ce6cdb20afa3c  ios/WorkoutApp/WorkoutAppUITests/WorkoutAppUITests.swift
```

</details>

### 2026-11-23

#### Added (app icon)

* PixelLift logo (pixel dumbbell with an orange progress cell) as the app icon: `AppIcon-1024.png` (light), `-dark.png` (same image; the background is already dark) and `-tinted.png` (light grey dumbbell, white progress cell, on black) in `Assets.xcassets/AppIcon.appiconset`. Rendered pixel-exact from the 1254 px source (`docs/brand/pixellift-logo-source.png`) by `scripts/make-app-icon.swift`: nearest-neighbour sampling, colours snapped to the logo's three, and edges snapped to straight rectangles, so there are no soft or jagged edges. The app builds with no asset warnings.

#### Added (repository and pipelines)

* Private GitHub repository `jessn-dev/PixelLift`; first commit.
* `.github/workflows/ci.yml` (Rust fmt/clippy/tests on Linux; iOS xcframework, unit tests, Release fixture check and, on `main`, UI tests on the self-hosted Mac runner) and `.github/workflows/release.yml` (manual TestFlight upload with an App Store Connect API key, build number = run number, E6 checksum inventory artifact). `ios/ExportOptions.plist`, `scripts/checksum-inventory.sh`, setup guide `docs/ci.md`.
* The glance-pass brief and review reports moved from the repo root to `docs/reviews/glance/`; the stale root `design_draft.md` was removed.

#### Verified (rollback check, before the first TestFlight upload)

* A diary written by the candidate build (13 events: an Undo void with `reason: "undo"`, a History void, two skips, one corrected skip) was restored by the **pre-pass code** (the snapshot in `ios/build/prepass/`): it decoded, validated, restored and rebuilt with no unknown events; 6 sets, 2 voided, the session finished. As expected, the old build shows the remaining skip as a set with no values (display only). Diary kept at `ios/build/rollback/diary-candidate.json`.
* The paid Apple Developer Program is active on team `YV77HKFXAP` (the team the project already signs with). `Info.plist` already sets `ITSAppUsesNonExemptEncryption = false`.

#### Added (glance pass P5 and P6: diary check, Release fixtures, docs)

* **Launch diary check** (`Storage/DiaryCheck.swift`, `Support/DiaryCheckStatus.swift`): at every launch (off in XCTest runs unless `-enable-diary-check`), a main-actor snapshot of the diary and the screens, compared in the background. A mismatch writes `Application Support/DiaryCheck/<UTC time>-<id>.json` (ids only).
* **Settings › Data:** "Check diary now" with a status line ("Match · N sets", "Out of date: run again", the mismatch or failure text), "Share mismatch reports", and "Rebuild projections" in every build with the confirmation texts.
* **Release builds exclude the debug fixtures** (`EXCLUDED_SOURCE_FILE_NAMES[config=Release] = *.xlsx`); checked: the Release `.app` has no `.xlsx`.
* **Epic 1 design:** "Review round 4" section, clock rule in the M5 row and release gate, pointer notes on "Sets today", the rotation counter and the session screen.
* Tests: `DiaryCheckTests` (4), `DiaryCheckUITests` (launch wiring). Unit tests: 67 passing; UI tests: 11 passing (full suite, including the import tests with the Debug fixtures).

#### Added (glance pass P4: Home, Root, Program, History, Settings, gate met)

* **Home:** a focus card first (the open workout with Resume, or "Today's completed workout"), "Next in your program" with the full sheet label and "Cycle N · Day N", the rings below; recompute paused while a pushed screen covers Home (Recent sessions and History now go through Home's path).
* **"+" menu:** "Resume Full Body A" / "Resume free session" while a session is open.
* **Program screen:** "when this cycle ends", "next cycle".
* **History:** tap a set to Correct (pencil cue); voided rows marked for VoiceOver; Save disabled while reps/seconds are blank or invalid or the weight does not parse; skipped sets correctable with "timed" from the planned target, or disabled with an explanation; "· cycle N".
* **UI tests:** Skip passed over after a relaunch and counted on the completed card; D7 correct 21 → 12 survives a relaunch; Home numbers update after a session; D4 now checks History. Force-quit test checks the Home card and where Resume lands. UI tests: 10 passing.

#### Added (glance pass P3: session screen and All sets, gate met)

* **Session screen** (`GuidedSetView.swift`, `SessionScreen`): Log set with a 700 ms lock set before the write, a freshness check on fresh data in the same step, success and error haptics, and the values captured at the tap; per-field drafts (`DraftBook`) over a `Suggestion` refreshed on every reload, with "From this session / last time" and "Suggested (· low end of target)" captions; the Last logged line with Undo (hidden after an Undo until the next log, from the diary); the Undo hold with restored values (also after a relaunch); pick, hold and plan-order precedence; Retry that replays only the failed action; target headline, "Program note:", "+ Warm-up or extra set", "N of 20 sets logged"; a signpost per Log set; a keyboard "Done" button (number pads have no return key).
* **All sets** (`SessionListView.swift`): Skip set (swipe or long press), "Skipped" rows, disabled while locked.
* **UI tests:** `SessionLoggingUITests` (double tap saves one set; D4 Undo keeps the other set's draft; an out-of-order Undo survives a relaunch with its values). The force-quit test waits for the lock and expects "3 of 20 sets logged". UI tests: 7 passing; unit tests: 63 passing.

#### Removed

* The 1-second "Saved ✓" flash and the "Last time" line on the session screen.

#### Added (glance pass P2: domain, gate met)

* `Domain/SetProgress.swift`: `shouldWrite` (freshness check), `isDone`, `progress` (done/skipped/total), `isWorking`, the shared cached `plan(versionId:dayIndex:cache:in:)`, and `planned(for:setIndex:in:)` for "timed" on skipped sets.
* `Domain/UndoHold.swift` (`find`, `hidesLastLogged`), `Domain/HomeFocus.swift` (with an explicit day window), `Domain/DayLabel.swift` (strips a leading weekday), `Domain/DraftBook.swift` (per-field drafts, `nil` untouched, `""` cleared).
* `SetSequence`: §6 target wording ("Target 12–15 reps", "Exercise target · 50 reps total", "To failure", "No target in your sheet", "Target 400 m", "Sheet says: …", "Drop set · …"), `now(plan:logged:picked:hold:)`, `next(plan:logged:now:)`, `repsSuggestionIsTargetLow`.
* Tests: `UndoHoldTests` (Pure rule), `SetProgressTests`, `HomeFocusTests`, `TargetTextTests`, `SessionLogicTests`, plus helpers in `TestSupport.swift`. Unit tests: 63 passing (was 37). No new warnings.

#### Changed

* `WeekStats` and `XPPreview` count only done sets as working sets (skips never count) and use `SetProgress.plan`.
* The session screen, All sets and the Program screen show the new target wording already (the screens themselves change in P3/P4).

#### Added (glance pass P1: storage and support, gate met)

* **Pre-pass snapshot** for the rollback check: `ios/build/prepass/WorkoutApp.app` (Debug, simulator) and `source-before-glance-pass.tar.gz` (git-ignored).
* `Log.session` and `Log.signposter` (`Support/Log.swift`).
* `TargetEvent.reason` (optional, nil writes no key) and `VoidReason.undo` (`Storage/Events.swift`). `currentSchemaVersion` unchanged.
* `EventStore`: "set saved" and "set voided" lines logged after `context.save()` succeeds; a "save failed" line with session, set position and error domain/code replaces the old `Log.db` line; new queries `setView(eventId:)`, `sessionVoids(sessionId:scanLimit:)` and `newestSetLoggedSeq(sessionId:)`.
* `WorkoutAppTests/UndoHoldTests.swift` (Decoding and Store parts, 5 tests). Unit tests: 37 passing (was 32). No new build warnings.

#### Removed

* `EventStore.lastEventId()` (no callers).

#### Added

* `concepts_brief.md`: the "Glance, Log, Put Down" pre-M5 logging pass, brainstormed and reviewed by 7 Goldfish lenses. All decisions D1-D8 are resolved in it.
* `docs/designs/glance_log_put_down.md`: the design for that pass (status Proposed). It has 7 user journeys, a technical plan, 25 rejected alternatives and a 30-file implementation plan. The Epic 1 design doc gets a "Review round 4" pointer when the pass is built (plan item 29).

* EGM review of `docs/designs/glance_log_put_down.md`, Stages 5-9. Reports in the repo root: `zoom_out_report.md` (0 Blockers, 7 Majors, 6 Nits), `comprehension_report.md` (0/7/9), `critic_report.md` (0/17/25), `intermediate_zoom_out_report.md` (0/8/6), `implementation_readiness_report.md` (3/21/16). The author concluded the review with all findings open, then resolved them the same day with `egm-resolve` (`goldfish_review_report.md`, `review_answers.md`). The design was rewritten with every accepted fix.

#### Decided (review resolution)

* **E1:** the Undo hold is kept across a relaunch and completed: only prescribed sets, the newest void of the session decides (by `seq`), restored values are rebuilt from the voided set.
* **E2:** the launch diary check stays automatic: a snapshot on the main actor, the comparison in the background, a mismatch report file per check, and "Rebuild projections" available in Release builds.
* **E3:** skipped sets can be corrected in History; "timed" comes from the stored plan snapshot.
* **E4:** G6 is narrowed: the card, session header and Sets today count done prescribed sets the same way.
* **E5:** the Next card is headed "Next in your program" and shows the full sheet label; title only on the active card, completed card and "+" menu.
* **E6:** the clock rule is file-based and proven by SHA-256 checksum manifests in the CHANGELOG at each upload (no git until Epic 1 ends).
* **T3 updated:** reps show "Suggested" or "Suggested · low end of target" while prefilled and untouched.
* **Stage 9 round 2** (`implementation_readiness_report_round2.md`: 0 Blockers, 14 Majors, 32 Nits; the single permitted re-audit). All accepted with refinements (`review_answers_round2.md`) and applied:
    * A pick suppresses the Undo hold only while active; a committed prescribed Undo clears the pick and shows the correction set.
    * Last logged stays hidden while any Undo void is newer than the latest log, derived from the diary (survives relaunch).
    * A `Suggestion` state recomputed on reload and NOW change; values captured at the tap feed the write and Retry.
    * "Timed" for a skipped set comes from its planned set; if unresolvable, Correct is disabled with an explanation.
    * Mismatch reports are shared from Settings; an always-visible "Check diary now" tied to the store revision drives the gate.
    * The clock rule uses a full Swift/Rust checksum inventory per upload plus a confirmed writer list.
    * New testable seams `SetProgress.shouldWrite` and `DraftBook`; the plan is renumbered to 32 items.
* Drafts are per field (`nil` untouched, `""` cleared). The lock is set before the write and released 700 ms after the save, or at once on failure. Retry replays only the failed action. `append` stays unchanged. "Save failed" lines carry session, set position and error code.

#### Decided (while drafting the design)

* **T1:** an Undo correction in progress is remembered by an optional `reason: "undo"` field on `SetVoided`, read back from the diary. No store migration.
* **T2:** the double-tap guard is a fixed 700 ms lock plus a re-check of saved sets inside `logSet`.
* **T3:** suggested values look the same as typed ones. Only the weight shows a source caption.
* **T4:** a `session` log category plus a launch check that compares the diary with the projections (DEBUG and TestFlight builds).
* After an Undo, picking another set ends the hold only until the app is closed (accepted difference from D5).
* Changes to the FFI or the Rust core also restart the M5 2-week clock after the first TestFlight upload.

#### Decided (pre-M5 logging pass; not yet in the design doc)

* **D1-D2:** the M5 2-week clock starts with the first TestFlight build. The whole pass goes into that build. After upload, write-path changes restart the clock and display-only changes do not.
* **D3:** "Sets today" keeps its count. Home shows "4 of 20 sets logged" on the active card and "20 of 21 sets logged" under "Today's completed workout".
* **D4:** after Log set, a haptic plus a "Last logged · Lat pulldown, set 2 · 100 lb × 12 · Undo" line that stays until the next log. Undo voids the exact record and restores its values. Drafts stay with their set.
* **D5:** Resume opens the first pending set in plan order, except for an Undo correction in progress. A Skip set action is added to All sets.
* **D6:** each pass through the rotation is a "Cycle". "Week" means only the calendar week. Week template stays 0.
* **D7:** a typo fix means correcting weight, reps or duration. Tapping a History row opens Correct. Adding a missed set is deferred to after M5.
* **D8:** final wording table in `concepts_brief.md`.

### 2026-11-22

#### Added (M4: import and review, gate met)

* **Import:** the file picker (`.xlsx`, `.ods`, PDF for the refusal message) and "Open in" from Mail and Files (`Info.plist` document types). Files are copied to the inbox cache first, and drafts are saved as JSON with autosave, Resume and Discard on Home. Cached files older than 30 days with no draft are removed on launch.
* **Review screen:** sheet picker, day cards with ✅ ⚠️ 🟥 rows and their source rows, ok/unsure/unreadable counts, the parse report, add and delete rows, and Save (blocked until 🟥 rows are fixed or kept as is).
* **Row editor:** live preview (150 ms debounce) with error positions, canonical examples, and quick buttons (sets −/+, last set to drop set, split superset, merge with next), plus "Keep as is" and delete.
* **Version switch sheet:** current and new days side by side, a reorder warning, three choices with nothing preselected, and the save in one batch.
* **Program screen:** active version's days, versions list, cancel a scheduled switch. Linked from Home and Settings.
* **Diagnostics export:** consent screen; includes only the selected sheets.
* **Broken test file** `fixtures/review_broken/broken_program.xlsx` and `scripts/make-broken-fixture.py`.
* **Tests:** 32 Swift unit tests, 4 UI tests and 45 Rust tests, all passing.

#### Fixed

* The floating tab bar covered the review screen's Save button. It now shows only on the Home root.
* The floating tab bar covered the last card on Home ("Recent sessions"). The bar's height is now measured, and Home, History and Settings leave that much bottom margin.
* `-reset-store` (tests) now also clears unfinished import drafts and the inbox cache.

#### Added (M3: storage and logging, gates passing)

* **FFI:** all 10 core calls exported through UniFFI (`ffi/src/lib.rs`, with `catch_unwind` on every call) and mirror types (`ffi/src/types.rs`). XCFramework and Swift bindings rebuilt.
* **iOS storage** (`ios/WorkoutApp/WorkoutApp/Storage/`):
    * the event-sourced diary (`EventRecord`, `Meta`)
    * all event payloads, including activities, free sessions, timed sets, `set_group_index` and unknown events (A5-A9)
    * projections, `Projector`, `EventStore` (atomic batches; a scheduled switch on wrap goes in the same batch)
    * versioned SwiftData schema and migration plan, with a store backup before opening
* **Domain:** `Rotation`, `SetSequence` (supersets alternate, drop sets follow), `Units` (kg/lb, round to 0.5), `DiaryFile` (export and restore; accepts unknown events).
* **Screens:**
    * Home: next day, Start, Skip, Pick, free session, Log activity
    * guided session: NOW card, Last time, prefill, warm-up and extra sets, add exercise (timed toggle), add activity, show all sets, finish
    * History with Correct and Void; Settings with units, export, restore (type RESTORE), versions, rebuild projections
    * DEBUG "Load my program" (bundled trimmed `.xlsx`)
* **Tests:** 22 Swift unit tests and 1 UI test, all passing on the iOS 27.2 simulator. The UI test logs 3 sets, force-quits, relaunches, checks the sets survived, finishes, and checks that the next day is Wednesday. The FFI has a Rust panic-guard test.

#### Added (XP preview and ring fixes)

* `Domain/XPPreview.swift`: attendance-only XP and level, calculated from the diary and shown as a fourth item under the rings ("Level 1 · 100/300 XP · preview"). 3 new unit tests (25 in total, all passing, plus the UI test).
* The activity goal defaults to 60 min a week and is adjustable in Settings. "Sets today" now counts today's program sessions only.
* An "overtraining" signal is logged as an idea in the PixelLift brief (not decided; the cautions are noted).

#### Added (visual design implemented)

* `Support/Theme.swift`: colours, dark screen background with blue header glow, `glassCard()` (native glass on iOS 26+, blur material on iOS 17-25), progress rings, ring legend, chips, primary and secondary button styles.
* `Features/Home/RootView.swift`: floating tab bar (Home, History, +, Settings). The **+** starts the next day, a free session or an activity.
* `Domain/WeekStats.swift`: gym sessions this week out of P, sets today out of planned, activity minutes this week out of a 150-minute default goal.
* Home restyled: greeting, rings card, Next card (Start, Skip, Pick), "This week 2/3" card, Recent sessions. The session screen has a large NOW card (big weight and reps fields, chips, last time). History and Settings use the dark background. The app is forced to dark mode.
* All 22 unit tests and the force-quit UI test pass on the iPhone 17 Pro simulator (iOS 26.4).

#### Decided

* Visual design: 8-bit pixel style for the logo only. The screens follow the author's dark glass mockup style (style only; the mockup's "SnapSets" name, logo and photos are not used). The mockup's content is mapped to Epic 1 decisions: weekly-quota rings, Recent sessions instead of PRs, "This week 2/3" instead of a daily streak, and tabs Home, History, +, Settings. Recorded in the Epic 1 design under "Visual design".

* **Coach `.ods` (group A) removed from Epic 1** (Epic 1 design, "Review round 3 amendments"). The author no longer has a coach.
    * M0 (V2-V6 expected outputs) and M2b (generic recognizer, group A gate, V6 holdout) move to a later epic about other people's files.
    * G1 is now the personal `.xlsx` at 100%.
    * M4's gate is the personal `.xlsx` with 0 edits, plus a deliberately broken test `.xlsx` that exercises every ⚠️/🟥 state.
    * The grammar keeps reading coach notation. Non-matching `.ods` files get "layout not supported".

#### Changed (project settings)

* `ios/WorkoutApp/WorkoutApp.xcodeproj/project.xcproj`: `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD` set to YES, so the iPhone app can also run on the Mac ("My Mac (Designed for iPhone)"). Built and checked. Also checked running on the iPhone 17 Pro simulator (iOS 26.4).

#### Still to check by hand (M3 gate)

* A full session logged on the iPhone in airplane mode.

#### Added (M2a: personal `.xlsx` parser, done)

* **Rust core parser** in `core/src/`:
    * `reader/` (`.ods` and `.xlsx` detection, the 25 MB, 500-entry and 100 MB limits)
    * `grid.rs` (cells, text normalization)
    * `model.rs` and `codec.rs` (program model, JSON with schema upgrade chain, unknown blocks kept)
    * `grammar/` (exercise cells with superset splitting, prescriptions with rep lists, ranges, drop-set tails and seconds, canonical writer)
    * `recognize/` (recognizer trait, `HeaderTableRecognizer`)
    * `sheet_score.rs`, `assemble.rs` (draft rows, `build_program`), `report.rs`, `preview.rs`, `rewrite.rs` (quick actions), `diagnostics.rs` (selected sheets only)
    * `lib.rs` (public API mirroring the FFI table)
* **Dependencies:** `calamine` 0.38, `winnow` 0.7, `zip` 9.8, `thiserror` 2, `serde`, `serde_json`, `sha2` 0.11.
* **Tests:** 43 in total, all passing. The personal `.xlsx` gate scores **100%** (25 rows) on `fixtures/personal_xlsx/expected/program.json`. Also: LiftVault files refused, `Workout Log` never chosen, codec round trips, size and zip-bomb limits, `build_program` round trip. `cargo clippy` gives 0 warnings, and the iOS targets still compile.
* **Fixtures:** `fixtures/liftvault/` (3 LiftVault files, for the refusal tests and the later M2b report).

#### Changed

* Epic 1 design: added an "As built in M2a" note under A1 (reader in one file, recognizer `accepts()`, extra column roles, `DraftRow.note` and `note_kind`, `import_draft_to_json`, canonical spacing). Canonical examples now read `3sets 5-8 reps`.

* `docs/designs/epic1_import_and_offline_logging.md`: added "Review round 2 amendments" (A1-A15), with inline pointer notes wherever they change the Technical Plan, Goals, Non-Goals, CUJ 6, the error table and the phase table. Summary:
    * A1: the personal `.xlsx` table layout is imported by a new `HeaderTableRecognizer`. The structural rule is a header with a day column. LiftVault `.xlsx` files get a new `UnsupportedLayout` error.
    * A2: M2 is split into M2a (`.xlsx`, built first, gated at 100%) and M2b (group A `.ods`); both must pass.
    * A3: trimmed fixture `fixtures/personal_xlsx/`, with no body data, gym name or nutrition.
    * A5-A9: unknown-event case, activities (cardio, recovery, other; minutes), free sessions, `set_group_index` and `technique_kind` on `SetLogged`, timed sets in seconds.
    * A10, A14, A15 (planned weekdays, pause, game enabled): specified now, built in PixelLift R1.
    * A11: diagnostics export limited to the selected sheets.
* Renamed the PixelLift brief from `concepts_brief.md` (project root) to `docs/designs/pixellift_rpg_concepts.md`, so Epic 1 amendment #6 can't archive it (brief amendment A13).
* `docs/designs/epic1_import_and_offline_logging.md`: amendment #6 now notes that its "move `concepts_brief.md`" step means the old Epic 1 brief, which is already archived.

#### Added

* `fixtures/personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx`: the personal `.xlsx` fixture (amendment A3).
    * Kept: `Training_#1`, `Split_Training`, `12-Week Roadmap` and `Workout Log`.
    * Removed: `Reminders`, `Nutrition`, `food_reminder_sheet` and `Body Progress`.
    * The training-window row is blanked and document metadata is stripped.
    * Checked: no gym name, body measurements or training times remain.
* `scripts/trim-personal-xlsx.py`: makes the fixture above from the git-ignored original (needs `openpyxl` 3.1.5).
* `fixtures/README.md`: explains the fixture and why it is trimmed.
* `CHANGELOG.md` (this file), backfilled from 2026-11-17.

### 2026-11-18

#### Added

* **M1 build spike (Rust to iPhone), verified working.**
    * Rust workspace (`Cargo.toml`, resolver 3, edition 2024), pinned to Rust 1.100.0 with the `aarch64-apple-ios` and `aarch64-apple-ios-sim` targets (`rust-toolchain.toml`).
    * `core/` (crate `workout-core`): `core_version()` plus one test.
    * `ffi/` (crate `workout-ffi`): UniFFI `=0.32.2` bindings exporting `core_version()`, the `uniffi-bindgen` tool, and `uniffi.toml` (Swift module `WorkoutCore`).
    * `scripts/build-xcframework.sh`: builds Rust for the device and the simulator, generates the Swift bindings, and packages `WorkoutCoreFFI.xcframework`.
    * `ios/WorkoutCoreBindings/`: local Swift package (product `WorkoutCore`). Its generated code builds in Swift 5 mode.
    * `ios/WorkoutApp/`: Xcode 27 app project (bundle ID `io.github.jessn-dev.WorkoutApp`), iPhone only, iOS 17 minimum, Swift 6, linked to `WorkoutCore`. `ContentView` shows `coreVersion()`.
    * Verified: "core 0.1.0" shows on the iPhone 18 Pro simulator (iOS 27.2) and on a physical iPhone 16 Pro Max.
* `.gitignore` for Rust, Xcode, generated bindings, IDE files and `workout_samples/`.
* `README.md`: overview, privacy note, prerequisites, layout and build commands.
* `docs/reviews/goldfish_review_report.md`: resolution of the Epic 1 readiness review (E1, E2 and items 1-7 accepted; items 8-78 to be decided during implementation).
* `docs/notes/rpg_blueprint_extracted.md`: text extracted from the RPG blueprint PDF (market claims unverified).
* PixelLift brainstorm brief (habit layer, RPG game skin, name and logo), now at `docs/designs/pixellift_rpg_concepts.md`, with its round-by-round history in `docs/archive/pixellift_rpg_brief_history.md`.

#### Changed

* `docs/designs/epic1_import_and_offline_logging.md`: "Review round 1 amendments" added (`build_program`, program, event and DiaryFile JSON schemas, Rust owns all JSON, 10 FFI calls, the accuracy metric, the phase table).

#### Removed

* `main.py` and `.venv/` (unused Python leftovers).

#### Decided

* App name: **PixelLift** (USPTO trademark, domain and social handles not checked yet). The bundle ID stays neutral.
* Epic 1 also imports the author's current 3-day `.xlsx` program. Both the `.xlsx` and the coach `.ods` must pass before Epic 1 leaves M2, and the `.xlsx` path is built first.
* Epic 1 data-contract amendments A1-A15 (unknown-event case, activities, free sessions, timed sets, `set_group_index`, planned weekdays, pause and game-enabled events) must be written into the Epic 1 design before M2.
* Build order: Epic 1, then Epic 1b (AWS backup), then the PixelLift layers.
* The XCFramework lives in `ios/WorkoutCoreBindings/Frameworks/` (SwiftPM requires it inside the package), not `ios/Frameworks/` as the Epic 1 design says. The design doc will be corrected under review item 26.

### 2026-11-17

#### Added

* `docs/designs/workout_program_importer.md`: RFC for importing a coach's workout program and logging sets offline.
* `docs/designs/epic1_import_and_offline_logging.md`: Epic 1 design (status Proposed).
* `docs/reviews/implementation_readiness_report.md`: Epic 1 readiness review (6 blockers, 40 majors, 31 nits).
* `docs/notes/brainstorm.md` and `docs/notes/aws-plan.md`: author's notes.
* `docs/archive/concepts_brief.md` and `docs/archive/design_draft.md`: archived Epic 1 brainstorm brief and draft.
