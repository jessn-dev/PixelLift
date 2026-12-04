# Glance, Log, Put Down: Pre-M5 Logging Pass

*   **Author:** Jesse Ngolab
*   **Status:** Proposed
*   **Date:** 2026-11-23
*   **Brief:** [concepts_brief.md](../reviews/glance/concepts_brief.md) (decisions D1–D8)
*   **Builds on:** [Epic 1 design](./epic1_import_and_offline_logging.md) (cited below as "Epic 1 design, <section> (`:line`)")
*   **Review:** EGM review Stages 5–9 on 2026-11-23. Findings were resolved with the author through `egm-resolve` on the same day; the decisions are recorded in [goldfish_review_report.md](../reviews/glance/goldfish_review_report.md) and [review_answers.md](../reviews/glance/review_answers.md).
*   **Paths:** app source paths are relative to `ios/WorkoutApp/WorkoutApp/`. Test and project paths, and the Detailed Implementation Plan's item headings, are relative to `ios/WorkoutApp/`. Doc paths and commands are relative to the repo root.

--------------------------------------------------------------------------------

## Overview

PixelLift is an iPhone workout log. It has a SwiftUI app over a Rust core and keeps an append-only diary of events on the phone. It makes no network calls. Epic 1 (import and offline logging) has milestones M1–M5. M1, M2 and M4 are done. M3 has one manual check left: a full session logged on the iPhone in airplane mode. M5 is the first TestFlight release.

This pass changes the Home screen, the session screen and History so that a lifter can do three things with one glance and one tap:

1.  **Glance:** see which workout is next, or which one is open, and how far through it they are.
2.  **Log:** record the weight and reps they actually did, separate from what the spreadsheet planned.
3.  **Put down:** lock the phone for a rest, knowing the set was saved, and fix it in one tap if it was wrong.

The pass ships in the first TestFlight build. The M5 gate needs about 2 weeks of the author's real sessions with no data loss, and that 2-week clock starts with this build (D1).

## The Problem

The author tested the app with the real program (`personal_program.xlsx`). The app saves each tapped set, but:

*   A successful save gets only a brief flash.
*   Draft loss is confirmed: typed values are wiped by other writes.
*   An unintended next-set save, or a duplicate save, is a risk identified in the code.

**The lifter cannot tell a set was saved.**

*   After **Log set**, the button turns green and reads "Saved ✓" for 1 second (`GuidedSetView.swift:177`, `:315-318`). At the same moment the card moves to the next set, and the lifter's thumb covers the button. The author never noticed the confirmation.
*   There is no haptic. A lifter who puts the phone down during a rest has no way to check later that the set was saved, other than leaving the session and opening History.
*   A wrong value can only be fixed in History, by a swipe that nothing on screen reveals.

**Two defects can write data the lifter did not enter.** These matter more than the display problems, because the M5 gate is "no data loss".

*   **Double tap (identified in code).** The card moves to the next set as soon as a set is saved, and the button stays active. A second tap within the flash saves the *next* set with prefilled values the lifter never entered. A faster tap may save the *same* set twice. The duplicate is hidden from the current-set display but counted in "sets logged" and "sets today".
*   **Typed values are wiped (confirmed).** Every write to the diary reloads the session screen and refills the weight and reps fields (`GuidedSetView.swift:117`, `:225`). Values typed but not yet saved are lost when anything else is written, for example an activity.

**Home answers the wrong question first.**

