# Goldfish Review Report: EGM Stage 9 (Implementation Readiness Test), Round 1

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/epic1_import_and_offline_logging.md` (lines 797-1461, `## Detailed Implementation Plan` to end of file)

**Context given to every reviewer:** lines 1-796 of the target (read-only context) and the RFC `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/workout_program_importer.md`.

**Codebase:** greenfield. No Rust or Swift code exists. API claims were checked from reviewer knowledge, not against code or URLs. Claims a reviewer marked as uncertain are tagged "(uncertain, verify)".

## Reviewer Status

| Reviewer | Standard | Status | Raw findings (B / M / N) |
| --- | --- | --- | --- |
| `egm-implementation-readiness` | implementation-readiness-standard | completed | 5 / 21 / 22 |
| `egm-codebase-details` | implementation-readiness-standard | completed | 3 / 36 / 16 |
| `egm-style` | persona defaults | completed | 1 / 27 / 22 |

No reviewer needed a retry.

## Summary

| Severity | Count (after deduplication) |
| --- | --- |
| 🔴 Blocker | 6 |
| 🟡 Major | 40 |
| 🟢 Nit | 31 |

**Verdict:** Not ready. All three reviewers returned "not ready" or "fail".

The file list is broad and well organized. The main gaps:

* Persisted data shapes (program JSON, event payloads, diary file) are not defined. G5 says these shapes are final for epic 1b.
* No function turns edited review rows into a saved `Program`.
* The accuracy gate has no metric and no expected-output schema.
* The plan has no file-to-milestone mapping and no phase exit checks.

**How findings were merged and rated:**

* Overlapping findings were merged into one entry. The ID uses the reviewer whose wording was used as the base. "Raised by" lists every reviewer who reported it.
* Severity is the majority rating across the reviewers who raised it. A tie goes to the higher rating. Where the synthesizer changed this, the entry says why.

---

## 🔴 Blockers

### egm-implementation-readiness-1-1: No path turns edited review rows into a `Program`
* **Severity:** 🔴 Blocker
* **Lines:** 873, 952-961, 975-986, 1299-1308, 1310-1318
* **Affected entries:** #8 `core/src/lib.rs`, #18 `core/src/assemble.rs`, #21 `core/src/rewrite.rs`, #60 `ReviewView.swift`, #61 `RowEditorView.swift`
* **Raised by:** implementation-readiness (Blocker), codebase-details (Blocker), style (Major, part of its M9)
* **Discrepancy:**
  * The user edits row text, uses quick buttons, and adds or deletes rows. Save then calls `program_to_json`.
  * `ImportDraft.program` was built at parse time, so after any edit it is out of date.
  * `preview_*` parses one cell. `apply_quick_action` returns only text. No core or FFI function rebuilds a `Program` from the edited rows.
  * `program_to_json` does not say whether its input is a `Program` or an `ImportDraft`.
  * `DraftRow` has no stable row ID and no link to its day, block or slot. `RowText` is never defined.
  * "Add row" has no insertion position, day, default text, status or `Src`.
* **Rationale:** Save cannot produce the reviewed program unless the implementer designs a new FFI call and a re-assembly algorithm. That breaks the Zero-Decision Rule and the RFC rule that Rust owns the program schema.
* **Suggested fix:**
  * Add `build_program(draft: ImportDraft, rows: Vec<RowText>) -> Result<Program, CoreError>` to #18, #8, #31, #32 and the Technical Plan FFI table. It re-runs the grammar on each row and reassembles days in row order.
  * Change `program_to_json` to take a `Program`.
  * Add `row_id`, `day_index`, `block_title`, `kind` (Exercise | DayHeading | SectionLabel | Note) and `origin` (Parsed | Added) to `DraftRow`.
  * Define `RowText { row_id, day_index, exercise_text, prescription_text }`.
  * Specify "Add row": insert after the selected row, in the same day, with empty text, status Unreadable until edited, and `Src` with no row or column.
  * Update the "8 calls" count on line 10.

### egm-codebase-details-1-1: The persisted program JSON schema is not defined
* **Severity:** 🔴 Blocker
* **Lines:** 881-887, 889-895, 1063-1070
* **Affected entries:** #10 `core/src/model.rs`, #11 `core/src/codec.rs`, #32 `ffi/src/types.rs`
* **Raised by:** codebase-details (Blocker), implementation-readiness (Blocker, part of its B1), style (Major, part of its M22)
* **Discrepancy:**
  * #10 says "as in the Technical Plan". The Technical Plan (lines 335-349) does not define `Note`, `WeekRange`, `ExerciseName`, `Intensity`, `Rest`, `Unit`, `Src` fields or `TechniqueKind`.
  * Field types are missing. Examples: whether `Qty.lo/hi` is `u32`, `f64` or a decimal; whether `Src` row and column are 0-based or 1-based.
  * The serde enum layout is missing. #11's "unknown `kind`" assumes an internal `kind` tag that is never stated.
  * The type of `Block::Unknown.raw`, and how it is written back out, is not stated.
  * No rule turns "Rest: one minute" into a `Rest` value, which #18 (line 958) needs.
* **Rationale:** `program_json` is embedded in `ProgramVersionSaved` events. G5 (line 85) says epic 1b uploads them without migration, so every implementer choice becomes permanent. The readiness standard uses "choosing a persisted schema" as its own example of a failing decision.
* **Suggested fix:**
  * In #10, list every type with field names, Rust types and serde attributes, for example `#[serde(tag = "kind", rename_all = "snake_case")]` on `Block`, `Target` and `Count`.
  * Define the missing types, for example:
    * `Note { kind: RestRule | WarmUp | Banner | Title | Other, text, src }`
    * `Rest { seconds: Option<u32>, raw: String }`, with a fixed word-to-seconds table
    * `WeekRange = Open | Range { lo, hi }`
    * `Intensity = Rpe(Qty) | PercentOneRm(Qty)`
    * `Unit = M | Km | Yd | Mi`
    * `Src` row and column 1-based
  * Define `Unknown { kind: String, raw: serde_json::Value }`, written back out as `raw`.
  * In #32, carry `raw` as a `String`, because UniFFI cannot export `serde_json::Value`.
  * Add one golden JSON example: a V5 superset row with a drop set.

### egm-codebase-details-1-2: Event payloads and the diary file encoding are not defined
* **Severity:** 🔴 Blocker
* **Lines:** 1192-1199, 1205-1209, 1274-1280
* **Affected entries:** #48 `Events.swift`, #49 `Projections.swift`, #57 `DiaryFile.swift`
* **Raised by:** codebase-details (Blocker, plus its Major M13 on `slot_ref`), implementation-readiness (Blocker, part of its B1)
* **Discrepancy:**
  * #48 says payload structs have "the listed fields". It gives no Swift types and no JSON key casing. The Technical Plan table uses snake_case (`session_id`, `target_event_id`) and Swift uses camelCase.
  * Swift's synthesized `Codable` for an enum with associated values emits `{"setLogged":{"_0":{...}}}`. That does not match separate `type` and `payload` columns.
  * The exact `type` strings are not given.
  * These shapes are not given: `slot_ref`, `prescription_snapshot` ("raw + parsed JSON"), `performed.duration`, `distance`, `rpe`.
  * The decimal-string format for loads is not given.
  * Whether dates carry fractional seconds is not given. `.iso8601` drops them.
  * `DiaryFile.events[].payload` is `Data`. The default `JSONEncoder` writes `Data` as base64 unless the plan says to embed it as a JSON object.
* **Rationale:** Same reason as egm-codebase-details-1-1: G5 makes these bytes final for epic 1b, and restore depends on them.
* **Suggested fix:**
  * `type` is the PascalCase case name, for example `"SetLogged"`.
  * `payload` is the bare payload struct, with explicit snake_case `CodingKeys`.
  * Add a payload table per event: field, Swift type, JSON key, required or optional.
  * Define `slot_ref` as `{week_template, day, block, slot}` (all integers). State whether it is stable across versions.
  * Decimal loads are strings with a `.` separator, no exponent and no trailing zeros.
  * `JSONEncoder` uses `.sortedKeys`. Dates use the format `yyyy-MM-dd'T'HH:mm:ss.SSS'Z'`.
  * `DiaryFile.events[].payload` is an embedded JSON object, decoded from `Data` and re-encoded to it.
  * Commit one golden JSON example per event type as a test fixture.

