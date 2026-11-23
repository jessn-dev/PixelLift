# Goldfish Review Report: Stage 7 Critic Review, Round 1

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/glance_log_put_down.md` (lines 1-483, from the top of the file through the line before "## Detailed Implementation Plan")

**Baseline reading given to each reviewer:** `docs/designs/epic1_import_and_offline_logging.md`, `CHANGELOG.md`

**Standards:** egm-design and egm-structural used `resources/document_standards/feature-spec-standard.md`. egm-style used its persona only.

## Reviewer Status

| Reviewer | Status | Raw findings reported |
| --- | --- | --- |
| `egm-design` | completed | 0 Blocker, 7 Major, 11 Nit |
| `egm-structural` | completed | 0 Blocker, 4 Major, 9 Nit |
| `egm-style` | completed | 0 Blocker, 9 Major, 15 Nit |

After deduplication: **0 Blocker, 17 Major, 25 Nit.**

Id scheme: `<reviewer>-1-<n>`. Each reviewer's findings are numbered in the order they reported them, Majors first and then Nits. A merged finding lists every source id. "(part)" means only part of that source finding is merged here. When reviewers gave different severities, the higher one is used.

The synthesizer checked two source claims directly:
- `GuidedSetView.swift:294`: a warm-up is logged with the planned set's `setIndex`. This supports design-1-1.
- `HistoryView.swift:119`: `CorrectSetView.timed` is `original.durationSeconds != nil`. This supports design-1-2.

All three reviewers also confirmed these claims as accurate:
- The optional `reason` key is safe for older builds, because `DiaryJSON.decoder()` sets only key and date strategies.
- `lastEventId()` has no callers.
- No haptic code exists in the app today.
- iOS 17 supports `.sensoryFeedback`.
- The `skipped` status exists.
- The Epic 1 anchors `:789-790`, `:996`, `:1155` and `:1864-1867` currently point at the right content.

---

## 🔴 Blocker

None reported.

---

## 🟡 Major

Data-correctness findings for the M5 gate come first (Major 1-6), then document-level findings.

### 1. Undo of a warm-up, extra or ad-hoc set is undefined and can write wrong data
* **Ids:** design-1-1
* **Reviewer:** `egm-design`
* **Lines:** 213-229 (mainly 215, 219, 225-228), 61
* **Problem:** The Last logged line shows the newest non-voided set of any kind. Undo then "opens that planned set with a `restored` draft". This fails for three kinds of set:
  * **Warm-up:** a warm-up keeps the planned set's `setIndex` (`GuidedSetView.swift:294`, confirmed). After Undo, the planned set is still pending, so the hold rule at line 225 applies. NOW becomes that planned set, prefilled with warm-up values. The next Log set then writes a *prescribed* set with the warm-up weight.
  * **Extra set:** an extra set has `setIndex >= setCount` (`:295`), so it matches no planned set. Voided extras also still count in the extra index at `:295`. Brief D4 says "Extra-set ids stay stable", and the design does not mention it.
  * **Ad-hoc or free-session set:** this set has no slot.
* **Rationale:** This is a way for the pass to corrupt the diary during the "no data loss" gate. It contradicts G9.
* **Suggested fix:**
  * Define Undo for each set kind. The restored draft keeps the original `setKind`, and re-logging uses that kind.
  * Only a prescribed void with `reason: "undo"` can create an Undo hold.
  * Say what NOW shows after Undo of an extra or ad-hoc set.
  * Add a CUJ or a unit test: "Undo of a warm-up never produces a prescribed set".

### 2. Correcting a skipped timed set in History writes seconds into `reps`
* **Ids:** design-1-2
* **Reviewer:** `egm-design`
* **Lines:** 233, 277 (also 215, 219)
* **Problem:** Skip writes no reps, weight or duration (line 233). `CorrectSetView` decides `timed` from `original.durationSeconds != nil` (`HistoryView.swift:119`, confirmed). For a skipped plank, `timed` is false, so "45" is saved as `reps: 45, durationSeconds: nil`. Line 277 approves this path without noting the problem. Lines 215 and 219 also do not say what Undo restores for a skipped set, which has no values.
* **Rationale:** This is a new source of wrong data created by this pass. DiaryCheck (line 291) cannot detect it.
* **Suggested fix:**
  * Give Correct a timed hint that does not depend on stored values. Either Skip writes `prescriptionSnapshot` and Correct takes "timed" from its target, or Correct looks up the planned set by session version, day and slot.
  * State that Undo of a skipped set falls back to prefill.

### 3. HomeFocus's "today" differs from D3, and G6's "cannot disagree" is not true as written
* **Ids:** design-1-3, style-1-5
* **Reviewers:** `egm-design`, `egm-style`
* **Lines:** 64, 251-257
* **Problem:**
  * HomeFocus uses "today's finished program sessions". D3 counts a session toward the day it *started*, and `WeekStats` uses `startedAt >= dayStart` (`WeekStats.swift:47`). A session from 23:30 to 00:20 is "finished today" for the card but not "today" for the ring.
  * With two program sessions in one day, the ring adds up both plans (`WeekStats.swift:59`), but the card shows one session. The screen would show "40/41" next to "20 of 21", which is the kind of mismatch the Problem section describes at line 40.
  * Before the first session of the day, the ring shows the next day's plan (`WeekStats.swift:14-16, 56-60`).
  * "One shared rule (planned sets only)" is vague. Line 241 defines `progress` as done, skipped and plan counts.
* **Rationale:** G6 says the card, header and rings "cannot disagree". The code paths above show that they can.
* **Suggested fix:**
  * Define the completed card's input as program sessions started today and finished.
  * State which session the card shows when there are several (the latest one, or a combined count).
  * Either make the ring and the card use the same set of sessions, or narrow G6. For example: "The card, the session header and the Sets today ring all count through `SetProgress` (done prescribed sets out of planned sets)."

### 4. The 700 ms lock has no stated basis, and the risk it leaves is not listed
* **Ids:** design-1-5
* **Reviewer:** `egm-design`
* **Lines:** 33, 59, 142, 180-195
* **Problem:**
  * The Problem section describes a second tap "within the flash", which lasts 1 s. The lock is 700 ms, and no reason is given for that number.
  * A tap after 700 ms still saves the *next* set with values the lifter never entered. Line 33 calls that a defect.
  * The freshness check catches only a repeat of the same planned set. DiaryCheck cannot detect the next-set case (line 291).
* **Rationale:** Part of the defect named in the Problem section is still possible, and the doc does not say so.
* **Suggested fix:**
  * Justify 700 ms against measured double-tap intervals and the reload time.
  * List the remaining case in Risks: a tap after the lock saves the next set, and the mitigation is the haptic, the Last logged line and Undo.
  * Or tie the lock to "NOW changed and the button was re-shown".

### 5. The clock-restart rule leaves out other diary writers
* **Ids:** design-1-6
* **Reviewer:** `egm-design`
* **Lines:** 296
* **Problem:** The rule lists "`logSet` and its `append` callers". This pass adds or changes other code that writes events:
  * Skip in `SessionListView` writes `SetLogged`.
  * Undo writes `SetVoided` with `reason`.
  * History Correct writes `SetCorrected`, and its Save validation changes.
  * `TargetEvent` itself changes.
* **Rationale:** Under the current wording, a later change to Skip or CorrectSetView might not restart the clock, even though either can corrupt data.
* **Suggested fix:** Reword the rule as: "any code that builds or appends a `DiaryEvent`, plus the Projector and every `EventStore.append` caller". Or list Skip, Undo and Correct by name.

### 6. The log retention claim has no source, and the doc does not say how logs are collected
* **Ids:** design-1-4, style-1-9
* **Reviewers:** `egm-design`, `egm-style`
* **Lines:** 282, 291, 456
* **Problem:**
  * Line 282 says iOS keeps `.notice` lines "for a few days". Unified-log retention depends on log volume and storage, and iOS does not guarantee it.
  * On iOS, an app cannot read logs from its own earlier launches through `OSLogStore`. Getting them needs a sysdiagnose, or Console.app with the device connected.
  * The gate lasts 2 weeks. A problem noticed on day 10 about a tap on day 3 may have no log left.
  * The rejection of Alternative X (line 456) depends on "the gate needs evidence", but the doc does not say how that evidence is collected.
* **Rationale:** The M5 gate decision depends on this evidence.
* **Suggested fix:**
  * Describe how retention works without a fixed number of days.
  * Add the collection step, for example a sysdiagnose after any suspected problem or once a week.
  * Or keep a small, privacy-safe ring buffer of `session` lines in the app and include it in the diagnostics export.
  * Add "log evidence may expire before it is needed" to Risks.

### 7. The Risks section is incomplete and sits inside the Technical Plan
* **Ids:** design-1-7, structural-1-1
* **Reviewers:** `egm-design`, `egm-structural`
* **Lines:** 298-302
* **Problem:** The section has three bullets:
  * Bullet 2 (the UI test breaks) is an implementation task, not a product risk.
  * Bullet 3 repeats Non-Goal line 78.
  * The heading has no number, but its sibling headings are numbered 1-9.

  Failure modes stated elsewhere are not listed here, and none has a mitigation next to it:
  * DiaryCheck's cost grows with the diary (290).
  * `AppTransaction` fails when offline (289).
  * DiaryCheck cannot detect a wrong set (291).
  * Drafts are lost when iOS ends the app (79, 207).
  * The Undo hold differs from D5 after a relaunch (229).
  * Warm-up and extra sets are guarded only by the lock (195).
  * Rollback depends on synthesized `Codable` ignoring unknown keys (221).
  * The issues in Majors 1-6, and Nits 12 and 15.
* **Rationale:** The standard's "Risks & Limits" section requires the failure modes and how each one is mitigated.
* **Suggested fix:**
  * Rename the section to "Risks and mitigations", or promote it to `##`.
  * Use a table with columns Risk | Failure mode | Mitigation | Specified in.
  * Add the items above, and a privacy row that points to the NFR.
  * Move the UI-test bullet into the implementation plan.

