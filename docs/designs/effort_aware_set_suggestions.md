# Effort-Aware Set Suggestions

*   **Author:** Jesse Ngolab
*   **Status:** Proposed
*   **Date:** 2026-11-27
*   **Source:** [Adaptive Training PRD](../Adaptive%20Training/adaptive_training_prd.md), converted from `PixelGrind_Adaptive_Training_PRD.pdf`. It's kept as source material and isn't edited.
*   **Review:** EGM review, Stages 5-8, on 2026-11-27. See the [consolidated report](../reviews/adaptive_training/consolidated_review_report.md) (action items A1-A30). The JBN-decisions are in [review_answers.md](../reviews/adaptive_training/review_answers.md), Q1-Q14, plus the scope decision "phased".
*   **Builds on:**
    *   [Epic 1 design](./epic1_import_and_offline_logging.md): the diary, the A5 unknown-event rule, and G5/G9.
    *   [Glance, Log, Put Down](./glance_log_put_down.md): the NOW card, drafts, the write path, Undo.
*   **Paths:**
    *   App source paths are relative to `ios/WorkoutApp/WorkoutApp/`.
    *   Test paths are relative to `ios/WorkoutApp/`.
    *   Doc paths are relative to the repo root.

--------------------------------------------------------------------------------

## Overview

PixelLift logs sets offline into an append-only diary on the phone. Today it records the weight and reps of each set, but not how hard the set felt. It suggests the weight from earlier in the session or from last time, and never suggests a change.

This design adds effort in two releases:

1.  **v0, Effort capture.** An optional RPE choice (6-10) on the NOW card, saved with the set. Last time's RPE is shown next to last time's weight. Programs that prescribe an RPE show it as a target. No new event types or fields: the diary's `Performed.rpe` field has existed since Epic 1.
2.  **v1, Readiness and heavier suggestions.** v1 is gated on v0 data.
    *   An optional readiness check (Low, Normal, High) when a workout starts.
    *   A "go heavier" pre-fill when last time's sets all reached the top of the rep range at a moderate RPE.
    *   A required pain flag that stops those suggestions for the exercise.

Both releases ship after the Epic 1 M5 gate (about 2026-12-08). Spreadsheet mode, the other half of the source PRD, is a separate decision (A1). It starts from making the existing All sets list editable inline. It isn't part of this design.

## The Problem

The author's own needs, from review question Q3 on 2026-11-27:

*   **B. Record how hard sets felt.** The app keeps weight and reps only. Two sessions with the same numbers can feel very different, and nothing records it. An RPE written down after the fact is guesswork.
*   **C. Account for how I feel before training.** On a bad day the app still suggests last time's weight and reps, and the lifter adjusts in their head.
*   **D. Know when to go heavier.** The app copies last time's weight forever. Deciding when to add weight is left to memory, or to the spreadsheet's 12-week roadmap sheet, which the app ignores (`glance_log_put_down.md:88`).

**What the evidence doesn't show yet.** The author's coach program prescribes neither weights nor RPE (`pixellift_rpg_concepts.md:241`). So there's no record yet of how the author's RPE behaves, and no basis for a "go heavier" rule.

That's why the release is phased:
*   v0 collects the data.
*   v1 is gated on that data (see "v1 gate").
*   Need A ("a set was harder than expected; should I go lighter?") wasn't reported, so no "go lighter" rule is designed.

**Why now.** v0 is a small, low-risk change to the logging screen. It can ship in the first build after the M5 gate, so the v1 gate data starts accumulating from the first post-gate session.

## Goals

*   **G1. Effort is saved with the set.** RPE is an optional choice (6, 7, 8, 9, 10) on the NOW card. Log saves it in `Performed.rpe`. Skipping it costs no tap.
    *   *Check:* unit tests on the write path; the UI test in Verification.
*   **G2. Effort is visible where the weight is decided.** The "From last time" line shows last time's RPE when there was one. A program's prescribed RPE shows as "Target RPE 8" (or "7-8").
*   **G3. Corrections keep effort.** Correcting a set in History keeps its RPE unless the lifter changes it. Today the correction writes `rpe: nil`, which would erase it (`Features/History/HistoryView.swift:180`).
*   **G4. The diary stays readable by the previous build** (Epic 1 G9). v0 adds no event type and no field. v1 adds only optional fields that older builds ignore.
*   **G5 (v1). Heavier suggestions are pre-filled, labelled, and never silent.** They're explained in one line, and pressing Log counts as acceptance. One tap restores last time's value.
*   **G6 (v1). Readiness and pain can only hold a suggestion back.** Low readiness, or a pain flag, removes the heavier suggestion. High readiness never adds one by itself.

