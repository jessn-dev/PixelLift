# Review answers: Stage 9 round 2

**Target:** `docs/designs/glance_log_put_down.md`. Full detail for each item is in `goldfish_review_report_round2.md` (same ids) and the reviewers' report `implementation_readiness_report_round2.md`.

## How to answer

Each item has an **Answer** line. Write one of these after it:

*   `Accept`: apply the proposed edit as written.
*   `Skip`: do nothing (the finding stays open as an accepted trade-off).
*   `Discuss`: I explain it in chat before deciding.
*   Any change in your own words.

Leave a line blank and I will ask you about it. When you are done, tell me in chat and I will apply everything in one batch. This was the last permitted Stage 9 audit: no third review runs after these edits.

None of these items re-opens E1–E6, T1–T4 or your round-1 answers.

---

## Majors

### MJ-1 · The Undo hold returns ids it never receives
*   **Problem:** `UndoHold.find` must return the void's id (for `holdDismissedFor`) and reload needs the voided set's id (to rebuild restored values), but no input carries either.
*   **Proposed edit:** `sessionVoids` returns `(seq, id, reason, target)` where `id` is the void's `EventRecord.id`. `find` takes that and returns `(planned, voidId, targetId)`. Items 11 and 12 use these names.

**Answer:** Accept