*   The three rings and the XP preview sit above the workout card (`HomeView.swift:43-47`). The card that says what to do next is below them.
*   While a session is open, the Resume card does not name the workout. The Next card for the same workout stays visible with a greyed-out Start button.
*   In the original screenshot, "20/21 sets today" sat next to "Start Wednesday" (from the author's test with the full program). It reads as one set left in an open session. It actually meant today's finished workout reached 20 of 21 sets, and Wednesday was the next workout. The count was right; the labels did not say what it counted.

**Words on screen mean more than one thing.**

*   "Week 2" on the Next card counts passes through the program rotation. "This week" counts the Monday–Sunday calendar week. "Week 1 3×15" is a note copied from the spreadsheet. All three can be on screen together and disagree.
*   The spreadsheet's note ("100 lb baseline; Week 1 3×15") sits directly under the rep target with no label. An outside reviewer read it as a second, conflicting target.
*   "+ Add set" opens a menu with warm-up and extra set. A lifter can mistake it for the button that saves the planned set.

**The proposed solution**, in one sentence per screen:

*   **Home:** one card comes first and depends on state: the open workout with Resume, today's completed workout, or the next workout in the program with Start. The rings move below it.
*   **Session:** the target is the headline. Log set gives a haptic and a "Last logged" line with Undo that stays until the next log. A guard stops a second tap from saving. Typed values survive other writes. A Skip set action lets the lifter drop a set on purpose.
*   **History:** tapping a set opens Correct, with a visible cue.
*   **Words:** a pass through the rotation is a "Cycle". "Week" means only the calendar week. The spreadsheet note is labelled "Program note".

## Goals

Each goal names its check.

*   **G1. One tap saves exactly one set.** A second tap within the 700 ms guard window (T2) saves nothing.
    *   *Check:* a UI test that double-taps Log set (`doubleTap()`) and asserts the count went up by exactly one and the next prescribed set is still pending; a unit test of `SetProgress.shouldWrite` in `SessionLogicTests`.
*   **G2. The save is confirmed without looking.** A success haptic fires when the set is written. A "Last logged" line, built from the saved record rather than the input fields, stays on the card until the next successful log or the end of the session.
    *   *Check:* CUJ 2.
*   **G3. A wrong set is one tap from fixed during the session.** Undo voids the exact saved record and reopens that set with its saved values. A draft typed for another set stays with that set.
    *   *Check:* CUJ 3 and the D4 acceptance test: log set 2 as 100 lb × 12, type a draft for set 3, lock the phone, unlock, Undo, correct set 2 to 100 lb × 11; the diary shows one active entry for set 2 and the set 3 draft is still there.
*   **G4. Typed values are never wiped by another write.** Prefill runs only when the current set changes, and never over a field the lifter edited or cleared.
    *   *Check:* `SessionLogicTests` (`DraftBook`): an intentionally blank field stays blank, a draft survives unrelated writes, and restoring one set keeps another set's draft; the manual on-device check.
*   **G5. Resume lands on the right set.** It opens the first pending set in plan order, except that an Undo correction in progress is kept, including across an app relaunch. A deliberately skipped set is passed over.
    *   *Check:* CUJ 1, CUJ 3 (out-of-order Undo, then relaunch), CUJ 4.
*   **G6. Home shows what to do next before anything else.** The card, the session header and the Sets today ring all count done prescribed sets the same way, through `SetProgress`.
    *   *Check:* CUJ 1, CUJ 7, `HomeFocusTests`.
*   **G7. Every label says what it counts.** "Cycle" for rotation passes, "This week" for the calendar week, "Program note" for spreadsheet text, and the wording in Technical Plan §6.
    *   *Check:* `TargetTextTests` for formatted targets and the reps caption; review of §6.
*   **G8. A saved value can be corrected after the workout.** Tapping a History row opens Correct. Correcting a done set leaves the session's set count unchanged. Correcting a skipped set to done adds one done set (E3).
    *   *Check:* CUJ 6 and the D7 acceptance test: correct a pulldown set from 100 lb × 21 to 100 lb × 12, reopen the app offline; the set shows 100 lb × 12 and the session's set count is unchanged.
*   **G9. The diary stays readable by the previous build.** No new event type, no change to `DiaryEvent.currentSchemaVersion`, no SwiftData schema change. The only format change is one optional key that an older build ignores.
    *   *Check:* the legacy and `reason` decode tests (item 22), and the rollback check in Verification.

## Non-Goals

*   **Double progression** ("add weight when all sets reach top reps", from the spreadsheet's 12-Week Roadmap sheet). It changes what gets prefilled, and therefore what gets saved.
*   **Using the baseline weight from the spreadsheet note.** The note is free text recording past performance, not a target.
*   **A rest-day state, or "Start early".** The rotation never reads the calendar. Both need planned weekdays (A10 in the Epic 1 design), deferred to PixelLift R1, the release after Epic 1b.
*   **Week-by-week targets.** The app keeps using the first week template only.
*   **Moving a set to another exercise, or adding a missed set to a finished session.** These change past counts. A separate decision after M5. The one exception is correcting a skipped set to done (G8, E3).
*   **Editing set notes, or correcting activities.** The app never lets the lifter type a set note.
*   **Hiding voided sets in History.** Undo leaves a struck-through row there.
*   **Undoing an Undo.** The diary has no event that reverses a void. The lifter logs the set again instead.
*   **Keeping typed drafts across an app relaunch.** Drafts are held in memory. If iOS closes the app, typed drafts are lost. Saved sets, the Last logged line and restored Undo values are rebuilt from the diary.
*   **Pixel-art styling outside the logo, and any change to XP rules.**
*   **Dropping any of the three rings or the XP preview.** The author uses all four.

## Open Questions

*   None.

## Critical User Journeys (CUJs)

### CUJ 1: Returning to an open workout

*   **Given:** a Full Body A session is open with 4 of 20 planned sets logged, and the app was closed (by the lifter or by iOS).
*   **When:** the lifter opens PixelLift.
*   **Then:** the first card on Home reads "Full Body A · Cycle 3 · Day 1 · 4 of 20 sets logged" with a **Resume** button, and no Next card is shown. Tapping Resume opens the first pending set in plan order. If the lifter did all three pulldown sets while the bench was taken, Resume opens Bench set 1.

### CUJ 2: Logging a set that differed from the plan

*   **Given:** the card shows Lat pulldown, Set 2 of 3, "Target 12–15 reps", weight 100 with "From this session" underneath, reps 12 with "Suggested · low end of target".
*   **When:** the lifter changes reps to 14 and taps **Log set** once (or twice by accident).
*   **Then:** the phone gives a success haptic, exactly one set is saved, and the card moves to set 3. Above it: "Last logged · Lat pulldown, set 2 · 100 lb × 14 · **Undo**". The target still reads "Target 12–15 reps". The line is still there after a 90-second rest with the phone locked.

### CUJ 3: Fixing the last set during a rest

*   **Given:** set 2 was logged as 100 lb × 12, and the lifter has typed a draft for set 3.
*   **When:** the lifter taps **Undo**.
*   **Then:** set 2 reopens with 100 and 12 in the fields, marked "Restored". The lifter changes 12 to 11 and logs it. The card returns to set 3 with the draft as typed. The diary has one active entry for set 2 (100 lb × 11). If the lifter had done the pulldown sets out of order (Bench set 1 still pending) and the app is closed before re-logging, Resume opens Lat pulldown set 2 again, with 100 and 12 and "Restored", not Bench set 1.

### CUJ 4: Dropping a set on purpose

*   **Given:** the lifter's shoulder hurts during bench press, with set 3 still pending.
*   **When:** the lifter opens All sets and taps **Skip set** on Bench set 3.
*   **Then:** the row shows "Skipped", the card moves on, and Resume no longer returns to it. When the session ends, Home shows "Today's completed workout · Full Body A · 19 of 20 sets logged · 1 skipped".

### CUJ 5: Reopening offline

*   **Given:** sets were logged, undone and skipped in airplane mode.
*   **When:** the app is force-quit and reopened.
*   **Then:** each set appears exactly once with its saved values, voided sets are not counted, and the session resumes at the right set (CUJ 1, CUJ 3).

### CUJ 6: Correcting the diary after training

*   **Given:** a finished workout has a pulldown set saved as 100 lb × 21.
*   **When:** the lifter opens it in History, taps the row (which shows a pencil icon), changes 21 to 12, and saves.
*   **Then:** the set shows 100 lb × 12 after reopening the app offline, and the session's set count is unchanged. Save stays disabled while the reps field is blank or not a whole number.

### CUJ 7: Home after training

*   **Given:** the lifter finished Full Body A today with 19 of 20 sets.
*   **When:** they open Home.
*   **Then:** the first card reads "Today's completed workout · Full Body A · 19 of 20 sets logged". Below it, the card headed "Next in your program" shows "Wednesday · Full Body B" and "Cycle 3 · Day 2", with **Start**.

### CUJ 8: Home after a week away

*   **Given:** the next workout is Cycle 3 · Day 2, and no session was logged in the current calendar week.
*   **When:** the lifter opens Home.
*   **Then:** the "Next in your program" card reads "Cycle 3 · Day 2", and This week reads "0 of 3 workouts".

## Technical Plan (Architecture)

Nothing in this pass touches the Rust core, the FFI or the parser.

### Terms

The Epic 1 design defines the diary, `EventRecord`, projections and `SetView` (Technical Plan, event table), the rotation, its wrap and the `week` counter (rotation rules), and warm-up and extra sets. This design adds:

*   **Slot:** one exercise line of a program day (`SlotRefValue`: `block`, `slot`).
*   **Prescribed set:** a planned set of a slot, as opposed to a warm-up or extra set.
*   **Covered:** a planned set that has a non-voided prescribed `SetView`, done or skipped.
*   **Added exercise:** an exercise added during a session, not in the plan.
*   **XP preview:** the attendance-only level and XP shown under the rings.

### Decisions this plan is built on

| # | Decision | Source |
| --- | --- | --- |
| D1 | The M5 2-week clock starts with the first TestFlight build. | brief |
| D2 | The whole pass goes into that one build. | brief |
| D3 | "Sets today" keeps its count. New card labels: "4 of 20 sets logged" (active), "Today's completed workout" (finished). | brief |
| D4 | After Log set: haptic plus a Last logged line with Undo until the next log. Undo voids the exact record and restores its values. Drafts stay with their set. Extra-set ids stay stable; the screen numbers extras 1, 2, 3. | brief |
| D5 | Resume opens the first pending set in plan order, except an Undo correction in progress. Skip set in All sets. | brief |
| D6 | A rotation pass is a "Cycle". "Week" means only the calendar week. Week template stays 0. | brief |
| D7 | A typo fix means correcting weight, reps or duration. Tapping a History row opens Correct. | brief |
| D8 | On-screen wording. §6 of this document is the complete wording table. | brief, updated by E5 |
| T1 | An Undo correction is remembered by an optional `reason: "undo"` key on `SetVoided`, read back from the diary. | drafting |
| T2 | The double-tap guard is a 700 ms lock plus a freshness check inside `logSet`. | drafting |
| T3 | Suggested and typed values look the same. The weight shows its source; reps show "Suggested" (or "Suggested · low end of target") while prefilled and untouched. | drafting, updated in review |
| T4 | A `session` log category plus an automatic launch check comparing the diary with the projections. | drafting, fixed in review (E2) |
| E1 | The Undo hold is kept across a relaunch and completed (only prescribed sets, newest void decides, values rebuilt). | review |
| E2 | The launch diary check stays automatic: a main-actor snapshot, a background comparison, a mismatch report per check, Rebuild in all builds. | review |
| E3 | Skipped sets can be corrected; "timed" comes from the set's planned target. If it cannot be resolved, Correct is disabled with an explanation. | review, mechanism set in round 2 |
| E4 | G6 is narrowed to one counting rule. | review |
| E5 | The Next card is headed "Next in your program" and shows the full sheet label. | review |
| E6 | The clock rule is file-based, proven by SHA-256 checksums in the CHANGELOG. | review |

### Overview of the parts

```text
┌───────────────────────────── Domain (logic, unit-tested) ─────────────────────────────┐
│ SetProgress  done / skipped / plan counts; working-set rule; shared plan lookup        │
│ HomeFocus    which card Home shows first (active / completed today / next)             │
│ DayLabel     strips a leading weekday ("Wednesday · ") for title-only places           │
│ UndoHold     finds an Undo correction in progress from session sets and voids          │
│ DraftBook    per-field drafts over suggestions (edit, clear, commit, restore)          │
└───────────────────────────────────────────────────────────────────────────────────────┘
          ▲                         ▲                              ▲
┌─────────┴──────────────────┐ ┌────┴────────────────────────┐ ┌───┴──────────────────────┐
│ SessionScreen (Log set,    │ │ HomeView  focus card, rings │ │ HistoryView  tap Correct │
│  lock, drafts, Last logged,│ │ RootView  "+" Resume label  │ │ SettingsView check rows, │
│  Undo, hold, Retry)        │ │                             │ │  Rebuild (all builds)    │
│ SessionListView  Skip set  │ │                             │ │                          │
└─────────┬──────────────────┘ └─────────────────────────────┘ └──────────────────────────┘
          │ append(event)  (unchanged signature)
          ▼
┌──────────────── Storage ───────────────┐
│ EventStore.append  one save per batch  │──► Log.session (after save, ids only)
│ Events: TargetEvent.reason (optional)  │
│ Projector (unchanged rules)            │
│ DiaryCheck  snapshot + pure fold       │
└────────────────────────────────────────┘
```

### 1. Saving a set: the write path

**`append` is unchanged.** Undo takes the record id from `SetView.eventId`, which the Projector sets to the `EventRecord.id` (`Projector.swift:81`). `lastEventId()` is removed, because nothing calls it and it can return the wrong record.

**Log set sequence** for a planned set:

```text
tap Log set
  │
  ├─ locked ? ──yes──► reject; Log.session "tap ignored by the lock"
  │
  ├─ locked = true                       (before the write starts)
  ├─ capture the payload: session id, exact set target, and the values shown
  │  on screen (draft ?? suggestion, per field)
  ├─ signpost interval begins
  ├─ in one main-actor step with no await:
  │    re-read store.sets(in: session); SetProgress.shouldWrite(...) ?
  │      no ──► no write; replay success haptic; Log.session "duplicate set
  │             blocked"; unlock after 700 ms
  │      yes ─► append(.setLogged(captured payload))
  ├─ append throws ──► .error haptic, red save-error state, unlock immediately,
  │                    keep the draft, pendingRetry = captured payload
  ▼ success
  .success haptic
  remove this set's draft
  reload: NOW moves on; Last logged shows the saved record (the signpost interval
  ends when the new event id is published with Last logged, even if the text is
  identical)
  unlock 700 ms after the save completed
```

*   The 700 ms lock covers an accidental double tap. It does not prove intent: a tap after the lock saves the next set. That set gets its own haptic and Last logged line, so it is visible and one tap from Undo (Risks).
*   The lock also disables the "+ Warm-up or extra set" menu and Skip. Warm-up and extra sets have no planned slot, so the freshness check cannot catch them; the lock is their only guard.
*   Today `append` runs synchronously on the main actor, so a second tap cannot be handled during the save. Locking before the write keeps the guard correct if the save ever moves off the main actor.
*   The haptic uses SwiftUI's `.sensoryFeedback`, triggered by counters that go up on each outcome. iOS 17 (the app's minimum) supports it. No haptic code exists in the app today.
*   The 1-second green "Saved ✓" flash is removed. The Last logged line replaces it.

**Retry.** Every action that writes from this screen (Log set, warm-up, extra set, Undo, Skip, activity, finish) captures its full payload at the initial tap: the session id, the exact set or Undo or Skip target, and the values shown on screen. If the write fails, that captured payload becomes `pendingRetry`. The error and Retry row sits outside the NOW card (so it also shows when every planned set is covered) and is hidden while `pendingRetry` is nil. Retry replays only the captured action, never re-reading the fields. Before writing, it re-checks that the action still applies (for example, that the set is still uncovered, or that the Undo target is not already voided). On failure it keeps `pendingRetry`; on success it clears it, and a successful Retry of finish dismisses the screen. Today Retry always saves the current set as prescribed (`GuidedSetView.swift:174`), whatever failed.

### 2. Typed values: drafts and captions

Today `reload()` calls `prefill()` after every write (`GuidedSetView.swift:225`), which wipes typed values.

*   Each set on screen may have a **draft** holding what the lifter changed, field by field. Drafts are kept in a `DraftBook` keyed by `NowItem.draftKey` (`PlannedSet.id` for a planned set, `adhoc:<name>` for an added exercise).
*   Each field in a draft is `nil` (untouched: show the suggestion), `""` (the lifter cleared it: stay blank until they type), or the typed or restored text.
*   **Suggestions** live in a `Suggestion` state (weight, weight source with its date, reps, and whether reps came from a reps target's low end). They are recomputed on every reload and whenever the NOW set changes, outside the view body, never during rendering. Drafts override them field by field, so a reload can refresh suggestions without touching anything the lifter typed or cleared (G4). After an added-exercise log, the refreshed suggestion prefills the next set from the set just logged, as today.
*   A prescribed or ad-hoc log that commits removes that set's draft. A warm-up or extra log keeps it. A failed write keeps it.
*   Drafts live in view state only. If iOS ends the app, typed drafts are lost (Non-Goal). The diary, the Last logged line and restored Undo values are rebuilt from storage.

**Captions** are derived from the suggestion and whether the field has a draft value:

*   **Weight:** "From this session" or "From last time · Nov 16" (from that set's `loggedAt`) while the weight field is untouched. Weight prefill sources stay as today: this session's last set of the exercise, otherwise `lastTime` (`EventStore.swift:179`).
*   **Reps:** "Suggested · low end of target" while reps are untouched and were prefilled from a reps target's low end (12 from 12–15). "Suggested" while reps (or seconds) are untouched and were prefilled another way: from the previous set for total-reps, failure or no-target sets, or from a seconds target's low end. No caption once the lifter edits or clears the field.

### 3. Undo and the Undo hold

**The Last logged line** is derived from storage on every reload:

*   It shows the newest non-voided set of the open session by `loggedAt`, built with the existing `describe(_ s: SetView)` (`GuidedSetView.swift:240-248`): "Last logged · Lat pulldown, set 2 · 100 lb × 12". The set number is 1-based. The weight is in the display unit. A timed set shows "· 45 sec". A set with no weight shows reps only. A warm-up shows "Warm-up" and an extra set "Extra set 1" in place of "set N". A skip shows "· Skipped".
*   It survives a relaunch and shows a value corrected from History. An activity or a failed save does not change it, because neither adds a set.
*   It is hidden while any Undo-marked `SetVoided` of the session is newer (by `seq`) than the session's newest `SetLogged`. This is derived from the diary on every reload, so it survives leaving the session and relaunching. A later History void does not bring the line back; only a new log does. So Undo only ever reaches the set just saved. It covers Undo of any workout set. It is also hidden when the session is finished.

**Undo** appends `SetVoided` for the line's `SetView.eventId`. For a workout set (prescribed, warm-up or extra), the payload carries `reason: "undo"`. History's Void and `ActivityVoided` carry no reason.

*   **Prescribed set:** after the void commits, the active selection (a picked set) is cleared and NOW becomes that planned set (the hold, below). A failed Undo keeps the selection and all drafts. If the voided entry has values, the fields show them, converted to the display unit as prefill does (`GuidedSetView.swift:256-257`), with the banner "Restored · edit and log again". If it was a skip, the fields show normal prefill and no "Restored" banner.
*   **Warm-up or extra set:** Undo only voids. NOW does not change.
*   Drafts for other sets are not touched.

**The `reason` key.** `TargetEvent`, the shared payload of `SetVoided` and `ActivityVoided`, gains `reason: String?` with an explicit `nil` default. `currentSchemaVersion` does not change. The synthesized encoder leaves out a nil optional, so History voids and activity voids are byte-for-byte unchanged. An older build decodes the payload and ignores the extra key, because `DiaryJSON.decoder()` sets only key and date strategies (`Storage/JSON.swift:25-37`) and Swift's synthesized decoding skips unknown keys. A payload without the key (every void written so far) decodes with `reason == nil`.

**The Undo hold rule** (`UndoHold`, a pure function, fed by two store queries: the session's voids and the session's newest `SetLogged` `seq`):

*   The newest `SetVoided` of the open session, ordered by `EventRecord.seq`, decides. A hold exists when that void is newer (by `seq`) than the session's newest `SetLogged` (the highest `seq` among the session's set records, voided ones included), has `reason == VoidReason.undo.rawValue`, targets a prescribed `SetView`, and that set's planned slot and set index are not covered.
*   A History void written after an Undo void is newer, carries no reason, and so cancels the hold (the Last logged line stays hidden until a new log, as above).
*   `EventRecord` has no session id, so the query reads the most recent `SetVoided` records (newest first, `scanLimit` 50), decodes each through `DiaryEvent.decode`, and keeps those whose target `SetView` belongs to this session. If none of the session's voids is within the scan, there is no hold, and Resume falls back to plan order. Both the hold and the Last logged visibility are derived from this one result.
*   **Precedence for NOW:** an added exercise in progress, then a set picked in All sets, then the hold, then the first pending set in plan order.
*   **Decided (JBN-decision 2026-12-04, option C):** the pick, and the continuation it moves to after its set is logged (since 2026-11-29), is saved per session on the iPhone (`PickMemory`, screen state in `UserDefaults`, not a diary entry). It comes back when the session screen is rebuilt or the app relaunches, and it is forgotten on Undo of a prescribed set and on Finish. Reason: TestFlight build 9 feedback, where after squat set 1, NOW went back to bench press set 3 because the pick was lost. D5 and Alternative K stand: with no pick, Resume still opens the first pending set in plan order.
*   **A pick only suppresses the hold while the pick is active.** Clearing the pick releases the suppression. A pick is cleared when its set is logged or skipped (today's rule at `GuidedSetView.swift:224`), and when a prescribed Undo commits. Logging or skipping any set also ends the hold through the diary.
*   **After a relaunch,** the hold is rebuilt from the diary, and the restored values are rebuilt from the voided `SetView`, which keeps its values (`Projector.swift:89` only sets `voided = true`). A pick is not remembered across a relaunch. **Accepted difference from brief D5** (JBN-decision): D5 says a pick ends the hold; here a pick only suppresses it while active, and after a relaunch Resume returns to the correction.

### 4. Skip set and the counting rules

**Skip** is an action on each pending row in All sets (`SessionListView`). It builds the same `SetLogged` as the prescribed branch (`GuidedSetView.swift:297-305`), including `prescriptionSnapshot`, with `Performed(reps: nil, load: nil, unit: <current unit>, durationSeconds: nil, distance: nil, rpe: nil, status: .skipped, note: nil)`. It uses the same lock sequence as Log set. Only after the event commits does it fire the success haptic and clear that set's draft. A failed Skip keeps the draft and sets `pendingRetry`. The All sets sheet stays open.

`SetSequence.isLogged` (`SetSequence.swift:95-99`) already counts a skipped set as covered, so Resume passes over it with no change.

**`SetProgress`** holds the status-aware rules:

| Function | Rule | Used by |
| --- | --- | --- |
| `shouldWrite(planned, kind:, logged:)` | false only for a prescribed set that is already covered | the freshness check in `logSet` and Skip |
| `isDone(planned, in:)` | a non-voided prescribed `SetView` for the slot and set index with status `done` | counts |
| `progress(plan:logged:)` | done count, skipped count, plan count | active card, completed card, session header |
| `isWorking(set)` | not voided, not a warm-up, status `done` | WeekStats session qualification, XPPreview |
| `plan(versionId:dayIndex:cache:in:)` | the planned sets for a version and day, decoding each program once per computation | WeekStats, SessionScreen, Home |

*   A skipped set is covered for Resume, and is excluded from logged-set counts, working-set qualification and XP.
*   `WeekStats` (`:35`, `:49`) and `XPPreview` (`:67-68`) use `isWorking` and `isDone`.
*   "Sets today" keeps its current rule (D3), now counting `done` only.
*   The session header uses `progress` for program sessions ("4 of 20 sets logged") and keeps "N sets logged" for free sessions, which have no plan (N = non-voided sets excluding warm-ups). The plan computation duplicated at `WeekStats.swift:51-55` and `GuidedSetView.swift:216-220` moves into `SetProgress.plan`.

### 5. Home

**The three rings and the XP preview.** Home has three rings and, separately, the XP preview line:

*   **Workouts:** finished program sessions with at least 3 working sets this calendar week, out of the program's planned days.
*   **Sets today:** done prescribed sets of the program sessions started today, out of their planned sets. With no session today, out of the next day's plan.
*   **Activity:** activity minutes this calendar week, out of the weekly goal.
*   **XP preview:** level and XP from attendance.

Their formulas stay the same, except that skipped sets no longer count as sets (Sets today, Workouts qualification, XP).

**`HomeFocus`** is a pure function that picks the first card:

| State | First card | Next card |
| --- | --- | --- |
| A program session is open | "Full Body A · Cycle 3 · Day 1 · 4 of 20 sets logged", button **Resume** | hidden |
| A free session is open | "Free session", button **Resume** | hidden |
| The latest program session that started today is finished, none open | heading line "Today's completed workout", then "Full Body A · 19 of 20 sets logged (· 1 skipped)" | shown below it |
| Otherwise | none (the Next card is first) | first |
| No active program version | the existing "No program yet" card | none |

*   **"Today"** is the calendar-day window `[start of day, start of next day)` from the same calendar `WeekStats` uses (`Calendar.current`), applied to `startedAt`. A session that starts at 23:30 and finishes after midnight belongs to the day it started.
*   With two program sessions in one day, the completed card shows the latest one and the Sets today ring counts both. Both use `SetProgress`, so each number is defined (G6).
*   A missing cycle or day number leaves out its "Cycle N" or "Day N" segment; a missing day label shows "Workout".
*   Card order becomes: focus card, Next card (if shown), unfinished imports, rings and XP preview, This week, Recent sessions. Today the rings come first (`HomeView.swift:43-52`).
*   **Next card:** heading "Next in your program". First line: the sheet's day label in full ("Wednesday · Full Body B", or "Day A" as is). Second line: "Cycle 3 · Day 2". Button **Start**. The heading frames the weekday as part of the program's label, not a due date.
*   **Title only** (without a leading weekday) on the active card, the completed card and the "+" menu: "Full Body A", "Resume Full Body A". `DayLabel` strips a recognised English weekday at the start of the label plus its separator (" · ", ":" or " - ", the separators the importer recognises in day headings; Epic 1 design, parser rules). Any other label ("Day A", "Push day") is left as is.
*   History and Recent sessions keep showing the full sheet label, as today.
*   "Week \(rotation.week)" (`HomeView.swift:145`) becomes "Cycle \(rotation.week)". The stored `week` field keeps its name.
*   **Recompute pause:** Home stays alive under the session screen. Its recompute pauses while Home's navigation stack is covered, and runs once when Home is visible again if the store revision changed. The Recent sessions "All" link (History) and session links (`SessionDetailView`, which can Void and Correct) move onto Home's navigation path as routes, so the same rule applies while they are open.
*   The tab bar "+" dialog (`RootView.swift:47-52`) shows "Resume Full Body A" as its first item while a session is open, in place of "Start next day".

### 6. Session screen wording

This section is the complete D8 wording table for every screen this pass changes.

| Where | Wording |
| --- | --- |
| Session header | "4 of 20 sets logged" (program session); "N sets logged" (free session) |
| Set chip | "Set 2 of 3" |
| Target headline: reps range | "Target 12–15 reps" (en dash) |
| Target headline: single value | "Target 10 reps" |
| Target: total reps | "Exercise target · 50 reps total" |
| Target: seconds | "Target 30–45 sec" |
| Target: failure | "To failure" |
| Target: no target | "No target in your sheet" |
| Target: distance | "Target 400 m", with the parsed unit (m, km, ft, yd, mi) |
| Target: unparsed text | "Sheet says: <text>" |
| Drop set | "Drop set · Target 8–10 reps" |
| Weight caption | "From this session" / "From last time · Nov 16" / none |
| Reps caption | "Suggested · low end of target" / "Suggested" / none |
| Spreadsheet note | "Program note: 100 lb baseline; Week 1 3×15" |
| Main button | "Log set" |
| After a save | "Last logged · Lat pulldown, set 2 · 100 lb × 12 · Undo" (formats in §3) |
| After Undo | "Restored · edit and log again" |
| Add-set menu | "+ Warm-up or extra set", items "Warm-up set" and "Extra set" |
| All sets | action "Skip set"; row shows "Skipped" |
| Home: active card | "Full Body A · Cycle 3 · Day 1 · 4 of 20 sets logged", button "Resume"; free session: "Free session", "Resume" |
| Home: completed card | heading "Today's completed workout", then "Full Body A · 19 of 20 sets logged · 1 skipped" |
| Home: Next card | heading "Next in your program", then the full sheet label, then "Cycle 3 · Day 2", button "Start"; link "Program" |
| Tab bar "+" | first item "Resume Full Body A" / "Resume free session" / "Start next day" |
| History | "· cycle 2"; pencil icon labelled "Edit"; Correct disabled for an unresolvable skipped set: "Can't correct: the original target is no longer available." |
| Program screen | "starts at Day 1 when this cycle ends"; chip "next cycle" |
| Settings › Data | "Check diary now"; "Share mismatch reports"; "Rebuild projections"; mismatch row "Diary and screens disagree: N missing from screens, M extra on screens"; failure row "Check failed (error <domain> <code>)" |
| Rebuild confirmation | "A mismatch report was saved. Rebuild the screens from the diary? Your diary is not changed." / "The mismatch report could not be saved (error <domain> <code>). Export the diary before rebuilding?" / "Rebuild the screens from the diary? Your diary is not changed." |

*   `PlannedSet.describe` (`SetSequence.swift:30-41`) produces the target strings. The All sets list, the Next line and the Program screen chips (`ProgramDetailView.swift:80`) use the same function, so they change too. One wording everywhere is intended.
*   The separate "Last time" line (`GuidedSetView.swift:161-165`) is replaced by the weight caption.
*   Extra sets are numbered 1, 2, 3 on screen among the non-voided extras of a slot. The stored `setIndex` does not change (D4).

### 7. History

*   Tapping a non-voided set row opens Correct. Each row shows a pencil icon as the edit cue. Swipe actions stay.
*   **Save rule** (the same in CUJ 6, here, in the History plan item and in the D7 UI test): Save stays disabled while the reps field (or seconds, for a timed set) is blank or not a whole number of 0 or more, or while a non-blank weight makes `Weight(text:unit:)` return nil or is not a finite number. A blank weight is allowed (bodyweight).
*   **Skipped sets** can be corrected (E3). A skip has no duration, so "timed" comes from the set's planned target: `SetProgress.plan` for the original session's `versionId` and `dayIndex`, matched by slot and set index (`PlannedSet.isTimed`). If no planned set matches, the skipped row stays visible, and Correct is disabled with "Can't correct: the original target is no longer available." Saving writes status `done`, so the session gains one done set.
*   The session row shows "· cycle N" (`HistoryView.swift:18`).

### 8. Diagnostics

**`Log.session`** is a new category in `Support/Log.swift`, with one owner per event:

*   `EventStore.append` logs each event **after `context.save()` succeeds**. For `SetLogged`: record id, slot (`block`, `slot`), set index, kind, status. For `SetVoided`: record id, target id, reason, plus slot, set index and kind from the target `SetView`.
*   In its `catch`, `EventStore.append` logs **"save failed"** with the session id, the set position (slot, set index, kind; omitted for a batch with no set event) and a safe error code: the error's domain and numeric code, never its message text. This replaces today's `Log.db.error(String(describing: error))` (`EventStore.swift:76`), which prints the whole error.
*   `SessionScreen` logs actions that reached the guard and were rejected: "duplicate set blocked" and "tap ignored by the lock". A tap on a disabled button may never reach the guard, so a missing line does not prove there was no tap.
*   No weights, reps or exercise names. This extends the rule at `Log.swift:3-4` (coach text and weights) to reps and exercise names.
*   iOS keeps unified logs for a limited time that depends on log volume; there is no fixed retention. To collect them, connect the iPhone to Console.app or take a sysdiagnose soon after a suspected problem. The lasting gate evidence is the diary export plus the mismatch report files.

**Signpost.** An `OSSignposter` interval starts when the guard accepts a Log set tap. `SessionScreen` notes `lastLogged?.eventId` before the write; the interval ends at the first reload that publishes Last logged with a different (new) event id, even if the displayed text is identical. It gives a repeatable timing in Instruments. Rendering can happen after the interval ends, so the on-screen check in Verification is still needed.

**`DiaryCheck`** runs once after every launch (Epic 1 ships to TestFlight only, so there is no build-type detection):

*   **Snapshot on the main actor:** one pass fetches `(type, schemaVersion, id, payload)` for every `EventRecord` and the ids of non-voided `SetView` rows. Both reads happen in the same main-actor turn, so a save cannot land between them.
*   **Comparison in the background:** a detached task runs the pure fold on those Sendable values. A `SetLogged` adds its record id. A `SetVoided` removes its target. Other types and `.unknown` events are ignored. It compares the result with the screen ids. Membership only; corrections are not compared.
*   **Result:** `DiaryCheckStatus` (`@Observable`, `Support/DiaryCheckStatus.swift`) holds `.consistent(setCount)`, `.mismatch(missingFromScreens:extraOnScreens:)` or `.failed(domain:code:)`, together with the store revision the snapshot was taken at. A result is **current** only while that revision equals the store's revision; any later write makes it stale. A mismatch is logged at `.error` with both counts. Payloads the fold cannot decode are skipped and counted in the log line.
*   **Mismatch report:** on a mismatch, the check writes `Application Support/DiaryCheck/<UTC timestamp>-<8-char UUID>.json` (for example `2026-12-09T07-41-03Z-3f9a1c2e.json`), holding the date, both counts and the record ids missing from or extra on the screens. Ids only. Unique names keep every report. Reports stay after a rebuild and can be shared from Settings.
*   **Settings › Data:** an always-visible **Check diary now** row runs the same check and shows its state ("Checking…", "Match · 412 sets", or the mismatch or failure row) with the time it ran. A stale result is shown as "Out of date: run again". On a mismatch, a red row reads "Diary and screens disagree: N missing from screens, M extra on screens". A failed check shows a grey row "Check failed (error <domain> <code>)". **Share mismatch reports** (a `ShareLink` over the report files) appears in the mismatch row and in the Data section whenever report files exist.
*   **Rebuild projections** moves out of `#if DEBUG` (`SettingsView.swift:59-65`) into a "Data" section, so it exists in TestFlight builds. Its confirmation reads "A mismatch report was saved. Rebuild the screens from the diary? Your diary is not changed." only after the report write succeeded. If the write failed, it reads "The mismatch report could not be saved (error <domain> <code>). Export the diary before rebuilding?" Without a mismatch, it reads "Rebuild the screens from the diary? Your diary is not changed."
*   **Tests:** the automatic check is suppressed in every XCTest run (when `XCTestConfigurationFilePath` is set, or `-reset-store` is passed). A test that verifies the launch wiring passes `-enable-diary-check` to turn it back on.
*   **What it cannot see:** a wrong set written to the diary. The lock, the freshness check and the guard log lines cover that.

### 9. Release build and the clock rule

*   The debug fixtures (`DebugFixtures/personal_program.xlsx`, `broken_program.xlsx`) are excluded from the Release configuration (Epic 1 design, Phases (`:996`, `:1155`)). Debug builds keep them for the UI tests.
*   **Clock rule (E6):** after the first TestFlight upload, any change to a protected path (`Storage/`, `core/`, `ffi/`) or to a confirmed writer or builder file restarts the 2-week clock. A layout-only edit in one of them also restarts it.
*   **Confirmed writer/builder files today:** `GuidedSetView.swift`, `HistoryView.swift`, `HomeView.swift`, `SettingsView.swift`, `ProgramDetailView.swift`, `ReviewView.swift` and `DebugFixtureLoader.swift`. The starting point is `grep -rl 'store.append(' ios/WorkoutApp/WorkoutApp`. That literal search can miss event construction and helper calls, so each upload also reviews new and changed files (below).
*   **Proof without git:** at each upload, record in that TestFlight build's CHANGELOG entry:
    1.  a checksum inventory of every Swift source file (`find ios/WorkoutApp -name '*.swift' -exec shasum -a 256 {} +`), plus the Rust files under `core/` and `ffi/`;
    2.  the list of confirmed writer/builder files for that build.

    Comparing with the previous build's inventory shows every new or changed file. Each one is reviewed for event construction, helper calls into a writer, and writes the literal search misses; any that write join the confirmed list. The restart rule applies to the protected paths and the confirmed files. Earlier inventories stay in the CHANGELOG. No git is used until Epic 1 ends.

### 10. Risks and mitigations

1.  **A tap after the 700 ms lock saves the next set.** Mitigation: its own haptic and Last logged line make it visible, and Undo is one tap away.
2.  **Home recomputes after writes.** Mitigation: paused while Home is covered (§5). Target: the Epic 1 "show as saved within 100 ms" (Epic 1 design, NFR Performance (`:784`)). The signpost measures when the Last logged state is published; the on-screen confirmation is verified on the iPhone before upload.
3.  **Rollback to the previous build.** It ignores `status`, so it shows skipped sets as empty working sets in counts and History (display only; the diary is unchanged). It ignores the `reason` key, so it treats Undo voids as ordinary voids. Mitigation: decode tests (item 22) and the rollback check in Verification.
4.  **iOS ending the app loses typed drafts** (Non-Goals). Restored Undo values are not lost: they are rebuilt from the voided set.
5.  **The launch check's cost grows with the diary:** about 200 events after the 2-week gate, about 5,000 a year. Mitigation: only the snapshot fetch runs on the main actor; the comparison runs in the background. The snapshot fetch is included when measuring launch cost at the gate.
6.  **Logs expire.** Mitigation: the diary export and the mismatch report files (shared from Settings) are the lasting evidence.
7.  **A new event-writing file can be missed by the confirmed list.** Mitigation: the full Swift source checksum inventory at each upload shows every new or changed file, and each is reviewed for writes (§9).

## Alternatives Considered

Three groups: scope and timing, behaviour, and technical choices. Author rejections link the brief or name the decision in this document. Rejections made in the brainstorm review link the brief's Analysis section.

### Scope and timing

#### Alternative A: Start the 2-week clock from dev-build sessions

*   **Pros:** sessions already logged on dev builds count toward the gate.
*   **Cons:** the write-path fixes in this pass would reset the clock, so the days logged before them only test code that is about to change.
*   **Reason for Rejection:** Rejected by author ([brief D1](../reviews/glance/concepts_brief.md)): no TestFlight build has shipped (`CHANGELOG.md:6`), so starting at the first TestFlight build costs no time and tests the code that ships.

#### Alternative B: Ship only the write-path fixes before M5

*   **Pros:** the smallest change before the gate, and an earlier first upload.
*   **Cons:** Home and the labels would change during or after the gate, in a second build.
*   **Reason for Rejection:** Rejected by author ([brief D2](../reviews/glance/concepts_brief.md)): with the clock starting at the first TestFlight build, one build restarts nothing. It delays the first upload by the size of this pass, which the author accepts.

#### Alternative C: Double progression ("add weight when all sets reach top reps")

*   **Pros:** matches the rule in the spreadsheet's 12-Week Roadmap sheet; weights would go up automatically.
*   **Cons:** it changes prefill, and so the saved values, during the data-loss gate.
*   **Reason for Rejection:** Rejected by author ([brief, Alternatives](../reviews/glance/concepts_brief.md)): the gain can wait until after the gate.

#### Alternative D: Use the baseline weight from the spreadsheet note

*   **Pros:** the weight field would not be empty on a first session.
*   **Cons:** the note ("100 lb baseline; Week 1 3×15") is free text recording past performance. Parsing it would make an unreliable value look like a target.
*   **Reason for Rejection:** Rejected by author ([brief, Alternatives](../reviews/glance/concepts_brief.md)): the note is history, not a target.

#### Alternative E: A rest-day state, planned weekdays, or "Start early" on Home

*   **Pros:** Home could tell a training day from a rest day.
*   **Cons:** the rotation never reads the calendar (`Rotation.swift:3-4`). These need planned weekdays (A10).
*   **Reason for Rejection:** Rejected by author ([brief, Alternatives](../reviews/glance/concepts_brief.md)): A10 is deferred to PixelLift R1.

#### Alternative F: Drop or merge ring metrics so the workout card dominates

*   **Pros:** a shorter Home screen.
*   **Cons:** removes numbers the author checks.
*   **Reason for Rejection:** Rejected by author ([brief, Alternatives](../reviews/glance/concepts_brief.md)): the author looks at all four. They move below the focus card instead.

#### Alternative G: Pixel-art styling for the new card or message

*   **Pros:** gives PixelLift personality on Home.
*   **Cons:** conflicts with the dark glass style chosen for Epic 1 (`CHANGELOG.md`, 2026-11-22, visual design).
*   **Reason for Rejection:** Rejected by author ([brief, Alternatives](../reviews/glance/concepts_brief.md)): pixel art stays on the logo only.

### Behaviour

#### Alternative H: Switch "sets today" to the next day's 0/N once a session ends

*   **Pros:** the ring always points forward.
*   **Cons:** hides today's result right after training. "0/20" reads as a quota the lifter is behind on.
*   **Reason for Rejection:** Rejected by author ([brief D3](../reviews/glance/concepts_brief.md)): the count stays; the completed card's label says what it counts.

#### Alternative I: A 5-second "Set saved" message

*   **Pros:** no permanent line on the card.
*   **Cons:** a lifter who puts the phone down during a rest never sees it.
*   **Reason for Rejection:** Rejected by author ([brief D4](../reviews/glance/concepts_brief.md)): the line stays until the next successful log or the end of the session.

#### Alternative J: Delay the write about 5 s so Undo can cancel it

*   **Pros:** Undo would leave no voided row in the diary.
*   **Cons:** a set is not saved for 5 s. If the app is closed in that window, the set is lost, which is what the M5 gate tests.
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): it breaks offline durability. Voided rows are accepted.

#### Alternative K: Resume at the set after the last one logged

*   **Pros:** a deliberately dropped set does not keep coming back.
*   **Cons:** silently skips sets done out of order, and Undo needs a special case.
*   **Reason for Rejection:** Rejected by author ([brief D5](../reviews/glance/concepts_brief.md)): plan order plus an explicit Skip set covers both cases.

#### Alternative L: Keep "Week" for the rotation counter

*   **Pros:** no label changes.
*   **Cons:** "Week 3" on the Next card next to "This week 0/3" and the spreadsheet's "Week 1" means three different things on one screen.
*   **Reason for Rejection:** Rejected by author ([brief D6](../reviews/glance/concepts_brief.md)): a rotation pass is a "Cycle".

#### Alternative M: Tap-to-edit on the Last logged line

*   **Pros:** fixes a wrong value with a `SetCorrected` instead of a void plus a new log.
*   **Cons:** two ways to fix the same set in the same place.
*   **Reason for Rejection:** Rejected by author ([brief D7](../reviews/glance/concepts_brief.md)): Undo covers corrections during the session.

#### Alternative N: "Add missed set" to a finished session

*   **Pros:** covers a forgotten set.
*   **Cons:** writes to finished sessions and changes past counts and XP.
*   **Reason for Rejection:** Rejected by author for this pass ([brief D7](../reviews/glance/concepts_brief.md)): deferred to a decision after M5.

#### Alternative O: "Set saved · 100 lb × 12" or "Just logged · Set 2"

*   **Pros:** "Set saved" is shorter.
*   **Cons:** once the card has moved on, neither names the exercise, so the lifter cannot tell what Undo will remove.
*   **Reason for Rejection:** Rejected by author ([brief D8](../reviews/glance/concepts_brief.md)): "Last logged · Lat pulldown, set 2" identifies the Undo target. "To failure" keeps the sheet's own instruction instead of "As many reps as you can".

#### Alternative P: Cut the Undo hold across a relaunch

*   **Pros:** removes the `reason` key, `UndoHold` and its two store queries; Undo reuses the pick override and plan order handles a relaunch.
*   **Cons:** after a relaunch, Resume goes to the first pending set in plan order, not to the correction, and the restored values are gone.
*   **Reason for Rejection:** Rejected by author (E1, this document): D5 asks that Resume return to the correction after a relaunch.

#### Alternative Q: No Correct on skipped rows

*   **Pros:** no timed hint needed; past counts never change.
*   **Cons:** a skip cannot be turned into a done set after the session.
*   **Reason for Rejection:** Rejected by author (E3, this document): the lifter may have done the set after all.

#### Alternative R: Keep G6 as written by sharing the card's and ring's session set

*   **Pros:** the card and the ring always show the same number.
*   **Cons:** needs a multi-session case in `HomeFocus`, and the card cannot name one workout when there are two.
*   **Reason for Rejection:** Rejected by author (E4, this document): two program sessions in one day is rare; one counting rule is enough.

#### Alternative S: Reorder or keep the sheet label on every card

*   **Pros:** "Full Body B · Wednesday" (title first) or the full label everywhere is consistent.
*   **Cons:** either order of the weekday can read as a due date. A full label on the active card ("Monday · Full Body A" on a Thursday) reads as "started on Monday".
*   **Reason for Rejection:** Rejected by author (E5, this document): the heading "Next in your program" explains the full label on the Next card; title only elsewhere.

### Technical choices

#### Alternative T: Store the void reason on `SetView`

*   **Pros:** the Undo hold is a plain projection query.
*   **Cons:** needs `SchemaV2` and a SwiftData migration. Migrations only run forward, so an older build cannot open the migrated store, which breaks the rollback rule (Epic 1 design, NFR Rollout and rollback (`:789-790`)).
*   **Reason for Rejection:** Rejected by author (T1, this document): a key on the void event gives the same result with no migration.

#### Alternative U: Keep the Undo hold in `UserDefaults`

*   **Pros:** no change to the diary format.
*   **Cons:** a second place that holds state. The hold is lost if the app dies between the void and the key write, on restoring an export mid-session, or on reinstall.
*   **Reason for Rejection:** Rejected by author (T1, this document): the diary stays the only source of truth.

#### Alternative V: A new `SetUndone` event type, or an idempotency key on `SetLogged`

*   **Pros:** explicit in the diary.
*   **Cons:** an older build decodes a new event type as `.unknown` (`Events.swift:197`) and breaks rollback.
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): `SetVoided` with an optional key does the job.

#### Alternative W: Undo through `lastEventId()`

*   **Pros:** no extra lookup.
*   **Cons:** it returns the newest record of any type (`EventStore.swift:86`), which can be an activity or an automatic `VersionActivated`.
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): Undo uses `SetView.eventId`, which is always the voided set's own record id.