## Non-Goals

*   **Suggesting a lighter weight.** Need A wasn't reported (Q3). Revisit it if the v0 data shows sets above RPE 9.5 on later sets. *Superseded where the lifter turns on a deload in a progression rule ([automated_progression.md](./automated_progression.md) Q5, JBN-decision 2026-12-04; not built).*
*   **Weighted history over 3-5 sessions, and comparability checks.** v1 uses last time only (Q10). The app keys history by exercise name and doesn't record variation, equipment or warm-up flags.
*   **Equipment increments as settings.** One fixed step: 5 lb or 2.5 kg (Q5). *Superseded for exercises with a progression rule, which has its own step ([automated_progression.md](./automated_progression.md) Q4, JBN-decision 2026-12-04; not built).*
*   **RIR as a stored value.** RIR is help text only: "RPE 8 ≈ 2 reps left" (Q12).
*   **Half-step RPE or RPE below 6** (Q14).
*   **Manual "recalculate", stored suggestion snapshots, algorithm versions, feedback records, a working-plan entity.** The suggestion is a pure function of the diary, so any past suggestion can be recomputed (Q6).
*   **Shadow mode.** Candidate rules are tested by replaying exported diaries (A22).
*   **Drafts across relaunch, or drafts in backups.** The glance-pass non-goal stands (Q11).
*   **Spreadsheet mode** (A1, Q2).
*   **Analytics.** The metric is computed from an exported diary.

## Supersedes

| Earlier decision | Where | Change | Reason |
| :--- | :--- | :--- | :--- |
| Non-goal: double progression, "it changes what gets prefilled, and therefore what gets saved" | `glance_log_put_down.md:88` | **v1 only:** a heavier weight may be pre-filled under the rule in "v1 heavier suggestion". | Need D (Q3). The risk named in the non-goal (a pre-fill changes what gets saved) is handled by the label, by Log-as-acceptance being visible, and by the one-tap restore. v1 is gated on v0 data. |
| Imported programs carry no weights; no prescribed loads | `epic1_import_and_offline_logging.md:951` | Unchanged. | The starting point stays "last time's weight". |

## Open Questions

None. Both were answered by the author on 2026-11-27:

1.  **How long the pain flag holds (v1):** for the rest of that session, and for the next session that contains the exercise. After that, suggestions can return without the lifter doing anything.
2.  **The v1 gate threshold:** at least 3 weeks after v0 ships, and at least 50 working sets with an RPE. Then the author reviews the exported diary before v1 starts.

## Critical User Journeys (CUJs)

### CUJ 1 (v0): Logging a set with effort

The lifter finishes set 2 of bench at 135 for 8. The NOW card shows 135 and 8, with "From last time: 135 × 8 · RPE 8" and a row of chips: 6 7 8 9 10. They tap 9, then Log.

*   The set is saved with `rpe: "9"`.
*   The Last logged line reads "Bench, set 2: 135 lb × 8 · RPE 9".
*   Had they not tapped a chip, Log would save the set with no RPE, exactly as today.

### CUJ 2 (v0): Fixing effort after training

In History, the lifter corrects set 2's reps from 8 to 7. The correction keeps RPE 9. The correction sheet shows the RPE chips with 9 selected, so it can be changed or cleared.

### CUJ 3 (v1): A heavier suggestion

Last time, all three bench sets were 135 × 8 (the top of the 6-8 range) at RPE 7, 8 and 8. Today's NOW card pre-fills set 1 with 140, labelled "Heavier: all sets reached 8 reps at RPE ≤ 8 last time", plus a button, "Use 135".

*   Log saves 140, which counts as accepting the suggestion.
*   Typing 137.5 saves that instead, which counts as an edit.
*   "Use 135" restores last time's weight.

### CUJ 4 (v1): A bad day

The lifter opens the workout and picks "Low" at the optional readiness check. No heavier suggestion appears today; set 1 shows 135 from last time. Skipping the check behaves like "Normal".

### CUJ 5 (v1): Pain

On set 2 of bench the lifter taps "Pain" next to the RPE chips, then Log. A neutral note appears once: "Heavier suggestions are off for bench. If pain continues, stop the exercise and get advice." There are no heavier suggestions for bench for the rest of this session or the next session with bench. After that, suggestions can return.

