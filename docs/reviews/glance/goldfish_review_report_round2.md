**Status:** resolved (2026-11-23). All 14 Majors and 32 Nits accepted in `review_answers_round2.md` (answered copy: `~/Downloads/review_answers_round2.md`), several with refinements; all applied to `docs/designs/glance_log_put_down.md`. No third audit (Stage 9 cap).

# Goldfish Annotated Review Report (Stage 9, round 2)

**Target:** `docs/designs/glance_log_put_down.md` (lines 633-906, Detailed Implementation Plan; spec lines cited where a fix touches them)

**Source:** `implementation_readiness_report_round2.md` (14 Majors, 32 Nits). This was the single permitted re-audit: no third audit runs after these fixes.

**Categories:** 46 PROPOSE FIX · 0 CONTEST · 0 ESCALATE · 0 DECLINE. No finding re-opens E1–E6, T1–T4 or the round-1 answers; each fixes how a decision is built or worded.

Each item: **Source ids** · **Scope** · **Problem** (from the report) · **Suggestion** · **Justification** · **Proposed edit**.

---

## Majors

### [MJ-1] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [items 3, 6, 11, 12](docs/designs/glance_log_put_down.md#L675-L753)
*   **Discrepancy Description:** `UndoHold.find` returns a void id that none of its inputs carry; reload also needs the target id to rebuild restored values.
*   **Rationale:** the signatures do not fit together.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** my rewrite error.
*   ***Proposed Edit:*** item 3 `sessionVoids` returns `[(seq: Int, id: UUID, reason: String?, target: UUID)]` (`id` = `EventRecord.id`). Item 6 takes the same tuple and returns `(planned: PlannedSet, voidId: UUID, targetId: UUID)?`. Items 11 and 12 use these names.

### [MJ-2] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [items 5, 11, 12](docs/designs/glance_log_put_down.md#L692-L753)
*   **Discrepancy Description:** `picked` is never cleared (Log set then blocks forever), Undo loses to `picked`, no state holds the current hold, the ad-hoc exercise has no place in the order, `adHoc` is used without introduction.
*   **Rationale:** one path blocks Log set; another breaks E1's Undo correction.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** confirmed: today's code clears the pick at `GuidedSetView.swift:224`; the rewrite dropped it.
*   ***Proposed Edit:*** item 11: "`reload()` sets `picked = nil` when `SetSequence.isLogged(picked, in: logged)` (today's rule at `:224`)"; "Undo of a prescribed set sets `picked = nil` and `holdDismissedFor = nil` before it appends"; add `@State var hold: (planned: PlannedSet, voidId: UUID, targetId: UUID)?`; "the existing `adHoc` state (`:37`, `:51-54`) keeps holding an added exercise". Precedence everywhere (spec §3, item 5): added exercise (`adHoc`), then `picked`, then hold, then plan order. `onSelect` sets `holdDismissedFor = hold?.voidId`. Add a `now(...)` case to item 23 ("picked set already covered → falls through"), and a step to the D4 UI test (pick set 3, type its draft, Undo set 2, set 2 reopens).

### [MJ-3] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [spec §3 lines 268-272; item 11](docs/designs/glance_log_put_down.md#L268-L272)
*   **Discrepancy Description:** "Last logged hidden after Undo" is memory only; after leaving the session or relaunching, Undo can reach an older set.
*   **Rationale:** breaks "Undo only ever reaches the set just saved".
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** valid; the diary already holds the data.
*   ***Proposed Edit:*** spec §3 and item 11: "The line is hidden while the session's newest `SetVoided` (by `seq`) has `reason == VoidReason.undo.rawValue` and is newer than the session's newest `SetLogged`. This is derived from the diary on every reload (the hold query already fetches it), so it survives leaving the session and relaunching. It applies to Undo of any workout set." Item 22 Pure rule adds this case; item 27 Undo-then-relaunch asserts `lastLoggedLine` does not exist after relaunch.

### [MJ-4] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [item 11; spec §2](docs/designs/glance_log_put_down.md#L256-L264)
*   **Discrepancy Description:** no state holds the suggestion; the new `.onChange` body is missing; captions need source/date and a target-low flag; `logSet` reads removed fields; computing only on `draftKey` change regresses ad-hoc logging, computing in the getter refetches every render.
*   **Rationale:** the core draft change cannot be built without inventing the suggestion model.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** valid; recomputing on reload is safe because drafts override field by field (G4 holds).
*   ***Proposed Edit:*** item 11: `struct Suggestion { var weight: String; var weightSource: WeightSource; var reps: String; var repsFromTargetLow: Bool }` with `enum WeightSource { case thisSession, lastTime(Date), none }`, in `@State var suggestion`. Rename `prefill()` to `suggestion(for: NowItem) -> Suggestion`. Recompute `suggestion` on every reload and on a NOW change (`.onChange(of: nowItem?.draftKey, initial: true) { suggestion = suggestion(for:) }`). `logSet` and `PendingRetry.log` resolve `drafts[key]?.x ?? suggestion.x` before writing. Spec §2: "Suggestions are recomputed on every reload and whenever the NOW set changes; drafts override them field by field."