### MJ-2 · The picked set is never cleared, and Undo loses to it
*   **Problem:** after logging a set picked in All sets, NOW stays on it and every Log set tap is blocked as a duplicate. In CUJ 3, picking set 3 then undoing set 2 never reopens set 2, because a pick beats the hold. No state holds the current hold. The added exercise has no place in the order.
*   **Proposed edit:** `reload()` clears `picked` once that set is logged (today's rule at `GuidedSetView.swift:224`). Undo of a prescribed set clears `picked` and `holdDismissedFor` before it writes. Add `@State var hold`. Order everywhere: added exercise, then picked set, then hold, then plan order. A pick sets `holdDismissedFor = hold?.voidId`. Add a test case and a D4 UI-test step (pick set 3, type a draft, Undo set 2, set 2 reopens).

**Answer:** Accept, with commit-gated state changes. An added exercise or All sets pick takes precedence while active. A pick can temporarily suppress an unresolved hold, and clearing the pick releases that suppression. After a prescribed Undo commits, clear the active selection and show the exact correction set. A failed Undo keeps the selection and drafts. Extend the D4 test to verify that the set 3 draft is still there when the lifter returns to it.

### MJ-3 · "Last logged hidden after Undo" is lost on relaunch
*   **Problem:** the hide rule lives in memory. After leaving the session or relaunching, the line shows the set before the voided one with a live Undo, so Undo could void an older set.
*   **Proposed edit:** derive it from the diary: the line is hidden while the session's newest `SetVoided` (by `seq`) is an Undo and is newer than the session's newest `SetLogged`. Applies to Undo of any workout set. Add a unit case and a UI assertion (no Last logged line after relaunch).

**Answer:** Accept, but check whether any Undo-marked SetVoided is newer than the latest successful SetLogged. A subsequent ordinary History void still cancels the correction hold under E1. It leaves Last logged hidden until a new set is logged. Add a regression case for that sequence across relaunch.

### MJ-4 · No state holds the suggested values
*   **Problem:** the plan removes `weightText`/`repsText` but never says where suggestions live, what the new prefill trigger does, or how `logSet` gets its values. Computing suggestions only when the set changes breaks prefill for added exercises; computing them on every render refetches "last time" constantly.
*   **Proposed edit:** a `Suggestion` state (weight, weight source with date, reps, "from target low end" flag). `prefill()` becomes `suggestion(for:)`, recomputed on every reload and on every NOW change. Drafts override it field by field, so typed values still survive (G4). `logSet` and Retry use `draft ?? suggestion` for each field.

**Answer:** Accept the Suggestion state and the per-field draft override, including an intentional blank. At the initial tap, resolve and capture the values shown on screen and their exact set target. Retry reuses that captured payload from round-one Issue 34. Refresh suggestions on reload or NOW changes outside the view body.

### MJ-5 · E3's "timed" rule for skipped sets cannot be built as written
*   **Problem:** `SetView` has no snapshot, and the app has no code to decode the snapshot JSON (only the Rust core can, and adding an FFI call is out of scope and restarts the clock).
*   **Proposed edit:** take "timed" from the skipped set's **planned set** instead: `SetProgress.plan` for the session's version and day, matched by slot and set index (`PlannedSet.isTimed`). This reuses the existing program decode. If nothing matches, timed is false. Skip still writes the snapshot. Add a test: a skipped Plank set resolves to timed. E3 itself is unchanged.

**Answer:** Accept lookup against the original session's program version, slot and set index. If the plan cannot resolve the type, keep the skipped row visible and disable Correct with an explanation that the original target is unavailable. Test both a skipped Plank resolving as timed and an unavailable prescription.

### MJ-6 · Mismatch reports go into an export you cannot reach
*   **Problem:** the plan adds reports to the import diagnostics export, which only opens from import screens and needs a spreadsheet file.
*   **Proposed edit:** drop that item. Settings gets a "Share mismatch reports" link (shares the files in `Application Support/DiaryCheck/`) in the mismatch row, and in the Data section whenever report files exist.

**Answer:** Accept

### MJ-7 · The freshness and draft unit tests have nothing to call
*   **Problem:** the freshness check sits inside `logSet` and drafts sit in the screen's private state, so unit tests cannot reach them (round-1 B3, still partly open).
*   **Proposed edit:** add `SetProgress.shouldWrite(...)` (false only for a prescribed set already covered), used by `logSet`. Add a small `DraftBook` type in `Domain/` that holds the drafts and their rules (edit, clear, commit, restore, value-or-suggestion); the screen uses it. The unit tests call these.

**Answer:** Accept. Run shouldWrite against fresh state within the same serialized write as append. Cover an intentional blank, preserving a draft across unrelated writes, and restoring one set while retaining the draft for another.

### MJ-8 · The phase table uses stale item numbers
*   **Problem:** P2 lists app files as its tests, names test "parts" that do not exist, P3's gate needs P4 code, and the Settings item is split across phases without saying so.
*   **Proposed edit:** renumber after MJ-6 and MJ-7, list each phase's tests by file and part name, move the force-quit UI test to P4, and show the Settings item's P4 part (Rebuild, no-mismatch text) and P5 part (check rows, share link, mismatch texts).

**Answer:** Accept. Reference concrete test suites or methods and add any required target membership in the phase that first builds the file.

### MJ-9 · "Started today" has no owner
*   **Problem:** `HomeFocus.compute` is told to filter by today but receives no date, so one test depends on the clock.
*   **Proposed edit:** `compute` takes `startOfDay: Date` and does the filter; the test passes a fixed date.

**Answer:** Accept with an explicit day window. Pass the calendar day start and next day start using the same calendar as WeekStats. Include sessions that started at or after the first boundary and before the second. Test fixed boundary dates and a session that finishes after midnight.

### MJ-10 · Several UI test steps still cannot be performed
*   **Problem:** the Undo-then-relaunch, Skip, D4 and force-quit steps cannot be done as written or assert nothing exact; the voided History row cannot be seen by XCUITest.
*   **Proposed edit:** concrete routes through All sets picks, exact strings and ids for every assertion, Skip checked before finishing, voided History rows get the accessibility value "voided", a `setsTodayRing` id for the Home-after-session check, and one named file per test.

**Answer:** Accept

### MJ-11 · The checksum file list is wrong
*   **Problem:** the list of files that write diary events misses `ProgramDetailView.swift`, `ReviewView.swift` and `DebugFixtureLoader.swift`, and includes `SessionListView.swift`, which never writes.
*   **Proposed edit:** correct the list, and build it at each upload with `grep -rl 'store.append(' ios/WorkoutApp/WorkoutApp` so a new writer cannot be missed (this also covers Risk 7).

**Answer:** Accept the corrected list and use the append search as a starting point. At each upload, record a Swift source checksum inventory so newly added or changed files can be reviewed for event construction, helper calls and writes that the literal search misses. Apply the restart rule to the protected paths and confirmed writer/builder files, and record their checksums with that TestFlight build in CHANGELOG. Keep the no-git workflow.

### MJ-12 · The Save rule points at the wrong items
*   **Problem:** "items 17 and 28" now means Settings and the project file.
*   **Proposed edit:** name them instead of numbering them: "the History item and the D7 UI test".

**Answer:** Accept

### MJ-13 · The gate step checks the previous launch
*   **Problem:** the check runs once per launch, so opening Settings after a session shows a stale result.
*   **Proposed edit:** "Check again" becomes an always-visible "Check diary now" in Settings › Data. Gate step: after each session, open Settings, tap Check diary now, confirm it reports a match. The launch check stays automatic (E2).

**Answer:** Accept. After each session, wait for Check diary now to finish and confirm the result is for the current store revision. If the check fails or a write makes its snapshot stale, the gate check stays pending until a fresh result is available.

### MJ-14 · "The session's newest SetLogged" is unclear
*   **Problem:** the plan does not say where that value comes from; ordering by time differs from ordering by `seq`; the spec says one query where the plan has two.
*   **Proposed edit:** `newestSetLoggedSeq(sessionId:)`: the highest `seq` among the session's set records, voided ones included. Spec says "two store queries".

**Answer:** Accept. Use the highest SetLogged sequence including voided records. Derive both the latest void for the correction hold and the latest Undo-marked void for message visibility from sessionVoids, keeping the two store queries.

---

## Nits

Answer once for the whole batch, or list the ids you want handled differently. Each edit is in the table in `goldfish_review_report_round2.md`.

| Id | Short description |
| --- | --- |
| N1 | Header says item headings are relative to `ios/WorkoutApp/` |
| N2 | Name `EventStore.sessionVoids` instead of "the UndoHold query" |
| N3 | Unit tests on Swift Testing, UI tests stay on XCTest; `@MainActor` suites where needed |
| N4 | One spelling for the undo reason (`VoidReason.undo.rawValue`) |
| N5 | Separate logged-field lists for `SetLogged` and `SetVoided` |
| N6 | Define the Next line |
| N7 | Nil cycle/day segments left out; `dayLabel ?? "Workout"` |
| N8 | Clean up the "remove" sentence in item 11 |
| N9 | Retry: session id in every case, Retry row outside the NOW card, hidden when nothing to retry, finish Retry dismisses |
| N10 | Lock bullet covers the blocked-duplicate branch |
| N11 | `SessionListView` gets `locked`; All sets button gets an id |
| N12 | "Today's completed workout" is a heading line |
| N13 | Define the day number and cite the pick menu |
| N14 | Diagram puts `DiaryCheck` under Storage |
| N15 | `DiaryCheck` type, isolation and error path ("Check failed" row) |
| N16 | Report writer takes a directory (tests use a temp folder) |
| N17 | Signpost ends when Last logged changes from its pre-tap value |
| N18 | Skip the launch check under XCTest too |
| N19 | Epic 1 insert point after line 1217 (the accepted 1207 was wrong) |
| N20 | Epic 1 rotation wording is at `:424` |
| N21 | Free-session count excludes warm-ups |
| N22 | Seconds targets show "Suggested", not "low end of target" |
| N23 | Weight rule is "`Weight(text:unit:)` returns nil" |
| N24 | State that Home still recomputes under Recent sessions detail screens (performance only) |
| N25 | Item 22 store test wording |
| N26 | One term: "each version" |
| N27 | Single-value string "Target 10 reps" in §6; non-text tests move to `SessionLogicTests.swift` |
| N28 | Link the round-1 reference |
| N29 | Drop a leftover sentence; item 27 covers CUJ 1–7 |
| N30 | Add an E2 row to the decisions table |
| N31 | §6 gains Home, History, Program and Settings wording |
| N32 | One name: "Release fixture check" |

**Answer (all Nits):** Accept as summarized, with these changes. N17: End the successful signpost when the new saved event ID is published with Last logged, even if the displayed text is identical. Keep the separate on-device 100 ms check for the rendered confirmation. N18: Suppress the automatic check in general XCTest runs and let tests that verify launch wiring explicitly enable it. N23: Keep the existing requirement to reject non-finite weight values. N24: Document the exception for a read-only Recent sessions detail. If the detail can write to the diary, apply the same Home visibility rule while it is open.