## Technical Plan (Architecture)

### Terms

*   **Diary, events, projections, the NOW card, drafts, Log, Undo:** as in the Epic 1 and glance designs.
*   **RPE:** rate of perceived exertion, 6-10, whole numbers. Saved as a decimal string in `Performed.rpe` ("8"), following that field's existing format.
*   **Target RPE:** the RPE a program prescribes for a set group, `Intensity::Rpe(Qty)` in `core/src/model.rs:241`. It's already exposed through the FFI (`ffi/src/types.rs:180`).
*   **Rep range:** `Target::Reps(Qty { lo, hi })` (`core/src/model.rs:219`).
*   **Last time:** the result of `EventStore.lastTime(exercise:setIndex:excluding:)` (`Storage/EventStore.swift:269`), the same source as today's weight pre-fill.
*   **Working set:** a set whose `setKind` is a working set, not a warm-up or extra set.
*   **Step:** 5 lb or 2.5 kg, depending on the lifter's unit.

### Decisions this plan is built on

| ID | Decision | From |
| :--- | :--- | :--- |
| Q1 | Split from spreadsheet mode; this design is written new, at v0 size | review_answers.md |
| Q3 | Needs B, C and D; not A | review_answers.md |
| Scope | Phased: v0 capture now; v1 readiness, heavier suggestions and pain later; no "go lighter" rule | review_answers.md |
| Q5 | Fixed step, rounding down | review_answers.md |
| Q6 | No new storage for suggestions; recompute from the diary | review_answers.md |
| Q7 | A pain flag is required before any heavier suggestion ships | review_answers.md |
| Q8 | Supersede `glance_log_put_down.md:88` for v1; everything ships after the M5 gate | review_answers.md |
| Q9 | Log counts as acceptance; one-tap restore | review_answers.md |
| Q10 | Last time only; readiness arrives in v1 | review_answers.md, scope decision |
| Q11 | Drafts stay in memory | review_answers.md |
| Q12 | RIR is help text only | review_answers.md |
| Q14 | Whole-number RPE 6-10, plus skip | review_answers.md |

### Overview of the parts

| Part | v0 | v1 |
| :--- | :--- | :--- |
| NOW card (`Features/Session/GuidedSetView.swift`) | RPE chips; RPE shown on the "From last time" line; target RPE label | Heavier pre-fill with a label and a "Use last time" button; Pain toggle |
| Drafts (`Domain/DraftBook.swift`) | Holds the selected RPE with the weight and reps | Same |
| Write path (Log, `SetProgress.shouldWrite`) | Writes `rpe` instead of `nil` | Writes the pain flag |
| History correction (`Features/History/HistoryView.swift`) | Keeps or edits `rpe` | Keeps the pain flag |
| Suggestion rule (`Domain/`, new pure file) | none | `HeavierSuggestion.compute(...)` |
| Session start | none | Optional readiness check, saved on `SessionStarted` |
| Diary schema (`Storage/Events.swift`) | **No change** | Two optional fields: `SessionStarted.readiness`, `Performed.pain` |
| Export, backup, restore | No change (the field already travels) | The new optional fields travel inside existing events |

### 1. v0: Capturing RPE

*   **Amendment, 2026-11-29 (JBN-decision): reps left, not RPE numbers.** Lifters see "How many more reps could you have done?" with the choices 0, 1, 2, 3 and 4+. The app saves RPE = 10 − reps left (4+ saves RPE 6), so `Performed.rpe`, the data and v1 don't change. Everywhere the lifter reads effort ("From last time", Last logged, History, the correction sheet) it shows reps left ("2 reps left"). A program's RPE target shows as "Aim: about 2 reps left". The goal is effort tracking without having to learn the RPE scale. The text below keeps the original RPE wording; read "chip 8" as "2 reps left". Code: `Domain/RepsLeft.swift`.
*   **Chips.** The NOW card gets a row of five chips, 6 to 10, below the reps field. At most one is selected, and tapping the selected chip clears it. They're large enough for one-handed use, at the platform's minimum touch target or bigger, and each has a VoiceOver label ("RPE 8, about 2 reps left").
*   **Draft.** The selection is held in the draft, like the typed weight and reps. It survives moving between sets and the Undo hold. Like any draft, it doesn't survive a relaunch (Q11).
*   **Log.** Log writes `Performed.rpe = "N"` when a chip is selected, and `nil` otherwise. Nothing else changes in the write path: the 700 ms duplicate guard (`SetProgress.shouldWrite`), the event IDs generated on the phone, and the Retry replay (`PendingRetry.log`) all stay. `PendingRetry.log` must carry the RPE, so a retried write saves the same value.
*   **Display.**
    *   The Last logged line adds " · RPE N" when present.
    *   The "From last time" line adds the last set's RPE when present.
    *   History rows show the RPE.
