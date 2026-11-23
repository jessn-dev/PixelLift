# Goldfish Review Report: Stage 9, Implementation Readiness Test (round 1)

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/glance_log_put_down.md` (lines 484-790, "## Detailed Implementation Plan" to the end of the file)

**Mode:** REVIEW. Lines 1-483 were read for context only.

**Overall verdict:** NOT READY. Two reviewers returned NOT READY (the style reviewer gives no verdict). Three problems stop the plan from being built or tested as written: the DiaryCheck concurrency design, the Settings repair path in Release builds, and item 26, which points at tests that do not exist.

## Reviewer Status

| Reviewer | Status | Raw findings |
| --- | --- | --- |
| `egm-implementation-readiness` | completed | 1 Blocker, 14 Major, 12 Nit |
| `egm-codebase-details` | completed | 3 Blocker, 14 Major, 13 Nit |
| `egm-style` | completed | 0 Blocker, 14 Major, 16 Nit |

After deduplication: **3 Blockers, 21 Majors, 16 Nits.**

**How ids work:** `implementation-readiness-1-n`, `codebase-details-1-n` and `style-1-n` number each reviewer's raw findings in the order they reported them. A merged finding lists every source id. When reviewers gave the same issue different severities, the merged finding takes the highest. iOS source paths are relative to `ios/WorkoutApp/WorkoutApp/` unless a finding says otherwise. Line numbers without a file name refer to the target document.

**What the reviewers confirmed:**
- Every iOS file path exists.
- Most line anchors match the code. These include `EventStore.lastEventId` (:86-90), `SetSequence` :95-99 and :102-105, and HomeView :43-52, :131-139, :141-172, :145, :154-155 and :295. They also include RootView :47-52, ProgramDetailView :39 and :92, HistoryView :18, SettingsView :61, and WorkoutAppUITests :23-28 and :37.
- `DistanceUnit` has the cases m, km, ft, yd and mi.
- The project uses Swift 6.0 with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and an iOS 17 minimum.
- There are 32 unit tests today.
- The Epic 1 anchors :996, :1155, :1200, :1209 and :1864-1867 exist.
- The synthesized `Codable` encoder leaves out a nil optional, and an older decoder ignores the extra key.

---

## 🔴 Blocker

### B1. DiaryCheck will not compile as specified, and it would not run off the main thread anyway
- **Ids:** implementation-readiness-1-1, codebase-details-1-3
- **Reviewers:** egm-implementation-readiness, egm-codebase-details
- **Lines:** 510-520 (item 3), 669-673 (item 19)
- **Problem:**
  - `nonisolated enum DiaryCheck` has a `static func run(container:) async` that fetches `EventRecord` and `SetView` rows and reads their properties.
  - The target defaults to MainActor isolation (`project.xcproj:79`). The `@Model` classes in `Storage/Models.swift` are not marked `nonisolated`, so they are inferred `@MainActor`. Under Swift 6, reading them from a nonisolated context is a compile error.
  - The codebase already works around this pattern. `XPPreview` is a `nonisolated enum`, but its `compute` is `@MainActor` (`XPPreview.swift:64`). `EventStore.swift:21-22` records the decision to use the main context.
  - Separately, `SWIFT_APPROACHABLE_CONCURRENCY = YES` (`project.xcproj:78`) means a plain `nonisolated async` function runs on its caller's actor. Called from `.task` on the root view, the full-diary decode would run on the main actor. Spec line 290 says the check must not block the first screen.
- **Rationale:** This step fails to build. Every fix requires a design choice the plan does not make, so the implementer would have to guess.
- **Suggested fix:** Choose one design, write it down, and confirm it with a compile. The options are:
  - (a) Fetch the `(type, schemaVersion, id, payload)` tuples and the non-voided `SetView` ids on the main actor. Pass these Sendable values to a detached task that runs the pure fold. `expectedActiveSetIds` already fits this.
  - (b) Run the check synchronously on `store.context`, on demand from Settings. This is the direction of Stage 5 #5 and Stage 8 zoom_out-8-6.
  - (c) Mark the model classes `nonisolated` and make `run` `@concurrent`. This adds `Storage/Models.swift` to the file list and restarts the D1 clock.
  - (d) Use a `@ModelActor`.
  - Also state which design the item 25 test exercises.

### B2. The Settings warning points at a button that only exists in DEBUG builds
- **Ids:** codebase-details-1-1, implementation-readiness-1-10, style-1-29
- **Reviewers:** egm-codebase-details, egm-implementation-readiness, egm-style
- **Lines:** 663-667 (item 18), 669-673 (item 19), 786 (Gate)
- **Problem:**
  - Item 18 places the mismatch row "above 'Rebuild projections' (:61)". The row tells the user to "Rebuild projections to repair the screens", and the plan says "After a rebuild, run the check again".
  - That button sits inside `#if DEBUG ... Section("Debug")` (`SettingsView.swift:59-65`). The check is meant for TestFlight (Release) builds, where the M5 gate runs. In those builds the warning points at nothing, and nothing can start the re-check. Spec line 288 repeats the mistake.
  - Several other things are left open:
    - which file holds `DiaryCheckStatus`;
    - how Settings reaches the container to re-run the check (it has only `store`);
    - which view ".task on the root" means;
    - what "missing" and "extra" are measured against.
  - Item 18 says "an `@Observable` holder", but item 19 names it `DiaryCheckStatus`.