#### Alternative X: Hold the card until the finger lifts

*   **Pros:** nothing changes under the thumb.
*   **Cons:** SwiftUI's `Button` does not report finger lift; VoiceOver and Switch Control have no touch events and need a timer fallback anyway. Each set takes until the finger lifts, plus about 700 ms, to advance.
*   **Reason for Rejection:** Rejected by author (T2, this document): a fixed lock with the freshness check is simpler and works with assistive input.

#### Alternative Y: A time-only lock with no freshness check

*   **Pros:** one flag.
*   **Cons:** the lock alone cannot stop a tap on a screen that has not reloaded from saving the same set twice.
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): the pair covers a repeat of the same set and taps within 700 ms. It does not cover a tap after 700 ms (Risks).

#### Alternative Z: Dim suggested values until edited

*   **Pros:** an untouched suggestion looks different from a typed value.
*   **Cons:** needs a contrast check on dark glass; dim values can read as empty, which leads to retyping correct values.
*   **Reason for Rejection:** Rejected by author (T3, this document): same style, with a weight source caption and a "Suggested" reps caption instead.

#### Alternative AA: Empty fields with the suggestion as placeholder text

*   **Pros:** no confusion between suggested and entered values.
*   **Cons:** typing both values on every set.
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): one-tap logging is kept.