### 8. Decisions D1-D8 are used but never stated, and `concepts_brief.md` is not linked
* **Ids:** structural-1-2
* **Reviewer:** `egm-structural`
* **Lines:** 19, 61, 65-66, 137, 229, 306, and the Alternative headings
* **Problem:**
  * Goals depend on D-ids: "D4 acceptance test" (61), "D8 wording table" (65) and "D7 acceptance test" (66).
  * Only T1-T4 have a table (139-144).
  * The D8 wording table is not in this doc, and section 6 (line 268) covers only part of it. G7 cannot be checked from this doc alone.
  * `concepts_brief.md` is a bare code span. The file is at the repo root, and a different `docs/archive/concepts_brief.md` already exists.
* **Rationale:** A reader new to the project must be able to follow the doc on its own. The baseline doc has a "Decisions this plan is built on" table and a block of related links.
* **Suggested fix:**
  * Rename line 135 to "Decisions this plan is built on", and add one row for each of D1-D8 above T1-T4.
  * Put the D8 wording table in this doc, or make section 6 complete and point G7 at it.
  * Add metadata links: `Brief: [concepts_brief.md](../../concepts_brief.md)` and `Related designs: [epic1_import_and_offline_logging.md](./epic1_import_and_offline_logging.md)`.

### 9. "Design doc `:NNN`" references do not name their file
* **Ids:** structural-1-3
* **Reviewer:** `egm-structural`
* **Lines:** 295, 296, 407, 419, 472
* **Problem:** `:996`, `:1155`, `:1864-1867` and `:789-790` never name the file, and `docs/designs/` holds three design docs. The anchors are correct today. Plan item 29 adds a section to the Epic 1 doc, so these line numbers will move.
* **Rationale:** The reader cannot tell which file is meant, and the line numbers will go stale.
* **Suggested fix:** Link the Epic 1 doc once. Then cite by section plus line, for example "Epic 1 design, NFR > Rollout and rollback (`:789-790`)".

