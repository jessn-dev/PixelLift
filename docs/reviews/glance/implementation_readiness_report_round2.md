# Goldfish Review Report: Stage 9, Implementation Readiness Test (round 2, re-audit)

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/glance_log_put_down.md` (lines 633-906, "## Detailed Implementation Plan" to the end of the file). Lines 1-632 were read for context only.

## Overall verdict: NOT READY

There are no Blockers. Fourteen Majors remain, and three of them are round-1 findings that were only partly fixed (B3, M17, and the M6 gaps). Most round-1 findings are fixed.

The remaining Majors fall into four groups:

- **The Undo flow.** The rewrite introduced new gaps here:
  - the void id is missing from the hold signatures;
  - the "picked" set is never cleared, and it beats the hold;
  - the "Last logged hidden after Undo" rule exists only in memory, so Undo can reach an older set.
- **Mechanisms that cannot be built as written:**
  - the skipped-set "timed" decode;
  - mismatch reports going out through the import diagnostics screen;
  - the suggestion state, which replaces `weightText`/`repsText`.
- **Test gates:**
  - the phase table uses stale item numbers;
  - two unit tests have no testable seam;
  - several UI test steps cannot be performed;
  - one HomeFocus test cannot work.
- **Verification and cross-references:**
  - the checksum file list is wrong;
  - one spec cross-reference points at the wrong items;
  - the gate step checks the previous launch, not the session.

All three reviewers say NOT READY (the style reviewer gives no verdict, but reports 10 Majors).

## Reviewer Status

| Reviewer | Status | Raw findings |
| --- | --- | --- |
| `egm-implementation-readiness` | completed | 0 Blocker, 8 Major, 10 Nit |
| `egm-codebase-details` | completed | 0 Blocker, 10 Major, 12 Nit |
| `egm-style` | completed | 0 Blocker, 10 Major, 27 Nit |

After deduplication: **0 Blockers, 14 Majors, 32 Nits.**

**How ids work:** `implementation-readiness-2-n`, `codebase-details-2-n` and `style-2-n` number each reviewer's raw findings in the order they reported them. A merged finding lists every source id. When reviewers gave the same issue different severities, the merged finding takes the highest. App source paths are relative to `ios/WorkoutApp/WorkoutApp/`. Test and project paths are relative to `ios/WorkoutApp/`. A line number with no file name refers to the target document.

**What the reviewers confirmed in the code:**
- Every cited line anchor matches the code. That includes TargetEvent `:87-89`, EventStore `:74-78`/`:86-90`/`:179`, and every GuidedSetView, SetSequence, WeekStats, XPPreview, HomeView, RootView, ProgramDetailView, HistoryView and SettingsView anchor. It also includes the Epic 1 anchors `:428`, `:1155`, `:1200`, `:1207`, `:1543-1826` and `:1864-1867`. The one exception is `:425` (see N20).
- `var reason: String? = nil` keeps the memberwise initializer, so the existing calls compile.
- The app, test and UI-test folders are synchronized (`project.xcproj:20-22`). New files need no registration, as line 637 says.
- There are 32 unit tests today. The debug program's day 1 has 20 planned sets (`CoreBridgeTests.swift:31`), so "3 of 20 sets logged" is right.
- `lastEventId()` has no callers.
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` applies to the app target only. The test targets are nonisolated by default.

---

## Round-1 Blockers and Majors