#### Alternative AB: A manual "Check diary" button instead of the launch check

*   **Pros:** no launch cost and no launch wiring.
*   **Cons:** runs only when the lifter remembers; a projection bug can go unseen.
*   **Reason for Rejection:** Rejected by author (E2, this document): the automatic check is kept, fixed to snapshot on the main actor and compare in the background.

#### Alternative AC: A local git commit at upload to prove the clock rule

*   **Pros:** a diff shows every changed file, including new ones.
*   **Cons:** starts git history before Epic 1 is finished, against the project rule.
*   **Reason for Rejection:** Rejected by author (E6, this document): SHA-256 manifests in the CHANGELOG.

#### Alternative AD: Rebuild the tab bar "+" menu

*   **Pros:** a menu designed around session state.
*   **Cons:** all four actions already exist (`RootView.swift:47-52`).
*   **Reason for Rejection:** Rejected in the brainstorm review ([brief, Analysis](../reviews/glance/concepts_brief.md)): only the "Resume" label is needed.

--------------------------------------------------------------------------------

## Non-Functional Requirements

*   **Data safety (the M5 gate).** Rollback rule (Epic 1 design, NFR Rollout and rollback (`:789-790`)): data written by a newer build must open read-only in an older build, never be corrupted. This pass adds no event type and does not change `DiaryEvent.currentSchemaVersion` or the SwiftData schema (`SchemaV1`). The only format change is the optional `reason` key, which an older build ignores. The rule is checked with a diary written by the candidate build (Verification); the decode tests cover one part of that check.
*   **Privacy.** `Log.session`, the mismatch reports and the signpost carry ids, positions, counts and error codes only. This pass extends the rule at `Log.swift:3-4` to reps and exercise names.
*   **Performance.** The Log set path adds one fetch (the freshness check) to the existing save. Target: Last logged on screen within 100 ms (Epic 1 design, NFR Performance (`:784`)), measured with the signpost and confirmed on the iPhone. The launch check's main-actor snapshot fetch is measured at launch.
*   **Accessibility.** The lock uses the disabled state. The haptic is not the only confirmation; the Last logged line is text and is read by VoiceOver. The History pencil icon has the accessibility label "Edit". During the 700 ms lock, VoiceOver should announce Log set as unavailable (dimmed), and the button must be activatable again afterwards; this is checked on the device and the observed wording recorded.
*   **Rollout and rollback.** First TestFlight build. Rollback is by expiring the build in App Store Connect.