### egm-implementation-readiness-1-2: UniFFI-generated Swift types are not `Codable`, but Swift must persist them as JSON
* **Severity:** 🔴 Blocker
* **Lines:** 1063-1070, 1192-1199, 1229-1234
* **Affected entries:** #32 `ffi/src/types.rs`, #48 `Events.swift`, #52 `ImportDraftStore.swift`
* **Raised by:** implementation-readiness (Blocker), codebase-details (Major M10). The tie goes to Blocker.
* **Discrepancy:**
  * #52 stores `ImportDraft` as JSON. UniFFI-generated records and enums do not conform to `Codable`.
  * #48 needs `parse_report_json` and a parsed `prescription_snapshot`. The FFI table has no function that produces either.
  * #52 stores an absolute "cached file path". The iOS container path changes after an app update, so the stored path breaks.
* **Rationale:** The implementer must choose between hand-written `Codable` conformances on generated types, which drift from the generated code, and new FFI calls, which change the agreed 8-call table.
* **Suggested fix:**
  * Add FFI functions `import_draft_to_json` and `import_draft_from_json`, `parse_report_to_json`, and `slot_snapshot_json(program_json, slot_ref) -> String`. Or have `ImportDraft` carry `draft_json` and `report_json` strings.
  * Update line 10 and the FFI table.
  * Store only the cache file name, relative to `Caches/ImportInbox/`.

### egm-implementation-readiness-1-3: The scheduled switch at wrap is unclear: stored event or derived state?
* **Severity:** 🔴 Blocker
* **Lines:** 1211-1217, 1244-1253
* **Affected entries:** #50 `Projector.swift`, #51 `EventStore.swift`, #54 `Rotation.swift`
* **Raised by:** implementation-readiness (Blocker, part of its B5), codebase-details (Major M5). The tie goes to Blocker.
* **Discrepancy:**
  * The Technical Plan (line 414) says a pending switch at wrap "is activated (stored as `VersionActivated`)".
  * #54's `applyScheduledSwitchOnWrap()` and #50's "Rotation updates call `Rotation.advance`" read as a projection-only state change.
  * The Projector cannot append events, because it also runs during `rebuild()`.
  * If the app appends the event and the Projector also applies the switch, a rebuild applies it twice.
  * The plan does not say which component appends the event.
* **Rationale:** This decides the event log's content, which G5 makes final, and whether replay gives the same result.
* **Suggested fix:** Choose one option and write it into #50, #51 and #54.
  * Option (a): when `SessionFinished` or `DaySkipped` wraps with a pending switch, `EventStore` appends `[SessionFinished, VersionActivated(mode: scheduled, start_day_index: 0)]` in one batch. The Projector never applies a switch on its own.
  * Option (b): the switch is derived state only. Then edit line 414 to say so.

### egm-implementation-readiness-1-4: The accuracy metric and the expected-output YAML schema are not defined
* **Severity:** 🔴 Blocker. Majority rating was Major. The synthesizer raised it: M0 runs first, in parallel with M1, and hand-writes these YAML files before the parser exists. M0 cannot start without the schema.
* **Lines:** 1005-1011, 1013-1019, 1120-1126, 1438-1439
* **Affected entries:** #24 `core/tests/group_a.rs`, #25 `core/tests/holdout_v6.rs`, #39 `fixtures/group_a/expected/V2.yaml` to `V6.yaml`
* **Raised by:** implementation-readiness (Blocker), codebase-details (Major M23), style (Major M4)
* **Discrepancy:**
  * "Field accuracy ... fail below 95%" does not define:
    * which fields count;
    * how expected rows are matched to draft rows;
    * the denominator;
    * how missing or extra rows are scored;
    * whether 95% applies per file or across V2-V5 together.
  * #39 lists what the YAML contains but gives no keys or types.
* **Rationale:** The 95% gate is the epic's main acceptance check. Without the schema and the metric, the M0 author and the test author will build things that do not match.
* **Suggested fix:**
  * Add a YAML schema with an example for one V5 day.
  * Define the metric:
    * Match rows by `(sheet, Src.row)`, with rows 1-based.
    * Fields per row are each slot's name, then each set group's count, target and technique, then the row status.
    * Accuracy = correct fields / expected fields, per file. A missing row counts all its fields wrong. An extra row counts its fields wrong.
    * Fail if any of V2-V5 is below 95%.
  * State that G1's "prescription fields" (line 56) means this field set.

---

## 🟡 Major

### egm-codebase-details-1-3: No atomic multi-event append
* **Lines:** 1219-1227, 1308, 1327-1329, 1364
* **Affected entries:** #51 `EventStore.swift`, #60 `ReviewView.swift`, #62 `VersionSwitchView.swift`, #67 `ProgramDetailView.swift`
* **Raised by:** codebase-details, implementation-readiness (part of its B5), style (part of its M9)
* **Discrepancy:** `append(_ event:)` takes one event. Save appends `ProgramVersionSaved` and then `VersionActivated`. Change appends `VersionSwitchCancelled` and then `VersionSwitchScheduled`. Each pair is two saves. The data flow on line 515 shows one combined append.
* **Rationale:** A crash between the two saves leaves a saved version that was never activated, or a cancelled switch with no replacement.
* **Suggested fix:** Add `append(_ events: [DiaryEvent]) throws`. It assigns consecutive `seq` values, applies the Projector to each event, and calls `save()` once. Every multi-event call site uses it.

### egm-implementation-readiness-1-5: `debug_trigger_panic` is missing from the release-only XCFramework
* **Lines:** 1061, 1088-1089, 1397
* **Affected entries:** #31 `ffi/src/lib.rs`, #35 `scripts/build-xcframework.sh`, #71 `CoreBridgeTests.swift`
* **Raised by:** implementation-readiness (Major), codebase-details (Major), style (Blocker). The majority rating is Major.
* **Discrepancy:** The function compiles only under `cfg(debug_assertions)`. The script builds only with `--release`, so the function is not in the library or in the generated bindings.
* **Rationale:** `CoreBridgeTests` will not compile as written.
* **Suggested fix:**
  * Gate the function on a Cargo feature `test-hooks` instead. Add `[features] test-hooks = []` to #30.
  * Have #35 build a second, test copy of the framework with `--features test-hooks`, used only by the `WorkoutAppTests` scheme.
  * Or drop the Swift panic check and test panics only in Rust.

### egm-implementation-readiness-1-6: No file-to-milestone mapping and no phase checkpoints
* **Lines:** 797-806 (the whole file list)
* **Affected entries:** all entries
* **Raised by:** implementation-readiness, codebase-details, style
* **Discrepancy:**
  * M0-M5 are named, but no entry is assigned to a milestone, and no milestone has an exit check.
  * The RFC's M1 "hello world" spike has no file subset.
  * The RFC's M3 logs against a parser-built program "loaded without the review screen". No file provides that loader.
  * The M1 CloudKit fallback time box (line 551) is never set.
* **Rationale:** The readiness standard requires phases that each end buildable and testable.
* **Suggested fix:**
  * Add a table of phase, entry numbers and exit commands. For example:

    | Phase | Entries | Exit check |
    | --- | --- | --- |
    | M1 | #1-#4, #30, #31 (`core_version` only), #33-#35, #41, #43, #44 | `scripts/build-xcframework.sh`, plus a simulator build that shows `core_version` |
    | M2 | #7-#29 | not given in the review |
    | M3 | #45-#57, #63-#66, #68, #71 | not given in the review |
    | M4 | #58-#62, #67, #69 | not given in the review |
    | M5 | #73 | not given in the review |

  * Add a debug-only "Load fixture program" action, and its file, for M3.
  * Set the M1 time box, for example 2 weeks.