### [MJ-5] [`egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Affected Scope:** [item 16; spec §7 line 374](docs/designs/glance_log_put_down.md#L374)
*   **Discrepancy Description:** `SetView` has no snapshot and `CoreBridge` cannot decode slot JSON, so "decoded through `CoreBridge`" cannot be built.
*   **Rationale:** E3 stands; only the mechanism is missing.
*   ***AI Suggestion:*** PROPOSE FIX (option b)
*   ***Justification:*** option (b) reuses the existing program decode (`CoreBridge.program(json:)` via `SetProgress.plan`) and needs no new JSON decoder or FFI. The session's version id and day index are stored, so the planned set is stable.
*   ***Proposed Edit:*** spec §7: "For a skipped set, 'timed' comes from its planned set: `SetProgress.plan` for the session's `versionId` and `dayIndex`, matched by slot and set index; `PlannedSet.isTimed`. If no planned set matches, timed is false." Item 16: `CorrectSetView` receives `timed: Bool` from `HistoryView`, which computes it this way. Skip still writes `prescriptionSnapshot` (item 12, for parity with logged sets). Add a unit test to item 23: a skipped Plank set resolves to timed.

### [MJ-6] [`egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Affected Scope:** [item 21; spec §8 lines 385, 394; Risk 6](docs/designs/glance_log_put_down.md#L385-L394)
*   **Discrepancy Description:** `DiagnosticsExportView` is the import consent screen, reachable only from import screens; reports cannot get off the phone.
*   **Rationale:** the "lasting evidence" has no exit.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** confirmed (`HomeView.swift:421`, `ReviewView.swift:59`). A `ShareLink` needs no format change.
*   ***Proposed Edit:*** drop item 21 (and `DiagnosticsExport.swift` from the file list). Item 17: a "Share mismatch reports" `ShareLink` (all files in `Application Support/DiaryCheck/`) in the mismatch row and in the Data section whenever report files exist. Spec §8 line 394 and Risk 6: "Reports stay after a rebuild and can be shared from Settings."

### [MJ-7] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [item 26; spec G1, G4](docs/designs/glance_log_put_down.md#L846-L847)
*   **Discrepancy Description:** the freshness and draft tests have nothing to call (round-1 B3 partly).
*   **Rationale:** G1 and G4 automated checks cannot be written.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** valid.
*   ***Proposed Edit:*** add to item 4 `static func shouldWrite(_ p: PlannedSet, kind: SetKind, logged: [SetView]) -> Bool` (false only for a prescribed set already covered); `logSet` uses it. New item `Domain/DraftBook.swift` (Create, P2): `nonisolated struct DraftBook` holding `[String: FieldDraft]` with `value(for key:, field:, suggestion:) -> String`, `edit(key:field:text:)`, `clear(key:field:)`, `commit(key:kind:)` (removes the draft for prescribed/ad-hoc only), `restore(key:weight:reps:)`; `SessionScreen` uses it. Item 26's two cases call these. (Item numbers shift; see MJ-8.)

### [MJ-8] [`egm-style`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Affected Scope:** [phase table lines 639-646; item 17](docs/designs/glance_log_put_down.md#L639-L646)
*   **Discrepancy Description:** stale item numbers; nonexistent part names; P3 gate asserts P4 code; item 17 split not shown.
*   **Rationale:** gates cannot be read or passed.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** my renumbering error.
*   ***Proposed Edit:*** renumber items after MJ-6/MJ-7 (drop old 21, add `DraftBook`), then: P2 tests: `UndoHoldTests` (Pure rule, Decoding), `SetProgressTests`, `HomeFocusTests`, `TargetTextTests` (target text, reps caption, XP). P3 tests: the draft and freshness unit tests; UI tests (double tap, D4, Undo then relaunch). P4 tests: UI tests (force-quit, Skip, D7, Home after a session). P5 adds "SettingsView (check rows, share reports, mismatch confirmations)". In P4 the Rebuild dialog shows only the no-mismatch text. Use each item's exact part labels.