### 10. Rejections are credited to people without links, and some give no trade-off
* **Ids:** structural-1-4, design-1-16, style-1-22, style-1-23 (part)
* **Reviewers:** `egm-structural`, `egm-design`, `egm-style`
* **Lines:** 314-462 (every "Reason for Rejection"). Specific cases: 318, 326, 350, 370, 396-400, 420, 426, 438, 450, 462
* **Problem:**
  * 16 entries start "Rejected by author:" and 7 start "Rejected in review (… reviewer)". None links to a decision record. `docs/reviews/` has no report for this pass.
  * Process references such as "(the zoom-out reviewer's view)" mean nothing to a new reader.
  * Some entries state no trade-off:
    * Alternative C (326) only repeats its Cons.
    * Alternative G (350) cites "an earlier decision" without saying where it is recorded.
    * Alternative O lists "none beyond the chosen wording" as its Pros (398), and its rejection (400) is a fragment that gives no reason.
* **Rationale:** The standard's Alternatives Rule forbids crediting a rejection to a maintainer without a link to the issue, discussion or PR. It also requires concrete trade-offs.
* **Suggested fix:**
  * Link each D-numbered rejection to `concepts_brief.md` ("Key Decisions" / "Alternatives Weighed"), and link review rejections to the review record. Otherwise drop the attribution and keep only the trade-off.
  * Give O a real advantage (for example, "Set saved" is shorter) and a real reason.
  * Point G at the Epic 1 "Visual design" decision (CHANGELOG 2026-11-22).