- **Rationale:** The gate's only repair path does not exist in the build the gate uses.
- **Suggested fix:**
  - Either move "Rebuild projections" out of `#if DEBUG`, or change the warning text and the repair path.
  - Name the file for `DiaryCheckStatus` and use that name in both items.
  - Say how the re-check runs. For example, give `DiaryCheckStatus` a `recheck(container:)` method, or add a "Check diary" button.
  - Name the root view (`RootView`, or the `WindowGroup` content).
  - Write the warning as "N missing from screens, M extra on screens".

### B3. Item 26 points at tests that do not exist, so the D8 target strings ship untested
- **Ids:** codebase-details-1-2, implementation-readiness-1-14
- **Reviewers:** egm-codebase-details, egm-implementation-readiness
- **Lines:** 681-730 (items 21-26), 776
- **Problem:**
  - Item 26 says `UnitsTests.swift` holds "existing tests for `SetSequence` and XP" and asks to update the target-text expectations. In fact, `UnitsTests.swift:5-54` covers only unit conversion, activity minutes and `XPPreview.totalXP`. The `SetSequence` tests are in `CoreBridgeTests.swift:27-58`, and no test anywhere checks `describe` or `targetText`.
  - "A skipped set earns no XP" cannot be tested through `totalXP`, which takes counts. It needs a store-backed test of `XPPreview.compute`.
  - Three other behaviours have no unit test:
    - `append` returning ids in order, including the auto-appended `VersionActivated`;
    - the freshness check that blocks a duplicate save of the same set (Stage 7 Nit 19 notes the UI test cannot reach it);
    - G4, typed values surviving an activity write, which is manual only (line 783).
- **Rationale:** G7 and the D8 wording would have no automated check. Following item 26 literally would add nothing.
- **Suggested fix:**
  - Rewrite item 26, or add a new test file, with one `describe`/`targetText` case per `Target` case. The cases are: reps range, single value, totalReps, seconds, failure, distance in each unit, noTarget, unparsed, and drop set.
  - Point the `SetSequence` changes at `CoreBridgeTests.swift` or at item 21.
  - Make the XP case a `@MainActor` store test.
  - Add an `EventStoreTests` case for the returned ids.
  - Move the freshness check into a testable function, or say why it stays untested.

---

## 🟡 Major

### M1. No phases or checkpoints, and the stated build order breaks the build
- **Ids:** implementation-readiness-1-3, codebase-details-1-4, style-1-1
- **Lines:** 486; plan as a whole (488-772)
- **Problem:**
  - Line 486 says "the order of sections is the build order". Items 2 and 3 call `Log.session`, but item 4 is the one that adds it.
  - Item 6 renames `isLogged` to `isCovered`. That breaks `GuidedSetView.swift:224` and `SessionListView.swift:31` until items 12 and 13 land.
  - All tests come after all screens.
  - Item 20 belongs to none of the five groups line 486 names.
  - The standard requires phases that each leave the code buildable and testable.
- **Suggested fix:** Group the items into phases, each ending in a build plus named test files. For example:
  - P1: storage and support (items 4, 1, 2), with item 22's store part.
  - P2: domain types and their call-site updates (items 5-11), with tests 21, 23, 24 and 26.
  - P3: session screen and list (items 12-13), with tests 27-28 (session part).
  - P4: Home, Root, History, Program and Settings.
  - P5: DiaryCheck, with test 25.
  - P6: project file and docs.
  - Or keep `isLogged` as a forwarding alias until P3.

### M2. The path base and the verification commands do not agree
- **Ids:** style-1-2, implementation-readiness-1-22, codebase-details-1-30 (command part), implementation-readiness-1-27 (path part)
- **Lines:** 486, 757, 767, 775-777
- **Problem:**
  - Line 486 says iOS paths are relative to `ios/WorkoutApp/`. Items 29 and 30, and the `-project` path at line 775, are relative to the repo root, and the plan does not say so.
  - The test command at line 776 has no `-project` flag, so it fails from the repo root. Line 777 is a bare flag, not a command.
  - No command or path is given for listing the Release `.app` contents.
  - No step covers the `-run-diary-check` path.
  - (The path-base change from line 133 was also raised in Stage 6 Nit 8 and Stage 7 Nit 10.)