### Additional Resources

*   [concepts_brief.md](../reviews/glance/concepts_brief.md): brainstorm brief, decisions D1–D8.
*   [Epic 1 design](./epic1_import_and_offline_logging.md): diary, rotation, rollback and performance rules.
*   Review reports in [docs/reviews/glance/](../reviews/glance/): `zoom_out_report.md`, `comprehension_report.md`, `critic_report.md`, `intermediate_zoom_out_report.md`, `implementation_readiness_report.md` (and `_round2`), `goldfish_review_report.md` (and `_round2`), `review_answers.md` (and `_round2`).

### Future Improvements

*   **Add a missed set, or move a set to another exercise, in a finished session** (after M5).
*   **Double progression** from the 12-Week Roadmap (Alternative C).
*   **Hide undone rows in History,** possible because Undo voids carry `reason: "undo"`.
*   **Week-by-week targets** once the importer builds more than one week template.
*   **Planned weekdays (A10)** for a rest-day state and "Start early" (PixelLift R1).
*   **Incremental XP counting.** `XPPreview` still scans the full set history when Home refreshes. Revisit if returning to Home becomes noticeably slow.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Phases

Each phase ends with a successful Debug build and its named tests passing. The app, test and UI-test folders are synchronized folders in the project (`project.xcproj`, `"kind": "folder"`), so new files join their target automatically. If a new file needs explicit target membership, add it in the phase that first builds that file.

