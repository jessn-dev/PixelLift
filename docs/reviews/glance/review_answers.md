Review answers: remaining items
Target: docs/designs/glance_log_put_down.md. Full detail for each item is in goldfish_review_report.md (same issue numbers).
How to answer
Each item has an Answer line. Write one of these after it:
- Accept: apply the proposed edit as written.
- Skip: do nothing.
- Discuss: I explain it in chat before deciding.
- Any change in your own words, for example Accept, but say 1 s instead of 700 ms.
For the two contests (Issues 21 and 44), write Agree with contest (no change) or Overrule (apply the reviewer's fix).

Leave a line blank and I will ask you about it. When you are done, tell me in chat and I will apply everything in one batch.

Already decided (not repeated here): E1 = keep and complete the Undo hold · E2 = automatic launch check, fixed · E3 = allow Correct on skipped rows with a timed hint · E4 = narrow G6 · E5 = "Next in your program" with the full sheet label; title only on the active card, completed card and "+" menu · E6 = CHANGELOG checksums with a file-based rule · Issues 1–7 accepted (with your additions).

Proposed edits below already reflect those decisions.
Proposed fixes
Issue 8 · Major · Risks section
- Problem: 3 bullets, no mitigations. One is a task, one repeats a Non-Goal, real risks are missing.
- Proposed edit: rename to "### 10. Risks and mitigations" with these rows:
  1. A tap after the 700 ms lock saves the next set. Mitigated by its haptic, the Last logged line and Undo.
  2. Home recomputes after writes. Mitigated by pausing while covered; the 100 ms target is checked with the signpost.
  3. Rollback: the older build shows skipped sets as empty working sets (display only), and ignores the reason key (a test asserts it decodes safely).
  4. iOS ending the app loses typed drafts. Restored Undo values are rebuilt from the voided set.
  5. The launch check's cost grows with the diary (about 5,000 events a year). Mitigated by running the comparison in the background; launch time is measured at the gate.
  6. Logs expire. The diary export and mismatch report files are the lasting evidence.
  7. A new event-writing file can be missed by the checksum list. Mitigated by a CHANGELOG note to re-check the list.
  Move the UI-test bullet to item 27. Delete the "void cannot be reversed" bullet.
Answer: Accept, with two clarifications. The signpost measures when Last logged state is published; verify the actual on-screen confirmation within 100 ms on the iPhone before upload. Include the main-actor snapshot fetch when measuring launch-check cost.
Issue 9 · Major · D1–D8 never stated; brief not linked
- Problem: decisions are cited by number only; the D8 wording table is missing; Q1–Q4 are cited but never shown.
- Proposed edit: rename "Decisions made while drafting" to "Decisions this plan is built on" and add one row each for D1–D8 above T1–T4 (T3 row updated to include the reps caption). Add to the header: "Brief: [concepts_brief.md](../../concepts_brief.md) · Builds on: [Epic 1 design](./epic1_import_and_offline_logging.md)". Open Questions: "None." §6 starts: "This section is the complete D8 wording table."
Answer: Accept
Issue 10 · Major · Core terms undefined
- Problem: diary, projection, slot, prescribed, covered, wrap, added exercise, XP are used without definitions.
- Proposed edit: a short "Terms" list at the start of the Technical Plan. Points to the Epic 1 design for diary, EventRecord, projections, SetView, rotation, wrap, warm-up and extra sets. Defines here: slot, prescribed set, covered, added exercise, XP preview.
Answer: Accept
Issue 11 · Major · "design doc :NNN" never names the file
- Problem: line references point at an unnamed file, and the rollback rule is never stated.
- Proposed edit: write "Epic 1 design, <section> (:NNN)" everywhere. Add to NFR Rollout: "Rollback rule (Epic 1 design): data written by a newer build must open read-only in an older build, never be corrupted."
Answer: Accept. Keep the older-build rollback rule explicit and check it with a diary written by the candidate build. The optional-reason decoding test covers one part of that check.
Issue 12 · Major · "Four rings" is wrong
- Problem: Home has three rings plus the XP line. Line 263 says the rings keep their values, then changes one.
- Proposed edit: write "three rings and the XP preview" everywhere. §5 names each ring with its numerator and denominator and says: "Their formulas stay the same, except that skipped sets no longer count as sets (Sets today, Workouts qualification, XP)."
Answer: Accept. List XP preview separately from the three rings. A skipped set is covered for Resume and is excluded from logged-set, working-set qualification and XP counts.
Issue 13 · Major · Full Body A has 20 and 21 planned sets
- Problem: CUJ 1 and CUJ 4 use 20; CUJ 7, the §5 table and the Problem section use 21.
- Proposed edit: CUJ 7 and the §5 table use "19 of 20 sets logged". The Problem section keeps "20/21" (what the screen showed) and adds "(from the author's test with the full program)".
Answer: Accept the 19-of-20 fixture wording. Keep 20/21 in the Problem section and attribute it to the original screenshot.
Issue 14 · Major · CUJ 7's last sentence contradicts its Given
- Problem: "after a week away, Cycle 3 · Day 1" contradicts "next is Day 2"; "both are accurate" cannot be tested.
- Proposed edit: a separate CUJ 8 "Home after a week away": Given the next workout is Cycle 3 · Day 2 and nothing logged this calendar week; Then the Next card reads "Cycle 3 · Day 2" and This week reads "0 of 3 workouts".
Answer: Accept
Issue 15 · Major · "M1–M4 are done" is wrong
- Problem: M3 still has one manual check.
- Proposed edit: "Epic 1 (import and offline logging) has milestones M1–M5. M1, M2 and M4 are done. M3 has one manual check left: a full session logged on the iPhone in airplane mode."
Answer: Accept
Issue 16 · Major · Goals not traced to checks
- Problem: line 57 says every goal has a journey; G1, G4, G7 and G9 do not.
- Proposed edit: "Each goal names its check." G1 → doubleTap() UI test + freshness unit test; G2 → CUJ 2; G3 → CUJ 3 + D4 test; G4 → unit test (typed values survive an activity write) + manual; G5 → CUJ 1, CUJ 4; G6 → CUJ 1, CUJ 7, HomeFocusTests; G7 → TargetTextTests (including the reps caption) + review of §6; G8 → CUJ 6 + D7 test; G9 → the reason decode test.
Answer: Accept, and map G5 to the out-of-order Undo relaunch check in CUJ 3. Cover T3's reps caption and intentional blank in the draft/session checks. Use TargetTextTests for formatted prescription targets.
Issue 17 · Major · G9 heading is absolute
- Problem: "Nothing in this pass can lose or corrupt diary data" cannot be proved.
- Proposed edit: "G9. The diary stays readable by the previous build."
Answer: Accept
Issue 18 · Major · Rejections credited without links; weak trade-offs
- Problem: "Rejected by author" and "(design reviewer)" have no links; Alternatives C, G and O give no real trade-off; B counts clock time only.
- Proposed edit: author rejections link the brief ("Rejected by author ([brief D<n>](../../concepts_brief.md))"); T-decisions say "(T<n>, this document)"; brainstorm-review rejections link the brief's Analysis, without reviewer names. Rewrite C, G and O with a real trade-off. Add to B: "It delays the first upload by the size of this pass." The intro names the three groups. Alternative V's rejection is updated for the new T3.
Answer: Accept
Issue 19 · Nit · isLogged rename claims a change that does not happen
- Problem: isLogged already counts skipped sets as covered.
- Proposed edit: keep isLogged as is; add "isLogged already counts a skipped set as covered, so Resume passes over it with no change." SetProgress keeps only isDone, progress, isWorking and plan. Remove the rename from items 6 and 13.
Answer: Accept
Issue 20 · Major · Last logged format and Undo edge cases
- Problem: unit, set number, warm-up, timed and no-weight formats are open; Undo of a skipped set has no values; a second Undo could reach an older set; restored values need unit conversion.
- Proposed edit: build the line with the existing describe(_ s: SetView): "Last logged · Lat pulldown, set 2 · 100 lb × 12" (1-based; display unit; "· 45 sec" for timed; reps only with no weight; "Warm-up" or "Extra set 1" for those kinds; "· Skipped" for a skip). After an Undo, the line is hidden until the next successful log, so Undo only reaches the set just saved. Undo of a skipped set voids it and reopens the set with normal prefill. Restored values are converted to the display unit.
Answer: Accept. Undoing a skipped prescribed set returns to that exact set with normal prefill, including after relaunch. Show Restored only when the voided entry supplied actual values.
Issue 22 · Nit · Extra-set renumbering only in the implementation plan
- Proposed edit: §6 bullet: "Extra sets are numbered 1, 2, 3 on screen among the non-voided extras of a slot. The stored setIndex does not change (D4)."
Answer: Accept
Issue 23 · Major · HomeFocus has no typed signature
- Problem: no types; cycle/day source, 0-based day, open free session and condition order undefined; HomeView's new fetches missing; RootView has no store.
- Proposed edit: enum HomeFocus { case active(title:cycle:dayNumber:done:total:), activeFree, completedToday(title:done:total:skipped:), next, noProgram } with typed values. Order: open program session → .active (cycle = SessionView.week, dayNumber = dayIndex + 1, title = DayLabel title); open free session → .activeFree ("Free session" with Resume); latest finished program session started today → .completedToday (E4); active version → .next; else .noProgram. Item 14 lists the new fetches in reload(). Item 15 adds @Environment(EventStore.self) to RootView.
Answer: Accept
Issue 24 · Nit · Home table "Otherwise" row
- Proposed edit: "| Otherwise | none (the Next card is first) | first |".
Answer: Accept
Issue 25 · Major · No phases; build order breaks the build
- Problem: Log.session used before it exists; accessibility ids listed in a test item; new types lack isolation.
- Proposed edit: add "### Phases": P1 storage and support; P2 domain + tests; P3 session screen and All sets; P4 Home, Root, Program, History, Settings; P5 launch check + mismatch report; P6 project file and docs. Each ends with a Debug build and its named tests passing. Accessibility ids move into items 12–14. SetProgress and HomeFocus are main-actor; DayLabel is nonisolated. New tests use Swift Testing.
Answer: Accept. If a new source or test file needs explicit target membership, add that membership in the phase that introduces the file so the phase can build and run its tests.
Issue 26 · Major · Path bases and commands
- Problem: two path bases; the test command lacks -project; no Release .app check command.
- Proposed edit: header line stating the path bases (app source, tests/project, docs and commands). Full commands for unit tests, UI tests, the Release build and find … -name '*.xlsx' (must print nothing), and cargo test --workspace.
Answer: Accept. Make the Release fixture check verify that the expected .app exists before inspecting its contents.
Issue 27 · Major · SetProgress.plan cannot serve WeekStats
- Proposed edit: plan(versionId: UUID?, dayIndex: Int?, cache: inout [UUID: Program], in ctx: ModelContext) throws -> [PlannedSet]; the cache holds decoded programs for one computation; main-actor.
Answer: Accept
Issue 28 · Major · Next card text and accessibility ids
- Problem: existing UI tests rely on nextDayLabel, startButton, programLink; text rules missing.
- Proposed edit (updated for E5): keep every existing accessibility id. Heading "Next in your program". nextDayLabel shows the full sheet label ("Wednesday · Full Body B", or "Day A" as is). Second line "Cycle 3 · Day 2". Button Start. The programLink reads "Program".
Answer: Accept
Issue 29 · Major · Correct's Save rule contradicts itself
- Proposed edit (updated for E3): one rule in CUJ 6, §7, items 17 and 28: "Save stays disabled while the reps field (or seconds, for a timed set) is blank or not a whole number, or while a non-blank weight does not parse. A blank weight is allowed (bodyweight). For a skipped set, 'timed' comes from the stored prescriptionSnapshot target."
Answer: Accept. Keep the existing numeric validation rules consistent across all four locations and reject non-finite weight values.
Issue 30 · Major · Skip event fields unspecified
- Proposed edit: Skip builds the same SetLogged as the prescribed branch, including prescriptionSnapshot (needed for E3), with Performed(reps: nil, load: nil, unit: <current unit>, durationSeconds: nil, distance: nil, rpe: nil, status: .skipped, note: nil). It uses the same lock sequence as Log set, fires the success haptic, removes that set's draft, and leaves the All sets sheet open.
Answer: Accept. Clear the draft and fire the success haptic only after the Skip event commits. A failed Skip retains the draft for retry.
Issue 31 · Major · Project-file key not given
- Proposed edit: "EXCLUDED_SOURCE_FILE_NAMES[config=Release]": "*.xlsx" on the WorkoutApp target, checked by the Release build command. Fallback if it does not exclude folder resources: move DebugFixtures/ out of WorkoutApp/ with Debug-only membership.
Answer: Accept, subject to the artifact check. Verify the built Release .app excludes the fixtures and the Debug UI tests can still import them. Use the Debug-only membership fallback if needed.
Issue 32 · Major · UI test steps cannot be built
- Proposed edit: item 27 waits for setChip "Set N of 3" and logSetButton.isEnabled between taps, and asserts "3 of 20 sets logged". Item 28 launches with -reset-store, sets lb in Settings, uses doubleTap(), names each exercise, id and expected string, states "background/foreground" as the stand-in for locking the phone, and describes the D7 fixture (log 100 × 21 on Lat pulldown, finish, correct).
Answer: Accept. After doubleTap(), assert the count increased by exactly one and the next prescribed set is still pending. Keep the separate force-quit check.
Issue 33 · Major · -in-memory-store used by no test
- Proposed edit: "relaunch with empty launch arguments (no -reset-store)".
Answer: Accept
Issue 34 · Major · Retry replays the wrong action
- Problem: Retry always saves the NOW set as prescribed, even after a failed Undo, Skip or activity.
- Proposed edit: @State var pendingRetry: PendingRetry? with cases log, undo, skip, other. The Retry button beside the save error replays only that action.
Answer: Accept, with a captured payload for every retryable action. Retry the original session/set ID and values, including the exact Undo or Skip target. Re-check that the action still applies before writing. Keep the pending action on failure and clear it after success.
Issue 35 · Major · TargetEvent initializer (applies because E1 = keep)
- Proposed edit: add var reason: String? and keep the memberwise initializer (existing calls compile). Add nonisolated enum VoidReason: String, Sendable { case undo }. Undo writes TargetEvent(targetEventId: id, reason: VoidReason.undo.rawValue).
Answer: Accept. Give the optional reason an explicit nil default, verify that a legacy payload without the key still decodes, and pass the undo reason only for workout-set Undo.
Issue 36 · Nit · Stale line references and type name
- Proposed edit: correct 10 line references (listed in the report) and write "SessionScreen (in GuidedSetView.swift)" at first mention.
Answer: Accept
Issue 37 · Nit · Imprecise wording in Overview and Problem
- Proposed edit: "with one glance and one tap"; "saves each tapped set, but does not confirm the save, and has two defects (one observed, one inferred from the code)"; "prefilled values"; "The duplicate is hidden…"; "within the 700 ms guard window (T2)".
Answer: Accept, with this wording for the observed behavior: “A successful save gets only a brief flash. Draft loss is confirmed. An unintended next-set save or duplicate is a risk identified in code.”
Issue 38 · Nit · Diagram and structure
- Proposed edit: fix diagram borders; label "Domain (logic, unit-tested)"; code spans for every file:line; three-group Alternatives intro; consistent H3 numbering; add "### Additional Resources" (brief, Epic 1 design, five review reports).
Answer: Accept
Issue 39 · Nit · Unsourced figures and NFR wording
- Proposed edit: "until the finger lifts, plus about 700 ms"; "typing both values on every set"; "This pass extends the rule at Log.swift:3-4 to reps and exercise names"; "During the 700 ms lock, VoiceOver reads the button as dimmed."
Answer: Accept, with an on-device VoiceOver check that Log set is announced as unavailable during the lock and can be activated again afterward. Record the wording observed on the device.
Issue 40 · Nit · Program screen also changes
- Proposed edit: items 6 and 16 say the Program screen chips (ProgramDetailView.swift:80) change through describe, intended (one wording everywhere).
Answer: Accept
Issue 41 · Nit · Items 29 and 30 placement
- Proposed edit: item 29 inserts after line 1207, cites the logging card at :428, adds the new files to the Epic 1 target-file list, and cites by section name. Item 30: entries under Unreleased for the build date, including Removed (lastEventId(), the "Saved ✓" flash) and the E6 checksums; one entry per feature.
Answer: Accept. Keep feature notes under Unreleased and record each checksum manifest with the specific TestFlight build at upload so earlier baselines stay available.
Issue 42 · Nit · Wording in the implementation plan
- Proposed edit: apply IR N12–N16 as written in implementation_readiness_report.md (encoder sentence, slot field names, lastLogged as a re-read cache, imperative verbs, enum case names, test wording).
Answer: Accept the wording edits summarized here for IR N12–N16. Keep the agreed behavior for draft preservation, Undo, the lock, and the verification checks.
Issue 43 · Nit · Say TargetEvent is the shared void payload (applies because E1 = keep)
- Proposed edit: "TargetEvent, the shared payload of SetVoided and ActivityVoided, gains…"
Answer: Accept
Contests
Issue 21 · Nit · Reviewer: cut on-screen extra-set renumbering
- Contest: you asked for it in the brainstorm: "Keep extra-set IDs stable in the diary and show consecutive numbering on screen" (concepts_brief.md, D4). Issue 22 adds it to the feature range.
- Write Agree with contest (keep renumbering) or Overrule (cut it).
Answer: Agree with contest
Issue 44 · Nit · Reviewer: project.xcproj "should be project.pbxproj"
- Contest: the file really is ios/WorkoutApp/WorkoutApp.xcodeproj/project.xcproj (Xcode's JSON project format); no project.pbxproj exists.
- Write Agree with contest (no change) or Overrule.
Answer: Agree with contest