- **Suggested fix:**
  - State "Commands run from the repository root; items 29-30 use repo-root paths."
  - Give the full `xcodebuild test -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp ...` command for unit and UI tests.
  - Give the listing step, for example `-derivedDataPath build`, then `ls build/Build/Products/Release-iphonesimulator/WorkoutApp.app | grep xlsx`.

### M3. The `TargetEvent` initializer is ambiguous or will not compile
- **Ids:** implementation-readiness-1-2, codebase-details-1-5, style-1-15
- **Lines:** 494, 611
- **Problem:**
  - Adding `var reason: String?` already gives a memberwise `init(targetEventId:reason:)` with a nil default.
  - Line 494 also asks for a "convenience initializer" with the same labels. "Convenience" is a class term, and `TargetEvent` is a struct. Line 611 passes `.undo`, which means the parameter is `VoidReason?`.
  - Declared in an extension, the new initializer makes `TargetEvent(targetEventId: s.eventId)` ambiguous at `HistoryView.swift:55` and `:70` and at `ProjectorTests.swift:20`.
  - The plan does not say that `VoidReason` must be `nonisolated` and `Sendable`, like the other enums in `Events.swift`.
- **Suggested fix:** Give the exact code. Either put `init(targetEventId: UUID, reason: VoidReason? = nil) { self.targetEventId = targetEventId; self.reason = reason?.rawValue }` inside the struct, or keep the memberwise initializer and write `reason: VoidReason.undo.rawValue` at line 611. Declare `nonisolated enum VoidReason: String, Sendable { case undo }`.