### egm-implementation-readiness-1-7: Fuzz setup fails: workspace member, stable toolchain, `--workspace` builds
* **Lines:** 830, 839, 847, 1041-1046, 1432, 1436, 1444, 1446
* **Affected entries:** #2 `README.md`, #3 `Cargo.toml`, #4 `rust-toolchain.toml`, #29 `core/fuzz/*`
* **Raised by:** implementation-readiness, codebase-details, style
* **Discrepancy:**
  * `cargo-fuzz` needs nightly by default. `rust-toolchain.toml` pins stable.
  * "Workspace member ... excluded from default builds" contradicts the verification commands. `cargo build`, `cargo test` and `cargo clippy` with `--workspace` ignore `default-members`, so they also build the libfuzzer targets.
  * `cargo fuzz` must run from `core/`.
  * The grammar target needs public grammar functions.
  * cargo-fuzz and cargo-llvm-cov are missing from the README prerequisites.
* **Rationale:** The verification plan cannot run as written.
* **Suggested fix:**
  * In #3, write `members = ["core", "ffi"]` and `exclude = ["core/fuzz"]`. Give the fuzz crate its own `[workspace]`.
  * Line 1446: `cd core && cargo +nightly fuzz run grammar -- -max_total_time=600`, and the same for `reader`.
  * Add nightly, `cargo install cargo-fuzz cargo-llvm-cov` to #2.
  * State how the fuzz target reaches the grammar: a `pub` module, or through `preview_*`.

### egm-implementation-readiness-1-8: Dependency versions are not pinned, and required crates are missing
* **Lines:** 840-841, 847, 991, 1011, 1041, 1053, 1080
* **Affected entries:** #3 `Cargo.toml`, #4 `rust-toolchain.toml`, #7 `core/Cargo.toml`, #22 `diagnostics.rs`, #24 `group_a.rs`, #29 fuzz, #30 `ffi/Cargo.toml`, #34 `uniffi-bindgen.rs`
* **Raised by:** implementation-readiness, codebase-details, style (Nits 3 and 4 in its report)
* **Discrepancy:**
  * No version is given for Rust, `calamine`, `winnow`, `zip`, `serde`, `thiserror`, `insta` or `uniffi`. winnow's API changed between 0.5, 0.6 and 0.7. calamine renamed `DataType` to `Data`.
  * These crates or features are needed but not listed:
    * `sha2`, for the SHA-256 in #22;
    * a YAML reader for `expected/*.yaml`. `serde_yaml` is unmaintained; `serde_yml` and `serde_norway` are alternatives;
    * insta's `yaml` feature;
    * `libfuzzer-sys`;
    * uniffi's `cli` feature, for `uniffi_bindgen_main()`;
    * zip writer features for the generated fixtures in #27.
  * "uniffi and its bindgen pinned" describes two dependencies, but the in-crate bin uses one.
* **Rationale:** The standard forbids leaving dependency selection to the implementer.
* **Suggested fix:**
  * List every crate in `[workspace.dependencies]` with an exact version and its features.
  * Pin the Rust version, for example `1.xx.0`.
  * Reword line 841 to "one `uniffi` dependency with the `cli` feature".

