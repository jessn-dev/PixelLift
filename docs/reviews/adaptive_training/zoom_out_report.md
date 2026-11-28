# Stage 5: Initial Zoom Out report

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md`, lines 1-380, converted from `PixelGrind_Adaptive_Training_PRD.pdf` on 2026-11-27.
*   **Reviewers:**
    *   `egm-zoom-out`, using `zoom-out-standard.md`. It also read `README.md`, `docs/designs/glance_log_put_down.md`, parts of the Epic 1 and PixelLift designs, and code, to look for reuse.
    *   `egm-inventive-catalyst`.
*   **Background given:** the 6 figures in `docs/Adaptive Training/`.

**Verdict (Zoom Out): not ready.** The objective is readable, so the doc only just passes the context check. The PRD reads as a generic spec written without this codebase in view:
*   Its core engine has no load to start from and no rule.
*   Much of its "foundation" milestone already ships.
*   It reverses several recorded non-goals without saying so.

---

## Part A: Zoom Out findings (2 Blocker, 8 Major, 4 Nit)

### Z1. Blocker. The recommendation engine has no starting load and no rule

*   **Where:** 6.2 (line 162), 7.1 (line 192), 9 WorkoutPrescription "planned load" (line 237), 12 "No history" (line 312), 6.4 (line 186), 8 (line 215), 16 (line 364).
*   **Problem:** everything starts from the load in "the original prescription", but imported programs carry no loads:
    *   Prescribed loads are an explicit non-goal (`docs/designs/epic1_import_and_offline_logging.md:951`).
    *   The author's coach program "has no weights or RPE" (`docs/designs/pixellift_rpg_concepts.md:241`).
    *   Today, the weight is pre-filled from this session or from last time (`ios/WorkoutApp/WorkoutApp/Features/Session/GuidedSetView.swift:443-468`, `Suggestion.WeightSource`).
    *   So "keep original" and "start from prescription" mean nothing for load. The numeric rule is also left open in three places.
*   **Why it matters:** the M3 and M4 exit criteria can't be met when there's nothing to start from and nothing to compute. Versioning, feedback and weighting all serve an engine that isn't defined.
*   **Direction:**
    *   Name the existing `Suggestion` (last time's weight plus the low end of the rep target) as the starting point.
    *   Write one deterministic v0 rule, for example "actual RPE 1 or more above target: suggest one step lighter for the next set; otherwise keep the plan".
    *   Or defer adaptive suggestions until RPE data exists.

### Z2. Blocker. It rebuilds what already exists and ignores the diary architecture

*   **Where:** 9 data model (lines 233-242), 9.2 (lines 248-256), 9.3 (lines 258-260), 15 M1 (line 356), 5.3 (lines 134-142), 10 AT-02 to AT-05.
*   **Problem:** line 233 says "fit the existing architecture", but the section proposes parallel concepts. Existing equivalents:

| PRD concept | Already in the app |
| :--- | :--- |
| WorkoutSet | `SetLogged`/`Performed`, which already has `rpe`, a status and `prescriptionSnapshot` (`ios/WorkoutApp/WorkoutApp/Storage/Events.swift:19-80`) |
| Corrections and voids | `SetCorrected`, and `SetVoided` with `reason: undo` |
| WorkoutPrescription | `ProgramVersionSaved` plus `prescriptionSnapshot` |
| SetDraft | `DraftBook` (`Domain/DraftBook.swift`) |
| Duplicate-submit guard | `SetProgress.shouldWrite` (the glance pass's 700 ms G1 guard) |
| Undo and resume | `UndoHold`, `SetSequence.now` (`Domain/UndoHold.swift`, `Domain/SetSequence.swift`) |
| Compact overview | The "All sets" list (`Features/Session/SessionListView.swift`) |
| Guided mode | `GuidedSetView` |
| Export and restore | The event diary plus the Epic 1b backup contracts (`contracts/`) |

    M1 is mostly a description of behavior that already ships.
*   **Why it matters:** built as written, it risks a second persistence model next to the append-only diary. That would break glance rule G9 (a diary must stay readable by the previous build) and the backup and restore contract.
*   **Direction:**
    *   Rewrite section 9 and M1 as changes to the diary.
    *   Add only the new events, for example daily effort settings and suggestion-response data.
    *   Follow the A5 unknown-event rule and `currentSchemaVersion`.
    *   State that export and restore come for free, because the new data travels as diary events.

### Z3. Major. No problem statement and no evidence

*   **Where:** sections 1 and 2 (lines 33-66).
*   **Problem:** there's no "Problem" section, no observed pain and no data from real sessions. Compare `glance_log_put_down.md:25-61`, which grounded every change in the author's real sessions. The program in use has no RPE or loads, so the main user may give autoregulation nothing to work with.
*   **Why it matters:** this fails the root-problem test. Nothing shows a real problem behind these features yet. Building ahead of need is the "you aren't gonna need it" risk.
*   **Direction:** add a Problem section with evidence, for example from the M5 two-week real-use log, and say which programs and users actually prescribe RPE.

### Z4. Major. Two independent features in one PRD, and spreadsheet mode isn't justified

*   **Where:** Scope (line 19), 5 (lines 107-148), 15 M1 vs M2-M5. Line 350 itself says "validate spreadsheet efficiency separately".
*   **Problem:** spreadsheet mode is about logging speed. Autoregulation is about what to lift. Neither depends on the other.
*   **Why it matters:** a second interaction mode doubles the state that must stay in sync when switching between Guided and Spreadsheet (lines 142, 298). Nothing shows that the Guided card plus All sets falls short.
*   **Direction:** split into two PRDs. For spreadsheet mode, first ask whether making the existing All sets list editable would be enough.

### Z5. Major. It reverses recorded non-goals without saying so

*   **Where:** AT-04 P0 (line 269), 9.2 "export/restore ... pending draft state" (line 255), 11.1 force-quit restores drafts (line 300), 12 (line 319), 7.1 and 7.2 load progression.
*   **Problem:** `glance_log_put_down.md` lists these as non-goals:
    *   keeping drafts across relaunch (line 96)
    *   double progression, "because it changes what gets prefilled, and therefore what gets saved" (line 88)
    *   the spreadsheet baseline note (line 89)
    *   week-by-week targets (lines 90-91)

    The PRD reverses them without citing them.
*   **Why it matters:** backing up drafts would push in-memory UI state into the backup contract. Changing the pre-fill reopens the data-integrity risk that the M5 gate is measuring.
*   **Direction:** add a "Supersedes" section that cites each decision and gives the new reason. Never back up drafts.

### Z6. Major. The recommendation infrastructure is speculative

*   **Where:** 6.1 manual recalculation (line 158), 6.3 Version (line 180), 9 SetRecommendation input snapshot and RecommendationFeedback (lines 239, 242), AT-11, AT-14, 8 recency weighting (lines 213-229).
*   **Problem:**
    *   The inputs change only when a set is logged or a setting changes, so the after-set reassessment already covers manual recalculation.
    *   Input snapshots, algorithm versions and a feedback entity serve "future tuning" that has no plan.
    *   The comparability checks (variation, equipment, range of motion, setup) need data that doesn't exist. History is keyed by the exercise name (`store.lastTime(exercise:setIndex:excluding:)`).
*   **Why it matters:** a lot of storage and UI with nothing that uses it.
*   **Direction:** for v0:
    *   Drop manual recalculation, snapshots, versioning and the feedback entity.
    *   Record the suggestion shown and the user's response as optional fields on the logged-set event.
    *   Use only the previous workout as history.

### Z7. Major. Readiness changes nothing, and the source of target RPE conflicts with the program model

*   **Where:** 4.1-4.2 (lines 97-105), 6.2 (line 166), AT-06, 1.2 (line 54).
*   **Problem:**
    *   Readiness is captured, but it must not map to RPE or raise load, and no rule says how it changes the output.
    *   The program model already holds a prescribed RPE per set group (`Intensity::Rpe`, `core/src/model.rs:240-241`). The PRD adds a user-chosen daily "intended RPE" and doesn't say which one wins.
*   **Why it matters:** an input that does nothing adds a setup step at the gym. Two RPE targets make suggestions ambiguous.
*   **Direction:**
    *   Cut readiness from v0, or define its exact effect.
    *   Rule: the program's RPE wins when present; the daily target applies only when the program has none.

### Z8. Major. Equipment increments are a feature that isn't in scope

*   **Where:** 5.2 (line 128), 6.3 (line 174), 7.1 (line 197), 12 (line 318), 13 (line 331).
*   **Problem:** four sections require "configured equipment increments", but nothing in the app models them (`Domain/Units.swift` has no step or plate concept), and the PRD specifies no settings, data or UI for them.
*   **Why it matters:** hidden scope that every recommendation depends on.
*   **Direction:**
    *   In v0, use a fixed step per unit (for example 5 lb or 2.5 kg), or leave rounding to the user's edit.
    *   Scope increment settings separately if they're ever needed.

### Z9. Major. Pain reporting has no input path

*   **Where:** 7.3 (lines 205-207), 12 (line 321).
*   **Problem:** "if the user reports pain", but no journey step, UI or data field captures it.
*   **Why it matters:** a safety behavior that can't be built or tested as written.
*   **Direction:** define a per-set flag (a field on the event), or cut it from v1.

### Z10. Major. The phasing contradicts itself

*   **Where:** 15 M3 vs M5 (lines 358, 360), 10 AT-07 P1 vs AT-12 P2.
*   **Problem:**
    *   The M3 initial recommendations need history, but history use is in M5 (P2). So what does M3 use?
    *   Also, `core/`, `ffi/` and `Storage/` are frozen until the M5 gate (about 2026-12-08, `README.md:17`), and the plan doesn't mention it.
*   **Direction:** state that M3 uses only the previous workout (the existing `lastTime`), and schedule every storage change after the gate.

### Z11. Nit. The name is out of date

*   **Where:** the title, line 14, line 37, and throughout.
*   **Problem:** the doc says "PixelGrind" throughout; the product is PixelLift (conversion note, line 4).
*   **Direction:** rename before further review, to avoid confusion with the repo's docs.

### Z12. Nit. Status names don't match the app's

*   **Where:** 5.2 Status (line 131).
*   **Problem:** "Pending, logged, corrected, voided" vs the app's `SetStatus` (done, skipped) plus voided. "Skipped" is missing.
*   **Direction:** reuse the existing terms.

### Z13. Nit. Some metrics need analytics the app doesn't have

*   **Where:** 14 (lines 339-346).
*   **Problem:** acceptance and override rates need telemetry, but the app keeps weights, reps and exercise names out of its logs (`glance_log_put_down.md:402`) and makes no analytics calls.
*   **Direction:** measure from the local diary or in moderated sessions, or drop these metrics.

### Z14. Nit. Section 13 repeats other sections

*   **Where:** 13 (lines 324-333).
*   **Problem:** it mostly repeats 5.1 and 5.3 (touch targets, labels as well as color).
*   **Direction:** merge it into those sections.

---

## Part B: Inventive Catalyst findings (9 Major, 4 Nit)

**Verdict:** the document has real false compromises. There are 13 findings: 9 Major and 4 Nit. F2, F3, F4 and F11 come closest to blocking, because they affect the scope of milestones M1 to M3.

### C1. Major. User control vs. speed of logging in the gym

*   **Where:** Core decisions, line 30. Sec 1 principle, line 39. Sec 4, line 90. Sec 6.1, line 157. Sec 7.1, line 199. Sec 11, line 290. Sec 14 metrics, lines 339 and 346.
*   **False compromise:** every suggestion needs its own explicit Accept, and the engine reassesses after every working set (AT-10). That adds a decision before each next set. The doc treats this friction as the price of "no silent changes", but it conflicts with the time-to-log and one-handed-use goals.
*   **Proposed transform** (Preliminary Action plus Inversion):
    *   The reassessment pre-fills the next set's draft, shown with the "suggested" treatment from 5.3 (line 139) and labelled with its rationale.
    *   The explicit Log action (AT-05) counts as acceptance of the values on screen.
    *   Editing a value counts as "edit". A one-tap "revert to original" counts as "keep original".
    *   Nothing changes silently, because Log is explicit and the value is labelled. The separate Accept tap goes away. The modal card from 5.4 stays only for the pre-workout plan.
*   **Secondary liabilities:**
    *   "Accepted" and "ignored but logged anyway" become hard to tell apart. RecommendationFeedback (line 242) needs a "logged-as-suggested" value, and the acceptance metric (line 342) must be redefined.
    *   The suggested styling must be very hard to miss, or users will log values they didn't notice.

### C2. Major. Data integrity built from six separate mutable records

*   **Where:** Sec 9 table, lines 235-242. Sec 9.1, line 246. Sec 9.2, lines 250-256. Sec 16, line 368.
*   **False compromise:** integrity rests on six separately stored concepts, plus rules for undo, correction, export, idempotency and audit. Every operation must keep all six consistent by hand.
*   **Gaps in the model:**
    *   The "session-level working plan" (line 246) is the central artifact but has no domain object.
    *   "Manually locked values" (line 90) have no field.
    *   Line 368 mentions an existing event/history model but doesn't build on it.
*   **Proposed transform** (Inversion: event sourcing on the existing event/history model):
    *   The prescription stays as immutable input.
    *   These become append-only events: RecommendationIssued (with snapshot), RecommendationResolved (accept, edit, reject, keep), SetLogged, SetCorrected and SetUndone.
    *   The working plan, the history view, the resume position and "planned vs suggested vs actual" become derived projections.
    *   The rules then follow mechanically:
        *   undo is a compensating event
        *   idempotency comes from the event ID
        *   export and restore copy the log
        *   correction keeps the audit trail by construction
    *   SetDraft goes in a separate, high-churn store outside the event log (Segmentation), so keystrokes never enter the log.
*   **Secondary liabilities:**
    *   the cost of rebuilding projections
    *   event payload versioning and migration
    *   larger exports
    *   debugging moves from reading rows to replaying events
    *   line 255 ("export pending draft state") must say whether drafts cross export, since they sit outside the log

### C3. Major. Traceability is deferred while the recommendations it would trace ship first

*   **Where:** Sec 6.3, line 180. Sec 9.2, line 251. AT-07 (P1), line 272. AT-14 (P2), line 279. M3 vs M5, lines 358-360. Sec 16, line 364. Sec 17, line 374.
*   **Contradiction:**
    *   Sec 9.2 and sec 17 require every past recommendation to be explainable.
    *   But the algorithm version and input snapshot (AT-14) are P2, while recommendations ship as P1 in M3 and M4.
    *   Recommendations issued before AT-14 can never be explained or replayed.
    *   The "validate with real logs" plan (lines 215 and 364) also loses its data.
*   **Proposed transform** (Extraction plus Preliminary Action):
    *   Write the engine as a pure, deterministic function, `recommend(snapshot) -> recommendation`, separate from UI timing.
    *   The three moments in 6.1 become one code path that differs only in its input snapshot.
    *   Storing the snapshot and version then costs almost nothing, so AT-14 moves to P1 alongside AT-07 (M3).
    *   Offline behaviour and replay-based validation come with it.
*   **Secondary liabilities:**
    *   snapshot storage grows with every set
    *   snapshot schema versioning
    *   the engine must not read hidden state (the clock, settings) from outside the snapshot

### C4. Major. M3 recommendations need history, but history is phased to M5

*   **Where:** Sec 6.1, line 156. Sec 6.2, lines 164-165. Sec 7.1, line 194. Sec 7.4, line 211. Sec 1.2, line 55. AT-12 (P2), line 277. Sec 15, M3 line 358 and M5 line 360. Sec 8, line 229.
*   **Contradiction:** M3 must produce initial suggestions, but history use (AT-12) arrives only in M5. Before M5, the engine has two options, and both break the spec:
    *   Use history anyway. That breaks the phasing, and it needs the sec 8 comparability checks, which are also slotted for M5.
    *   Use only readiness and RPE. That comes close to the non-goal at line 55. And with no history, 7.4 and line 312 say to show the original, so M3 would mostly suggest nothing.
*   **Proposed transform** (Segmentation):
    *   Split history into two parts:
        *   the previous comparable session plus the comparability checks, delivered in M3
        *   the recency-weighted 3-5 session window, delivered in M5
    *   State plainly what M3 suggests with no history: the original prescription only.
*   **Secondary liabilities:**
    *   The comparability logic (variation, equipment, units, working-set flag) moves onto the M3 critical path.
    *   Weighting may be built twice: a simple rule now, a tuned rule later.

### C5. Major. The tuning data can't exist until the feature ships, and the feature waits on tuning

*   **Where:** Sec 8, line 215. Sec 14, lines 342-343. Sec 14.1, line 350. Sec 16, line 364. Sec 17, line 378.
*   **False compromise:** the coefficients aren't to be set "until tested against real logs". But the only source of logs with RPE, readiness and recommendation outcomes is the feature itself.
*   **Biased signals:** acceptance and override rates (lines 342-343) are distorted by the recommendation shown. Line 343 admits it can't tell "poor logic" from "poor explanation".
*   **Proposed transform** (Blessing in Disguise plus Preliminary Action: shadow mode):
    *   From M2, when RPE capture ships, compute recommendations on the device but don't display them.
    *   Record each would-be suggestion, its snapshot and the actual outcome.
    *   Score candidate formulas offline by replaying these logs.
    *   This doesn't break "no silent changes", because nothing is displayed or applied.
*   **Secondary liabilities:**
    *   on-device compute and storage
    *   validating "against real logs" needs those logs off the device: consent, privacy and export plumbing in an offline-first app
    *   shadow data still reflects un-adapted training, so it is selection-biased

### C6. Major. A single RPE target for the session treats normal fatigue across sets as a deviation

*   **Where:** Sec 7.2, line 203. Sec 6.1, line 157. Sec 9 DailyWorkoutSettings, line 238. The expanded mockup ("Target RPE 7" for 3 straight sets).
*   **Contradiction:** line 203 asks for two things that conflict:
    *   An above-target RPE triggers a conservative suggestion.
    *   Normal fatigue across sets must not trigger a change.
    *   With one target per session (line 238), straight sets at a fixed load that drift RPE 7, 8, 9 are normal, yet sets 2 and 3 read as "above target". The spec gives the engine no way to tell drift from a real deviation.
*   **Proposed transform** (Dynamics):
    *   Express the target as a per-set expected band, derived from the prescription and the set index. Example: set 1 at 7 ±0.5, rising by about 0.5 to 1 per set.
    *   Trigger only on readings outside the band.
    *   Model the band explicitly: as an input in 6.2 and as data in sec 9.
*   **Secondary liabilities:**
    *   band calibration per exercise category (links to sec 16, line 365)
    *   harder one-line explanations
    *   less predictable behaviour at the band's edges

### C7. Major. User edits lock out future suggestions, and "eligible" is undefined

*   **Where:** Sec 4, line 90 ("manually locked values"). Sec 11, line 291. Sec 11.1, line 303. Sec 12, line 316. Sec 15 M4, line 359.
*   **False compromise:** respecting an edit appears to mean freezing that set out of reassessment. Example: a user pre-edits set 3 to 130 lb, then reports RPE 10 on set 2. The engine either stays silent about set 3 or overwrites the edit.
*   **Missing definition:** "eligible future set" is the main gate for AT-10, AT-11 and M4, but it is never defined, and it has no field in sec 9.
*   **Proposed transform** (Segmentation of value layers):
    *   The user-edited or locked value stays authoritative and is never overwritten.
    *   The engine may still attach a suggestion alongside it that changes nothing ("you set 130; suggested 120 based on set 2 RPE 10").
    *   Define eligibility as a rule: not logged, not voided, same exercise, after the current set.
    *   Add a lock/edit flag to the plan model.
*   **Secondary liabilities:**
    *   a third visual value state on a narrow row (sec 5.3, line 140; sec 13, line 327)
    *   more test cases

### C8. Major. Durability is hedged against a zero-data-loss target

*   **Where:** Sec 12, line 319 ("restore latest persisted draft or clearly disclose unsaved state"). Sec 9.3, line 260 ("when safe and feasible"). Sec 9.2, line 250. Sec 14, line 340 ("Zero lost entered values"). Sec 11.1, line 300. Sec 17, line 375.
*   **Contradiction:** the edge-case table accepts losing entered data as long as the loss is disclosed. The metric and the definition of done require zero loss.
*   **Proposed transform** (Beforehand Cushioning):
    *   Commit each field to the local draft store as it changes (debounced, about 300 ms), and also when the app goes to the background or another lifecycle event fires.
    *   Saved state then always matches what's on screen, minus the debounce window, so the "disclose unsaved state" branch becomes a fallback that almost never runs.
    *   Replace "when safe and feasible" with a named condition, for example "the prescription changed since the draft was saved".
*   **Secondary liabilities:**
    *   more writes and more battery use
    *   the debounce window is still a measurable, very small loss window, and the metric should state it

### C9. Major. Two interaction modes risk two copies of session state

*   **Where:** Sec 5, line 109. Sec 5.3, line 142. Sec 11.1, line 298. Sec 13, line 333.
*   **Issue:** Guided and Spreadsheet must switch "without losing state", keeping exact values and focus, but the doc never says whether they share one state model. If each keeps its own, every switch is a sync point and a P0 data-loss risk.
*   **Proposed transform** (Intermediary or Segmentation):
    *   One session state store holds the drafts, the working plan and the cursor.
    *   Both modes are views over that store and nothing more. A mode switch then swaps views and moves no state.
    *   State this as an architectural constraint for M1.
*   **Secondary liabilities:**
    *   An existing Guided mode with its own state needs refactoring before M1.
    *   The shared store becomes a single point of failure, so its tests matter more.

### C10. Nit. Readiness is collected but has no specified effect

*   **Where:** Sec 1.2, line 54. Sec 3, line 74. Sec 4.1, line 97. Sec 4.2, line 105. Sec 6.2, line 166. Sec 7.1, lines 192-199 (readiness absent).
*   **Issue:** the non-goal at line 54 rules out any upward effect, line 97 rules out mapping readiness to RPE, and 7.1 never says how readiness changes a suggestion. The user pays setup friction for an input that does nothing the spec defines.
*   **Proposed transform:** choose one and state it.
    *   **Option A:** a defined one-way effect. Low readiness may only lower the starting point or widen caution.
    *   **Option B** (Blessing in Disguise): capture readiness only as a variable for the F5 validation, and say so in the UI.
*   **Secondary liabilities:**
    *   Option A needs calibration.
    *   Option B means users may expect an effect that never happens.

### C11. Major. The pain safeguard has no input path

*   **Where:** Sec 7.3, line 207. Sec 12, line 321.
*   **Gap:** "user reports pain" appears nowhere else:
    *   not in the sec 5.2 columns (lines 127-132)
    *   not in the mockups
    *   not in the sec 9 objects (lines 237-242)
    *   not in the requirements (AT-01 to AT-14) or the sec 11.1 tests
    *   So a safety rule has no trigger.
*   **Proposed transform** (Blessing in Disguise):
    *   Add a discomfort flag at the RPE capture point that already exists after each set.
    *   The flag stops suggestions for that exercise in the engine.
    *   Add a requirement (P1, M2) and a regression test.
*   **Secondary liabilities:**
    *   another control on a crowded row
    *   careful wording, for liability
    *   a rule for how long the lockout lasts

### C12. Nit. "Reject" and "keep original" are inconsistent across the doc

*   **Where:** Sec 5.4 mockup (Accept / Edit / Keep original; no Reject), line 148. Sec 6.3, line 179. Sec 9, line 242. AT-08, line 273. Core decisions, line 30 (no Reject).
*   **Issue:** four actions are specified, but only three are shown. The difference between reject and keep original is undefined, yet the feedback record stores them separately, and the ambiguity leaks into the tuning data.
*   **Proposed transform:** either define the two, or merge them.
    *   Reject means "dismiss the suggestion, keep the current working plan".
    *   Keep original means "revert to the prescription".
    *   Then align the mockup, the table and the requirement.
*   **Secondary liabilities:** none significant.

### C13. Nit. The rounding direction for equipment increments is unspecified

*   **Where:** Sec 12, line 318. Sec 6.3, line 174. Sec 7.1, line 197.
*   **Issue:** "round only to a valid increment ... never exceed safe constraints" doesn't say which way to round. Rounding up can break the conservative intent, and no sec 9 object holds equipment increments.
*   **Proposed transform:**
    *   Round toward the conservative side: down for load, unless the user is below the rep range.
    *   Add an equipment-increment entity or setting to sec 9.
*   **Secondary liabilities:** systematic slight under-loading, which the rationale needs to disclose.

### Most important overall

F2 and F3 together remove most of the persistence and traceability rules, because the rules follow from one structure: an append-only event log plus a pure engine over snapshots. That structure reuses the event/history model the doc already mentions at line 368.