### 11. "Epic 1 milestones M1-M4 are done" is not accurate
* **Ids:** style-1-1, structural-1-13
* **Reviewers:** `egm-style` (Major), `egm-structural` (Nit)
* **Lines:** 11
* **Problem:** CHANGELOG.md lines 101-103 list an open M3 hand check: "A full session logged on the iPhone in airplane mode". The Epic 1 phase table (`:1153`) says "Built; one check left".
* **Rationale:** The doc's statement of project status does not match the project records.
* **Suggested fix:** "M1, M2 and M4 are done. M3 has one manual check left (a full session on the iPhone in airplane mode)."

### 12. Home has three rings and an XP line, not "four progress rings"
* **Ids:** style-1-2, design-1-17 (part)
* **Reviewers:** `egm-style`, `egm-design`
* **Lines:** 38, 80, 81, 263, 344
* **Problem:** `HomeView.swift:108-117` builds three `RingValue`s: Workouts, Sets today and Activity. The fourth item is `XPLegend`. Line 80 puts "any change to the XP preview" out of scope, so the doc treats XP both as a ring and as a separate item.
* **Rationale:** One thing has two names, and the count is wrong.
* **Suggested fix:** Write "three rings and the XP preview" everywhere. Or define once: "the four ring items (three rings plus the XP preview line)".

### 13. Line 263 says the rings keep their values, then changes one
* **Ids:** style-1-3
* **Reviewer:** `egm-style`
* **Lines:** 263 (see also 245)
* **Problem:** "The four rings keep their values" is followed by "'Sets today' counts `done` sets only". Line 245 also changes `WeekStats` and `XPPreview`, so skipped sets no longer count toward the Workouts ring or XP.
* **Rationale:** The two sentences contradict each other.
* **Suggested fix:** "The rings keep their formulas, except that skipped sets no longer count as sets (Sets today, Workouts qualification, XP)."

### 14. Goals are not traced to CUJs or tests
* **Ids:** style-1-4, structural-1-9
* **Reviewers:** `egm-style` (Major), `egm-structural` (Nit)
* **Lines:** 57
* **Problem:** Line 57 says each goal's test is "described as journeys under Critical User Journeys". This is not true for all goals:
  * G1 is checked by a UI test, not a CUJ.
  * G4, G7 and G9 have no named test and no CUJ.
  * There is no table that maps goals to journeys.
* **Rationale:** The claim covers more than the content does, and a tester cannot find the check for each goal.
* **Suggested fix:** Tag each goal with its CUJ number, test name or "checked by review", and reword line 57 to match.