| Round-1 id | Topic | Status | Evidence |
| --- | --- | --- | --- |
| B1 | DiaryCheck compile / main thread | fixed (E2 applied) | Item 18 takes a snapshot on the main actor and runs the fold in `Task.detached`. Remaining isolation Nit: N15. |
| B2 | Rebuild only in DEBUG | fixed | Item 17 moves Rebuild into "Data". `DiaryCheckStatus` has its own file (item 19). The check runs from `RootView` `.task` (item 20). |
| B3 | Item 26 points at missing tests | **not fixed (partly)** | `TargetTextTests` and the XP store test were added. The freshness and draft-survival unit tests have nothing to call. See MJ-7. |
| M1 | No phases | fixed | P1-P6 table added. New defect: stale test numbers. See MJ-8. |
| M2 | Path base and commands | fixed | Full `xcodebuild` commands, an `.app` existence check and a `find` check. Small heading-path Nit: N1. |
| M3 | TargetEvent initializer | fixed | Memberwise initializer kept; `nonisolated enum VoidReason: String, Sendable`. |
| M4 | `append` signature | fixed | `append` is unchanged; `lastEventId()` is removed. |
| M5 | Undo-hold rule gaps | settled (E1), applied | Kind check, slotRef plus setIndex, newest void by `seq`, `scanLimit`. New defect: the void id is missing. See MJ-1. |
| M6 | Hold and pick interaction | settled (E1), **partly applied** | Precedence and `holdDismissedFor` are stated. Clearing `picked`, and Undo while a set is picked, are open. See MJ-2. |
| M7 | `nowItem?.id` / prefill trigger | fixed | `NowItem.draftKey`; `.onChange(of: nowItem?.draftKey, initial: true)`. |
| M8 | `SetDraft` model incomplete | fixed | `FieldDraft` with nil and `""` meanings; warm-up and extra logs keep the draft. New defect: no suggestion state. See MJ-4. |
| M9 | Lock never re-enables | fixed | `locked` Bool plus a 700 ms `Task.sleep`. |
| M10 | Retry replays the wrong action | fixed | `enum PendingRetry` with payloads. Small gaps: N9. |
| M11 | `SetProgress.plan` vs WeekStats | fixed | `plan(versionId:dayIndex:cache:in:)`. |
| M12 | `HomeFocus` signature | fixed | Typed cases and order. New defect: the "today" filter has no owner. See MJ-9. |
| M13 | Next card text and ids | fixed (E5 applied) | Existing ids kept; "Next in your program". |
| M14 | Correct's Save rule | settled (E3), applied | One rule in §7. New defects: the decode path (MJ-5) and a stale spec cross-reference (MJ-12). |
| M15 | Skip event fields | fixed | Same `SetLogged` as the prescribed branch, `status: .skipped`. |
| M16 | Project-file key | fixed | Literal `EXCLUDED_SOURCE_FILE_NAMES[config=Release]`, with a fallback and an artifact check. |
| M17 | UI test steps cannot be built | **not fixed (partly)** | `setChip` wait, "3 of 20", `doubleTap()` and lb setup are fixed. The Skip, Undo-relaunch and D4 steps, and the focusCard assertion, still cannot be built. See MJ-10. |
| M18 | Launch arguments | fixed | Skip on `-reset-store`; relaunch with empty arguments. Remaining Nit about the unit-test host: N18. |
| M19 | Logging owner | fixed | `EventStore.append` logs after `save()`; `SessionScreen` logs the guard lines. |
| M20 | Last logged format | fixed | Format, unit conversion and skip rules are stated. New defect: the hide-after-Undo state. See MJ-3. |
| M21 | Ids in a test item / coverage | fixed | Ids moved into items 11-13 and 16. |

**Settled, not re-opened:**
- E1-E6 and T1-T4.
- Issue 21 (extra-set renumbering) and Issue 44 (`project.xcproj`).
- Issues 45-47, which include IR-N3.
- IR-N2, which E2 removed.

---

## 🔴 Blocker

None.

---

## 🟡 Major

### MJ-1. `UndoHold.find` must return a void id that none of its inputs carry
- **Ids:** implementation-readiness-2-3, codebase-details-2-1, style-2-3
- **Reviewers:** egm-implementation-readiness, egm-codebase-details, egm-style
- **Lines:** 675 (item 3), 699-700 (item 6), 735 (item 11), 753 (item 12)
- **Problem:**
  - `sessionVoids` returns `[(seq: Int, reason: String?, target: UUID)]`, and `find` takes the same tuple.
  - `find` returns `(planned: PlannedSet, voidId: UUID)?`, and `holdDismissedFor` stores "the void's record id". No input carries the void's `EventRecord.id`.
  - Reload also needs the voided `SetView` to rebuild the restored values, but `find` does not return the target id.
- **Rationale:** The signatures do not fit together. The implementer must choose which signatures to change, or match the dismissal on `seq` instead.
- **Suggested fix:**
  - Make the tuple `(seq: Int, id: UUID, reason: String?, target: UUID)` in items 3 and 6, where `id` is the `EventRecord.id`.
  - Return `(planned: PlannedSet, voidId: UUID, targetId: UUID)?`.
  - Use the same names in items 11 and 12.

### MJ-2. The `picked` override is never cleared, and an Undo loses to it
- **Ids:** implementation-readiness-2-2, codebase-details-2-2, style-2-19
- **Reviewers:** egm-implementation-readiness, egm-codebase-details, egm-style
- **Lines:** 692 (item 5), 733, 741 (item 11), 753 (item 12)
- **Problem:**
  - **`picked` is never cleared.** Today `reload()` drops a picked planned set once it is logged (`GuidedSetView.swift:224`: `if case .planned(let p) = adHoc, SetSequence.isLogged(p, in: logged) { adHoc = nil }`). Item 11 replaces this use of `adHoc` with `picked`, and `SetSequence.now` returns `picked` first with no coverage check. Nothing clears `picked`. After the lifter logs a picked set, NOW stays on a covered set, and every Log set tap hits "duplicate set blocked".
  - **Undo loses to `picked`.** In CUJ 3's out-of-order case, the lifter picks pulldown set 3 to type its draft and then undoes set 2. `picked` beats the hold, so set 2 never reopens. This contradicts §3, CUJ 3 and the D4 test in item 27.
  - **The current hold is not kept anywhere.** `onSelect` must set `holdDismissedFor` to the current hold's void id, but no state holds the current hold.
  - **The ad-hoc exercise has no place in the order.** The precedence does not say where an `.adHoc` exercise (still held in `adHoc`) sits.
  - **`adHoc` is never introduced.** Line 733 uses it without saying it is existing state (`:37`, `:51-54`, `:121`).