*   **Target RPE.** When the current set group has `Intensity::Rpe`, the card shows "Target RPE 8" (or "Target RPE 7-8"), with "≈ 2 reps left" as help text. It's for display only, in v0 and v1.
*   **Timed and distance sets.** No chips. RPE applies to sets with reps only.

### 2. v0: Corrections keep RPE

`HistoryView`'s correction currently builds a new `Performed` with `rpe: nil` (`Features/History/HistoryView.swift:180`). It must copy the existing `rpe` and show the chips with the current value selected, so the lifter can keep, change or clear it.

Undo voids the set as today. The voided set's RPE is restored into the draft along with its weight and reps, following the existing rule that restored Undo values are rebuilt from the voided set.

### 3. v1 gate

v1 starts only after the author reviews an exported diary, and finds both:
*   at least 3 weeks since v0 shipped
*   at least 50 working sets with an RPE (decided 2026-11-27)

The review checks that the heavier rule below would have fired at sensible times. To do that, it replays the rule over the exported diary in a unit test fixture. No shadow mode is needed.

### 4. v1: Readiness

> **Built 2026-11-29** (JBN-decision to build v1 now, without waiting for the data gate). The heavier rule needs saved reps-left values anyway, so it stays silent until there is data. Choices made for the build:
> * **Readiness storage:** the field on the session's first `SetLogged` (`SetLogged.readiness`), so the check can be answered after the session starts.
> * **Wording:** the reason uses reps left, for example "Heavier: every set last time reached 8 reps with 2+ reps left".
> * **Pain note:** it shows on the NOW card while that exercise is current for the rest of the session.
> * **Code:** `Domain/HeavierSuggestion.swift`; the readiness check, the Pain toggle and "Use 135" in `Features/Session/GuidedSetView.swift`; `Performed.pain` and `SetLogged.readiness` in `Storage/Events.swift`. Both fields are optional and left out of the JSON when empty, so existing payloads are byte-for-byte the same.

*   **The check.** When a planned session starts, a one-line prompt appears above the NOW card: "How do you feel today? Low · Normal · High · Skip". It never blocks logging. It disappears after the first choice, or after the first set is logged.
*   **Storage.** `SessionStarted` gains an optional field, `readiness: String?` ("low", "normal" or "high"). If the choice is made after `SessionStarted` is written, the app writes it with the session's first set instead, using a field of the same name on `SetLogged`'s session context. See "Schema changes and rollback", which pins down which form ships.
*   **Effect.** Low turns off heavier suggestions for the session. Normal, High and skipped have no effect, because High never adds a suggestion by itself (G6, source PRD non-goal at line 55).

### 5. v1: Heavier suggestion

`Domain/HeavierSuggestion.swift` holds a pure function. It reads only the diary projections and the program, and no clock or settings beyond the unit.

**Inputs:**
*   the exercise's rep range, from `Target::Reps`
*   the optional target RPE
*   the lifter's unit
*   last time's working sets of that exercise: weight, reps, RPE, pain
*   today's readiness
*   any pain flag on this exercise today or in its previous session

**The rule fires for set 1 of an exercise only when every condition holds:**
1.  The set group has a rep range `lo-hi`, with `hi` greater than `lo`. Fixed-rep sets, timed sets and AMRAP sets never fire.
2.  Last time, every working set of the exercise reached `hi` reps at the same weight.
3.  Every one of those sets has an RPE, and each is 8 or less. When the program prescribes a target RPE, the limit is the top of that target instead. Any missing RPE means no suggestion.
4.  Readiness today isn't Low.
5.  No pain flag on this exercise in this session or its previous session.

**Output:**
*   **The weight:** last time's weight plus one step (5 lb or 2.5 kg).
*   **The label:** "Heavier: all sets reached `hi` reps at RPE ≤ `limit` last time".
*   **Later sets:** sets 2 onward pre-fill from this session as today, so they follow whatever was logged for set 1.