### [MJ-9] [`egm-codebase-details`, `egm-style`] - Severity: Major
*   **Affected Scope:** [items 7, 24](docs/designs/glance_log_put_down.md#L707-L708)
*   **Discrepancy Description:** the "started today" filter has no owner; one test depends on the clock.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** the test cannot be written against the signature.
*   ***Justification:*** putting the filter in `compute` keeps it pure and testable.
*   ***Proposed Edit:*** `compute(openSession: SessionView?, latestFinishedProgramSession: SessionView?, startOfDay: Date, progress: ..., hasActiveVersion: Bool)`; `compute` applies `startedAt >= startOfDay`. Item 24's case passes a fixed `startOfDay`.

### [MJ-10] [`egm-implementation-readiness`, `egm-style`, `egm-codebase-details`] - Severity: Major
*   **Affected Scope:** [item 27](docs/designs/glance_log_put_down.md#L850-L861)
*   **Discrepancy Description:** Undo-then-relaunch, Skip, D4 and force-quit steps cannot be performed; assertions name no literal or id; no file per test.
*   **Rationale:** the D4/D5/D7 acceptance tests fail or assert nothing.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** valid.
*   ***Proposed Edit:*** split into `WorkoutAppUITests.swift` (force-quit) and `SessionLoggingUITests.swift` (the rest). Force-quit: assert `focusCard` label "Full Body A · Cycle 1 · Day 1 · 3 of 20 sets logged" (id on the card's title text) and `setChip` "Set 1 of N" with N from the debug program's second exercise (read from the fixture in the test). Undo then relaunch: open All sets, pick Lat pulldown set 1, type 100, log; pick set 2, log (Bench set 1 still pending); Undo; terminate; relaunch with no arguments; Resume; assert weight "100", reps "12", `restoredBanner`, and no `lastLoggedLine`. Skip: skip Bench set 3, terminate, relaunch, Resume, assert `nowExercise`/`setChip` is not Bench set 3; then finish; assert the completed card ends "· 1 skipped". D4: route via All sets picks; voided History rows get `accessibilityValue("voided")` (item 16) and the test asserts it. D7: read `loggedCountLabel`'s value before and after. Home after a session: assert the Sets today ring's value (id `setsTodayRing`, added in item 13) increased by the sets logged.

### [MJ-11] [`egm-codebase-details`] - Severity: Major
*   **Affected Scope:** [spec §9 line 403; item 30; Gate](docs/designs/glance_log_put_down.md#L403)
*   **Discrepancy Description:** the checksum file list misses `ProgramDetailView.swift`, `ReviewView.swift`, `DebugFixtureLoader.swift` and includes `SessionListView.swift`, which never appends.
*   **Rationale:** the manifest cannot prove the rule with a wrong list.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** confirmed by a search for `store.append(`.
*   ***Proposed Edit:*** spec §9: "Today those Swift files are `GuidedSetView.swift`, `HistoryView.swift`, `HomeView.swift`, `SettingsView.swift`, `ProgramDetailView.swift`, `ReviewView.swift` and `DebugFixtureLoader.swift` (found with `grep -rl 'store.append(' ios/WorkoutApp/WorkoutApp`)." Item 30 and the Gate run that same `grep` to build the list at each upload.

### [MJ-12] [`egm-style`] - Severity: Major
*   **Affected Scope:** [spec line 373](docs/designs/glance_log_put_down.md#L373)
*   **Discrepancy Description:** "items 17 and 28" should be the Correct item and the D7 UI test.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** stale cross-reference.
*   ***Justification:*** renumbering error.
*   ***Proposed Edit:*** reference the items by name ("the History item and the D7 UI test"), so later renumbering cannot break it.

### [MJ-13] [`egm-style`] - Severity: Major
*   **Affected Scope:** [Gate line 902](docs/designs/glance_log_put_down.md#L902)
*   **Discrepancy Description:** opening Settings after a session shows the last launch's result.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** the gate would miss a mismatch caused during the session.
*   ***Justification:*** "Check again" already exists; making it always visible adds no new mechanism and keeps E2 automatic.
*   ***Proposed Edit:*** item 17: the "Check again" button becomes an always-visible "Check diary now" row in the Data section (the mismatch row keeps its own). Gate: "After each session, open Settings, tap Check diary now, and confirm it reports a match."

### [MJ-14] [`egm-style`, `egm-implementation-readiness`] - Severity: Major
*   **Affected Scope:** [item 3; spec lines 282, 516](docs/designs/glance_log_put_down.md#L282)
*   **Discrepancy Description:** source of "the session's newest SetLogged" unclear; `loggedAt` order differs from `seq`; one vs two queries.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** a wrong value makes holds appear or vanish.
*   ***Justification:*** valid.
*   ***Proposed Edit:*** replace `seq(of:)` with `newestSetLoggedSeq(sessionId: UUID) throws -> Int?`: the maximum `EventRecord.seq` over the `eventId`s of the session's `SetView` rows, voided rows included. Spec line 282 and Alternative P: "two store queries".

---

## Nits (all PROPOSE FIX, applied as the report suggests)

| Id | Proposed edit |
| --- | --- |
| N1 | Header Paths line: "Item headings are relative to `ios/WorkoutApp/`." |
| N2 | Isolation line: "`SetProgress`, `HomeFocus` and `EventStore.sessionVoids`". |
| N3 | "New unit tests use Swift Testing; UI tests stay on XCTest. Mark a suite `@MainActor` when it creates `@Model` objects or calls main-actor types, as `ProjectorTests` does." |
| N4 | Use `VoidReason.undo.rawValue` in item 6 too. |
| N5 | Two lists: SetLogged (record id, slot, set index, kind, status); SetVoided (record id, target id, reason, plus slot, set index and kind from the target `SetView`). |
| N6 | "The Next line (today `nowAndNext.next`) is computed from the plan with NOW removed." |
| N7 | Leave out "Cycle N" / "Day N" when nil; `DayLabel.title(session.dayLabel ?? "Workout")`. |
| N8 | "Remove `weightText`, `repsText`, `savedFlash` (the 1-second flash) and the 'Last time' line." |
| N9 | Add `sessionId` to every `PendingRetry` case; show the error and Retry row outside the NOW card; hide Retry when `pendingRetry == nil`; log the payload's `sessionId` for batches with no set event; a successful Retry of `.finish` dismisses the screen. |
| N10 | "On success or a blocked duplicate, unlock after 700 ms; on failure, unlock at once." |
| N11 | `SessionListView` gains `let locked: Bool`; the All sets button gets id `allSetsButton`. |
| N12 | "Today's completed workout" is a heading line above "Full Body A · 19 of 20 sets logged". |
| N13 | Use `rotation.next(dayCount:)`'s result + 1 (the real property), and cite the pick menu at `HomeView.swift:161-164`. |
| N14 | Diagram: list `DiaryCheck` under Storage (its file is `Storage/DiaryCheck.swift`), keep the pure fold mentioned there. |
| N15 | `nonisolated enum DiaryCheck` with `@MainActor static func snapshot`; `nonisolated enum Outcome: Equatable, Sendable`; `run` throws; `DiaryCheckStatus` logs the error's domain/code and shows a grey "Check failed (code)" row; the fold skips undecodable payloads and counts them in the log line. |
| N16 | `writeReport(_:now:directory:)` with a default directory, as `ImportDraftStore(directory:)`; tests use a temporary folder. |
| N17 | Capture `lastLogged?.eventId` before the write; end the signpost at the first reload where it differs; `@State var signpostState: OSSignpostIntervalState?`. |
| N18 | Also skip the launch check when `XCTestConfigurationFilePath` is set in the environment. |
| N19 | Epic 1 insert point: after line 1217, before `### Target Files to Create/Modify` (line 1219). |
| N20 | Rotation wording at Epic 1 `:424`. |
| N21 | Free-session `n` = non-voided sets excluding warm-ups. |
| N22 | `repsSuggestionIsTargetLow` covers reps targets only; a seconds target shows "Suggested". |
| N23 | Save rule: "a non-blank weight for which `Weight(text:unit:)` returns nil". |
| N24 | State accepted: Home still recomputes under the Recent sessions detail screens (pushed outside `path`); performance only. |
| N25 | Item 22 Store: "assert that `sessionVoids` returns `reason == VoidReason.undo.rawValue`". |
| N26 | Use "each version" in both places. |
| N27 | Add "Target 10 reps" (single value) to §6; move the XP, draft and freshness cases to `SessionLogicTests.swift`; G7 points at `TargetTextTests` for the reps caption. |
| N28 | "(round-1 B3, `implementation_readiness_report.md`)". |
| N29 | Drop "The UI-test bullet formerly in Risks lives here."; "Why: CUJ 1–7, G1". |
| N30 | Add an E2 row to the decisions table. |
| N31 | Add rows to §6 for Home, History, Program and Settings wording ("Next in your program", "Resume free session", "next cycle", "Edit", "Check diary now", "Share mismatch reports", the rebuild confirmations). |
| N32 | Use "Release fixture check" everywhere. |