### 15. G9's heading is an absolute claim that cannot be proved
* **Ids:** style-1-6
* **Reviewer:** `egm-style`
* **Lines:** 67 (see also Nit 18)
* **Problem:** "Nothing in this pass can lose or corrupt diary data". The pass adds new writes: Skip, Undo voids and a new field. The criteria that follow are narrower and can be measured.
* **Rationale:** Majors 1 and 2 show ways the pass can corrupt data, so the heading claims more than the design delivers.
* **Suggested fix:** Retitle as "G9. The diary format stays readable by the previous build", and keep the three criteria.

### 16. The CUJs give two different plan sizes for Full Body A
* **Ids:** style-1-7
* **Reviewer:** `egm-style`
* **Lines:** 40, 93, 111, 127-129, 256
* **Problem:** CUJ 1 (93) and CUJ 4 (111) use 20 planned sets. CUJ 7 (127-129), the state table (256) and the Problem section (40) use 21.
* **Rationale:** These lines are acceptance text, so a tester cannot tell which number is correct.
* **Suggested fix:** Use one plan size for Full Body A, or name a different workout in the 21-set examples.

### 17. The last sentence of CUJ 7 contradicts its own Given and has a subjective pass condition
* **Ids:** style-1-8
* **Reviewer:** `egm-style`
* **Lines:** 129
* **Problem:** The Given is "finished Full Body A today", and the next workout is "Cycle 3 · Day 2". A week away does not move the rotation (`Rotation.swift:3-4`), so "Cycle 3 · Day 1" contradicts the Given. "Both are accurate" cannot be checked.
* **Rationale:** A tester cannot pass or fail this step.
* **Suggested fix:** Make the week-away case a separate scenario with its own Given, or change it to "Cycle 3 · Day 2". Replace "both are accurate" with the observable result.

---

## 🟢 Nit

### 1. "No network" conflicts with `AppTransaction`, and TestFlight detection has no alternative considered
* **Ids:** style-1-10, design-1-18
* **Reviewers:** `egm-style`, `egm-design`
* **Lines:** 11, 289, 470
* **Problem:**
  * `AppTransaction.shared` "can need the network the first time" (289), but line 11 says the app has no network.
  * Line 289 says "DEBUG builds and TestFlight builds only", then says the check runs anyway when detection fails. That includes offline App Store builds.
  * No alternative was weighed, such as a build setting or an Info.plist flag set only for the TestFlight archive.
* **Suggested fix:**
  * Line 11: "makes no network calls of its own; one StoreKit call may reach Apple on first launch (section 8)".
  * Line 289: change "only" to "only, unless detection fails".
  * Add one line comparing `AppTransaction` with a compile-time or build-setting flag.

### 2. "Without thinking about the app" cannot be measured
* **Ids:** style-1-11
* **Lines:** 13
* **Suggested fix:** Drop the clause, or write "with one glance and one tap".

### 3. "Records sets correctly" conflicts with the defects in the same sentence
* **Ids:** style-1-12
* **Lines:** 23
* **Problem:** The sentence also uses "found" for the double save, which line 33 says was inferred from the code, not observed.
* **Suggested fix:** "it saves each tapped set, but does not confirm the save, and has two defects (one observed, one inferred from code) that can write wrong data."

### 4. "Copied values" is imprecise, and "It" has no clear referent
* **Ids:** style-1-13
* **Lines:** 33
* **Suggested fix:** Write "prefilled values" (`GuidedSetView.swift:250-268`) and "The duplicate is hidden…".

### 5. "Guard window" is used before it is defined
* **Ids:** style-1-14
* **Lines:** 59
* **Suggested fix:** "within the 700 ms guard window (T2)".

### 6. Q1-Q4 are never defined
* **Ids:** style-1-15, structural-1-8
* **Lines:** 85
* **Suggested fix:** Keep "None" and drop the history, or name each question in one line with its resolution.

### 7. The diagram labels the Domain layer "pure", but two of its parts are not pure
* **Ids:** style-1-16
* **Lines:** 149-155
* **Problem:** `DiaryCheck` reads every `EventRecord` on its own `ModelContext` (286, 290). `UndoHold` is "a pure function plus one query" (223).
* **Suggested fix:** Write "Domain (logic, unit-tested)", or move the query parts to Storage.