**On the NOW card:**
*   The suggestion is a new case, `Suggestion.WeightSource.heavier(reason)` (`Features/Session/GuidedSetView.swift:37`), shown with the "suggested" styling and its label.
*   A typed draft always wins.
*   "Use 135" puts last time's weight into the draft.
*   Log saves whatever the card shows. There's no separate Accept.

**Recomputing.** Because the rule is pure and deterministic over the diary, any past suggestion can be recomputed. Rule changes ship with a code comment and a test fixture. No version is stored in the diary.

### 6. v1: Pain flag

*   **The control.** A "Pain" toggle next to the RPE chips. It's off by default and applies to the set being logged.
*   **Storage.** `Performed` gains an optional field, `pain: Bool?`, which is written only when true. Corrections keep it.
*   **Effect.** The heavier rule's condition 5: no heavier suggestion for that exercise for the rest of the session, or in the next session that contains it. After that, suggestions can return without the lifter doing anything. A neutral note shows once per session for that exercise. It gives no diagnosis.
*   **Copy.** "Heavier suggestions are off for <exercise>. If pain continues, stop the exercise and get advice."

### 7. Schema changes and rollback

**v0:** no schema change. `Performed.rpe` has existed since Epic 1. Older builds already decode it, and the backup contract already carries it inside the event payload.

**v1:** two optional, additive fields, `SessionStarted.readiness` (or its fallback on the first `SetLogged`) and `Performed.pain`.
*   An older build's `Codable` decoding ignores unknown keys. The diary stays readable (G9), and `currentSchemaVersion` stays 1.
*   **Known limit:** an older build that corrects a set re-encodes `Performed` without `pain`. That drops the flag on that set. It matters only if the lifter rolls back mid-week. The rollback check in Verification records it.
*   **Pick one form before v1 work starts:** a field on `SessionStarted` (needs the choice before the session starts), or a field on the first `SetLogged` (allows choosing after start). Both are additive.

### 8. Measuring

> **Tool (2026-11-29, removed 2026-12-02):** `scripts/effort-report.py` printed these measures from a diary export. It was removed because it copied the app's rules (JBN-decision: no second copy of an app rule). When there is tuning data, the report is rebuilt on the app's own code: a Swift test runner, or an in-app screen after the M7 gate.

From an exported diary, without analytics:
*   **v0:** the share of working sets with an RPE, per week.
*   **v1:**
    *   heavier suggestions shown: recomputed, as pre-fills
    *   logged unchanged vs. edited vs. restored to last time
    *   pain flags per 100 working sets, before and after v1

### 9. Risks and mitigations

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| A heavier pre-fill is logged without being noticed (v1) | A set saved at a weight the lifter didn't lift | The suggested styling plus the label; one-tap restore; Correct in History. The v1 gate review checks the logged-unchanged share. |
| A heavier suggestion contributes to injury (v1) | Harm | It's never more than one step. It needs top reps on every set at RPE ≤ 8. It's off on Low readiness or a pain flag. Missing RPE means no suggestion. No "go lighter" or other automatic change exists. |
| The RPE chips slow logging (v0) | Glance-and-log regresses | The chips are optional; skipping costs no tap. Set-logging time is checked in the M5-style real-use review after v0. |
| A correction erases RPE (v0) | Lost effort data | Section 2; a unit test asserts the correction keeps it. |
| Rollback drops the pain flag on corrected sets (v1) | One flag lost per corrected set | Recorded in section 7; checked in Verification. |
| The rule changes and old suggestions recompute differently (v1) | Past suggestions can't be reproduced exactly | Rule changes ship with a test fixture and a comment. If that's ever not enough, add a field after a review (Q6, option C). |
| Effort and pain data in backups | Health-related data leaves the phone in the Epic 1b backup | Backup is opt-in, family-only and uses Cognito identity. The privacy note for Epic 1b adds RPE, readiness and pain. Export files are the lifter's own. |

## Alternatives Considered