- **Rationale:** As written, one path leaves Log set always blocked, and another breaks the Undo correction that E1 keeps.
- **Suggested fix:** In item 11, state the following:
  - "`reload()` sets `picked = nil` when `SetSequence.isLogged(picked, in: logged)`" (today's rule).
  - "Undo of a prescribed set sets `picked = nil` and `holdDismissedFor = nil` before it appends."
  - Add `@State var hold: (planned: PlannedSet, voidId: UUID, targetId: UUID)?`.
  - State the full order: ad-hoc exercise, then `picked`, then hold, then plan order.
  - Add a `now(...)` case to item 23 and a step to the D4 UI test.

### MJ-3. The rule "Last logged is hidden after Undo" lives only in memory, so Undo can reach an older set
- **Ids:** implementation-readiness-2-1, codebase-details-2-4, style-2-5
- **Reviewers:** egm-implementation-readiness, egm-codebase-details, egm-style
- **Lines:** 733, 741 (item 11); against spec §3, lines 268-272
- **Problem:**
  - `lastLogged` is re-read from storage on every reload and shows the newest non-voided set. The line is also "hidden after an Undo until the next successful log".
  - No state field holds "hidden", and no rule derives it from the diary.
  - `SessionScreen` starts with fresh `@State` on every push. After an Undo, the lifter may leave and Resume, or relaunch (CUJ 3's path). The line then shows the set before the voided one, with a live Undo button.
- **Rationale:** One more tap voids an older set. That breaks "Undo only ever reaches the set just saved" (spec line 272, D4).
- **Suggested fix:**
  - Derive the rule from the diary: hide the line when the session's newest `SetVoided` (by `seq`) has `reason == VoidReason.undo.rawValue` and is newer than the session's newest `SetLogged`. The hold query already fetches this data.
  - Say that the rule also covers Undo of warm-up and extra sets.
  - Add a test to item 22 or 27: Undo, leave the session, Resume, and the line stays hidden.

### MJ-4. Where suggestions live, and what replaces `prefill()`, are not defined. Ad-hoc logging regresses.
- **Ids:** implementation-readiness-2-6, codebase-details-2-3, style-2-21
- **Reviewers:** egm-implementation-readiness, egm-codebase-details, egm-style
- **Lines:** 731-736 (item 11); against spec §2, lines 256-264
- **Problem:**
  - Item 11 removes `weightText` and `repsText`. The fields bind to `drafts[key]?.field ?? suggestion`, but no state or type holds `suggestion`.
  - The body of the new `.onChange(of: nowItem?.draftKey, initial: true)` is not given.
  - The captions need the weight source and date ("From last time · Nov 16") and a "from target low end" flag. Today's `prefill()` (`GuidedSetView.swift:252-269`) exposes neither.
  - `logSet` (`:284-285`) reads the removed fields. The plan does not say how it now picks its values.
  - **Two ways to compute the suggestion, both broken:**
    - Computed only when `draftKey` changes: an added exercise keeps the key `adhoc:<name>` across sets. After a log, its draft is removed and the fields fall back to a stale suggestion, which is blank for set 1. So the next set is not prefilled from the set just logged. Today's code does prefill it.
    - Computed inside the Binding getter: it changes after every write, and it runs the `lastTime` fetch (`EventStore.swift:179`) on every render.
- **Rationale:** The core draft change cannot be built without the implementer inventing the suggestion model. The obvious reading regresses ad-hoc logging.
- **Suggested fix:**
  - Declare `struct Suggestion { weight: String; weightSource: .thisSession | .lastTime(Date) | none; reps: String; repsFromTargetLow: Bool }` in `@State`.
  - Rename `prefill()` to `suggestion(for: NowItem) -> Suggestion`.
  - Recompute it on every reload as well as on a NOW change. This is safe, because drafts override it field by field, so G4 still holds.
  - `logSet` and `PendingRetry.log` resolve `drafts[key]?.x ?? suggestion.x` before writing.

### MJ-5. The skipped-set "timed" rule in Correct has no way to read the snapshot
- **Ids:** implementation-readiness-2-4, codebase-details-2-5
- **Reviewers:** egm-implementation-readiness, egm-codebase-details
- **Lines:** 782 (item 16); spec §7, line 374
- **Problem:**
  - `CorrectSetView` receives a `SetView`. `SetView` has no `prescriptionSnapshot` (`Models.swift:94-158`). The snapshot exists only in the `SetLogged` payload (`Events.swift:79`).
  - The snapshot is serde JSON of a Rust `Slot` (`core/src/lib.rs:148-154`). `CoreBridge` has only `program(json:)` (`CoreBridge.swift:63`), and the FFI exports only the encoder `slot_snapshot_json` (`ffi/src/lib.rs:88`).
  - Adding an FFI function is out of scope (spec line 156), and it would restart the clock (E6). So "decoded through `CoreBridge`" cannot be built.
- **Rationale:** E3 is settled, and this does not re-open it. Only the mechanism is missing.
- **Suggested fix:** Spell out a Swift-only path. Either:
  - **(a)** Fetch the `EventRecord` where `id == original.eventId`, then decode it with `DiaryEvent.decode`. Take `prescriptionSnapshot` from `.setLogged`. Decode it with a private `Decodable` over `{"sets":[{"target":{"kind":…}}]}` (serde internally tagged, `core/src/model.rs:217-218`). Set `timed = sets[original.setGroupIndex ?? 0].target.kind == "seconds"`. A missing snapshot or a decode failure gives `false`.
  - **(b)** Look up the `PlannedSet` through `SetProgress.plan`, using the session's `versionId` and `dayIndex` plus the slot and set index.

  Name the file that holds the helper. Add a unit test: a skipped Plank set gives timed.

### MJ-6. Item 21 puts mismatch reports into an export the lifter cannot reach
- **Ids:** implementation-readiness-2-5, codebase-details-2-6
- **Reviewers:** egm-implementation-readiness, egm-codebase-details
- **Lines:** 812-815 (item 21); spec §8, lines 385 and 394; Risk 6
- **Problem:**
  - `DiagnosticsExportView` is the consent screen for exporting a spreadsheet import. It opens only from `ImportFailureView` (`HomeView.swift:421`) and `ReviewView.swift:59`. It needs the cached xlsx bytes, and it serializes the Rust `diagnosticsBundle(bytes:fileName:sheetNames:)` (`DiagnosticsExport.swift:51`).
  - Adding report files would mean one of two things:
    - changing the Rust bundle, which is out of scope and restarts the clock;
    - inventing a container format, with the consent text unchanged.
  - A lifter who sees the red mismatch row has no route to this screen.
- **Rationale:** The spec calls these reports "the lasting gate evidence". As planned, nothing can get them off the phone.
- **Suggested fix:**
  - Drop item 21.
  - In item 17, add a "Share mismatch reports" `ShareLink` to the mismatch row, and to the Data section whenever report files exist. Or attach the reports beside "Export my data" (`SettingsView.swift:47-54`).
  - Update spec line 394 to match.

### MJ-7. The freshness and draft-survival unit tests have nothing to call (round-1 B3 not fixed)
- **Ids:** implementation-readiness-2-7, codebase-details-2-8, style-2-9
- **Reviewers:** egm-implementation-readiness, egm-codebase-details, egm-style
- **Lines:** 846-847 (item 26); spec line 68 (G1 and G4 checks)
- **Problem:**
  - T2 places the freshness check inside `logSet`, and drafts live in `SessionScreen`'s private `@State` (spec line 259). A Swift Testing unit test cannot reach either.
  - Round 1 asked to "move the freshness check into a testable function, or say why it stays untested". The rewrite lists the tests but adds no function.
- **Rationale:** The automated checks for G1 and G4 cannot be written.
- **Suggested fix:**
  - Add `static func shouldWrite(_ p: PlannedSet, kind: SetKind, logged: [SetView]) -> Bool` to `SetProgress` (or `SetSequence`), and have `logSet` use it.
  - Add a small `nonisolated struct DraftBook` in `Domain/` that holds `[String: FieldDraft]`, with `value(for:field:suggestion:)`, `edit`, `clear`, `commit(key:kind:)` and `nowChanged`. `SessionScreen` uses it.
  - Add both to the file list and point item 26's two cases at them.
  - Otherwise, state that G4 is checked by the UI test and by hand only, and remove the unit-test claim from G1 and G4.

### MJ-8. The phase table still uses the old item numbers, and some gates cannot pass
- **Ids:** style-2-1, implementation-readiness-2-9, codebase-details-2-7, style-2-26
- **Reviewers:** egm-style, egm-implementation-readiness, egm-codebase-details
- **Lines:** 639-646, 785
- **Problem:**
  - **P2:** the tests column says "items 20, 21, 22, 23, 24". Items 20 and 21 are `WorkoutAppApp.swift` and `DiagnosticsExport.swift`, which are P5 code, not tests. P2 also changes `describe` (item 5) and the XP count (item 10), but it does not gate on item 26.
  - **Part names:** "item 22 (decode and query parts)" and "item 27 (session parts)" name parts that do not exist. Item 22's parts are "Pure rule", "Store" and "Decoding".
  - **P3:** item 27's force-quit test asserts `focusCard`, which is P4 code, so it cannot pass in P3.
  - **P5:** item 17 is split across P4 and P5, but the P5 row lists only 18-21.
  - **Item 17 in P4:** its confirmation text ("A mismatch report was saved...") needs `DiaryCheckStatus`, which arrives in P5.
- **Rationale:** An implementer cannot tell which tests gate each phase, and some of the listed gates cannot pass.
- **Suggested fix:**
  - P2 tests: items 22 (Pure rule, Decoding), 23, 24, and 26 (target text, reps caption, XP).
  - P3 tests: items 26 (draft, freshness) and 27 (double tap, D4, Undo then relaunch).
  - P4 tests: item 27 (force-quit, Skip, D7, Home after a session).
  - Add "17 (check rows)" to P5.
  - In P4, item 17 shows only the no-mismatch confirmation. Add the other two texts in P5.
  - Use the part labels exactly as they appear in each item.

### MJ-9. The "started today" filter has no single owner, so one HomeFocus test cannot work
- **Ids:** codebase-details-2-9, style-2-6
- **Reviewers:** egm-codebase-details, egm-style
- **Lines:** 707-708 (item 7), 832 (item 24)
- **Problem:**
  - The parameter `latestFinishedStartedToday` implies that the caller filters by date.
  - The Order bullet puts `startedAt >= startOfDay` inside `compute`, but `compute` has no `now` or `startOfDay` input.
  - Item 24's case "a session started yesterday and finished today is not today's" therefore depends on the system clock, or tests nothing.
- **Rationale:** The test cannot be written against the stated signature.
- **Suggested fix:** Choose one owner.
  - **Either** `compute(openSession:latestProgramSession:startOfDay:progress:hasActiveVersion:)` does the filter;
  - **or** `HomeView.reload` filters, and that test case moves out of `HomeFocusTests`.

### MJ-10. Several UI test steps still cannot be performed as written (round-1 M17 not fixed)
- **Ids:** implementation-readiness-2-8, style-2-7, style-2-8, style-2-33, codebase-details-2-17
- **Reviewers:** egm-implementation-readiness, egm-style, egm-codebase-details
- **Lines:** 850-861 (item 27)
- **Problem:**
  - **Undo then relaunch (857):** "do Lat pulldown sets before Bench set 1, Undo pulldown set 2". If all three pulldown sets are logged, Last logged shows set 3, and Undo reaches only the set just saved (spec line 272). The weight field also starts blank on a fresh store, so 100 must be typed. Reps 12 comes from the 12-15 low end.
  - **Skip (858):** "skip Bench set 3, finish; Home shows '· 1 skipped'; relaunch and Resume pass over it". After a finish there is no open session and nothing to Resume.
  - **D4 (856):** the step does not say how to reach Lat pulldown set 2 and then type "a set 3 draft". Under plan-order NOW, this needs All sets picks (which MJ-2 decides) or Bench sets 1-3 plus pulldown set 1 logged first. Also, XCUITest cannot see "one struck-through row".
  - **Force-quit (853):**
    - "Assert the `focusCard` text" gives no literal. On a fresh store it is "Full Body A · Cycle 1 · Day 1 · 3 of 20 sets logged".
    - The plan does not say which element carries `focusCard`.
    - "Set 1 of N" leaves N open.
  - **Home after a session (860):** "shows the updated numbers" names no id or value. It is the only automated check of the recompute pause (Risk 2).
  - **D7 (859):** "an unchanged count" does not name the label to read.
  - **Files:** the heading says "(Modify / Create)" but does not say which test goes in which file.
- **Rationale:** These are the acceptance tests for D4, D5 and D7. As written they fail or assert nothing.
- **Suggested fix:**
  - **Undo then relaunch:** log Lat pulldown sets 1 and 2 through All sets picks, typing 100 (Bench set 1 still pending). Tap Undo on set 2, terminate, and relaunch with no arguments. Resume, then assert 100 / 12 and `restoredBanner`.
  - **Skip:** skip, relaunch, Resume, and assert NOW is not Bench set 3. Then finish, and assert the completed card ends "· 1 skipped".
  - **D4:** name the route. Give voided History rows an accessibility value (for example "voided") in item 16, and assert that value.
  - Give literal strings and ids for every assertion, and name the file for each test.

### MJ-11. The checksum file list used by the E6 manifest does not match the code
- **Ids:** codebase-details-2-10
- **Reviewers:** egm-codebase-details
- **Lines:** 879-882 (item 30), 902 (Gate); the list itself is at spec line 403
- **Problem:** The list of Swift files that append diary events is wrong.
  - It leaves out `ProgramDetailView.swift:43` (`versionSwitchCancelled`), `ReviewView.swift:347` and `Features/Settings/DebugFixtureLoader.swift:20`.
  - It includes `SessionListView.swift`, which never calls `append`. Skip is appended by `SessionScreen` through `onSkip`.
  - Item 15 edits `ProgramDetailView.swift`, so the first manifest would miss a file that this pass changes and that appends events.
  - (Synthesizer check: the call sites were confirmed with a search for `store.append(`.)
- **Rationale:** The E6 rule itself is settled and not re-opened. This finding is about the list it applies to: the manifest cannot prove the clock rule if the list is wrong.
- **Suggested fix:** Correct the list in §9 and use the corrected list in item 30.

### MJ-12. Spec line 373 sends the Save rule to the wrong items
- **Ids:** style-2-2
- **Reviewers:** egm-style
- **Lines:** spec line 373, which governs items 16 and 27
- **Problem:** "Save rule (the same in CUJ 6, here and in items 17 and 28)". After renumbering, item 17 is `SettingsView` and item 28 is the project file. Correct is item 16, and the D7 UI test is item 27.
- **Rationale:** This one sentence says where the Save rule applies, and it points at the wrong files. The text was left over from before the rewrite.
- **Suggested fix:** Change it to "items 16 and 27".

### MJ-13. The gate step checks the last launch, not the session
- **Ids:** style-2-10
- **Reviewers:** egm-style
- **Lines:** 902
- **Problem:** "After each session, open Settings and confirm there is no 'Diary and screens disagree' row." The check runs once per launch (spec line 389), and "Check again" appears only after a mismatch. Opening Settings after a session shows the result from the last launch, so a mismatch caused during the session is not seen.
- **Rationale:** The gate's daily check would miss exactly what it is meant to catch.
- **Suggested fix:** "After each session, force-quit and reopen the app, then open Settings and confirm there is no 'Diary and screens disagree' row." Or add an always-visible "Check diary" action and say to use it.

### MJ-14. The hold's "newest SetLogged" input is unclear, and the number of store queries disagrees
- **Ids:** style-2-4, implementation-readiness-2-13
- **Reviewers:** egm-style, egm-implementation-readiness
- **Lines:** 676 (item 3); spec lines 282 and 516
- **Problem:**
  - `seq(of eventId:)` is "used to find the seq of the session's newest SetLogged". The plan does not say where that event id comes from.
  - The `SetView` with the newest `loggedAt` is not always the one with the highest `seq`, for example after a correction. The spec orders by `seq`.
  - Spec line 282 says the hold is "fed by one store query". Item 3 adds two, and Alternative P (line 516) says "two store queries".
- **Rationale:** The hold decision depends on this value. If the wrong value is used, a hold can appear or disappear wrongly.
- **Suggested fix:**
  - Replace `seq(of:)` with `newestSetLoggedSeq(sessionId:)`, the maximum `seq` over the `eventId`s of the session's `SetView` rows, voided rows included. Or state that rule for `seq(of:)` in words.
  - Make spec line 282 say "two store queries".

---

## 🟢 Nit

### N1. The item headings do not use the stated path base
- **Ids:** style-2-11
- **Lines:** 652-863
- **Problem:** Line 9 makes app paths relative to `ios/WorkoutApp/WorkoutApp/`. The headings use `WorkoutApp/Support/Log.swift`, which is relative to `ios/WorkoutApp/`.
- **Fix:** Say in line 9 that the headings are relative to `ios/WorkoutApp/`, or remove the `WorkoutApp/` prefix.

### N2. "The `UndoHold` query" does not exist
- **Ids:** style-2-12
- **Lines:** 648
- **Problem:** `UndoHold` is a pure `nonisolated` enum. The query is `EventStore.sessionVoids`.
- **Fix:** Write "`SetProgress`, `HomeFocus` and `EventStore.sessionVoids`".

### N3. The test framework and isolation rule are too broad in one place and too narrow in another
- **Ids:** style-2-13, implementation-readiness-2-15, codebase-details-2-22 (isolation part)
- **Lines:** 648, 827, 832
- **Problem:**
  - "New tests use Swift Testing" also covers the UI tests in item 27, which run on XCTest.
  - The test targets have no default actor isolation (`project.xcproj:99-115`), so any test that creates `@Model` objects must be `@MainActor`, even with no store.
- **Fix:** "New unit tests use Swift Testing; UI tests stay on XCTest. Mark the whole suite `@MainActor` when it creates `@Model` objects or calls main-actor types, as `ProjectorTests` does."

### N4. The undo reason has two spellings
- **Ids:** style-2-14
- **Lines:** 699-700, 741
- **Problem:** Item 6 compares with the literal `"undo"`, while item 11 writes `VoidReason.undo.rawValue`.
- **Fix:** Use `VoidReason.undo.rawValue` in both places.

### N5. The list of logged fields is muddled
- **Ids:** style-2-15
- **Lines:** 673
- **Problem:** "For a void" appears twice in one parenthesis, and "status" is listed for voids too.
- **Fix:** Use two lists:
  - SetLogged: record id, slot, set index, kind, status.
  - SetVoided: record id, target id, reason, plus slot, set index and kind from the target `SetView`.

### N6. `next` is never defined
- **Ids:** style-2-16
- **Lines:** 692
- **Fix:** "The Next line (today `nowAndNext.next`) is computed from the plan with NOW removed."

### N7. Optional values feed text that needs non-optional values
- **Ids:** style-2-17, implementation-readiness-2-12, codebase-details-2-22 (optional part)
- **Lines:** 706-708, 762, 769
- **Problem:**
  - `cycle: Int?` and `dayNumber: Int?` are interpolated directly, which prints "Optional(3)" and adds warnings that the Verification plan forbids.
  - `SessionView.dayLabel` is `String?`, but `DayLabel.title(_:)` takes a `String`.
- **Fix:** State a fallback for each:
  - `dayLabel ?? "Workout"`;
  - leave out the "Cycle N" or "Day N" segment when its value is nil.

### N8. "`savedFlash`, the 1-second flash" reads as two things
- **Ids:** style-2-18
- **Lines:** 731
- **Fix:** "Remove `weightText`, `repsText`, `savedFlash` (the 1-second flash) and the 'Last time' line."

### N9. Gaps in Retry
- **Ids:** style-2-20, implementation-readiness-2-14, codebase-details-2-21
- **Lines:** 674, 734, 740
- **Problem:**
  - The `PendingRetry` cases have no session id, although spec line 249 says the payload holds one.
  - The save error and Retry sit in the NOW card. With every planned set covered there is no NOW card, so a failed `.finish` or `.activity` shows no Retry.
  - `reload()`'s catch also sets `saveError` (`:227`), which can leave Retry visible with nothing to replay.
  - A "save failed" log line for a batch with no set event (activity, finish) has no set position.
- **Fix:**
  - Add the session id to the cases, or remove it from line 249.
  - Show the error and Retry row outside the NOW card.
  - Hide Retry when `pendingRetry == nil`.
  - Log the payload's `sessionId` for batches with no set event.
  - Say that a successful Retry of `.finish` dismisses the screen.

### N10. The Lock bullet leaves out the duplicate-blocked branch
- **Ids:** style-2-22
- **Lines:** 739
- **Fix:** "On success or a blocked duplicate, unlock after 700 ms; on failure, unlock at once."

### N11. `SessionListView` has no way to receive `locked`
- **Ids:** style-2-23, implementation-readiness-2-17 (lock part), codebase-details-2-18
- **Lines:** 751
- **Problem:** `SessionListView.swift:5-8` has no `locked` input. The All sets button also has no accessibility id for the Skip UI test.
- **Fix:** Add `let locked: Bool` and an `allSetsButton` id.

### N12. The completed card is two strings in one place and one string in another
- **Ids:** style-2-24
- **Lines:** 762, against spec lines 146 and 328
- **Fix:** Say whether "Today's completed workout" is a heading line or a prefix.

### N13. `day` and "the pick menu" are not defined
- **Ids:** style-2-25
- **Lines:** 763
- **Fix:** Write `rotation.dayIndex + 1` (or the real property name), and cite the pick menu's line.

### N14. DiaryCheck sits in two different layers
- **Ids:** style-2-27
- **Lines:** 792, against diagram line 198
- **Problem:** The diagram puts DiaryCheck in Domain, but its file is `Storage/DiaryCheck.swift`.
- **Fix:** Move one of them so that they agree.

### N15. DiaryCheck has no declared type, isolation or error path
- **Ids:** implementation-readiness-2-10, codebase-details-2-11, style-2-28
- **Lines:** 795-799, 804
- **Problem:**
  - The enclosing type is never declared.
  - Under MainActor default isolation, a plain nested `Outcome` is main-actor, so returning it from `Task.detached` may not compile.
  - `snapshot` throws, but `run` neither throws nor returns an error.
  - The fold's behaviour on a payload it cannot decode is not stated.
- **Fix:**
  - Declare `nonisolated enum DiaryCheck` (the `XPPreview` pattern, `XPPreview.swift:14`, `:64`), with `snapshot` marked `@MainActor`, and `nonisolated enum Outcome: Equatable, Sendable`.
  - Make `run` `throws`. `DiaryCheckStatus` logs the error's domain and code, and either shows no row or a grey "Check failed" row (pick one).
  - The fold skips payloads it cannot decode and counts them in the log line.

### N16. `writeReport` writes into the test host's real Application Support
- **Ids:** implementation-readiness-2-16, codebase-details-2-12
- **Lines:** 798, 837
- **Fix:** Add `directory: URL` with a default, following `ImportDraftStore(directory:)` (`ImportDraftStore.swift:76`). Use a temporary folder in item 25.

### N17. The signpost end condition needs a record id the screen never gets
- **Ids:** implementation-readiness-2-11, codebase-details-2-13
- **Lines:** 737; spec line 387
- **Problem:** `append` returns nothing, so `SessionScreen` cannot match "a Last logged value whose record id matches the save".
- **Fix:** Capture `lastLogged?.eventId` before the write. End the interval at the first reload where it differs. Add `@State var signpostState: OSSignpostIntervalState?`.

### N18. The launch check still runs in the unit-test host (round-1 M18, partly)
- **Ids:** codebase-details-2-14
- **Lines:** 809
- **Problem:** The unit-test host launches the app with no arguments (`project.xcproj:114`). So does the second launch in `ImportReviewUITests.swift:78`.
- **Fix:** Also skip the check when `XCTestConfigurationFilePath` is set, or state that it runs there.

### N19. The Epic 1 insert point still swallows the milestone text (round-1 N9: the accepted anchor is wrong)
- **Ids:** codebase-details-2-15
- **Lines:** 871
- **Problem:** Epic 1 line 1208 is blank. An H3 inserted after 1207 still puts lines 1209-1217 ("The work follows the milestones…") under the new heading. Round 1 suggested 1207, and the author accepted that. The synthesizer confirmed in the file that the anchor itself is wrong.
- **Fix:** Insert after line 1217, before `### Target Files to Create/Modify` (line 1219).

### N20. One Epic 1 line reference is off by one
- **Ids:** codebase-details-2-16
- **Lines:** 874
- **Fix:** The rotation week-counter wording is at Epic 1 `:424`, not `:425`.

### N21. The free-session count `n` is not defined
- **Ids:** codebase-details-2-19
- **Lines:** 742
- **Problem:** Today's header counts warm-ups (`GuidedSetView.swift:48`).
- **Fix:** Define `n`, and say whether warm-ups count.

### N22. The reps-caption flag does not say whether a seconds target counts
- **Ids:** implementation-readiness-2-17 (caption part), codebase-details-2-20
- **Lines:** 694
- **Problem:** `prefill` uses `q.lo` for `.seconds` too (`GuidedSetView.swift:263`).
- **Fix:** Say whether `repsSuggestionIsTargetLow` covers seconds targets.

### N23. The "non-finite weight" rule duplicates the parser
- **Ids:** codebase-details-2-22 (weight part)
- **Lines:** 782
- **Problem:** `Weight(text:unit:)` uses `Decimal` and already rejects bad input (`Units.swift:26-28`).
- **Fix:** State the rule as "`Weight(text:unit:)` returns nil".

### N24. The recompute pause misses some pushed screens
- **Ids:** implementation-readiness-2-18
- **Lines:** 764
- **Problem:** The Recent sessions links (`HomeView.swift:241`, `:247`) push views that are not in `path`. Home still recomputes under them.
- **Fix:** State that this is accepted (it affects performance only), or switch those links to `HomeRoute` values.

### N25. Item 22's store test describes the wrong API
- **Ids:** style-2-29
- **Lines:** 821
- **Problem:** `sessionVoids` already returns a decoded `reason`.
- **Fix:** Write "assert that `sessionVoids` returns `reason == "undo"`". If the raw payload is the point, write "fetch the `EventRecord` and decode its payload".

### N26. One thing, two terms
- **Ids:** style-2-30
- **Lines:** 685, 827
- **Problem:** Line 827 says "each version" and line 685 says "each program".
- **Fix:** Use one term.

### N27. `TargetTextTests` contents and naming
- **Ids:** style-2-31
- **Lines:** 843-848
- **Problem:**
  - "Single value" has no expected string in §6.
  - The file also holds the XP, draft and freshness tests.
  - G7 says "session tests" check the reps caption, but item 26 puts that check in `TargetTextTests`.
- **Fix:**
  - Add the single-value string to §6.
  - Move the non-text cases to a file named for them.
  - Make G7 and item 26 agree.

### N28. An unlinked reference to round 1 (round-1 N16, line-715 part, not fixed)
- **Ids:** style-2-32
- **Lines:** 848
- **Fix:** Write "round-1 B3, `implementation_readiness_report.md`".

### N29. A leftover sentence and an overstated "Why" line
- **Ids:** style-2-34
- **Lines:** 853, 861
- **Problem:**
  - "The UI-test bullet formerly in Risks lives here." describes the rewrite, not the plan.
  - "Why: CUJ 1-8, G1" claims too much: no step covers CUJ 8.
- **Fix:** Drop the sentence. List only the CUJs that item 27 actually exercises.

### N30. The decision table has no E2 row
- **Ids:** style-2-35
- **Lines:** 800-810, 871; spec lines 170-188
- **Problem:** Items 18-20 cite E2, and item 29 lists E1-E6, but E2 appears only inside the T4 row.
- **Fix:** Add an E2 row.

### N31. §6 is called "complete", but the plan adds strings outside it
- **Ids:** style-2-36
- **Lines:** spec line 343; items 13-17
- **Problem:** The plan adds wording that §6 does not list. Examples are "Next in your program", "Resume free session", "next cycle", "Edit", "Check again", and the rebuild confirmations.
- **Fix:** Either call §6 "the complete session-screen wording", or add rows for Home, History, Program and Settings.

### N32. One check, two names
- **Ids:** style-2-37
- **Lines:** 646, 865, 890
- **Problem:** Lines 646 and 865 say "Release check"; line 890 says "Release fixture check".
- **Fix:** Use one name.
