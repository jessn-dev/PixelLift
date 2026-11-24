# Changelog

All notable changes to this project are recorded here, newest first.

* The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Entries are grouped by date while Epic 1 is in progress.
* Version numbers start when the first TestFlight build ships.
* The private GitHub repository will be created after Epic 1 is finished. Until then, this file is the project history: nothing is committed to git yet.
* How to add an entry: put it under **Unreleased**, in the section for today's date, under one of **Added**, **Changed**, **Removed**, **Fixed** or **Decided**. **Decided** records design decisions that change no file.

## Unreleased (Epic 1 in progress)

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