| Alternative | Why not |
| :--- | :--- |
| **The source PRD as written:** a recommendation engine with a daily target RPE, readiness, 3-5 session weighting, an accept/edit/reject card, snapshots, versioning, spreadsheet mode | No starting load (programs carry none). Six storage concepts duplicate the diary. It reverses three recorded non-goals. No problem statement. See the consolidated report, A1-A6. |
| **Readiness and heavier suggestions in the first release** | The rule would be tuned with no RPE data from this lifter. Rejected in the scope decision. |
| **Double progression without RPE** (top reps on all sets means add weight) | Ignores how hard the sets were. A grinding top-rep set would trigger the same jump as an easy one. Need B (record effort) would also go unmet. |
| **A daily target RPE that drives suggestions** | The author's program has no target RPE. A daily target adds a setup step, and conflicts with programs that do prescribe one (Z7). |
| **Suggesting lighter after a hard set** | Need A wasn't reported (Q3). |
| **An explicit Accept card for each suggestion** | One extra decision per suggested set, against glance-and-log. Reject vs. keep original was ambiguous to four reviewers (Q9). |
| **Storing an input snapshot for each suggestion** | New event types, backup growth and migration, for an explanation the pure rule can recompute (Q6). |

## Non-Functional Requirements

*   **Offline:** everything works with no network, as today.
*   **Performance:** the heavier rule runs once per NOW-card reload, over one exercise's last session. It adds no measurable delay; it's checked with the existing reload signpost.
*   **Accessibility:**
    *   The chips and the Pain toggle have VoiceOver labels and meet the minimum touch target.
    *   Suggested values are marked by a text label, not by color alone.
    *   Dynamic Type works.
*   **Privacy:** no new logging of weights, reps or RPE to the system log (`glance_log_put_down.md:402`).
*   **Rollback:**
    *   v0: a diary written by v0 opens in the previous build.
    *   v1: the same holds, with the limit in section 7.

## Detailed Implementation Plan

### Phases

| Phase | Scope | Starts | Exit |
| :--- | :--- | :--- | :--- |
| **v0** | Sections 1 and 2 | After the M5 gate passes (about 2026-12-08); `GuidedSetView.swift` and `HistoryView.swift` are writer files under the gate freeze | Unit and UI tests pass; rollback check passes; one week of the author's sessions with RPE recorded |
| **v1 gate** | Section 3 review | At least 3 weeks after v0, with at least 50 working sets with RPE | The author approves the rule against the replayed diary; the schema form in section 7 is chosen |
| **v1** | Sections 4-6 | After the gate | Unit and UI tests pass; rollback check, with the pain-flag limit recorded |

### Target Files to Create/Modify

**v0:**
*   `Features/Session/GuidedSetView.swift`:
    *   the RPE chips and the draft binding
    *   `rpe:` in the Log write (`:583`)
    *   the "From last time" and target RPE labels
    *   carrying `rpe` in `PendingRetry.log`
*   `Domain/DraftBook.swift`: an RPE value per set draft.
*   `Features/History/HistoryView.swift`: keep and edit `rpe` in corrections (`:180`); show RPE on rows.
*   The Last logged line's view (in `Features/Session/`): append " · RPE N".
*   `WorkoutAppTests/Features/Session/`: tests for writing and clearing RPE, Retry keeping it, and corrections keeping it.
*   `WorkoutAppUITests/Features/Session/SessionLoggingUITests.swift`: a test that logs with RPE, relaunches, and checks History shows it.

**v1** (the list is confirmed at the v1 gate):
*   `Domain/HeavierSuggestion.swift` (new), with table-driven tests in `WorkoutAppTests/Domain/`, including replaying a fixture diary.
*   `Features/Session/GuidedSetView.swift`: the `WeightSource.heavier` case, the label, the "Use last time" button and the Pain toggle.
*   `Storage/Events.swift`: the optional `readiness` and `pain` fields.
*   The readiness prompt (in `Features/Session/`).
*   `contracts/`: regenerate the golden upload and restore files with the new optional fields.

### Verification Plan

1.  **Unit tests:**
    *   RPE is written, cleared and retried.
    *   A correction keeps RPE.
    *   v1: the rule's truth table, covering each condition alone and the missing-RPE case.
    *   v1: Low readiness and pain suppress the suggestion.
    *   v1: older-build decoding of the new fields.
2.  **UI tests:** CUJ 1 and CUJ 2 for v0; CUJs 3-5 for v1.
3.  **Rollback check:** write a diary with the candidate build, and open it in the previous TestFlight build. Sets and RPE display, and nothing is corrupted. For v1, also note the pain-flag limit.
4.  **Real use:** after v0, one week of the author's sessions: RPE recorded, no data loss, and the diary check matches.
5.  **v1 gate review** (section 3).