| Phase | Items | Tests that must pass |
| --- | --- | --- |
| P1 Storage and support | 1, 2, 3 | existing suite; `UndoHoldTests` (Decoding, Store) |
| P2 Domain | 4–11 | `UndoHoldTests` (Pure rule); `SetProgressTests`; `HomeFocusTests`; `TargetTextTests`; `SessionLogicTests` |
| P3 Session screen and All sets | 12, 13 | `SessionLoggingUITests` (double tap, D4 acceptance, Undo then relaunch) |
| P4 Home, Root, Program, History, Settings (Rebuild part) | 14–17, 18 (Rebuild part) | `WorkoutAppUITests` (force-quit); `SessionLoggingUITests` (Skip, D7 acceptance, Home after a session) |
| P5 Launch check | 18 (check part), 19, 20, 21 | `DiaryCheckTests`; `SessionLoggingUITests` (launch wiring) |
| P6 Project file and docs | 30, 31, 32 | Release fixture check (Verification) |

**Isolation:** the app target defaults to MainActor (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`); the test targets have no default isolation. `SetProgress`, `HomeFocus` and `EventStore.sessionVoids` are main-actor because they read `@Model` objects. `UndoHold.find`, `DayLabel`, `DraftBook` and the `DiaryCheck` fold are `nonisolated` pure code over plain values. New unit tests use Swift Testing; UI tests stay on XCTest. Mark a suite `@MainActor` when it creates `@Model` objects or calls main-actor types, as `ProjectorTests` does.

### Target Files to Create/Modify

#### 1. `WorkoutApp/Support/Log.swift` (Modify) · P1

*   **Proposed Changes:**
    *   Add `static let session = Logger(subsystem: subsystem, category: "session")`. Callers use `.notice` for events and `.error` for failures and mismatches. Interpolated values are ids, integers, enum raw values and error domain/code, marked `privacy: .public`.
    *   Add `static let signposter = OSSignposter(subsystem: subsystem, category: "session")`.
*   **Why:** T4, §8.

#### 2. `WorkoutApp/Storage/Events.swift` (Modify) · P1

*   **Proposed Changes:**
    *   In `TargetEvent` (`:87-89`), add `var reason: String? = nil`. Keep the memberwise initializer, so `TargetEvent(targetEventId: s.eventId)` at `HistoryView.swift:55`, `:70` and `ProjectorTests.swift:20` compiles unchanged.
    *   Add `nonisolated enum VoidReason: String, Sendable { case undo }`.
    *   No custom `encode(to:)`: the synthesized one uses `encodeIfPresent`, so a nil `reason` writes no key (asserted in item 22).
    *   `currentSchemaVersion` does not change.
*   **Why:** T1, E1.

#### 3. `WorkoutApp/Storage/EventStore.swift` (Modify) · P1

*   **Proposed Changes:**
    *   `append` keeps its signature.
    *   Remove `lastEventId()` (`:86-90`).
    *   After `context.save()` succeeds, log each event through `Log.session` with the two field lists in §8.
    *   In the `catch` (`:74-78`), replace `Log.db.error(String(describing: error))` with a `Log.session.error` "save failed" line: the batch's session id (from the first `SetLogged`/`SetVoided`/`ActivityLogged`/`SessionFinished` in the batch), the set position when the batch has a set event, and `(error as NSError).domain` and `.code`.
    *   Add `func sessionVoids(sessionId: UUID, scanLimit: Int = 50) throws -> [(seq: Int, id: UUID, reason: String?, target: UUID)]`: fetches `EventRecord` where `type == "SetVoided"`, sorted by `seq` descending, with `fetchLimit = scanLimit`; decodes each through `DiaryEvent.decode(type:schemaVersion:payload:)` (`Events.swift:196`); keeps those whose target `SetView` has this `sessionId`. `id` is the void's `EventRecord.id`.
    *   Add `func newestSetLoggedSeq(sessionId: UUID) throws -> Int?`: the highest `EventRecord.seq` among the `eventId`s of the session's `SetView` rows, voided rows included.
*   **Why:** E1 hold and Last logged visibility, §8 logging.

#### 4. `WorkoutApp/Domain/SetProgress.swift` (Create) · P2

*   **Proposed Changes:** `enum SetProgress` (main-actor) with:
    *   `static func shouldWrite(_ p: PlannedSet, kind: SetKind, logged: [SetView]) -> Bool`: false only when `kind == .prescribed` and `SetSequence.isLogged(p, in: logged)`. `logSet` and Skip call it on freshly read sets in the same main-actor step as `append`, with no `await` between.
    *   `static func isDone(_ p: PlannedSet, in logged: [SetView]) -> Bool`
    *   `static func progress(plan: [PlannedSet], logged: [SetView]) -> (done: Int, skipped: Int, total: Int)`
    *   `static func isWorking(_ s: SetView) -> Bool`: not voided, kind not warm-up, status `done`.
    *   `static func plan(versionId: UUID?, dayIndex: Int?, cache: inout [UUID: Program], in ctx: ModelContext) throws -> [PlannedSet]`. `cache` holds decoded programs per version for one computation. Replaces `WeekStats.swift:51-55` and `GuidedSetView.swift:216-220`.
*   **Why:** D3, D5, G1, G6, E3.

#### 5. `WorkoutApp/Domain/SetSequence.swift` (Modify) · P2

*   **Proposed Changes:**
    *   `isLogged` (`:95-99`) is unchanged; it already counts a skipped set as covered.
    *   Add `static func now(plan: [PlannedSet], logged: [SetView], picked: PlannedSet?, hold: PlannedSet?) -> PlannedSet?`: `picked` if not logged, then `hold`, then the first set not `isLogged`. The added exercise (`adHoc`) is checked before this by the caller. The Next line (today `nowAndNext.next`) is computed from the plan with NOW removed.
    *   `PlannedSet.describe` (`:30-41`) produces the §6 target strings. Ranges use an en dash (U+2013). `targetText` gives "Drop set · Target 8–10 reps" for drop sets.
    *   Add `static func repsSuggestionIsTargetLow(_ p: PlannedSet) -> Bool`: true only for a `.reps` target. A `.seconds` target gives false, so it shows "Suggested".
*   **Why:** D5, D8, T3.

#### 6. `WorkoutApp/Domain/UndoHold.swift` (Create) · P2

*   **Proposed Changes:** `nonisolated enum UndoHold` with:
    *   `static func find(newestLoggedSeq: Int?, voids: [(seq: Int, id: UUID, reason: String?, target: UUID)], targetKind: (UUID) -> SetKind?, targetPlanned: (UUID) -> PlannedSet?, isCovered: (PlannedSet) -> Bool) -> (planned: PlannedSet, voidId: UUID, targetId: UUID)?`. Take the void with the highest `seq`. A hold exists if its `seq` is above `newestLoggedSeq`, its `reason == VoidReason.undo.rawValue`, its target kind is `.prescribed`, its target maps to a planned set (by `slotRef` and `setIndex`), and that planned set is not covered.
    *   `static func hidesLastLogged(newestLoggedSeq: Int?, voids: ...) -> Bool`: true when any void with `reason == VoidReason.undo.rawValue` has a `seq` above `newestLoggedSeq`.
*   **Why:** E1, MJ-3.

#### 7. `WorkoutApp/Domain/HomeFocus.swift` (Create) · P2

*   **Proposed Changes:** main-actor `enum HomeFocus: Equatable`:
    *   `case active(title: String, cycle: Int?, dayNumber: Int?, done: Int, total: Int)`, `case activeFree`, `case completedToday(title: String, done: Int, total: Int, skipped: Int)`, `case next`, `case noProgram`.
    *   `static func compute(openSession: SessionView?, latestFinishedProgramSession: SessionView?, dayStart: Date, nextDayStart: Date, progress: (SessionView) -> (done: Int, skipped: Int, total: Int), hasActiveVersion: Bool) -> HomeFocus`.
    *   Order: an open program session → `.active` (title = `DayLabel.title(session.dayLabel ?? "Workout")`, cycle = `SessionView.week`, dayNumber = `dayIndex.map { $0 + 1 }`); an open free session → `.activeFree`; `latestFinishedProgramSession` with `dayStart <= startedAt < nextDayStart` → `.completedToday`; an active version → `.next`; else `.noProgram`.
    *   The caller computes `dayStart` and `nextDayStart` with `Calendar.current`, the calendar `WeekStats` uses.
*   **Why:** D3, E4, G6.

#### 8. `WorkoutApp/Domain/DayLabel.swift` (Create) · P2

*   **Proposed Changes:** `nonisolated enum DayLabel` with `static func title(_ label: String) -> String`. If the label starts with an English weekday name (case-insensitive) followed by " · ", ":" or " - ", return the rest, trimmed. Otherwise return the label unchanged.
*   **Why:** E5.

#### 9. `WorkoutApp/Domain/DraftBook.swift` (Create) · P2

*   **Proposed Changes:** `nonisolated struct DraftBook` holding `[String: FieldDraft]`, where `FieldDraft { var weight: String?; var reps: String? }` (`nil` untouched, `""` cleared):
    *   `func value(for key: String, field: Field, suggestion: String) -> String` (draft value if non-nil, including `""`; otherwise the suggestion).
    *   `func isTouched(key:field:) -> Bool` (drives the captions).
    *   `mutating func edit(key:field:text:)`, `clear(key:field:)` (stores `""`), `restore(key:weight:reps:)`.
    *   `mutating func commit(key:kind:)`: removes the draft for a prescribed or ad-hoc log; keeps it for a warm-up or extra log.
*   **Why:** G3, G4, testable drafts (MJ-7).

#### 10. `WorkoutApp/Domain/WeekStats.swift` (Modify) · P2

*   **Proposed Changes:** `working` (`:35`) uses `SetProgress.isWorking`. `setsToday` (`:49`) counts prescribed sets with status `done`. The plan lookup (`:51-55`) uses `SetProgress.plan`. Otherwise unchanged (D3).
*   **Why:** D3, D5.

#### 11. `WorkoutApp/Domain/XPPreview.swift` (Modify) · P2

*   **Proposed Changes:** the working-set count (`:67-68`) uses `SetProgress.isWorking`.
*   **Why:** a skipped set earns no XP.

#### 12. `WorkoutApp/Features/Session/GuidedSetView.swift` (Modify) · P3

The view type in this file is `SessionScreen`.

*   **Proposed Changes:**
    *   **Remove** `weightText`, `repsText`, `savedFlash` (the 1-second flash) and the "Last time" line (`:161-165`).
    *   **Keep** the existing `adHoc` state (`:37`, `:51-54`) for an added exercise.
    *   **Add to `NowItem`** `var draftKey: String` (`p.id` for `.planned`, `"adhoc:\(name)"` for `.adHoc`).
    *   **Add state:** `drafts: DraftBook`; `suggestion: Suggestion` (`struct Suggestion { var weight: String; var weightSource: WeightSource; var reps: String; var repsFromTargetLow: Bool }`, `enum WeightSource { case thisSession, lastTime(Date), none }`); `locked: Bool`; `successCount`, `errorCount`; `picked: PlannedSet?` (replaces the pick use of `adHoc` for planned sets); `hold: (planned: PlannedSet, voidId: UUID, targetId: UUID)?`; `hideLastLogged: Bool`; `pendingRetry: PendingRetry?`; `lastLogged: SetView?` (re-read from storage on every reload: a cache, not a source of truth); `signpostState: OSSignpostIntervalState?` and `signpostPreviousId: UUID?`.
    *   **`enum PendingRetry`**, each case carrying `sessionId` and the payload captured at the initial tap: `log(NowItem, SetKind, weight: String, reps: String, sessionId: UUID)`, `undo(eventId: UUID, sessionId: UUID)`, `skip(PlannedSet, sessionId: UUID)`, `activity(ActivityLogged)`, `finish(sessionId: UUID)`.
    *   **Reload (`:213-229`):** fetch session, plan, `logged`, `activities`, `lastLogged`, then `store.sessionVoids` and `store.newestSetLoggedSeq` once, and derive `hold` (`UndoHold.find`) and `hideLastLogged` (`UndoHold.hidesLastLogged`). Clear `picked` when `SetSequence.isLogged(picked, in: logged)` (today's rule at `:224`). When a hold is found, its planned set has no draft, and the voided `SetView` has values, call `drafts.restore` with those values converted to the display unit. Recompute `suggestion = suggestion(for: nowItem)`. Do not touch drafts otherwise. If the signpost is open and `lastLogged?.eventId != signpostPreviousId`, end it.
    *   **NOW:** `adHoc` if set; else `SetSequence.now(plan:logged:picked:hold:)`.
    *   **Suggestion trigger:** `prefill()` becomes `func suggestion(for: NowItem?) -> Suggestion` (same sources as today: this session's last set of the exercise, else `lastTime`; reps from the target's low end, else the previous set). It runs on every reload and in `.onChange(of: nowItem?.draftKey, initial: true)`, which replaces `.onChange(of: nowItem) { prefill() }` (`:118`). It never runs in the view body.
    *   **Fields:** each field binds through a `Binding` that reads `drafts.value(for:field:suggestion:)` and writes `drafts.edit` (or `drafts.clear` for an empty string).
    *   **Log set:** the sequence in Technical Plan §1. The payload is captured at the tap from `drafts.value(...)`. The guard logs "tap ignored by the lock" and "duplicate set blocked".
    *   **Haptics:** `.sensoryFeedback(.success, trigger: successCount)` and `.sensoryFeedback(.error, trigger: errorCount)`.
    *   **Lock:** `locked = true` before the write. On success or a blocked duplicate, `Task { try? await Task.sleep(for: .milliseconds(700)); locked = false }`. On failure, `locked = false` at once. `.disabled(locked)` on Log set, the add-set menu and (through item 13) Skip.
    *   **Undo:** appends `.setVoided(TargetEvent(targetEventId: lastLogged.eventId, reason: VoidReason.undo.rawValue))` for a workout set. After it commits, for a prescribed set, clear `picked`; the next reload derives `hold` and `hideLastLogged`. A failed Undo keeps `picked` and all drafts and sets `pendingRetry`.
    *   **NOW card (`:144-196`):** the target headline instead of the target chip; "Program note:" before the slot note; the weight and reps captions (§2), shown while `drafts.isTouched` is false; "Restored · edit and log again" while NOW is the hold's set and the voided entry supplied values; the button "Log set"; the menu "+ Warm-up or extra set" with "Warm-up set" and "Extra set".
    *   **Error row:** the save error and a **Retry** button (id `retryButton`) sit outside the NOW card, shown only while `pendingRetry != nil`. Retry re-checks that the captured action still applies, then replays it. A successful Retry of `.finish` dismisses the screen.
    *   **Last logged line** above the NOW card, per §3, shown when `lastLogged != nil`, `!hideLastLogged` and the session is open, with an **Undo** button.
    *   **Header (`:59-63`):** "\(done) of \(total) sets logged" from `SetProgress.progress` for a program session; "\(n) sets logged" for a free session (n = non-voided sets excluding warm-ups).
    *   **Extra-set display numbering:** consecutive among non-voided extras of the slot. The stored `setIndex` (`:295`) is unchanged.
    *   **Accessibility ids:** keep `loggedCountLabel`, `logSetButton`, `nowExercise` and the field ids; add `setChip` (as one combined accessibility element), `lastLoggedLine`, `undoButton`, `restoredBanner`, `retryButton`, `allSetsButton`.
    *   **Keyboard Done button:** number pads have no return key and cover Log set, so a keyboard toolbar "Done" (id `keyboardDoneButton`) clears focus (`@FocusState`). Added during P3.
*   **Why:** D4, D5, D8, T2, T3, E1, G1–G5.

#### 13. `WorkoutApp/Features/Session/SessionListView.swift` (Modify) · P3

*   **Proposed Changes:**
    *   Add `let locked: Bool` and `var onSkip: (PlannedSet) -> Void`.
    *   Rows show "Skipped" for a skipped set (status from `logged`).
    *   Each pending row gets a trailing swipe action and a context-menu item **Skip set** (id `skipSetButton`), disabled while `locked`.
    *   `SessionScreen` implements `onSkip` per Technical Plan §4, calling `SetProgress.shouldWrite` before `append` in the same step.
    *   Selecting a row calls `onSelect`, which sets `picked`.
    *   Row text uses the updated `targetText`.
*   **Why:** D5.

#### 14. `WorkoutApp/Features/Home/HomeView.swift` (Modify) · P4

*   **Proposed Changes:**
    *   **Routes:** add `case history` and `case sessionDetail(UUID)` to `HomeRoute` (`:6-10`). The Recent sessions "All" link (`:241`) and session links (`:247`) push these routes onto `path` instead of inline destinations, so the recompute pause covers them (`SessionDetailView` can Void and Correct).
    *   **Data:** `reload()` (`:273-288`) also fetches the open session, the latest finished program session, its sets, and computes `HomeFocus` with `dayStart`/`nextDayStart` from `Calendar.current`.
    *   **Order (`:43-52`):** focus card, Next card when shown, unfinished imports, rings and XP preview, This week, Recent sessions.
    *   **Focus card** (id `focusCard` on its title text): `.active` → "\(title) · Cycle \(cycle) · Day \(dayNumber) · \(done) of \(total) sets logged" (segments left out when nil) with **Resume** (keep `resumeButton`); `.activeFree` → "Free session" with Resume; `.completedToday` → heading line "Today's completed workout", then "\(title) · \(done) of \(total) sets logged", plus " · \(skipped) skipped" when `skipped > 0`. Replaces the resume card (`:131-139`).
    *   **Next card (`:141-172`):** heading "Next in your program"; `nextDayLabel` shows the full sheet label; second line "Cycle \(rotation.week) · Day \(nextDay + 1)", where `nextDay` is the existing `rotation.next(dayCount:)` result (`:33`); button **Start** (keep `startButton`); the header link (keep `programLink`) reads "Program". Hidden while a session is open, instead of the disabled Start at `:154-155`. The pick menu (`:161-164`) keeps "Day N – full label".
    *   **Rings:** add id `setsTodayRing` (value = done count) for the Home-after-session test.
    *   **Recompute pause:** gate `.task(id: store.revision)` (`:82`) on `path.isEmpty`; when `path` becomes empty, reload once if the revision changed since the last reload.
*   **Why:** D3, D6, E4, E5, G6, N24.

#### 15. `WorkoutApp/Features/Home/RootView.swift` (Modify) · P4

*   **Proposed Changes:** add `@Environment(EventStore.self)`. Before showing the dialog (`:47-52`), read `store.openSession()`. If a program session is open, the first button reads "Resume \(DayLabel.title(dayLabel ?? "Workout"))"; if a free session is open, "Resume free session". Both run `.startNext`, which already opens the open session (`HomeView.swift:295`). Otherwise "Start next day".
*   **Why:** D8, E5.

#### 16. `WorkoutApp/Features/Program/ProgramDetailView.swift` (Modify) · P4

*   **Proposed Changes:** "starts at Day 1 when this week wraps" (`:39`) becomes "starts at Day 1 when this cycle ends". The chip "next week" (`:92`) becomes "next cycle". The day cards' target chips (`:80`) change through item 5.
*   **Why:** D6, G7.

#### 17. `WorkoutApp/Features/History/HistoryView.swift` (Modify) · P4

*   **Proposed Changes:**
    *   "· week \(w)" (`:18`) becomes "· cycle \(w)".
    *   Each non-voided set row becomes tappable, opening `CorrectSetView`, with a trailing `pencil` image labelled "Edit". Voided rows get `.accessibilityValue("voided")`. Swipe actions (`:52-59`) stay.
    *   `CorrectSetView` receives `timed: Bool?` from the caller. For a done set, `timed = original.durationSeconds != nil`. For a skipped set, the caller resolves the planned set with `SetProgress.plan` (the session's `versionId` and `dayIndex`), matched by slot and set index, and passes `plannedSet.isTimed`; if nothing matches it passes nil, and the row disables Correct with "Can't correct: the original target is no longer available." (§6).
    *   Save follows the §7 rule.
*   **Why:** D7, E3, G8.

#### 18. `WorkoutApp/Features/Settings/SettingsView.swift` (Modify) · P4 (Rebuild part), P5 (check part)

*   **Proposed Changes:**
    *   **P4:** move "Rebuild projections" out of `#if DEBUG` (`:59-65`) into a "Data" section, with the no-mismatch confirmation ("Rebuild the screens from the diary? Your diary is not changed.").
    *   **P5:** read `DiaryCheckStatus` from the environment. Add the always-visible **Check diary now** row, the mismatch row, the failure row, the "Out of date: run again" state and **Share mismatch reports** (`ShareLink` over the files in `Application Support/DiaryCheck/`), and the two mismatch confirmation texts (§8). After a rebuild, run the check again.
*   **Why:** §8, MJ-6, MJ-13.

#### 19. `WorkoutApp/Storage/DiaryCheck.swift` (Create) · P5

*   **Proposed Changes:** `nonisolated enum DiaryCheck`:
    *   `static func expectedActiveSetIds(_ records: [(type: String, schemaVersion: Int, id: UUID, payload: Data)]) -> (ids: Set<UUID>, undecodable: Int)`: the pure fold; undecodable payloads are skipped and counted.
    *   `@MainActor static func snapshot(store: EventStore) throws -> (revision: Int, records: [...], screenIds: Set<UUID>)`: both fetches and `store.revision` in one main-actor call.
    *   `static func run(store: EventStore) async throws -> (revision: Int, outcome: Outcome)`: takes the snapshot, then runs the fold and comparison in `Task.detached`. `nonisolated enum Outcome: Equatable, Sendable { case consistent(setCount: Int), mismatch(missingFromScreens: [UUID], extraOnScreens: [UUID]) }`.
    *   `static func writeReport(_ outcome: Outcome, now: Date, directory: URL = <Application Support/DiaryCheck>) throws -> URL`: the JSON report with a unique name.
*   **Why:** T4, E2.

#### 20. `WorkoutApp/Support/DiaryCheckStatus.swift` (Create) · P5

*   **Proposed Changes:** `@Observable final class DiaryCheckStatus` with `state: State` (`idle`, `checking`, `consistent(setCount:revision:date:)`, `mismatch(missing:extra:revision:date:)`, `failed(domain:code:date:)`), `reportURL: URL?`, `reportError: (domain: String, code: Int)?`, `func isCurrent(storeRevision: Int) -> Bool`, and `func check(store: EventStore) async`, which runs the check, writes a report on a mismatch, and records the URL or the error. A thrown error sets `.failed` and is logged with its domain and code.
*   **Why:** E2, MJ-13.

#### 21. `WorkoutApp/WorkoutAppApp.swift` (Modify) · P5

*   **Proposed Changes:** create a `DiaryCheckStatus` and put it in the environment of `RootView`. In `.task` on `RootView`, call `status.check(store:)` unless the environment has `XCTestConfigurationFilePath` or the arguments contain `-reset-store`; `-enable-diary-check` overrides both.
*   **Why:** E2, N18.

#### 22. `WorkoutAppTests/UndoHoldTests.swift` (Create) · P1–P2

*   **Proposed Changes:**
    *   **Decoding (P1):** a `TargetEvent` with nil reason encodes with no `reason` key; a legacy payload with no key decodes with `reason == nil`; a payload with `"reason":"undo"` decodes through a test-only struct with only `targetEventId` (as an older build would).
    *   **Store (P1):** append through `EventStore`; assert `sessionVoids` returns the void's `id` and `reason == VoidReason.undo.rawValue`; assert `newestSetLoggedSeq` includes voided rows.
    *   **Pure rule (P2):** an Undo void newer than the last log gives a hold; a later `SetLogged` ends it; a History void (no reason) gives none; a History void after an Undo void gives none but `hidesLastLogged` stays true; an Undo of a warm-up gives no hold but hides Last logged; an Undo whose set was re-logged gives none.
*   **Why:** E1, G9, MJ-3.

#### 23. `WorkoutAppTests/SetProgressTests.swift` (Create) · P2

*   **Proposed Changes:** done vs skipped; voided sets not counted; `progress` gives 19 done, 1 skipped, 20 total; `isWorking` excludes warm-ups, skips and voided sets; `now(plan:logged:picked:hold:)` precedence, including a picked set that is already logged falling through to the hold; `plan` decodes each version once; a skipped Plank set resolves to a timed planned set; an unknown slot resolves to nil.
*   **Why:** D3, D5, E3.

#### 24. `WorkoutAppTests/HomeFocusTests.swift` (Create) · P2

*   **Proposed Changes:** with fixed `dayStart`/`nextDayStart`: an open program session beats a finished one; an open free session gives `.activeFree`; a session started inside the window and finished gives `.completedToday` with skips; a session started at 23:30 the day before and finished after midnight is not today's; a session started at exactly `nextDayStart` is not today's; no session gives `.next`; no version gives `.noProgram`. `DayLabel.title`: "Wednesday · Full Body B" → "Full Body B"; "monday: Push" → "Push"; "Day A" and "Full Body A" unchanged.
*   **Why:** D3, E4, E5.

#### 25. `WorkoutAppTests/DiaryCheckTests.swift` (Create) · P5

*   **Proposed Changes:** the fold (logged minus voided; corrections, unknown and undecodable payloads handled); `run` on a consistent store gives `.consistent` with the current revision; deleting one `SetView` (and saving) gives a mismatch with that id missing; a write after the snapshot makes `isCurrent` false; `writeReport` into a temporary directory writes two files with different names for two calls in the same second.
*   **Why:** E2.

#### 26. `WorkoutAppTests/TargetTextTests.swift` (Create) · P2

*   **Proposed Changes:** one `describe`/`targetText` case per target type: reps range ("Target 12–15 reps"), single value ("Target 10 reps"), total reps, seconds, failure, distance in each unit, no target, unparsed, drop set. Reps caption: `repsSuggestionIsTargetLow` true for a reps target, false for seconds and others. A `@MainActor` store test of `XPPreview.compute`: a session with 2 done sets and 1 skipped set does not qualify.
*   **Why:** G7, round-1 B3 (`implementation_readiness_report.md`).

#### 27. `WorkoutAppTests/SessionLogicTests.swift` (Create) · P2

*   **Proposed Changes:**
    *   `SetProgress.shouldWrite`: a covered prescribed set → false; an uncovered one → true; warm-up and extra → true.
    *   `DraftBook`: clearing a field stores `""` and `value` stays blank; an unrelated write (simulated by rebuilding the suggestion) leaves a draft intact; restoring set 2 keeps set 3's draft; `commit` removes a prescribed draft and keeps it for a warm-up.
*   **Why:** G1, G4, MJ-7.

#### 28. `WorkoutAppUITests/WorkoutAppUITests.swift` (Modify) · P4

*   **Proposed Changes:** the force-quit test (`:12-44`): between the three Log set taps, wait for `setChip` to read "Set N of 3" and for `logSetButton.isEnabled`. Assert `loggedCountLabel` "3 of 20 sets logged" (`:28`, `:37`). After relaunch, assert `focusCard` reads "Full Body A · Cycle 1 · Day 1 · 3 of 20 sets logged" and that Resume opens the first set of the debug program's second exercise (`setChip` "Set 1 of N", with N read from the fixture plan in the test).
*   **Why:** CUJ 1, CUJ 5.

#### 29. `WorkoutAppUITests/SessionLoggingUITests.swift` (Create) · P3–P5

*   **Proposed Changes:** setup for every test: launch with `-reset-store`, load the debug program, set units to lb in Settings.
    *   **Double tap (P3):** `doubleTap()` on `logSetButton`; assert `loggedCountLabel` went up by exactly one and `setChip` shows the next prescribed set, still pending.
    *   **D4 acceptance (P3):**
        1.  Via `allSetsButton`, pick Lat pulldown set 2; type 100 and 12; tap Log set.
        2.  Pick Lat pulldown set 3; type 105 in weight (its draft).
        3.  Send the app to the background and back (the stand-in for locking the phone).
        4.  Tap `undoButton` on `lastLoggedLine` (it names set 2). Assert the pick is cleared, NOW is Lat pulldown set 2, weight "100", reps "12", and `restoredBanner` exists.
        5.  Change reps to 11 and tap Log set.
        6.  Via All sets, pick set 3; assert weight "105" (the draft survived).
        7.  (P4, needs item 17) Open History; assert one set 2 row reads 100 × 11 and one row has accessibility value "voided". In P3 the test asserts "1 of 20 sets logged" and "100 lb × 11" in the Last logged line instead.
    *   **Undo then relaunch (P3):** via All sets, pick Lat pulldown set 1, type 100, log; pick set 2, log (Bench set 1 still pending). Tap Undo. Terminate; relaunch with no arguments; Resume. Assert weight "100", reps "12", `restoredBanner`, and that `lastLoggedLine` does not exist.
    *   **Skip (P4):** skip Bench set 3 in All sets. Terminate; relaunch with no arguments; Resume; assert `nowExercise`/`setChip` is not Bench set 3. Finish; assert the completed card text ends "· 1 skipped".
    *   **D7 acceptance (P4):** log Lat pulldown as 100 × 21, finish, open History, tap the row, change 21 to 12, save; read `loggedCountLabel`-equivalent session count in History before and after; relaunch with empty arguments (no `-reset-store`); assert 100 × 12 and an unchanged count. A blank reps field keeps Save disabled.
    *   **Home after a session (P4):** note `setsTodayRing`'s value, log two sets, go back to Home; assert the value went up by 2.
    *   **Launch wiring (P5):** launch with `-enable-diary-check`; open Settings; assert the Check diary now row shows "Match".
*   **Why:** CUJ 1–7, G1, G3, G5, G8.

#### 30. `WorkoutApp.xcodeproj/project.xcproj` (Modify) · P6

*   **Proposed Changes:** add `"EXCLUDED_SOURCE_FILE_NAMES[config=Release]": "*.xlsx"` to the `WorkoutApp` target's build settings (the app bundles no other `.xlsx`). Confirm with the Release fixture check, and confirm the Debug UI tests still import the fixtures. If the setting does not exclude resources from the synchronized folder, move `DebugFixtures/` out of `WorkoutApp/` and add it as a folder with Debug-only membership.
*   **Why:** M5 prerequisite (Epic 1 design, Phases (`:996`, `:1155`)).

#### 31. `docs/designs/epic1_import_and_offline_logging.md` (Modify) · P6

*   **Proposed Changes:**
    *   Insert a "Review round 4" H3 after line 1217, before `### Target Files to Create/Modify` (line 1219), that links this design and lists D1–D8, T1–T4 and E1–E6 in one line each.
    *   Write the clock rule (E6) into the M5 row (Phases, `:1155`) and the release gate (`:1864-1867`).
    *   Amend the "Sets today" note (`:1200`) to say done sets only.
    *   Add pointer notes at the rotation week-counter wording (`:424`) and the logging card (`:428`).
    *   Add the new files to the Epic 1 iOS target-file list (`:1543-1826`).
    *   Cite by section name, since these line numbers shift after the insert.
*   **Why:** the Epic 1 design stays the source of truth.

#### 32. `CHANGELOG.md` (Modify) · P6

*   **Proposed Changes:** under **Unreleased**, in the section for the build date: Added, Changed, Fixed (double tap, draft wipe, Retry replaying the wrong action), Removed (`lastEventId()`, the "Saved ✓" flash, the DEBUG-only restriction on Rebuild). One entry per feature, not per file. At each upload, record that TestFlight build's Swift and Rust checksum inventory and its confirmed writer/builder list (§9), keeping earlier ones.
*   **Why:** the project's changelog rule, E6.

### Verification Plan

*   **Debug build:** `xcodebuild build -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`
*   **Unit tests:** `xcodebuild test -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WorkoutAppTests`. The existing 32 tests pass, plus items 22–27.
*   **UI tests:** the same command with `-only-testing:WorkoutAppUITests`, including `ImportReviewUITests` (which still imports the debug fixtures).
*   **Rust:** `cargo test --workspace` stays at 45 passing (no core change).
*   **Release fixture check:** `xcodebuild build -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build`, then `test -d build/Build/Products/Release-iphonesimulator/WorkoutApp.app` must succeed, and `find build/Build/Products/Release-iphonesimulator/WorkoutApp.app -name '*.xlsx'` must print nothing.
*   **Static analysis:** record the warning count before the pass; the build must not add warnings under Swift 6.
*   **Coverage:** every function in `SetProgress`, `UndoHold`, `HomeFocus`, `DayLabel`, `DraftBook` and the `DiaryCheck` fold has a unit test.
*   **Rollback check:** before the pass starts, archive the current build as the "previous build". Before upload, export a diary from the candidate build that contains an Undo void, a History void, a skip and a corrected skip. Restore it into the previous build on a fresh simulator: it must open, show every set, and not crash.
*   **Manual on the iPhone (airplane mode):**
    1.  Run the D4 and D7 acceptance tests by hand.
    2.  Log a full session (this also closes the open M3 check).
    3.  Type values, clear one field, add an activity mid-set, and confirm the typed values and the blank field survive.
    4.  With a populated diary, confirm that Last logged appears on screen within 100 ms of the tap (signpost in Instruments plus a slow-motion screen recording).
    5.  With VoiceOver on, confirm Log set is announced as unavailable during the lock and can be activated again afterwards. Record the wording observed.
    6.  Check that `Log.session` lines appear in Console.app with no weights, reps or exercise names.
    7.  Measure launch time including the launch check's snapshot fetch.
*   **Gate:** upload the first TestFlight build and record its checksum inventory and confirmed writer list (E6). The 2-week clock starts (D1). After each session, open Settings, tap **Check diary now**, wait for it to finish, and confirm it reports a match for the current data (not "Out of date"). If the check fails, or a write makes its result stale, the gate check for that session stays pending until a fresh, current result is available.

--------------------------------------------------------------------------------

*Drafted with EGM*