### M4. Two different signatures for `append`, and the returned ids have no consumer
- **Ids:** style-1-3, implementation-readiness-1-16, codebase-details-1-18 (append part)
- **Lines:** 503 (against spec line 173)
- **Problem:**
  - Line 173 says the single-event `append` returns the first id. Line 503 says it returns `[UUID]`.
  - Logging has moved into `EventStore` (line 507), and Undo uses `SetView.eventId`, so no plan item reads the returned ids.
  - (Also raised in Stage 5 #3, Stage 6 Major 3, Stage 7 Nit 20 and Stage 8 #9.)
- **Suggested fix:** Pick one signature and use it in both places, or leave `append` unchanged.

### M5. The Undo-hold rule and its inputs have gaps that can write wrong data
- **Ids:** implementation-readiness-1-8, codebase-details-1-8, codebase-details-1-20, style-1-4
- **Lines:** 505, 552-553, 613, 691-695 (against spec line 225)
- **Problem:**
  - **No kind check.** `UndoHold.find` does not filter by set kind. A warm-up is stored with its planned set's `slotRef` and `setIndex` (`GuidedSetView.swift:294`). Because `reload()` recomputes the hold on every revision, an Undo of a warm-up becomes a hold on the planned set. That contradicts line 613.
  - **No mapping.** The plan never says how a target `SetView` maps to a `PlannedSet`.
  - **History voids are ignored.** `recentUndoVoids` keeps only `reason == "undo"`. Under line 553, a newer History void in the same session therefore gives a hold. Under spec line 225 ("the newest set event decides"), it gives none.
  - **The limit runs before the filter.** `fetchLimit` 20 applies before the reason and session filters, so `limit` caps voids of any reason, not Undo voids.
  - **The types do not match.** `recentUndoVoids` returns `[(record:, target:)]`, but `find` takes `[(createdAt:, target:)]`. The plan states no conversion, and it renames `createdAtUTC` to `createdAt`.
  - (Also raised in Stage 7 Major 1 and Nit 12, and Stage 8 zoom_out-8-1.)
- **Suggested fix:**
  - Consider only targets with `kind == .prescribed` and a non-nil `slotRef`. Map them by slotRef plus setIndex.
  - Pass every `SetVoided` record of the session, with its reason, and let the newest one decide.
  - Make `recentUndoVoids` return exactly the tuple `find` takes, and keep the name `createdAtUTC`. Rename `limit` to `scanLimit`, or say what it caps.
  - Use one wording of the rule in lines 225 and 553.
  - Add tests for "Undo of a warm-up gives no hold" and "a History void after an Undo void gives no hold".
  - Or adopt the Stage 8 cut, which removes UndoHold entirely.

### M6. How the hold interacts with the existing pick override, and with reload, is undefined
- **Ids:** implementation-readiness-1-4, codebase-details-1-9, style-1-6
- **Lines:** 544, 592-594, 599, 612 (against spec line 229)
- **Problem:**
  - Today, NOW is `adHoc ?? nowAndNext.now` (`GuidedSetView.swift:51-54`), and a pick in All sets sets `adHoc` (`:121`). The plan does not say whether `adHoc` still wins over `hold`.
  - The plan does not say whether `onSelect` clears `hold`, or what the Next line shows during a hold.
  - `hold` is both set and cleared as state (lines 599, 612) and recomputed in every `reload()` (line 593). Any write, such as an added activity, would bring back a hold the lifter dismissed by picking another set. Spec line 229 says a pick ends the hold until relaunch.
- **Suggested fix:**
  - Write one state model down.
  - Precedence: the `adHoc` pick, then `hold`, then plan order.
  - Add `holdDismissedFor: UUID?`, holding the void's record id. `onSelect` sets it, and `reload` ignores a hold whose void matches it.
  - Compute `next` from the plan with NOW removed.

### M7. `nowItem?.id` does not exist, and the existing prefill trigger is not replaced
- **Ids:** implementation-readiness-1-5, codebase-details-1-10, style-1-24
- **Lines:** 591, 594
- **Problem:**
  - `NowItem` (`GuidedSetView.swift:6-23`) is an `Equatable` enum with no `id`, so `.onChange(of: nowItem?.id)` will not compile.
  - The draft key rule (`PlannedSet.id` or `"adhoc:<name>"`) needs the same identity.
  - The plan does not say to replace the existing `.onChange(of: nowItem) { prefill() }` at `:118`. If both stay, prefill still overwrites drafts.
- **Suggested fix:**
  - Add `var draftKey: String` to `NowItem`: `p.id` for `.planned`, `"adhoc:\(name)"` for `.adHoc`.
  - Replace line 118 with `.onChange(of: nowItem?.draftKey, initial: true)`.

### M8. The `SetDraft` model is incomplete
- **Ids:** implementation-readiness-1-6, style-1-8
- **Lines:** 591, 595, 599
- **Problem:**
  - "On success ... remove the draft." A warm-up or extra set logged from the menu leaves NOW unchanged, so `onChange` does not fire and prefill does not run. If the planned set's draft is removed, its fields go blank and the typed values are lost. That is the G4 defect again.
  - The plan does not say how the `TextField`s bind to `drafts[key]` when the entry is nil.
  - It does not say that editing sets the origin to `edited` (spec line 205).
  - Reps are prefilled from "the low end of the target", but `Source` has only `thisSession` and `lastTime`. No case fits a value taken from the target.
- **Suggested fix:**
  - State that only a prescribed or ad-hoc log removes the draft, and that a warm-up or extra log keeps it.
  - Give the shape of the custom `Binding`, which creates an `edited` entry on write.
  - Add a `target` case to `Source`, or make the origin `suggested(Source?)` and say reps use nil.

### M9. The 700 ms lock has no way to re-enable the button
- **Ids:** implementation-readiness-1-7, codebase-details-1-6, style-1-25 (lock part)
- **Lines:** 592, 597, 599, 608-609
- **Problem:**
  - `lockedUntil: Date` plus "disabled while locked" will most likely become `.disabled(Date() < lockedUntil)`. SwiftUI does not redraw when time passes, so Log set stays disabled until some unrelated redraw. That breaks the one-tap flow with prefilled values.
  - `now + 0.7 s` uses an undefined `now`, and it switches from the 700 ms used everywhere else.
- **Suggested fix:**
  - Use `@State var locked = false`. On success, set `locked = true` and start `Task { try? await Task.sleep(for: .milliseconds(700)); locked = false }`.
  - Bind `.disabled(locked)` on the button, the menu and Skip.
  - Keep `lockedUntil = Date() + 0.7` only for the check at tap time, or drop it.

### M10. Retry can replay the wrong action
- **Ids:** codebase-details-1-7, implementation-readiness-1-26 (Retry part), style-1-25 (Retry part)
- **Lines:** 600, 602-609
- **Problem:**
  - Every `append` in the screen sets `saveError`: activity, finish, and now Undo and Skip (`GuidedSetView.swift:271-281`).
  - Retry always calls `logSet(item, kind: .prescribed)` (`:174`).
  - So after a failed Undo, activity, Skip, warm-up or extra set, Retry would save the NOW set as a prescribed set. That is unintended data during the "no data loss" gate.
  - The NOW card list never adds the Retry button that line 600 refers to.
- **Suggested fix:**
  - Store the failed action, for example `enum PendingRetry { case log(NowItem, SetKind), undo(UUID), skip(PlannedSet) }`, and make Retry replay only that action.
  - Add "a Retry button beside the save error" to the NOW card bullets.

### M11. `SetProgress.plan` cannot serve WeekStats
- **Ids:** implementation-readiness-1-11, codebase-details-1-11, style-1-20
- **Lines:** 536, 576
- **Problem:**
  - `plan(for session: SessionView, versions: inout [UUID: Program], in:)` needs a session. WeekStats also computes the next day's plan with no session (`WeekStats.swift:56-57`).
  - "One cached plan lookup" does not say that `versions` is the cache.
  - The duplicate is cited as `GuidedSetView.swift:216-220` here and as `:219` at line 247.
  - This helper calls CoreBridge and SwiftData, so `SetProgress` is not "pure" as item 5 claims, and its isolation matters for its tests.
- **Suggested fix:**
  - Use `plan(versionId: UUID?, dayIndex: Int?, cache: inout [UUID: Program], in ctx: ModelContext) throws -> [PlannedSet]`, with an optional overload that takes a session.
  - Explain the cache, cite one line range, and state the isolation.

### M12. `HomeFocus` has no usable signature, and HomeView's data loading is not described
- **Ids:** implementation-readiness-1-9, codebase-details-1-12, style-1-7, style-1-10 (day-index part)
- **Lines:** 556-562, 633-636, 703
- **Problem:**
  - The cases `active(title, cycle, day, done, total)` have no labels or types.
  - `compute(openSession:, todaysFinishedProgramSessions:, progress:, hasProgram:)` is not valid Swift and gives no types. It is unclear what `progress:` is.
  - The plan does not say:
    - where `cycle` comes from (it should be `SessionView.week`, `Models.swift:77`);
    - whether `day` is 0-based (the active card prints `Day \(day)`, the Next card `Day \(day + 1)`);
    - whether `title` is `DayLabel.split(...).title`;
    - what an open free session shows (`startFree` leaves a session with no cycle, day or plan; `HomeView.swift:325-331`);
    - which check runs first between `.next` and `.noProgram`;
    - whether "finished today" means `startedAt` or `finishedAt`.
  - The parameter is `hasProgram`, but the text says "active version".
  - `HomeView.reload` (`:273-288`) keeps only `openSessionId`. The plan does not add fetches for the open session, today's sessions, their plans or their sets.
  - (Also raised in Stage 6 Nit 12 and, for "today", Stage 7 Major 3.)
- **Suggested fix:**
  - Write the real Swift signature and an enum with labelled, typed values.
  - Add a case or a rule for an open free session.
  - List the conditions in order and use one term.
  - Add a short step list for `HomeView.reload()`.

### M13. The Next card text is underspecified and could break existing UI tests
- **Ids:** codebase-details-1-13, style-1-10, style-1-11, implementation-readiness-1-23 (Next-card part)
- **Lines:** 634, 637-639
- **Problem:**
  - `DayLabel.split` returns `weekday: String?`, but the plan does not say what the line prints when it is nil. The broken fixture has no weekday, and `ImportReviewUITests.swift:66` expects "Day A".
  - The plan says to keep only `resumeButton` and `loggedCountLabel`. It does not say to keep `nextDayLabel`, `startButton` or `programLink`, which four UI tests depend on (`WorkoutAppUITests.swift:18-22, 41-43`; `ImportReviewUITests.swift:29, :64, :74, :89`).
  - Line 637 already puts "Cycle \(rotation.week)" in the line, and line 638 also renames the header link to "Cycle \(rotation.week)". "Cycle" would then show twice on one card. Line 638 also drops " · Program" from the link, which line 262 does not ask for.
- **Suggested fix:**
  - Leave out the weekday segment when it is nil.
  - State "Keep all existing accessibility ids", and say `nextDayLabel` must still contain the weekday.
  - Give the full text of the Next card header and of the `programLink` label.

### M14. Correct's Save rule contradicts the spec and the UI test
- **Ids:** implementation-readiness-1-12, codebase-details-1-15, style-1-12
- **Lines:** 660, 753 (against spec lines 123 and 276)
- **Problem:**
  - Item 17 allows an empty weight field. The spec says "Save stays disabled while a field is blank", and item 28 asserts that "A blank field keeps Save disabled" without naming the field.
  - "The number field" does not say whether it means reps, seconds, or both.
  - Correcting a skipped timed set is not settled, because `timed` comes from `durationSeconds != nil` (`HistoryView.swift:119`).
  - (Also raised in Stage 7 Major 2 and Stage 8 zoom_out-8-2.)
- **Suggested fix:**
  - Decide whether a blank weight is allowed (bodyweight sets suggest yes).
  - Make lines 123, 276, 660 and 753 agree, and name the fields.
  - Decide whether skipped rows can be corrected.

### M15. The event Skip writes is not fully specified
- **Ids:** implementation-readiness-1-13, codebase-details-1-14, style-1-27
- **Lines:** 618-626
- **Problem:**
  - "Nil reps, load and duration" leaves several fields open: `performed.unit` (not optional), `setGroupIndex`, `techniqueKind`, `prescriptionSnapshot`, `versionId` and `dayIndex`.
  - The plan does not say whether the sheet closes, or what happens to that set's draft.
  - "Same lock and freshness check" does not say whether Skip is blocked by the lock, starts it, or fires the success haptic.
  - The plan says "load" here and "weight" at spec line 233.
  - (Related to Stage 7 Major 2.)
- **Suggested fix:**
  - Build the same `SetLogged` as the prescribed branch at `GuidedSetView.swift:297-305`, with `Performed(reps: nil, load: nil, unit: <current unit>, durationSeconds: nil, distance: nil, rpe: nil, status: .skipped, note: nil)`.
  - State the snapshot decision, the effect on the sheet and the draft, and the lock and haptic behaviour.

### M16. The project-file edit does not give the exact key or pattern
- **Ids:** codebase-details-1-16, implementation-readiness-1-21
- **Lines:** 675-679
- **Problem:**
  - This JSON project format writes per-configuration settings as `"KEY[config=Release]"` (`project.xcproj:179-209`). Target build settings have no per-configuration block (`:52-84`).
  - The files come from a synchronized folder (`"kind": "folder"`, `:20`), so the relative pattern `DebugFixtures/*` may not match.
- **Suggested fix:** Give the literal entry, for example `"EXCLUDED_SOURCE_FILE_NAMES[config=Release]": "*.xlsx"` or `"*/DebugFixtures/*"`. Keep the check of the Release `.app`.

### M17. The UI test steps in items 27 and 28 cannot be built as written
- **Ids:** implementation-readiness-1-15, codebase-details-1-17, style-1-30 (735, 742-751 parts)
- **Lines:** 732-755
- **Problem:**
  - **Item 27:**
    - Monday's first slot is bench press with 3 sets, so `nowExercise` does not change between the first three taps. The `setChip` id is only added in item 28.
    - After NOW changes, the button stays disabled for the rest of the 700 ms, and a tap on a disabled button does nothing.
    - "3 of N" gives no value for N.
    - "Resume opens the 4th planned set" names nothing to assert.
  - **Item 28:**
    - Two `tap()` calls cannot be made 100 ms apart.
    - "100 lb" depends on the simulator region (`UnitSetting.regionDefault`).
    - "Log set 2" does not name the exercise or the setup.
    - "Count +1" does not name the label.
    - "Background and foreground" stands in for G3's lock and unlock without saying so.
    - The fixture for D7's "21 reps" set is not described.
  - (Partly raised in Stage 7 Nit 19.)
- **Suggested fix:**
  - Between taps, wait for `setChip` to read "Set N of 3" and for `logSetButton.isEnabled`.
  - Assert the literal "3 of 20 sets logged".
  - Use `doubleTap()`, set the unit to lb explicitly, and name the exercise, the ids and the expected strings for every step.

### M18. The launch arguments in the plan do not match the ones the tests use
- **Ids:** style-1-13, codebase-details-1-27
- **Lines:** 672, 753
- **Problem:**
  - No test passes `-in-memory-store`. The flag appears only in `WorkoutAppApp.swift:26`, and the UI tests use `-reset-store`.
  - The unit-test host also launches the app with the on-disk store (`project.xcproj:90`, `:114`).
  - As a result, the skip rule is dead code, and DiaryCheck runs during every unit and UI test run.
  - "Relaunch with `-in-memory-store` off" means nothing. The real risk is relaunching with `-reset-store` still set.
  - No test uses `-run-diary-check`.
- **Suggested fix:**
  - Restate the skip rule in terms of the flags the tests actually pass.
  - Write "relaunch with empty launch arguments (no `-reset-store`)".
  - Drop `-run-diary-check`, or name the test that uses it.

### M19. Nobody owns the session logging, and some events are never logged
- **Ids:** style-1-5, implementation-readiness-1-18, codebase-details-1-19, codebase-details-1-25
- **Lines:** 507, 525, 597-598 (against spec lines 190 and 282)
- **Problem:**
  - Item 2 logs inside `EventStore`, but the spec diagram (line 190) has `logSet` log "set saved".
  - "Tap ignored by the lock" (spec line 282) is never logged at line 597.
  - Item 2 also logs History voids, which the spec does not list.
  - For `SetVoided`, the slot and status are not in the payload, and the plan does not say how to get them.
  - The plan does not say that logging must happen after `context.save()` succeeds (`EventStore.swift:72`).
  - `SlotRefValue`'s fields are `block` and `slot`, not "block/index".
- **Suggested fix:**
  - State once which file emits each of the five events, and log only after a successful save.
  - Add "log 'tap ignored by the lock'" to line 597.
  - Say what a void log line contains.

### M20. The Last logged line format and the restored draft are not fully defined
- **Ids:** style-1-9, implementation-readiness-1-25, codebase-details-1-23, codebase-details-1-24
- **Lines:** 610-613
- **Problem:**
  - "<exercise>, set <n> · <weight> × <reps>" leaves several questions open:
    - Does `<weight>` include the unit?
    - Is `<n>` 1-based, given that `setIndex` is 0-based?
    - How are warm-ups numbered?
    - What shows for timed sets and sets with no weight?
  - The restored draft must convert the stored load to the display unit, as prefill does (`GuidedSetView.swift:256-257`). Otherwise kg and lb values can mix.
  - The plan does not say what the restored draft holds after an Undo of a skipped set.
  - (Also raised in Stage 6 Nit 13.)
- **Suggested fix:**
  - Reuse `describe(_ s: SetView)` (`GuidedSetView.swift:240-248`).
  - Spell out each placeholder, with timed and no-weight examples.
  - Convert units for the restored draft.
  - State the rule for a skipped set.

### M21. Production work is filed under a test item, and the coverage claim is too strong
- **Ids:** style-1-14
- **Lines:** 735, 754, 779
- **Problem:**
  - The accessibility ids (`lastLoggedLine`, `undoButton` and the others) are listed "as needed" in item 28, a test file. They must be added in items 12-14.
  - Item 27 needs `setChip`, which only a later item adds.
  - Line 779 claims every function in five types is unit-tested. No item tests `SetProgress.plan` or `DiaryCheck.shouldRun()`.
- **Suggested fix:**
  - Move each id into the screen item that owns its view, and drop "as needed".
  - Add the missing test cases, or exclude `shouldRun` by name.

---

## 🟢 Nit

### N1. `setView(eventId:)` has no caller
- **Ids:** implementation-readiness-1-17, codebase-details-1-18 (setView part)
- **Lines:** 505-506
- **Problem and fix:** Undo already has `lastLogged`, and the hold receives `sessionSets`. The same fetch is already inline at `Projector.swift:85` and `:89`. Drop the function or name its caller. `recentUndoVoids` should decode through `DiaryEvent.decode(type:schemaVersion:payload:)` (`Events.swift:196`), so that voids from a newer schema become `.unknown`.

### N2. `shouldRun()` leaves cases open
- **Ids:** implementation-readiness-1-19, codebase-details-1-26
- **Lines:** 517
- **Problem and fix:** Add rules for `AppTransaction.Environment.xcode` (a Release build run from Xcode, as in the verification step) and for `VerificationResult.unverified`. Mention `import StoreKit`. (Related to Stage 7 Nit 1.)

### N3. The DiaryCheck tests need helpers the plan does not list
- **Ids:** implementation-readiness-1-20
- **Lines:** 717-724
- **Problem and fix:** `makeStore()` (`TestSupport.swift:6-10`) hides the container, so a test cannot call `run(container:)`. A test that deletes a `SetView` must also call `context.save()` before another context can see the change. Add `WorkoutAppTests/TestSupport.swift` (Modify) to the file list.

### N4. DiaryCheck naming and claims
- **Ids:** style-1-18
- **Lines:** 516, 520
- **Problem and fix:**
  - The nested `Result` shadows Swift's `Result`. Rename it, for example to `Outcome`.
  - Say what `.consistent(count)` counts.
  - "Proves whether the diary and the screens agree" claims too much. Say "checks that the active set ids match", since spec line 291 limits the check to membership.

### N5. The new types and tests have no declaring type or isolation
- **Ids:** style-1-19, implementation-readiness-1-26 (isolation part)
- **Lines:** 528-568, 681-724
- **Problem and fix:**
  - Items 5, 7 and 9 list `static func`s but never declare `enum SetProgress`, `enum UndoHold` or `enum DayLabel`.
  - State their isolation: the types that touch `@Model` objects stay MainActor, and `DayLabel` can be `nonisolated`.
  - Say that the new tests use Swift Testing, with `@MainActor` where needed.

### N6. `isLogged` already passes over skipped sets, and there are now two `isCovered` functions
- **Ids:** codebase-details-1-21, style-1-21
- **Lines:** 543, 598, 622
- **Problem and fix:** `isLogged` has no status check (`SetSequence.swift:95-99`), so "skipped sets are passed over" already describes today's behaviour. Keep one function, renamed in place, and name it at line 598.

### N7. The `describe` change also changes the Program screen
- **Ids:** implementation-readiness-1-24, codebase-details-1-22, style-1-22
- **Lines:** 545, 625, 651
- **Problem and fix:**
  - `ProgramDetailView.swift:80` uses `PlannedSet.describe` for its chips, so the Program screen will also show "Target 12–15 reps". Say whether that is intended.
  - The range is `:30-41`, not `:30-39`.
  - Write "the updated `targetText` output", not "the new `targetText`", because the property already exists (`SetSequence.swift:25`).

### N8. RootView and HomeView details
- **Ids:** codebase-details-1-28, implementation-readiness-1-23 (Root part)
- **Lines:** 639, 645
- **Problem and fix:**
  - `RootView` has no `@Environment(EventStore.self)`; add one.
  - Define the title as `DayLabel.split(dayLabel).title`, and give the label for an open free session.
  - Name the views that get `DayLabel` titles: the Recent card (`HomeView.swift:256`), the session header (`GuidedSetView.swift:60`) and History (`:15`).

### N9. Item 29 inserts the new section in the wrong place
- **Ids:** codebase-details-1-29, style-1-30 (761-764 part)
- **Lines:** 757-765
- **Problem and fix:**
  - Inserting before `:1209` puts the milestone text at 1209-1217 under "Review round 4". Insert after line 1207 instead.
  - "Logging card" and "History Correct" have no anchors. The logging card is at `:428`.
  - Bare line numbers will drift once the new section is inserted.
  - The Epic 1 iOS target-file list (`:1543-1826`) does not get the 5 new files.
  - (Also raised in Stage 7 Major 9.)

### N10. The CHANGELOG entry location
- **Ids:** style-1-30 (770 part), implementation-readiness-1-27 (CHANGELOG part)
- **Lines:** 767-771
- **Problem and fix:** The rule (`CHANGELOG.md:8`) puts entries under **Unreleased** in today's dated section, not "under the build date". "For each item above" implies 30 entries. Add a **Removed** entry for `lastEventId()` and the "Saved ✓" flash.

### N11. Some names and line references are wrong
- **Ids:** implementation-readiness-1-27, codebase-details-1-30 (line part), style-1-15 (line part)
- **Lines:** 494, 574, 593, 602, 659, 594, 624
- **Problem and fix:**
  - The type in `GuidedSetView.swift` is `SessionScreen`, not `GuidedSetView`.
  - Correct these line references:
    - `TargetEvent` is at `:87-89`, not `:86-88`.
    - WeekStats `working` is at `:35`, not `:36`.
    - `reload` is at `:213-229`, not `:212-230`.
    - The NOW card is at `:144-196`, not `:141-195`.
    - The History swipe actions are at `:52-59`, not `:51-57`.

### N12. The encoder sentence mixes a rule with a fact
- **Ids:** style-1-16
- **Lines:** 495
- **Fix:** "No custom `encode(to:)`: the synthesized one uses `encodeIfPresent`, so a nil `reason` writes no key (asserted in item 22)."

### N13. The slot field names do not match the code
- **Ids:** style-1-17
- **Lines:** 507
- **Fix:** Write "slot (`block`, `slot`)", matching `SlotRefValue`.

### N14. `lastLogged` contradicts spec line 213
- **Ids:** style-1-23
- **Lines:** 592
- **Fix:** Say "`lastLogged`, re-read from storage on every reload (a cache, not a source of truth)".

### N15. Fragments, undefined names and loose pronouns
- **Ids:** style-1-26, style-1-28
- **Lines:** 602-613, 634-635
- **Problem and fix:**
  - Lines 602-609 use fragments with no verb. Use imperative verbs, and say whether "✓ Log set" loses its tick.
  - Line 612 uses an undefined `drafts[id]`, and "set `hold`" does not say to what. Write "set `hold` to that planned set". Change "puts no hold" to "sets no hold".
  - In item 14, use the enum case names `.active` and `.completedToday`, and write "when `skipped > 0`".

### N16. Wording in the tests and the verification plan
- **Ids:** style-1-30 (remaining parts)
- **Lines:** 696, 697, 710, 715, 776, 778, 784
- **Problem and fix:**
  - **696:** decode `record.payload` and assert `reason == "undo"`.
  - **697:** use "a test-only struct with only `targetEventId`".
  - **710:** define "the goal" as the ring's denominator.
  - **715:** "review finding" has no link.
  - **776:**
    - Item 26 is modified, not new, so "new files 21-26" is wrong.
    - The CHANGELOG's 45 tests is a workspace total, so use `cargo test --workspace`.
  - **778:** record the warning count before the change and require that it does not grow.
  - **784:** say "no weights, reps or exercise names".

---

**Already raised and not repeated here (per the style reviewer):**
- The "Why:" lines cite D-ids, but there is no D table (Stage 6 Major 1, Stage 7 Major 8).
- On-screen renumbering of extra sets at line 615 (Stage 6 Nit 14, Stage 8 #12).
- The 20-versus-21 set totals at line 537 (Stage 7 Major 16).