### 8. Diagram borders are off by one column
* **Ids:** structural-1-12
* **Lines:** 149-161
* **Problem:** The right border on line 152 (DayLabel) is one column past lines 150-154. The side borders on lines 158-160 are one column wider than the corners on lines 157 and 161.
* **Suggested fix:** Check the diagram in a monospace view and pad or trim the lines.

### 9. Some code line references are out of date
* **Ids:** style-1-17, structural-1-7, design-1-17 (part)
* **Lines:** 203, 221, 276, 277
* **Problem:**
  * `SetSequence.swift:17` should be `:18` (`PlannedSet.id`).
  * `Storage/JSON.swift:24-36` should be `25-37`.
  * `HistoryView.swift:126-130` should be `131-135` (the Save action).
  * `CorrectSetView (:130)` should be `:135` (`status: .done`).
* **Suggested fix:** Correct the numbers, or cite symbol names instead.

### 10. The doc uses two different base folders for paths
* **Ids:** structural-1-5
* **Lines:** 27-40, 133, 301
* **Problem:**
  * Line 133 sets the base to `ios/WorkoutApp/WorkoutApp/`, but the Detailed Implementation Plan (486) uses `ios/WorkoutApp/`.
  * The Problem section cites paths before the base is declared.
  * Most citations are bare filenames, and some include subfolders.
  * `WorkoutAppUITests.swift` is outside the stated base.
* **Suggested fix:** Declare one base in the metadata, use base-relative paths everywhere, and give the UI-test file its full path.

### 11. Code citations are formatted in different ways
* **Ids:** structural-1-6
* **Lines:** 245, 277, 314, 337, 419, 425, 461
* **Problem:** Some `file:line` citations are plain text instead of code spans. Bare `:130`, `:36`, `:49` and `:67-68` leave the reader to guess the file.
* **Suggested fix:** Put every citation in a code span, with its filename.

### 12. The Undo-hold query is not fully specified
* **Ids:** style-1-18, design-1-9
* **Lines:** 225-227
* **Problem:**
  * "A small limit" has no number. History voids from other sessions could push this session's void out of the window.
  * The query compares wall-clock `loggedAt` with `createdAtUTC`, so a clock change can reorder them.
  * The doc does not say what happens when a newer History void (with no reason) exists for this session.
* **Suggested fix:** Order by `EventRecord.seq`. State that the newest void for the session decides. Size the limit, or filter by type and session before applying it.

### 13. Restored values are lost on relaunch, though the app could rebuild them
* **Ids:** design-1-13
* **Lines:** 63, 105, 207, 229
* **Problem:** After a relaunch, the hold comes back but the draft does not. Set 2 then reopens with prefill values, not "its saved values" (G3). The voided `SetView` still holds those values.
* **Suggested fix:** When the hold is found at load, rebuild the `restored` draft from the voided `SetView`. Or state that this is accepted.

### 14. Drafts are ambiguous when a set has only suggested values
* **Ids:** design-1-14
* **Lines:** 203-205
* **Problem:** If a visit that only prefills creates a draft, that set's suggested values go stale after other sets are logged.
* **Suggested fix:** State that only `edited` and `restored` fields are kept, and `suggested` fields are recomputed each time NOW changes.

### 15. DiaryCheck can report a mismatch that does not exist
* **Ids:** design-1-10
* **Lines:** 284-290
* **Problem:** The check reads `EventRecord` and `SetView` separately on a background context while the main context may be writing. The two reads are not a snapshot.
* **Suggested fix:** Compare only `SetView`s whose `eventId` is among the records read, or re-check once before showing the warning.

### 16. The event-count figures use different bases
* **Ids:** style-1-19, design-1-11
* **Lines:** 290
* **Problem:** 200 events in 2 weeks is about 5,200 a year, not 32,000. The 32,000 comes from the Epic 1 rebuild target (`:785`). No time budget is given for the decode.
* **Suggested fix:** Use the same rate for both figures, and give a time target, for example "under N s at 32k events on the device".