### egm-implementation-readiness-1-9: Error types contradict the Technical Plan or are not defined
* **Lines:** 879, 1027, 1060, 1068, 1168
* **Affected entries:** #9 `error.rs`, #26 `codec.rs` tests, #31 `ffi/src/lib.rs`, #32 `types.rs`, #44 `CoreBridge.swift`
* **Raised by:** implementation-readiness (its M4 and M22), style (its M1 and M17), codebase-details (its M35 and Nit N2)
* **Discrepancy:**
  * The Technical Plan (lines 484 and 497) says FFI calls return `Result<_, CoreError>` and a panic becomes `CoreError::Internal`. #31 and #32 use `FfiError::Internal`. No variant list is given, and no mapping from `CoreError` to `FfiError`.
  * `UserFacingError` (#44) has no cases.
  * `UnsupportedFileType { detected }` gives no type for `detected`. The UI must tell Excel from PDF (line 531).
  * `TooLarge { limit_bytes }` also covers the entry-count limit. A "limit 25 MB" message is wrong for a zip bomb.
  * Line 879 has `TooLarge { limit_bytes }` and line 497 has `TooLarge`.
  * No variant covers:
    * a missing or future `schema_version` (#26 "a clear error");
    * invalid program JSON;
    * an unknown sheet name.
* **Rationale:** Tests and UI messages cannot be written against undefined variants.
* **Suggested fix:**
  * Make `FfiError` mirror `CoreError` one-to-one, and edit line 484 to match.
  * Add `enum DetectedType { Xlsx, Pdf, OtherZip, Unknown }`.
  * Change `TooLarge` to `TooLarge { kind: FileSize | EntryCount | Uncompressed, limit }`.
  * Add `UnsupportedSchemaVersion { found: Option<u32> }`, `InvalidProgramJson { message }` and `SheetNotFound { name }`.
  * Define `UserFacingError` in #44: case, message, `offersDiagnostics`.
  * Rewrite #26's test text: "A missing version gives `found: None`. A future one gives `found: Some(n)`."

### egm-implementation-readiness-1-10: Generic recognizer rules are ambiguous, and the trait does not match the Technical Plan
* **Lines:** 897-902, 912-933
* **Affected entries:** #12 `grid.rs`, #14 `sheet_score.rs`, #15 `recognize/mod.rs`, #16 `recognize/generic.rs`
* **Raised by:** implementation-readiness, codebase-details (its M12 and Nit N3), style (its M2 and Nit 9)
* **Discrepancy:**
  * "In capital letters" is undefined. V5's `DROPSETS and SUPERSETS` and V6's `Straight SETS andGiant Sets` are not all caps.
  * The section-label check (step 4) runs before the banner check (step 5), so banners match as section labels first.
  * "Mostly-text column" has no threshold.
  * No rule covers a sheet where no column reaches 70%.
  * The number of header words needed for a header row is not given.
  * `ColumnRole` has no Sets, Reps or Rest role, but LiftVault has separate Sets and Reps columns.
  * The header word lists differ: line 932 has `Technique`, line 299 does not.
  * The day-heading separator is optional on line 915 and required on line 283.
  * `Recognition.segments` and `column_roles` have no types. `confidence` is computed but never used.
  * The Technical Plan's `recognize(&self, grid: &Grid)` (line 287) differs from #15's `recognize(&self, sheet: &Sheet)` plus `name()`. #12 has no type named `Grid`.
* **Rationale:** The recognizer drives the accuracy gate. Each gap is a decision left to the implementer.
* **Suggested fix:**
  * "Capital" = at least 60-70% of letters uppercase, plus at least 1 uppercase token of 4 or more letters. Ignore words of 3 letters or fewer.
  * Run the "banner before the first day heading" check before the section-label check.
  * "Mostly text" = at least 50-60% of non-empty cells are Text and not prescriptions.
  * No prescription column gives `NoProgramFound`.
  * A header row needs at least 2 known words.
  * Add `ColumnRole::Sets`, `Reps` and `Rest`, with the merge rule `"{sets}sets {reps}"`.
  * Align the header word list and the separator rule with the Technical Plan.
  * Type `segments` as `Vec<Segment { first_row, last_row, column_roles }>`.
  * State that `confidence` is used for diagnostics only.
  * Rename `Grid` to `Sheet` in the Technical Plan (or the reverse) and update line 287.

### egm-codebase-details-1-4: Row status rules and 🟥 acknowledgement are not defined
* **Lines:** 960, 1124, 1304-1307
* **Affected entries:** #18 `assemble.rs`, #19 `report.rs`, #39 expected YAML, #52 `ImportDraftStore.swift`, #60 `ReviewView.swift`
* **Raised by:** codebase-details, style (its M8 and Nit 10), implementation-readiness (part of its M5 and B2)
* **Discrepancy:**
  * Nothing says what makes a row Ok, Unsure or Unreadable. Save gating, the expected YAML and the ✅ ⚠️ 🟥 marks all depend on it.
  * "Each 🟥 row has been acknowledged" has no control, no stored field, and no place in G3's list of allowed edits.
  * The plan does not say what an acknowledged 🟥 row becomes in the saved program.
* **Rationale:** The Save button and the expected outputs cannot be built without these rules.
* **Suggested fix:**
  * State once, in #18 or #19, how status maps to report severity and to the marks:
    * Ok = parsed, with no report item.
    * Unsure = parsed, with a Warning item: list-length mismatch, `Nsets` only, or ignored-column text on the row.
    * Unreadable = a grammar error, `Target::Unparsed`, or a Noise row.
  * Add a **Keep as unreadable** toggle and `acknowledged: Bool` per row in `ImportDraftFile`.
  * An acknowledged row becomes a slot with `Target::Unparsed(raw)`.
  * Add acknowledgement to G3.

### egm-implementation-readiness-1-11: Grammar edge rules are missing
* **Lines:** 935-950, 993-1003
* **Affected entries:** #17 `core/src/grammar/*`, #18 `assemble.rs`, #23 `core/tests/grammar.rs`
* **Raised by:** implementation-readiness, codebase-details, style (its M23)
* **Discrepancy:**
  * The "reps inside the name" detection rule is not given. It must tell `7reps for Upper Chest - …` apart from a trailing `7reps each`.
  * The Technical Plan's "`Nsets` only, reps in the exercise cell" case (line 317) is missing from #17, #18 and #23.
  * Precedence is unstated: is the `N reps each` suffix stripped before or after splitting on ` - `?
  * The drop-set output is unclear: does the technique go on a new group or on the parent's last set?
  * The list-mismatch result says both "keeps N" and "uses the list as given".
  * It is unclear whether "one set group per listed number" means N groups each with `count = Exact(1)`.
  * The `canonical(parse(x))` round trip must ignore `src` and positions, and the plan does not say so.
* **Rationale:** These cases appear in group A, so they affect the 95% gate.
* **Suggested fix:**
  * Write the ordered algorithm and the output model for each case.
  * Give the reps-in-name regex, for example `\b\d+\s*reps?\b` anywhere except a trailing `N reps each`, checked before splitting. Example matches: `(15 reps High)`, `7reps for Upper Chest`.
  * In #18, state that `Nsets` plus the slot's each-target becomes `SetGroup { count: Exact(N), target: Reps(each) }`.
  * Add the missing cases to #23.

### egm-style-1-1: The unit for text positions is not defined
* **Lines:** 879, 950, 973, 983, 1315
* **Affected entries:** #9 `error.rs` (`InvalidText { position }`), #17 grammar, #20 `preview.rs`, #21 `rewrite.rs` (`SplitSuperset { at_char }`), #44 `CoreBridge.swift`, #61 `RowEditorView.swift`
* **Raised by:** style, codebase-details, implementation-readiness (part of its M6, and its Nit N4)
* **Discrepancy:**
  * The grammar returns byte positions.
  * The quick action takes `at_char`, which names no unit.
  * Swift shows the error "at its position", but `String.Index` is not a byte offset.
  * Normalization makes non-ASCII text certain.
* **Rationale:** Error markers and split points will land in the wrong place.
* **Suggested fix:**
  * Choose one unit for every position that crosses the FFI: Unicode scalar offsets, or UTF-8 byte offsets.
  * Rename `at_char` to `at`.
  * Name the conversion helper in #44, for example `unicodeScalars.index(_:offsetBy:)` or a `String.index(utf8Offset:)` helper.

### egm-implementation-readiness-1-12: Quick-action contracts and edge cases are underspecified, and "always canonical" is untested
* **Lines:** 975-986, 1045, 1317
* **Affected entries:** #21 `rewrite.rs`, #29 fuzz, #61 `RowEditorView.swift`
* **Raised by:** implementation-readiness, codebase-details (its M18), style (its M16 and Nit 12)
* **Discrepancy:**
  * The input and output row counts per action are not stated. Split goes from 1 row to 2, but which prescription does each row get? Merge needs 2 rows.
  * These cases are undefined:
    * `LastSetToDropSet` on `4sets 12,10,8,6`, on a single number, on a range, on N=1, or on a row that already has a drop set;
    * `SetsDecrement` at N=1;
    * `MergeWithNext` when the two prescriptions differ;
    * any action on an unparseable row.
  * The UI for choosing `at_char` is not described.
  * `DeleteRow` duplicates the Review screen's **Delete row**.
  * No test or fuzz target checks that `apply_quick_action` output parses again.
* **Rationale:** "The output is always canonical text that parses again" is a claim the plan does not test.
* **Suggested fix:**
  * Add a table of input, action and output (or error) for each case, mirrored as tests in a new `core/tests/rewrite.rs`. Add a fuzz target `rewrite.rs`.
  * An action that does not apply returns `InvalidText` and leaves the text unchanged.
  * Split copies the prescription to both rows.
  * `at` is chosen by tapping a separator chip in #61.

### egm-implementation-readiness-1-13: Multi-sheet selection is not defined
* **Lines:** 912-915, 960, 1303
* **Affected entries:** #14 `sheet_score.rs`, #18 `assemble.rs`, #60 `ReviewView.swift`
* **Raised by:** implementation-readiness, codebase-details
* **Discrepancy:**
  * `sheet_names: Option<[String]>` and `selected_sheets` are plural, but nothing says how several sheets combine.
  * The default selection, the tie-break, and what happens to edits after a sheet change are not stated.
* **Rationale:** These choices change the program a user saves.
* **Suggested fix:**
  * Default to the top-scored sheet. Ties go to workbook order.
  * Either allow one sheet only (`sheet_name: Option<String>`), or append days from selected sheets in workbook order.
  * Changing the selection discards edits after a confirmation dialog.

### egm-implementation-readiness-1-14: Rotation rules are incomplete
* **Lines:** 1244-1253, 1286, 1326-1329
* **Affected entries:** #54 `Rotation.swift`, #58 `HomeView.swift`, #62 `VersionSwitchView.swift`
* **Raised by:** implementation-readiness, style (its M12), codebase-details (its M32)
* **Discrepancy:**
  * The signatures are pseudo-code.
  * `advance(after: finished | skipped dayIndex)` "adds 1 to the week counter" reads as happening on every call.
  * The plan does not say when `DayPicked` is appended, or what happens when the user picks a day and does not start it.
  * A wrap is undefined when the user picks an earlier day.
  * The starting week value is not given.
  * Whether `VersionActivated` changes the week is not given.
  * "Switch now at the next position" is undefined when the new version has fewer days.
* **Rationale:** Rotation decides the "Next" suggestion on every launch.
* **Suggested fix:**
  * Give Swift signatures, for example `static func next(_ s: RotationSnapshot, dayCount: Int) -> Int`.
  * Wrap only when advancing from index `dayCount - 1`. On a wrap, go to 0 and add 1 to the week. Otherwise the week does not change.
  * Append `DayPicked` on pick. The suggestion stays on the picked day until that day is finished or skipped.
  * The week starts at 1. `startOver` keeps the week.
  * For the fewer-days case, choose one: clamp the position, or disable choice 1 with an explanation.

### egm-implementation-readiness-1-15: The synchronous Projector needs program data decoded by Rust
* **Lines:** 1167, 1206, 1215-1217, 1247
* **Affected entries:** #44 `CoreBridge.swift`, #49 `Projections.swift`, #50 `Projector.swift`, #54 `Rotation.swift`
* **Raised by:** implementation-readiness
* **Discrepancy:**
  * `Projector.apply` is synchronous and runs inside `append`.
  * `VersionView` day labels and the Rotation day count need `programFromJson`, but `CoreBridge` exposes only `async` methods.
  * `rebuild()` would call Rust once for each version event.
* **Rationale:** The Projector cannot be written without choosing between a design change and a sync FFI path.
* **Suggested fix:** State one choice:
  * add `day_labels: [String]` and `day_count` to the `ProgramVersionSaved` payload at save time; or
  * let the Projector call the generated synchronous FFI function directly.

### egm-codebase-details-1-5: `Meta.lastSeq` is never written back, and `@Attribute(.unique)` upserts
* **Lines:** 1183, 1187-1190, 1222-1227
* **Affected entries:** #46 `EventRecord.swift`, #47 `Meta.swift`, #51 `EventStore.swift`
* **Raised by:** codebase-details, style (its M6), implementation-readiness (part of its M11)
* **Discrepancy:**
  * `append` reads `Meta.lastSeq` and assigns `+1`, but never stores the new value.
  * `restore` leaves out "set `Meta.lastSeq`", which the Technical Plan requires (line 458).
  * SwiftData's `@Attribute(.unique)` replaces an existing row on conflict. It does not throw. A repeated `seq` therefore silently overwrites an earlier event.
  * The plan does not say who creates the single `Meta` row.
* **Rationale:** As written, the next append overwrites diary event 1. That breaks G4 and the rule that events are never changed.
* **Suggested fix:**
  * `append`: fetch or create `Meta`; set `seq = lastSeq + 1`; set `Meta.lastSeq = seq`; check that no record has that `seq`; insert; apply; save.
  * `restore`: set `Meta.lastSeq = max(seq)` in the same save, and call `rollback()` on any error.
  * Document in #46 that `.unique` is an upsert, not a guard.
  * Add a test that restores and then appends.

### egm-codebase-details-1-6: The EventStore actor and context model are not specified
* **Lines:** 1158-1159, 1219-1227
* **Affected entries:** #43 `WorkoutApp.swift`, #51 `EventStore.swift`
* **Raised by:** codebase-details (its M8 and M9), implementation-readiness (part of its M11)
* **Discrepancy:**
  * The actor style is not given: `@ModelActor`, or a plain actor holding a non-`Sendable` `ModelContext` under Swift 6.
  * Autosave is not disabled, so the rule that "a rollback leaves neither the event nor the projection" is not guaranteed.
  * (uncertain, verify) On iOS 17, saves from a background `ModelContext` often did not refresh `@Query` views on the main context. The target is iOS 17.0.
  * How `append` derives `type`, `schemaVersion` and `tzOffsetMinutes` is not given.
* **Rationale:** The live Home and Session screens and the "saved" indicator depend on these choices.
* **Suggested fix:**
  * Choose one design: a `@MainActor` final class over `container.mainContext`, or a `@ModelActor actor` with a stated refresh fallback (post a notification, then refetch). The fallback could also be to raise the minimum to iOS 18.
  * Set `autosaveEnabled = false`.
  * Derive `type` from the case name. Set `schemaVersion = 1`. Set `tzOffsetMinutes = TimeZone.current.secondsFromGMT() / 60`.

### egm-implementation-readiness-1-16: Store backup and "newer store opened read-only" cannot work as written
* **Lines:** 1158, 1171-1178
* **Affected entries:** #43 `WorkoutApp.swift`, #45 `Schema.swift`
* **Raised by:** implementation-readiness, codebase-details, style (its M18)
* **Discrepancy:**
  * SwiftData migrates inside `ModelContainer.init`, so the code cannot copy the store "before a migration".
  * Copying only the `.store` file misses the `-wal` and `-shm` files.
  * Detecting a store that is newer than the app needs a version marker, and none is defined.
  * (uncertain, verify) A `SchemaV1` container throws on a newer model version, and `allowsSave: false` does not bypass that.
  * The banner text and location are not given.
* **Rationale:** The feature that protects the diary from data loss during migration cannot be built as described.
* **Suggested fix:**
  * Keep a sidecar file `Workout.store.schema.json` holding `{"schema": 1}`.
  * Before opening the store, compare it with the app's schema version:
    * Store is older: copy `Workout.store`, `-wal` and `-shm` to `Backups/<date>/`, then open.
    * Store is newer: open nothing, and show a full-screen "install the latest build" message.
  * Write the marker after a successful open.
  * Add an Open Questions "(verify)" item.

### egm-codebase-details-1-7: Swift 5 language mode cannot be set per folder, and the project creation method is undecided
* **Lines:** 1135-1143, 1445
* **Affected entries:** #41 `ios/WorkoutApp.xcodeproj`
* **Raised by:** codebase-details, style (its M7), implementation-readiness (its M16)
* **Discrepancy:**
  * The Swift language mode and warnings-as-errors are target-level build settings. "`Generated/` compiled in Swift 5 mode ... (verify)" cannot be done inside one target, and leaves the decision open.
  * The plan does not say how the `.xcodeproj` is created: the Xcode GUI, or XcodeGen (a new dependency).
* **Rationale:** The build settings in #41 and line 1445 cannot be applied as written.
* **Suggested fix:**
  * Put `Generated/*.swift` in its own target, either a local Swift package `WorkoutCoreBindings` with `swiftLanguageModes: [.v5]` and a `binaryTarget` for the XCFramework, or a framework target.
  * The app target uses Swift 6 with `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`.
  * State the creation method. If XcodeGen, add `ios/project.yml` with a pinned version.

### egm-codebase-details-1-8: The shared Xcode scheme is not in the file list
* **Lines:** 813-821, 1135-1143, 1434, 1437
* **Affected entries:** #1 `.gitignore`, #41 `ios/WorkoutApp.xcodeproj`
* **Raised by:** codebase-details
* **Discrepancy:** `xcodebuild -scheme WorkoutApp … test` needs a shared scheme that includes both test targets. Without one, the scheme is stored only in per-user data, which is not committed.
* **Rationale:** The verification commands fail on a clean checkout.
* **Suggested fix:**
  * Add `ios/WorkoutApp.xcodeproj/xcshareddata/xcschemes/WorkoutApp.xcscheme` as Create, with both test targets.
  * Add `xcuserdata/` to #1.

### egm-implementation-readiness-1-17: `build-xcframework.sh` has no exact commands
* **Lines:** 1084-1092
* **Affected entries:** #33 `ffi/uniffi.toml`, #34 `uniffi-bindgen.rs`, #35 `scripts/build-xcframework.sh`
* **Raised by:** implementation-readiness, codebase-details
* **Discrepancy:**
  * No bindgen command is given.
  * No step renames the generated modulemap to `module.modulemap` in a headers directory, which `-create-xcframework` needs.
  * No `rm -rf` of an existing XCFramework, so a second run fails.
  * `cargo build -p workout-ffi` also builds the bindgen binary for the iOS targets.
  * The library name is not stated.
* **Rationale:** Each gap stops the script on a first or second run.
* **Suggested fix:** Write the commands out:
  1. `set -euo pipefail`.
  2. `cargo build --release --lib -p workout-ffi --target <each target>`.
  3. Build the bindgen on the host and run `generate --library target/aarch64-apple-ios/release/libworkout_ffi.a --language swift --out-dir <tmp>`.
  4. Move the `.swift` file to `Generated/`. Move the `.h` file and the modulemap, renamed `module.modulemap`, to `<tmp>/headers/`.
  5. `rm -rf ios/Frameworks/WorkoutCoreFFI.xcframework`.
  6. `xcodebuild -create-xcframework -library … -headers … -library … -headers … -output …`.

### egm-implementation-readiness-1-18: Resuming an open session (CUJ 2) has no UI or rules
* **Lines:** 1282-1289, 1331-1338
* **Affected entries:** #58 `HomeView.swift`, #63 `GuidedSetView.swift`
* **Raised by:** implementation-readiness
* **Discrepancy:**
  * CUJ 2 (lines 141-152) has the user reopen the app after a force-quit and log the remaining sets. HomeView has no "Resume" entry.
  * No rule says whether Start or Skip is allowed while a session is open.
  * Nothing in the UI produces `performed.status: skipped`.
* **Rationale:** A core journey and the force-quit manual test (line 1452) cannot be completed.
* **Suggested fix:**
  * Add an "In progress: Day N – Resume" card, driven by a `SessionView` with `finished == nil`. Hide Start and Skip while it is shown.
  * Add a "Skip set" button, or remove `skipped`.

### egm-implementation-readiness-1-19: SetSequence, SetView fields and "Last time" are underspecified
* **Lines:** 1205-1209, 1255-1264, 1335
* **Affected entries:** #49 `Projections.swift`, #55 `SetSequence.swift`, #63 `GuidedSetView.swift`
* **Raised by:** implementation-readiness
* **Discrepancy:**
  * `SetView` "current values after corrections" lists no fields. There is no `loggedAt` or `seq`, so "most recent" has no order.
  * The plan does not say whether links are SwiftData relationships or ID fields.
  * The `round_index` and `set_index` of warm-up and extra sets are not given, so they cannot be re-inserted in position.
  * "Last time" matching on "same exercise name and position" is not defined.
  * The input type of SetSequence (the generated UniFFI `Program` or something else) is not given.
* **Rationale:** The guided logging screen cannot be built without these.
* **Suggested fix:**
  * List the `SetView` fields with types, including `reps`, `load`, `unit`, `status`, `loggedAt: Date` and `seq: Int`.
  * Warm-up `set_index` = the index of the set it comes before. Extra `set_index` = last + 1 + n.
  * Last time = the latest non-voided, non-warm-up `SetView` with an equal `exercise_name` and an equal `(round_index, set_index)`. If none exists, use any set of that exercise.
  * Define the SetSequence input and output types.

### egm-codebase-details-1-9: iOS test seams, fixtures and framework choice are not defined
* **Lines:** 1386-1407
* **Affected entries:** #41 `ios/WorkoutApp.xcodeproj`, #43 `WorkoutApp.swift`, #71 `ios/WorkoutAppTests/`, #72 `GuidedSessionUITests.swift`
* **Raised by:** codebase-details, implementation-readiness (its M15), style (its M14 and M25)
* **Discrepancy:**
  * "A forced save failure" has no way to force the failure.
  * "No API mutates `EventRecord`" has no defined check.
  * "A random sequence of events" has no generator rules. For example, corrections must target an existing `SetLogged`.
  * The V5 and V6 `.ods` files, an `.xlsx` and the `SchemaV1` store fixture are not in the file list or the test bundle resources. The store fixture has no creation procedure.
  * UI tests cannot reliably drive the Files picker. No launch argument resets the store between runs.
  * "XCTest or Swift Testing" leaves the framework choice open.
* **Rationale:** Several listed tests cannot be written as described.
* **Suggested fix:**
  * Add a `ModelSaving` (or `EventContext`) protocol injected into `EventStore`, with a failing test double.
  * Use a seeded generator with valid-order rules, and log the seed on failure.
  * Add `ios/WorkoutAppTests/Fixtures/{Jesse-Ngolab-V5.ods, sample.xlsx, SchemaV1.store}`, and describe how the store fixture is made.
  * Add DEBUG-only launch arguments `-uitest-reset` and `-uitest-import <name>`, read in #43.
  * Use Swift Testing for unit tests and XCTest for UI tests.

### egm-codebase-details-1-10: Limit tests have no expected variants and no stated fixture origin
* **Lines:** 1029-1034
* **Affected entries:** #27 `core/tests/limits.rs`
* **Raised by:** codebase-details, implementation-readiness (part of its M15), style (Nit 15)
* **Discrepancy:**
  * No expected `CoreError` is given for random bytes or an empty file.
  * "Huge uncompressed size" is vague.
  * Nothing says whether the 26 MB file, the 1,000-entry zip and the zip bomb are committed or generated.
* **Rationale:** The tests cannot assert specific results.
* **Suggested fix:**
  * Random bytes and the empty file give `NotASpreadsheet`. The three size cases give `TooLarge` with the matching kind.
  * The zip bomb is "over 100 MB uncompressed".
  * Build the zips in the test with `zip::ZipWriter`, which needs a dev-dependency feature.

### egm-style-1-2: The fixture file list uses ellipses and globs, and the PDF fixture is missing
* **Lines:** 1033-1034, 1110, 1115-1131
* **Affected entries:** #27 `limits.rs`, #37 `fixtures/README.md`, #38 `fixtures/group_a/*.ods`, #39 `expected/*.yaml`, #40 `fixtures/liftvault/*.xlsx`
* **Raised by:** style
* **Discrepancy:**
  * The readiness standard allows globs only for generated output. `V2.ods … V6.ods`, `V2.yaml … V6.yaml` and `*.xlsx` are hand-made inputs.
  * #27 needs a PDF, but no PDF is copied.
  * #37 names Muscle & Strength files that the plan never copies.
* **Rationale:** The file boundary must be exact.
* **Suggested fix:**
  * List each `.ods` and `.yaml` path.
  * List the three `.xlsx` sources by exact name, each with a target name, for example `workout_samples/8 Week Mass Building Hypertrophy Workout _ LiftVault.com.xlsx` to `fixtures/liftvault/mass-building-8wk.xlsx`.
  * Add `fixtures/pdf/upper_lower4day.pdf`, copied from `workout_samples/`, or drop the Muscle & Strength reference.

### egm-implementation-readiness-1-20: Weight input parsing, the stored decimal format and the default unit are not defined
* **Lines:** 1197, 1266-1272, 1335
* **Affected entries:** #48 `Events.swift`, #56 `Units.swift`, #63 `GuidedSetView.swift`
* **Raised by:** implementation-readiness, codebase-details (its M34 and Nit N12), style (its M13 and Nit 22)
* **Discrepancy:**
  * Input such as `62,5` in comma-decimal locales is not handled.
  * The stored string format is not given.
  * The rounding of ties is not given.
  * The default unit for `Locale.MeasurementSystem.uk` is not given.
  * The conversion is written as a bare `0.45359237`.
* **Rationale:** Loads are stored permanently, so the format must be fixed now.
* **Suggested fix:**
  * Parse input with `Decimal(string:locale: .current)`.
  * Store with the `en_US_POSIX` locale (`.` separator, no trailing zeros).
  * Round ties half away from zero (`.plain`).
  * `.us` maps to lb. `.metric` and `.uk` map to kg.
  * Write "1 lb = 0.45359237 kg".

### egm-implementation-readiness-1-21: UUIDv7 generation is not specified
* **Lines:** 1198
* **Affected entries:** #48 `Events.swift`
* **Raised by:** implementation-readiness (Major), codebase-details (Nit), style (part of Nit 22). The tie goes to Major.
* **Discrepancy:**
  * Foundation on iOS 17 has no UUIDv7 generator. No implementation or dependency is chosen.
  * The list of IDs leaves out `version_id`.
* **Rationale:** IDs are permanent and are uploaded in epic 1b.
* **Suggested fix:**
  * Specify a hand-written RFC 9562 layout: 48-bit Unix milliseconds, version 7, variant `10`, and 74 random bits from `SystemRandomNumberGenerator`.
  * Test the version and variant bits.
  * Add `version_id` to the list.

### egm-implementation-readiness-1-22: "Open in" leaves copies in `Documents/Inbox`
* **Lines:** 1151, 1236-1242
* **Affected entries:** #42 `Info.plist`, #53 `ImportInbox.swift`
* **Raised by:** implementation-readiness, codebase-details
* **Discrepancy:** With `LSSupportsOpeningDocumentsInPlace = NO`, iOS copies incoming files into `Documents/Inbox/`. The app must delete them, and that folder is backed up. #53 only copies onward. The Technical Plan claim that "iOS removes its own temporary copy" (line 439) needs checking.
* **Rationale:** The coach's files stay on the device and in backups, which goes against the privacy intent.
* **Suggested fix:**
  * In `receive(url:)`, delete the source after copying if it is inside `Documents/Inbox`.
  * Have `cleanup()` remove leftovers there.
  * Add this to `ImportInboxTests`, and mark line 439 "verify".

### egm-codebase-details-1-11: The diagnostics bundle fails on the error paths that offer it, and leaves out the app version
* **Lines:** 988-991, 1297, 1376-1379
* **Affected entries:** #22 `diagnostics.rs`, #59 `ImportFlow.swift`, #69 `DiagnosticsExport.swift`
* **Raised by:** codebase-details, style (its M15), implementation-readiness (Nit N18)
* **Discrepancy:**
  * The error table offers diagnostics after a Rust panic and after `NoProgramFound`. `diagnostics_bundle` re-runs the same pipeline, so it panics again, or it has no `ImportDraft` to include.
  * Rust cannot know the app version, which CUJ 8 and the consent text promise (lines 204 and 502).
  * There is no `sheet_names` parameter, so the bundle shows the default sheet selection, not the user's.
* **Rationale:** The feature fails in exactly the cases it exists for.
* **Suggested fix:**
  * Run each stage under its own `catch_unwind`, and record a `stage_errors` list.
  * Make `recognition`, `import_draft` and `report` optional in the JSON.
  * Change the signature to `diagnostics_bundle(bytes, file_name, app_version: String, sheet_names: Option<Vec<String>>)`, and update the FFI table (line 494).
  * Test the panic case.

### egm-codebase-details-1-12: Reader details are unspecified
* **Lines:** 897-902, 904-910
* **Affected entries:** #12 `grid.rs`, #13 `core/src/reader/*`
* **Raised by:** codebase-details (Major), implementation-readiness (Nit N10), style (Nit 8). Majority rating was Nit. Kept at Major because the merged entry covers five gaps, and the check order decides which error the #27 tests expect.
* **Discrepancy:**
  * The order of size checks and type detection is not fixed.
  * No mapping is given from calamine `Data` variants (`Int`, `Float`, `String`, `Bool`, `DateTime`, `DateTimeIso`, `DurationIso`, `Error`, `Empty`) to `Cell.kind`.
  * Number-to-text formatting is not given. Is `15.0` written as `"15"`?
  * Calamine read errors (encrypted or corrupt files) have no `CoreError` mapping.
  * Nothing says who adds the date and duration report items (line 280).
* **Rationale:** Each gap is a decision left to the implementer.
* **Suggested fix:**
  * Fix the order: byte size, open zip, entry and uncompressed checks, type detection, calamine.
  * Add the full mapping table.
  * Write whole-number floats with no decimal point.
  * Map calamine errors to `NotASpreadsheet`.
  * The assembler emits Info items for `DateIso` and `DurationIso` cells.

### egm-codebase-details-1-13: Zip-bomb protection trusts declared sizes and ignores ODS repeat attributes (uncertain, verify)
* **Lines:** 909
* **Affected entries:** #13 `core/src/reader/*`, #27 `limits.rs`, #29 fuzz
* **Raised by:** codebase-details
* **Discrepancy:**
  * The total uncompressed size comes from the zip headers, which can lie.
  * ODS `table:number-rows-repeated` and `number-columns-repeated` can expand a small `content.xml` into billions of cells. The reviewer is unsure how calamine handles this.
* **Rationale:** The 100 MB cap may not bound memory use on untrusted input.
* **Suggested fix:**
  * Stop decompression at a streamed limit, or confirm that calamine enforces one.
  * Cap total cells, for example at 200,000, and return `TooLarge` above it.
  * Add a fuzz seed and a `limits.rs` case with large repeat counts.

### egm-codebase-details-1-14: Editor input is never normalized
* **Lines:** 902, 970-986
* **Affected entries:** #12 `grid.rs`, #20 `preview.rs`, #21 `rewrite.rs`, #61 `RowEditorView.swift`
* **Raised by:** codebase-details
* **Discrepancy:** `normalize_text` runs only in the reader. iOS Smart Punctuation turns `--` into an em dash, so typed text may not parse.
* **Rationale:** Users would see parse errors for text that looks correct.
* **Suggested fix:** Choose one: `preview_*` and `apply_quick_action` call `normalize_text` first, or the editor turns off smart dashes and quotes.

### egm-codebase-details-1-15: The `.ods` UTType decision is deferred
* **Lines:** 1145-1150, 1295
* **Affected entries:** #42 `Info.plist`, #59 `ImportFlow.swift`
* **Raised by:** codebase-details (Major), implementation-readiness (Nit N16). The tie goes to Major.
* **Discrepancy:**
  * "If iOS doesn't already declare it (verify)" leaves the decision open.
  * (uncertain, verify) iOS has no built-in `UTType` for `.ods`.
  * `LSItemContentTypes` is not listed.
  * Whether the Info.plist is generated or hand-written is not stated.
* **Rationale:** `.fileImporter` and "Open in" both need the type.
* **Suggested fix:**
  * Always add `UTImportedTypeDeclarations` for `org.oasis-open.opendocument.spreadsheet`: extension `ods`, MIME type `application/vnd.oasis.opendocument.spreadsheet`, conforming to `public.data`.
  * In Swift, use `UTType(importedAs:)`.
  * Add `LSItemContentTypes`. Choose `GENERATE_INFOPLIST_FILE = NO` or a merged plist.

### egm-style-1-3: `fixtures/` is committed in the plan, but has a git-ignored subfolder in the Technical Plan
* **Lines:** 823 (Technical Plan line 264)
* **Affected entries:** #1 `.gitignore`
* **Raised by:** style, codebase-details (its M31), implementation-readiness (Nit N1)
* **Discrepancy:** Line 823 commits all of `fixtures/`. Line 264 says raw coach files go in a git-ignored subfolder.
* **Rationale:** An implementer cannot follow both rules.
* **Suggested fix:** Choose one rule. For example, edit line 264 to "committed; the repository is private".

### egm-style-1-4: "Change" for a pending switch is ambiguous
* **Lines:** 1364 (also 1326)
* **Affected entries:** #67 `ProgramDetailView.swift`, #62 `VersionSwitchView.swift`
* **Raised by:** style (Major), implementation-readiness (Nit N14). The tie goes to Major.
* **Discrepancy:**
  * "Change cancels and schedules again" does not say what changes. The only scheduled choice is "next week at Day 1".
  * The plan does not cover a switch that is already pending when another version is saved.
* **Rationale:** The UI and the event sequence cannot be built from this sentence.
* **Suggested fix:**
  * **Change** opens `VersionSwitchView` for the pending version. Confirming appends `VersionSwitchCancelled` plus the event for the new choice, in one batch (see egm-codebase-details-1-3).
  * State that a new save replaces any pending switch.

### egm-style-1-5: Tapping a set in the session list "logs it or jumps"
* **Lines:** 1343
* **Affected entries:** #64 `SessionListView.swift`
* **Raised by:** style
* **Discrepancy:** The sentence leaves the behaviour open.
* **Rationale:** This is an interaction decision left to the implementer.
* **Suggested fix:**
  * Tapping an unlogged set makes it the NOW set and returns to `GuidedSetView`.
  * Tapping a logged set opens it read-only, with **Correct** and **Void**.

### egm-style-1-6: "Review edit" (the 5-per-file gate) is not defined
* **Lines:** 1441 (G1, line 58)
* **Affected entries:** Verification Plan
* **Raised by:** style
* **Discrepancy:**
  * The plan does not say what counts as one edit.
  * It drops G1's exclusion for rows with reps inside the exercise name.
* **Rationale:** A hand count against an undefined unit cannot pass or fail consistently.
* **Suggested fix:**
  * One review edit = one committed change to one row (**Done**, a quick button, **Add row** or **Delete row**), or one sheet-selection change.
  * Rows flagged for reps inside the name are not counted.

### egm-style-1-7: The release gate cannot be measured
* **Lines:** 1454-1457
* **Affected entries:** Verification Plan (Release gate, M5)
* **Raised by:** style
* **Discrepancy:** "About 2 weeks" and "no data loss" have no count and no check.
* **Rationale:** M5 has no pass or fail condition.
* **Suggested fix:**
  * 14 calendar days, with at least 8 logged sessions.
  * No data loss: every set in the author's own log for those sessions appears in History and in a final diary export.

### egm-style-1-8: The file boundary at the repository root is open
* **Lines:** 849-857, 1419
* **Affected entries:** #5 `main.py`, `.venv/`; #6 moves; #74 `docs/designs/epic1_import_and_offline_logging.md`
* **Raised by:** style (Major), codebase-details (its M36), implementation-readiness (Nits N5 and N6)
* **Discrepancy:**
  * "Confirm with the author before deleting" makes #5 conditional.
  * The root files `concepts_brief.md` and `design_draft.md` are not covered.
  * #74 marks an existing file as Create.
* **Rationale:** The implementer cannot tell which files are in scope.
* **Suggested fix:**
  * Decide #5 now, or move it to Open Questions.
  * Add `concepts_brief.md` and `design_draft.md` to the move list, or state that they stay.
  * Change #74 to Modify.

### egm-codebase-details-1-16: Correction rules are not defined
* **Lines:** 1216, 1356
* **Affected entries:** #50 `Projector.swift`, #66 `HistoryView.swift` and `SessionDetailView.swift`
* **Raised by:** codebase-details
* **Discrepancy:**
  * The plan does not say whether corrections stack (the latest by `seq` wins).
  * It does not say whether `target_event_id` always points at the original `SetLogged`.
  * It does not say whether a voided set can be corrected or un-voided.
* **Rationale:** The projection and the "rebuild equals step by step" test depend on these rules.
* **Suggested fix:** State the rules in #50 and test them in `ProjectorTests`.

---

## 🟢 Nits

Each Nit gives the ID, lines, entry, problem, reason and fix.

* **egm-style-1-9** (801-805, intro). The milestone list items have no separator. Reason: they are hard to read. Fix: "**M0**: expected outputs (in parallel with M1)."
* **egm-style-1-10** (819-820, #1). "Built by a script" is vague. Reason: the script is named elsewhere. Fix: name `scripts/build-xcframework.sh`.
* **egm-style-1-11** (886, #10). "Derive `serde`" is not a real derive, and the round-trip tests in #26 need `PartialEq` and `Debug`. Also raised by implementation-readiness M22. Fix: "derive `Serialize`, `Deserialize`, `Clone`, `Debug`, `PartialEq`."
* **egm-style-1-12** (894, #11). "The chain is in place" is filler. Fix: "`from_json` dispatches on `schema_version` so a v1-to-v2 step can be added. Version 1 has no steps."
* **egm-style-1-13** (960, #18). Stray space in "`}> , report }`". Fix: remove it.
* **egm-style-1-14** (1019, 1102, #25, #36). Two claims overstate. "Runs only through" is false, because `cargo test -- --ignored` also runs it. "This enforces" is false, because `--force` bypasses the check. Also raised by codebase-details N7. Fix: "is meant to run only through" and "guards against an accidental second scoring".
* **egm-style-1-15** (1015, #25). Four terms for one thing: "unseen-file", "holdout", "unseen", "kept back". Fix: use "holdout" everywhere.
* **egm-style-1-16** (1036-1039, #28). The report path resolves from `core/`, and the run command is not given. Also raised by implementation-readiness N9 and codebase-details N8. Fix: write to `$CARGO_MANIFEST_DIR/../docs/reports/liftvault_generic.md`, and give the command `cargo test -p workout-core --features xlsx-report --test liftvault_report -- --ignored`.
* **egm-style-1-17** (1070 vs 874; 1080 vs 841). Two statements are repeated. Fix: delete the second of each pair.
* **egm-style-1-18** (904, 935, 1350, 1448). Partial paths, such as `grammar/exercise.rs`. Fix: use full repository-relative paths.
* **egm-style-1-19** (1397, #71). The Swift test uses the Rust name `debug_trigger_panic`. Fix: `debugTriggerPanic()`.
* **egm-style-1-20** (908 and others). Mixed spelling: "recognise", "greyed", "cancelled". Fix: use US spelling in prose. Identifiers such as `VersionSwitchCancelled` may stay.
* **egm-style-1-21** (1113, 1280, 1374, 1437, 1453). Vague words: "how expected outputs are written", "readable messages", "hidden debug section", `xcodebuild … test`, "match". Fix:
  * Point to #39.
  * "Each error names the failed check and the first bad `seq`."
  * "Shown only in DEBUG builds."
  * Write the full command.
  * "Match the state before export."
* **egm-style-1-22** (1131, 1427, 1461). Three small wording fixes:
  * Give the reason Dan John is excluded (an RFC decision).
  * #75's claim that the reports show "how well the generic recognizer generalizes" is too strong, because V6 shares group A's layout. State what each report records.
  * "*Drafted with EGM*" is tool attribution. Drop it unless the project keeps it as a convention.
* **egm-implementation-readiness-1-23** (816-821, #1). `.gitignore` leaves out `core/fuzz/target/`, `corpus/` and `artifacts/`. Also raised by codebase-details M27. Fix: add them.
* **egm-implementation-readiness-1-24** (1100, #36). The folder is not a git repository yet, so recording "the git commit" fails. Also raised by codebase-details N7. Fix: add `git init` and a private-remote step to M1.
* **egm-implementation-readiness-1-25** (1099-1100, #36). The script must read the accuracy from test output, but no output format is defined. Fix: define marker lines such as `ACCURACY=0.97`.
* **egm-implementation-readiness-1-26** (1439, G1 line 54). G1 promises "0 rows dropped in V2-V6", but the V6 no-drop check runs only in the ignored holdout test. Fix: gate the V6 no-drop check in the default run (it needs no YAML), or reword G1.
* **egm-implementation-readiness-1-27** (915, #14). The percentage scale and the use of normalized text are not stated. Fix: "percentage 0-100, matched on normalized text".
* **egm-implementation-readiness-1-28** (931, #16). Program-note matching does not state case. Fix: "case-insensitive".
* **egm-implementation-readiness-1-29** (1308, #60). The first `VersionActivated` has no `mode`, and `version_no` is not defined. Also raised by codebase-details N13 and style M9. Fix: `VersionActivated(mode: startOver, start_day_index: 0)`, and `version_no = max + 1`. State that epic 1 has one program, so each later import is a new version of it.
* **egm-implementation-readiness-1-30** (1297, #59). On a parse error, it is unclear whether the cached file is deleted at once or left for the 30-day cleanup. Fix: state which.
* **egm-implementation-readiness-1-31** (842, 1060, #3, #31). `catch_unwind` needs `AssertUnwindSafe`. `panic = "unwind"` is already the default. UniFFI support for tuple enum variants such as `Target::Distance(Qty, Unit)` needs checking. Also raised by codebase-details N1. Fix: note all three. Use named fields if tuple variants are unsupported.
* **egm-implementation-readiness-1-32** (1434, 1437, 1447-1449). Verification command gaps. Also raised by codebase-details N15 and N16. The gaps:
  * The `xcodebuild … test` command is cut short.
  * Coverage needs `-enableCodeCoverage YES`.
  * `cargo llvm-cov --fail-under-lines` is global, and Xcode has no per-module gate.
  * The `iPhone 16` simulator depends on the Xcode version.
  
  Fix: write the full commands. Name a script that applies the per-module 85% check, using `--json` or `xccov`. Pin the Xcode version in the README, or use `OS=latest`.
* **egm-implementation-readiness-1-33** (Verification Plan; NFRs at lines 770-773). The performance targets have no measurement step. Fix: add a test or manual step for import time and for rebuilding 32k events.
* **egm-implementation-readiness-1-34** (1384, #70). No subsystem string. "Never logged above debug" is vague. Also raised by codebase-details N14 and style. Fix: subsystem = the bundle ID; coach text and weights logged only at `.debug`, with `privacy: .private`.
* **egm-codebase-details-1-17** (1075, #33). The `[bindings.swift]` keys are not given. The module name only applies if the generated file is in its own module. Fix: give the exact keys, and align them with egm-codebase-details-1-7.
* **egm-codebase-details-1-18** (847, 1089, #4, #35). Only the Apple-silicon simulator target is built. Fix: state the assumption, or add `x86_64-apple-ios` and `lipo`.
* **egm-codebase-details-1-19** (909, #13). "25 MB" is not defined, and the error for an oversized file is not named. Also raised by style Nit 8. Fix: give the byte count (for example 25 × 1,048,576) and name `TooLarge`.
* **egm-codebase-details-1-20** (1205-1209, #49). `ProgramView`, `SetView` and the other projection names read like SwiftUI views. Fix: rename them to `*Projection`.
* **egm-codebase-details-1-21** (1272, #56). `@AppStorage` does not work inside an `@Observable` class. Fix: state where `UnitSetting` lives (a view property, or `UserDefaults` read directly).

---

## Reviewer notes outside their own lens

These were passed on by reviewers, and are included in the findings above or listed here:

* No asset catalog or app icon is in the file list. TestFlight upload needs an app icon. Raised by style for the readiness reviewer. Not counted above; treat it as a Major candidate for round 2.
* `RotationState` (#49) has no field for a pending `DayPicked`. Raised by style. Covered by egm-implementation-readiness-1-14.
