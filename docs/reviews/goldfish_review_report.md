# Goldfish Annotated Review Report

**Status:** partially resolved (2026-11-18). Accepted: E1, E2, Items 1-7. Items 8-78 open, to be decided during implementation.

**Target:** `docs/designs/epic1_import_and_offline_logging.md` (lines 797-1461, Detailed Implementation Plan)
**Source findings:** `implementation_readiness_report.md` (Stage 9, round 1: 6 Blockers, 40 Majors, 31 Nits, plus 1 Major candidate)

**Totals:**

| Category | Count |
| :--- | :--- |
| PROPOSE FIX | 75 |
| ESCALATE | 2 |
| DECLINE | 1 |
| CONTEST | 0 |

I wrote the design, and I found no finding I could disprove with evidence the reviewers could read. Where a reviewer offered more than one fix, the proposed edit names the one I chose and says why. You can overrule any of those choices in the interactive breakdown.

---

## Escalated (need your knowledge, not just approval)

### [Issue E1] [`egm-style` + `egm-implementation-readiness`] - Severity: Major
*   **Affected Scope:** [Lines 849-857, 1419](./docs/designs/epic1_import_and_offline_logging.md#L849-L857) (#5, #6, #74)
*   **Discrepancy Description:**
    *   #5 deletes `main.py` and `.venv/` only "after confirming with the author".-Yes delete these
    *   The root files `concepts_brief.md` and `design_draft.md` aren't covered.- Archive this docs/archive
    *   #74 is marked Create, but the file now exists.- EXPLAIN THIS IN DETAIL
*   **Rationale:** the file boundary has to be fixed before work starts.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** only you can decide whether the PyCharm sample and `.venv` can go, and what happens to the brainstorm artifacts. #74 → Modify is mechanical and will be applied either way.
*   ***Proposed Edit:***
    *   Location: #5, #6, #74.
    *   Change: record your decision for #5 (delete, or keep). Add `concepts_brief.md` and `design_draft.md` to #6, either as a move to `docs/notes/` or as an explicit "stays". Mark #74 as Modify.

### [Issue E2] [`egm-implementation-readiness`] - Severity: Major (part of 1-6) EXPLAIN this in detail
*   **Affected Scope:** [Line 551 (Technical Plan) and the M1 phase](./docs/designs/epic1_import_and_offline_logging.md#L797-L806)
*   **Discrepancy Description:** the time box for the M1 build spike, after which the CloudKit fallback triggers, is never set.
*   **Rationale:** a fallback with no trigger never fires.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** the length depends on how much time you have each week, which isn't in any file.
*   ***Proposed Edit:***
    *   Location: the new phase table (see Issue 7).
    *   Change: "M1 time box: **N weeks** of part-time work. If the app can't call `core_version()` on a device by then, re-decide Alternative A (Swift-only)." Reviewers suggested 2 weeks.

---

## Prioritized Findings & AI Suggestions

### Blockers

### [Issue 1] [`egm-implementation-readiness`] - Severity: Blocker (1-1)
*   **Affected Scope:** [Lines 873, 952-986, 1299-1318](./docs/designs/epic1_import_and_offline_logging.md#L873) (#8, #18, #21, #60, #61)
*   **Discrepancy Description:** no function rebuilds a `Program` from edited review rows. `program_to_json`'s input is unclear, and `DraftRow` has no row ID.
*   **Rationale:** Save can't produce the reviewed program.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** a real gap. Rust must own reassembly, because it owns the schema.
*   ***Proposed Edit:***
    *   Add `build_program(draft_json, rows: Vec<RowText>) -> BuiltProgram { program_json, report_json, day_labels: Vec<String> }` to #8, #18, #31, #32 and the FFI table. It re-runs the grammar on each row and reassembles the days in row order.
    *   Remove `program_to_json`.
    *   Add these fields to `DraftRow`: `row_id: u32`, `day_index`, `block_title`, `kind: Exercise|DayHeading|SectionLabel|Note`, `origin: Parsed|Added`.
    *   Define `RowText { row_id, kind, exercise_text, prescription_text, acknowledged }`.
    *   Add row: insert after the selected row, in the same day, as `kind = Exercise`, with empty text and status Unreadable until edited, and a `Src` with no row or column.

### [Issue 2] [`egm-codebase-details`] - Severity: Blocker (1-1)
*   **Affected Scope:** [Lines 881-895, 1063-1070](./docs/designs/epic1_import_and_offline_logging.md#L881) (#10, #11, #32)
*   **Discrepancy Description:** the persisted program JSON schema is missing: undefined types, no field types, no serde layout, and no `Unknown.raw` type.
*   **Rationale:** `program_json` is permanent once it's in events.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** a real gap, made final by G5.
*   ***Proposed Edit:*** in #10, add a full type table with field names, Rust types and serde attributes:
    *   **Enums:** `#[serde(tag = "kind", rename_all = "snake_case")]` on `Block`, `Target`, `Count`, `Intensity`, `WeekRange` and `TechniqueKind`.
    *   **Numbers:** `Qty { lo: u32, hi: u32 }`.
    *   **`Src`:** `{ sheet: String, row: Option<u32>, col: Option<u32>, raw: String }`, with rows and columns 1-based.
    *   **`Note`:** `{ kind: RestRule|WarmUp|Banner|Title|Other, text, src }`.
    *   **`Rest`:** `{ seconds: Option<u32>, raw }`, using a fixed word table: `one`–`ten` → 1–10, `minute(s)`/`min` → ×60, `sec(s)`/`second(s)` → ×1.
    *   **`WeekRange`:** `Open | Range { lo, hi }`.
    *   **`Intensity`:** `Rpe(Qty) | PercentEffort(Qty)`. This keeps the earlier decision: effort is an intensity, not a load.
    *   **`Unit`:** `M | Km | Ft | Yd | Mi`.
    *   **`Unknown`:** `{ kind: String, raw: serde_json::Value }`, written back out as is. In #32 it's carried as a `String`.
    *   Add one golden JSON example: V5 row 7, with its drop set.

### [Issue 3] [`egm-codebase-details`] - Severity: Blocker (1-2)
*   **Affected Scope:** [Lines 1192-1209, 1274-1280](./docs/designs/epic1_import_and_offline_logging.md#L1192) (#48, #49, #57)
*   **Discrepancy Description:** event payload JSON isn't defined: casing, `type` strings, `slot_ref`, decimal and date formats. The default Swift enum encoding wouldn't match, and `Data` would be written as base64.
*   **Rationale:** this is the format epic 1b uploads and restore reads.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** a real gap.
*   ***Proposed Edit:*** apply the reviewer's fix as written:
    *   `type` is the PascalCase event name.
    *   `payload` is the bare struct, with snake_case `CodingKeys`.
    *   Add a payload table per event: field, Swift type, JSON key, required.
    *   `slot_ref = { week_template, day, block, slot }`, all integers. It's valid only within one `version_id`.
    *   Decimals are strings using `.`, with no exponent and no trailing zeros.
    *   Dates use `yyyy-MM-dd'T'HH:mm:ss.SSS'Z'`, with `.sortedKeys`.
    *   `DiaryFile.events[].payload` is an embedded JSON object.
    *   Commit one golden JSON file per event type, under `ios/WorkoutAppTests/Fixtures/events/`.

### [Issue 4] [`egm-implementation-readiness`] - Severity: Blocker (1-2)
*   **Affected Scope:** [Lines 1063-1070, 1192-1199, 1229-1234](./docs/designs/epic1_import_and_offline_logging.md#L1063) (#32, #48, #52)
*   **Discrepancy Description:** UniFFI types aren't `Codable`. No FFI call produces the report JSON or the snapshot JSON. The absolute cache path breaks after an app update.
*   **Rationale:** Swift can't persist drafts or snapshots as planned.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** a real gap. Keeping Rust as the JSON producer avoids hand-written `Codable` code that drifts from the generated types.
*   ***Proposed Edit:***
    *   `ImportDraft` gains `draft_json: String`.
    *   Add `import_draft_from_json(json) -> ImportDraft` and `slot_snapshot_json(program_json, slot_ref) -> String`. `build_program` returns `report_json` (Issue 1).
    *   Drafts store `draft_json` and the edited `RowText` as JSON written by Swift. `RowText` is simple enough that Swift defines a `Codable` mirror of it.
    *   Store only the cache **file name**, relative to `Caches/ImportInbox/`.
    *   The final FFI table becomes `parse_spreadsheet`, `import_draft_from_json`, `preview_exercise_cell`, `preview_prescription`, `apply_quick_action`, `build_program`, `program_from_json`, `slot_snapshot_json`, `diagnostics_bundle` and `core_version`. That's 10 calls, so update line 10 and the "Supersedes" note.

### [Issue 5] [`egm-implementation-readiness`] - Severity: Blocker (1-3)
*   **Affected Scope:** [Lines 1211-1217, 1244-1253](./docs/designs/epic1_import_and_offline_logging.md#L1211) (#50, #51, #54)
*   **Discrepancy Description:** it's unclear whether the scheduled switch at wrap is a stored event or derived state, so a rebuild could apply it twice.
*   **Rationale:** replay has to be deterministic.
*   ***AI Suggestion:*** PROPOSE FIX, using option (a)
*   ***Justification:*** the Technical Plan (line 414) already says "stored as `VersionActivated`". Option (a) makes every state change an event, which is your earlier decision.
*   ***Proposed Edit:***
    *   When a `SessionFinished` or `DaySkipped` causes a wrap while a switch is pending, `EventStore` appends `[that event, VersionActivated(mode: scheduled, start_day_index: 0)]` in one batch.
    *   The Projector never activates a version on its own.
    *   Add `mode: scheduled` to `VersionActivated`.
    *   Add a `ProjectorTests` case: a rebuild after a scheduled switch matches the step-by-step state.

### [Issue 6] [`egm-implementation-readiness`] - Severity: Blocker (1-4)
*   **Affected Scope:** [Lines 1005-1019, 1120-1126, 1438-1439](./docs/designs/epic1_import_and_offline_logging.md#L1005) (#24, #25, #39)
*   **Discrepancy Description:** "field accuracy" and the expected-output schema aren't defined.
*   **Rationale:** M0 can't start without them.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** a real gap.
*   ***Proposed Edit:***
    *   Define the metric:
        *   Match rows by `(sheet, src.row)`.
        *   The fields per row are each slot's name, then each set group's count, target and technique, then the row status.
        *   Accuracy = correct fields ÷ expected fields, per file. A missing or extra row counts all its fields wrong.
        *   Fail if any of V2-V5 is below 95%.
    *   Expected files become **JSON**, `fixtures/group_a/expected/V{n}.json`, read with `serde_json`. That avoids picking a YAML crate when `serde_yaml` is unmaintained.
    *   Add the schema, and an example for V5 Monday.
    *   G1's "prescription fields" = this set of fields.

### Majors

### [Issue 7] [`egm-implementation-readiness`] - Severity: Major (1-6)
*   **Affected Scope:** [Lines 797-806](./docs/designs/epic1_import_and_offline_logging.md#L797)
*   **Discrepancy Description:** files aren't mapped to milestones, there are no exit checks, there's no M3 fixture loader, and there's no M1 time box.
*   ***AI Suggestion:*** PROPOSE FIX (the time-box value is escalated in E2)
*   ***Justification:*** a real gap.
*   ***Proposed Edit:*** add a phase table giving each milestone's entries and exit command:
    *   **M1:** a simulator build that shows `core_version()`.
    *   **M2:** `cargo test --workspace` passes the bar.
    *   **M3:** the `WorkoutAppTests` unit tests and the force-quit UI test pass.
    *   **M4:** all 5 group A files can be imported and saved.
    *   **M5:** the release gate.

    Also add a DEBUG-only "Load fixture program" action, which parses the bundled V5 file and saves it with no review, in a new file `ios/WorkoutApp/Features/Settings/DebugFixtureLoader.swift`.

### [Issue 8] [`egm-codebase-details`] - Severity: Major (1-3)
*   **Discrepancy Description:** there's no atomic multi-event append, so Save and Change each write two events in separate saves.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add `append(_ events: [DiaryEvent])`, which gives consecutive `seq` values and does one `save()`. Every multi-event call site uses it (#51, #60, #62, #67).

### [Issue 9] [`egm-implementation-readiness`] - Severity: Major (1-5)
*   **Discrepancy Description:** `debug_trigger_panic` isn't in the release-only XCFramework, so `CoreBridgeTests` won't compile.
*   ***AI Suggestion:*** PROPOSE FIX, by dropping the Swift panic check
*   ***Justification:*** a second test build of the XCFramework adds build complexity for one test. Rust can test the `catch_unwind` wrapper directly.
*   ***Proposed Edit:*** remove `debug_trigger_panic` from #31 and #71. Add `ffi/tests/panic.rs`, which calls the internal wrapper with a panicking closure and asserts `FfiError::Internal`.

### [Issue 10] [`egm-implementation-readiness`] - Severity: Major (1-7)
*   **Discrepancy Description:** the fuzz crate is in the workspace, `--workspace` builds it, and cargo-fuzz needs nightly.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   In #3: `members = ["core", "ffi"]` and `exclude = ["core/fuzz"]`. The fuzz crate gets its own `[workspace]`.
    *   The command becomes `cd core && cargo +nightly fuzz run <target> -- -max_total_time=600`.
    *   #2 lists nightly, `cargo install cargo-fuzz cargo-llvm-cov`.
    *   The grammar is reached through `pub mod grammar`.

### [Issue 11] [`egm-implementation-readiness`] - Severity: Major (1-8)
*   **Discrepancy Description:** no versions are pinned, and some crates and features are missing.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** I can't confirm current exact versions from inside this design. The mechanical rule is to take the latest release when M1 starts, then pin it.
*   ***Proposed Edit:*** in #3, list every crate with its features:
    *   `calamine`, `winnow`, `serde` (derive), `serde_json`, `zip` (read and write for tests), `thiserror`, `sha2`, `insta` (json)
    *   `uniffi` (cli), as one dependency
    *   `libfuzzer-sys` (fuzz crate)

    Rule: "pin each to its exact latest version at the start of M1 (`=x.y.z`), commit `Cargo.lock`, and record the versions in the README." `rust-toolchain.toml` pins `1.100.0`, the installed stable version.

### [Issue 12] [`egm-implementation-readiness`] - Severity: Major (1-9)
*   **Discrepancy Description:** `FfiError` contradicts `CoreError`, `UserFacingError` is undefined, `TooLarge` is overloaded, and some errors have no variants.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix as written:
    *   `FfiError` mirrors `CoreError` one-to-one.
    *   `DetectedType` = `Xlsx | Pdf | OtherZip | Unknown`.
    *   `TooLarge { kind: FileSize|EntryCount|Uncompressed|CellCount, limit }`.
    *   New variants: `UnsupportedSchemaVersion { found: Option<u32> }`, `InvalidProgramJson`, `SheetNotFound`.
    *   `UserFacingError { message, offersDiagnostics }`, one case per variant.

### [Issue 13] [`egm-implementation-readiness`] - Severity: Major (1-10)
*   **Discrepancy Description:** recognizer rules are ambiguous, and the trait takes `Grid` in one place and `Sheet` in the other.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   "Capital" = at least 60% of letters uppercase, ignoring words of 3 letters or fewer.
    *   The banner check runs before the section-label check.
    *   "Mostly text" = at least 50% of non-empty cells are text that isn't a prescription.
    *   No prescription column → `NoProgramFound`.
    *   A header row needs at least 2 known words.
    *   Add `ColumnRole::Sets|Reps|Rest`, merged into `"{sets}sets {reps}"`. Only the LiftVault report uses it.
    *   One header word list.
    *   Typed `Segment`.
    *   `confidence` is used for diagnostics only.
    *   Use the name `Sheet` everywhere, including line 287.

### [Issue 14] [`egm-codebase-details`] - Severity: Major (1-4)
*   **Discrepancy Description:** there are no Ok/Unsure/Unreadable rules, and acknowledging a 🟥 row isn't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   Status rules as the reviewer proposed:
        *   Ok = no report item.
        *   Unsure = a Warning item (list mismatch, `Nsets` only, ignored-column text).
        *   Unreadable = a grammar error, `Unparsed`, or a Noise row.
    *   A **Keep as unreadable** toggle sets `acknowledged` in `RowText`. That row is saved as a slot with `Target::Unparsed(raw)`.
    *   Add the toggle to G3's list of edits.

### [Issue 15] [`egm-implementation-readiness`] - Severity: Major (1-11)
*   **Discrepancy Description:** grammar edge rules are missing.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** write the ordered algorithm in #17:
    1. Normalize.
    2. Strip `SUPERSET:`.
    3. Detect reps inside the name with `\b\d+\s*reps?\b` outside a trailing `N reps each`. If found, return one Unparsed slot.
    4. Strip the trailing `N reps each`.
    5. Split.

    Also state that:
    *   a rep list gives N groups, each `Exact(1)`
    *   a drop set is a new group: `Exact(n)`, `Reps(m)`, technique `DropSet` / `LastSet`
    *   on a mismatch, the list wins and a Warning is added
    *   `Nsets` plus a slot "each" target gives `Exact(N)` × `Reps(each)`
    *   the round trip ignores `src`

    Add these cases to #23.

### [Issue 16] [`egm-style`] - Severity: Major (1-1)
*   **Discrepancy Description:** the unit for text positions isn't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Swift's `unicodeScalars` view maps one-to-one to Rust `char`s.
*   ***Proposed Edit:*** every position that crosses the FFI is a **Unicode scalar offset**. Rename `at_char` to `at`. #44 converts with `unicodeScalars.index(startIndex, offsetBy:)`.

### [Issue 17] [`egm-implementation-readiness`] - Severity: Major (1-12)
*   **Discrepancy Description:** quick-action contracts and edge cases aren't defined, and "always canonical" is untested.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   Add a table of input, action and output or error to #21.
    *   An action that doesn't apply returns `InvalidText` and leaves the text unchanged.
    *   Split copies the prescription to both rows.
    *   Merge needs both rows to have the same prescription; otherwise it returns `InvalidText`.
    *   `at` is chosen by tapping a separator chip.
    *   Remove the `DeleteRow` action, because the review screen already deletes rows.
    *   Add `core/tests/rewrite.rs` and the fuzz target `core/fuzz/fuzz_targets/rewrite.rs`.

### [Issue 18] [`egm-implementation-readiness`] - Severity: Major (1-13)
*   **Discrepancy Description:** multi-sheet selection isn't defined.
*   ***AI Suggestion:*** PROPOSE FIX, allowing **one sheet only**
*   ***Justification:*** every group A file has exactly one training sheet.
*   ***Proposed Edit:*** use `sheet_name: Option<String>`. Default to the top-scored sheet, with ties going to workbook order. Changing the sheet discards edits after a confirmation dialog.

### [Issue 19] [`egm-implementation-readiness`] - Severity: Major (1-14)
*   **Discrepancy Description:** rotation rules are incomplete.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   Swift signatures.
    *   Wrap only when advancing from `dayCount-1`; then add 1 to the week.
    *   `DayPicked` is appended on pick, and the suggestion stays on that day until it's finished or skipped.
    *   The week starts at 1. `startOver` and `now` keep the week.
    *   When the new version has fewer days than the next position, choice 1 is **disabled with an explanation**.

### [Issue 20] [`egm-implementation-readiness`] - Severity: Major (1-15)
*   **Discrepancy Description:** the synchronous Projector needs program data that Rust decodes.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add `day_labels` to the `ProgramVersionSaved` payload from `BuiltProgram` (Issue 1). The Projector never calls Rust.

### [Issue 21] [`egm-codebase-details`] - Severity: Major (1-5)
*   **Discrepancy Description:** `Meta.lastSeq` is never written back, and `.unique` upserts.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   `append` fetches or creates `Meta`, writes back `lastSeq`, checks for an existing `seq`, then saves once.
    *   `restore` sets `lastSeq = max(seq)` and rolls back on error.
    *   Document that `.unique` replaces rather than guards.
    *   Add a test that restores and then appends.

### [Issue 22] [`egm-codebase-details`] - Severity: Major (1-6)
*   **Discrepancy Description:** the actor and context model isn't chosen, autosave isn't disabled, and `@Query` refresh on iOS 17 is uncertain.
*   ***AI Suggestion:*** PROPOSE FIX: a `@MainActor final class EventStore` over `container.mainContext`
*   ***Justification:*** writes are tiny (one set). Using the main context avoids the uncertain refresh behavior for background contexts on iOS 17.
*   ***Proposed Edit:***
    *   `autosaveEnabled = false`.
    *   `type` comes from the case name, `schemaVersion = 1`, and `tzOffsetMinutes = TimeZone.current.secondsFromGMT()/60`.
    *   `rebuild()` and `restore()` run on the main actor behind a progress view.

### [Issue 23] [`egm-implementation-readiness`] - Severity: Major (1-16)
*   **Discrepancy Description:** the store backup and the read-only open of a newer store can't work as written.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add a sidecar file `Workout.store.schema.json` holding `{"schema":1}`. Before opening the store:
    *   If the store is older: copy `.store`, `-wal` and `-shm` to `Backups/<date>/`, then open.
    *   If the store is newer: show a full-screen "Install the latest build" message, and open nothing.

    Write the marker after a successful open. Remove "opened read-only".

### [Issue 24] [`egm-codebase-details`] - Severity: Major (1-7)
*   **Discrepancy Description:** Swift 5 language mode can't be set per folder, and how the project is created is undecided.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   New entry `ios/WorkoutCoreBindings/Package.swift`: a local Swift package with `swiftLanguageModes: [.v5]`, a `binaryTarget` pointing at the XCFramework, and the generated Swift file in its target.
    *   The app target uses Swift 6 with warnings treated as errors.
    *   The `.xcodeproj` is created once in the Xcode GUI and committed. No XcodeGen dependency.

### [Issue 25] [`egm-codebase-details`] - Severity: Major (1-8)
*   **Discrepancy Description:** there's no shared Xcode scheme, and `xcuserdata` isn't ignored.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add `ios/WorkoutApp.xcodeproj/xcshareddata/xcschemes/WorkoutApp.xcscheme` (Create), with both test targets. Add `xcuserdata/` to #1.

### [Issue 26] [`egm-implementation-readiness`] - Severity: Major (1-17)
*   **Discrepancy Description:** `build-xcframework.sh` has no exact commands.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** write the reviewer's 6 steps, with library name `libworkout_ffi.a`. Step 2 uses `--lib`. Bindgen runs on the host, and its output goes to `ios/WorkoutCoreBindings/Sources/WorkoutCore/`.

### [Issue 27] [`egm-implementation-readiness`] - Severity: Major (1-18)
*   **Discrepancy Description:** there's no UI to resume an open session, and nothing produces `skipped`.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Home shows "In progress: Day N – Resume" while a session is unfinished, and hides Start and Skip day. The NOW card gets a **Skip set** button, which logs `status: skipped`.

### [Issue 28] [`egm-implementation-readiness`] - Severity: Major (1-19)
*   **Discrepancy Description:** `SetView` fields, warm-up and extra positions, and the "Last time" rule aren't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   List the fields, including `loggedAt` and `seq`. Links are ID fields, not relationships.
    *   A warm-up's `set_index` = the index of the set it comes before. An extra set's `set_index` = last + 1 + n.
    *   The "Last time" rule is as the reviewer wrote it.
    *   SetSequence's input is the UniFFI `Program` from `program_from_json`.

### [Issue 29] [`egm-codebase-details`] - Severity: Major (1-9)
*   **Discrepancy Description:** the iOS tests have no seams or fixtures, and the test framework is undecided.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   A `ModelSaving` protocol with a test double that always fails.
    *   A seeded event generator.
    *   `ios/WorkoutAppTests/Fixtures/` holding `Jesse-Ngolab-V5.ods`, `sample.xlsx`, `SchemaV1.store` (created by a documented test helper) and the event JSON files.
    *   DEBUG launch arguments `-uitest-reset` and `-uitest-import`.
    *   Swift Testing for unit tests, XCTest for UI tests.

### [Issue 30] [`egm-codebase-details`] - Severity: Major (1-10)
*   **Discrepancy Description:** the limit tests have no expected errors and no stated fixture origin.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** random bytes and the empty file give `NotASpreadsheet`. The size cases give `TooLarge` with the matching kind. The zip bomb is over 100 MB uncompressed. Zips are generated in the test with `zip::ZipWriter`.

### [Issue 31] [`egm-style`] - Severity: Major (1-2)
*   **Discrepancy Description:** fixture paths use ellipses and globs, and the PDF fixture is missing.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** list every fixture path exactly. Rename the LiftVault files to `mass-building-8wk.xlsx`, `power-muscle-burn.xlsx` and `bbm-strongman.xlsx`. Add `fixtures/pdf/upper_lower4day.pdf` for the refusal test.

### [Issue 32] [`egm-implementation-readiness`] - Severity: Major (1-20)
*   **Discrepancy Description:** weight input parsing, the decimal format, tie rounding and the `.uk` default aren't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix as written.

### [Issue 33] [`egm-implementation-readiness`] - Severity: Major (1-21)
*   **Discrepancy Description:** UUIDv7 generation isn't specified, and `version_id` is missing from the list.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** a hand-written RFC 9562 layout, with a test of the version and variant bits. Add `version_id` to the list.

### [Issue 34] [`egm-implementation-readiness`] - Severity: Major (1-22)
*   **Discrepancy Description:** copies that "Open in" leaves in `Documents/Inbox` are never deleted.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** delete the source file after copying if it's inside `Documents/Inbox`. `cleanup()` removes leftovers there. Add a test, and mark line 439 "(verify)".

### [Issue 35] [`egm-codebase-details`] - Severity: Major (1-11)
*   **Discrepancy Description:** the diagnostics bundle fails on the error paths that offer it, and it lacks the app version and sheet name.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** run each stage under its own `catch_unwind` and record `stage_errors`. The draft and report sections become optional. New signature: `diagnostics_bundle(bytes, file_name, app_version, sheet_name: Option<String>)`. Add a panic-path test.

### [Issue 36] [`egm-codebase-details`] - Severity: Major (1-12)
*   **Discrepancy Description:** reader details are unspecified.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** apply the reviewer's fix:
    *   Check order: byte size, zip, entries, uncompressed size, file type, calamine.
    *   A mapping table from calamine `Data` to `Cell.kind`.
    *   Whole-number floats are written without a decimal point.
    *   Calamine errors map to `NotASpreadsheet`.
    *   The assembler emits Info items for date and duration cells.

### [Issue 37] [`egm-codebase-details`] - Severity: Major (1-13)
*   **Discrepancy Description:** zip-bomb limits trust the sizes declared in the zip, and ODS repeat attributes aren't capped.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** decompress `content.xml` through a byte counter that stops at 100 MB before calamine runs. Cap total cells at 200,000 (`TooLarge { kind: CellCount }`). Add a `limits.rs` case and a fuzz seed with huge repeat counts.

### [Issue 38] [`egm-codebase-details`] - Severity: Major (1-14)
*   **Discrepancy Description:** text typed in the editor is never normalized.
*   ***AI Suggestion:*** PROPOSE FIX, doing both
*   ***Proposed Edit:*** `preview_*`, `apply_quick_action` and `build_program` call `normalize_text` first. The editor also sets `.autocorrectionDisabled()` and turns off smart dashes and quotes.

### [Issue 39] [`egm-codebase-details`] - Severity: Major (1-15)
*   **Discrepancy Description:** the `.ods` type decision is deferred, and `LSItemContentTypes` is missing.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** always add `UTImportedTypeDeclarations` for `org.oasis-open.opendocument.spreadsheet` (extension `ods`, MIME type, conforms to `public.data`), and `LSItemContentTypes`. Swift uses `UTType(importedAs:)`. The plist is hand-written, with `GENERATE_INFOPLIST_FILE = NO`.

### [Issue 40] [`egm-style`] - Severity: Major (1-3)
*   **Discrepancy Description:** `fixtures/` is committed in the plan, but the Technical Plan has a git-ignored subfolder.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** change Technical Plan line 264 to "committed; the repository is private".

### [Issue 41] [`egm-style`] - Severity: Major (1-4)
*   **Discrepancy Description:** what "Change" does to a pending switch is ambiguous.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** **Change** opens `VersionSwitchView` for the pending version. Confirming appends `[VersionSwitchCancelled, new choice]` in one batch. A new save replaces any pending switch, and that cancellation goes in the same batch.

### [Issue 42] [`egm-style`] - Severity: Major (1-5)
*   **Discrepancy Description:** tapping a set in the session list "logs it or jumps".
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** tapping an unlogged set makes it the NOW set. Tapping a logged set opens it read-only, with **Correct** and **Void**.

### [Issue 43] [`egm-style`] - Severity: Major (1-6)
*   **Discrepancy Description:** "review edit" isn't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** one edit = one committed change to one row (Done, a quick button, Add row, Delete row or Keep as unreadable), or one sheet change. Rows with reps inside the exercise name don't count.

### [Issue 44] [`egm-style`] - Severity: Major (1-7)
*   **Discrepancy Description:** the release gate can't be measured.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** 14 calendar days with at least 8 logged sessions. Every set in your own notes for those sessions appears in History and in a final diary export.

### [Issue 45] [`egm-codebase-details`] - Severity: Major (1-16)
*   **Discrepancy Description:** correction rules aren't defined.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   Corrections stack, and the latest by `seq` wins.
    *   `target_event_id` always points at the original `SetLogged`.
    *   A voided set can't be corrected, and there's no un-void: log the set again instead.
    *   Add tests in `ProjectorTests`.

### [Issue 46] [`egm-style` (note)] - Severity: Major candidate
*   **Discrepancy Description:** there's no asset catalog or app icon, which a TestFlight upload needs.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add `ios/WorkoutApp/Assets.xcassets` (Create), with `AppIcon` (a single 1024×1024 image) and `AccentColor`.

### Nits

| Issue | ID | Suggestion | Proposed edit |
| :--- | :--- | :--- | :--- |
| 47 | style-1-9 | PROPOSE FIX | Milestone list with separators. |
| 48 | style-1-10 | PROPOSE FIX | Name `scripts/build-xcframework.sh`. |
| 49 | style-1-11 | PROPOSE FIX | Derive `Serialize`, `Deserialize`, `Clone`, `Debug`, `PartialEq`. |
| 50 | style-1-12 | PROPOSE FIX | Reword the upgrade-chain sentence. |
| 51 | style-1-13 | PROPOSE FIX | Remove the stray space. |
| 52 | style-1-14 | PROPOSE FIX | "Meant to run only through" / "guards against an accidental second scoring". |
| 53 | style-1-15 | PROPOSE FIX | Use "holdout" everywhere. |
| 54 | style-1-16 | PROPOSE FIX | Report path through `CARGO_MANIFEST_DIR`, plus the run command. |
| 55 | style-1-17 | PROPOSE FIX | Delete the repeated statements. |
| 56 | style-1-18 | PROPOSE FIX | Full repository-relative paths. |
| 57 | style-1-19 | PROPOSE FIX | Moot after Issue 9, since the Swift panic test is removed. |
| 58 | style-1-20 | PROPOSE FIX | US spelling in prose. |
| 59 | style-1-21 | PROPOSE FIX | Make the vague words concrete, as listed. |
| 60 | style-1-22 | PROPOSE FIX (2 of 3 parts) | Give the Dan John reason, and reword the #75 claim. |
| 61 | style-1-22 (part 3) | DECLINE | Keep "*Drafted with EGM*": it's part of the EGM template. |
| 62 | ir-1-23 | PROPOSE FIX | Ignore the fuzz `target/`, `corpus/` and `artifacts/` folders. |
| 63 | ir-1-24 | PROPOSE FIX | Add `git init` and a private remote to M1. |
| 64 | ir-1-25 | PROPOSE FIX | Output marker lines `ACCURACY=`, `WRONG_FIELD=`. |
| 65 | ir-1-26 | PROPOSE FIX | The V6 no-drop check runs by default (it needs no expected file). |
| 66 | ir-1-27 | PROPOSE FIX | Percentage 0-100, on normalized text. |
| 67 | ir-1-28 | PROPOSE FIX | Notes matched case-insensitively. |
| 68 | ir-1-29 | PROPOSE FIX | First activation is `VersionActivated(mode: startOver, 0)`, `version_no = max+1`, one program in epic 1. |
| 69 | ir-1-30 | PROPOSE FIX | On a parse error the cached file is kept until the user leaves the error screen, then deleted. |
| 70 | ir-1-31 | PROPOSE FIX | Note `AssertUnwindSafe`. Use named fields instead of tuple enum variants (`Distance { qty, unit }`). |
| 71 | ir-1-32 | PROPOSE FIX | Full `xcodebuild` commands with `-enableCodeCoverage YES` and `OS=latest`. Add `scripts/coverage-gate.sh` for the 85% check per module. |
| 72 | ir-1-33 | PROPOSE FIX | Add a timed import test and a timed rebuild of 32k events to the verification plan. |
| 73 | ir-1-34 | PROPOSE FIX | Logging subsystem = the bundle ID. Coach text only at `.debug`, with `privacy: .private`. |
| 74 | cd-1-17 | PROPOSE FIX | Exact `[bindings.swift]` keys (`module_name`, `ffi_module_name`, `ffi_module_filename`), matched to Issue 24. |
| 75 | cd-1-18 | PROPOSE FIX | State the assumption: Apple-silicon Mac only, no x86_64 simulator. |
| 76 | cd-1-19 | PROPOSE FIX | 25 × 1,048,576 bytes; error `TooLarge { kind: FileSize }`. |
| 77 | cd-1-20 | PROPOSE FIX | Rename the projections to `*Projection`. |
| 78 | cd-1-21 | PROPOSE FIX | `UnitSetting` reads `UserDefaults` directly; views use `@AppStorage`. |