### 17. The performance risk and NFR are incomplete
* **Ids:** style-1-20, design-1-12, style-1-24 (part)
* **Lines:** 300, 470
* **Problem:**
  * "If it is slow" has no threshold.
  * `XPPreview.compute` also fetches every non-voided `SetView` on the main thread after each write (`XPPreview.swift:67`).
  * "One fetch and one save" leaves out the `meta()` fetch, the Projector and `CoreBridge` work in `append`, and the reload afterwards.
  * The Epic 1 target "show as saved within 100 ms" (`:784`) is not carried into this pass.
  * Line 470 says the recompute "is measured" in the present tense.
* **Suggested fix:** Add XPPreview to the risk. Restate the 100 ms target as the threshold. Write "adds one fetch to the existing path" and "must be measured before upload".

### 18. An older build reads skipped sets differently after a rollback
* **Ids:** design-1-8
* **Lines:** 67, 468
* **Problem:** An older build ignores `status`. It counts skipped sets as working sets in WeekStats and XP (`WeekStats.swift:35`, `XPPreview.swift:68`), and it shows them in History as sets with no values.
* **Suggested fix:** Note this in the data-safety NFR as a display-only difference after rollback.

### 19. The UI-test plans are hard to build as written
* **Ids:** design-1-15
* **Lines:** 59, 301
* **Problem:**
  * XCUITest `tap()` waits for the app to go idle, so it cannot reliably tap twice "about 100 ms apart".
  * G1 tests only the lock, not the freshness check.
  * In the force-quit test, waiting for NOW to change is not enough, because the lock lasts longer than the reload.
* **Suggested fix:** Use `doubleTap()` for G1, unit-test the freshness check, and wait for `logSetButton.isEnabled` in the force-quit test.

### 20. Alternative S gives the wrong reason why Undo is correct
* **Ids:** design-1-17 (part)
* **Lines:** 219, 426
* **Problem:** Undo takes the id from `SetView.eventId` (219), so it does not rely on `append` returning ids. The returned ids serve only `Log.session`.
* **Suggested fix:** Correct the rejection at 426, and state why `append` returns ids.

### 21. The same points repeat across sections
* **Ids:** style-1-21
* **Lines:** 71-78, 302, 322-338, 369, 390-394, 476-480
* **Problem:** "A void cannot be reversed" appears three times. Each deferred item appears in Non-Goals, Alternatives and Future Improvements.
* **Suggested fix:** Keep the full statement in one place and cross-reference it elsewhere. Drop the Risks bullet at 302.

### 22. Two figures in the Alternatives have no source
* **Ids:** style-1-23 (part)
* **Lines:** 431, 449
* **Problem:** "About 1 s longer" (431) has no source. "One extra keystroke" (449) is too low: empty fields mean typing both the weight and the reps.
* **Suggested fix:** Give the source for the 1 s, or write "until the finger lifts". Write "typing both values on every set".

### 23. NFR privacy and accessibility wording is imprecise
* **Ids:** style-1-24 (part)
* **Lines:** 469, 471
* **Problem:**
  * `Support/Log.swift:3-4` covers "coach text and weights", not reps or exercise names.
  * VoiceOver does not announce a state "for 700 ms". It reads the state when the button gets focus.
* **Suggested fix:** "This pass extends the rule at `Log.swift:3-4` to reps and exercise names." "During the 700 ms lock, VoiceOver reads the button as 'dimmed'."

### 24. The Alternatives intro describes two groups, but there are three
* **Ids:** structural-1-10
* **Lines:** 306
* **Problem:** There are three H3 groups. "Technical choices" also holds alternatives rejected in review (R, S, U, W, Y), not only T1-T4.
* **Suggested fix:** Describe the three groups as they appear, with their sources.

### 25. Technical Plan H3 numbering is mixed, and there is no Additional Resources list
* **Ids:** structural-1-11
* **Lines:** 135-298, 474
* **Problem:** The Technical Plan has two unnumbered H3s, then 1-9, then an unnumbered Risks. The baseline doc has an "Additional Resources" list, and this doc does not.
* **Suggested fix:** Number all Technical Plan H3s or none. Add `### Additional Resources` with the links from Major 8.
