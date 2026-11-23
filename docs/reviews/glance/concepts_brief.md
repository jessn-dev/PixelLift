# Glance, Log, Put Down: Pre-M5 Logging Pass

* **Author:** Jesse Ngolab
* **Date:** 2026-11-23

**Reviewer status:** egm-design: completed · egm-codebase-details: completed · egm-zoom-out: completed · egm-comprehension: completed · egm-implementation-readiness: completed · egm-structural: completed · egm-inventive-catalyst: completed

All iOS paths below are relative to `ios/WorkoutApp/WorkoutApp/`. Doc paths are relative to the repo root. The synthesizer spot-checked the load-bearing references (GuidedSetView.swift:48, :117-118, :177, :225; WeekStats.swift:46-59; EventStore.swift:46, :73, :86; WorkoutAppUITests.swift:23-28).

## Overview

PixelLift is an iPhone workout log. It uses SwiftUI over a Rust core and keeps an append-only, offline event diary. M5 is the TestFlight release. Its gate needs about 2 weeks of the author's real sessions with no data loss.

This pass asks one question. Can a lifter glance at today's plan, record what they actually did, and put the phone down knowing the set was saved? The proposal changes three places:

- **Home screen:** one state-driven primary card: the active workout with Resume, today's completed workout, or the next workout with Start. The four metrics move below it. "Sets today" keeps its count and gets clearer labels.
- **Session screen:** the rep target is shown apart from the entered values. The weight prefill shows its source. Log set gives a haptic and a "Last logged" line with Undo that stays until the next log. A guard stops a double tap. The add-set menu gets a clearer label. A Skip set action is added to All sets.
- **History:** tapping a set opens Correct, with a visible edit cue.
- **Words:** each pass through the rotation is a "Cycle". "Week" means only the Monday–Sunday calendar week.

No TestFlight build has shipped, so the 2-week clock starts with the first TestFlight build, and this pass goes into that build (decision D1).

The author resolved decisions D1–D8 after the review. They are recorded under **Key Decisions** and override the reviewer proposals in **Analysis** where the two differ.

All seven lenses agree on the main point. The write-path items are the real reason to do this before M5. Without the double-tap guard, a quick second tap writes a set the lifter never entered. That is a data-integrity defect against the M5 gate, not a cosmetic one. Several other items already exist in the code, or are display-only changes.

## Analysis

### 1. The double-tap defect is broader than stated

- `logSet` is bound to the `item` captured when the button was drawn (GuidedSetView.swift:177).
- `append` is synchronous and bumps `revision` (EventStore.swift:73). The screen reloads only later, through `.task(id: store.revision)` (GuidedSetView.swift:117).
- The button is never disabled during the 1 s "Saved ✓" flash (:177, :315-318). Overlapping flash tasks also clear the flash early.

Two failure modes follow (design, codebase-details, implementation-readiness, inventive-catalyst):

- **Second tap after the reload.** It logs the *next* planned set. The weight is copied from this session and the reps reset to the target's low end (:254, :263). This is the case the author described.
- **Second tap before the reload (inferred from code, not observed).** It logs the *same* planned set twice. `SetSequence.isLogged` uses `contains` (SetSequence.swift:96), so NOW/Next hides the duplicate. But the header count (GuidedSetView.swift:48) and `setsToday` (WeekStats.swift:49) both count it.

Nothing dedupes on write. `SetLogged` carries no client set id, and the record id is created inside `append` (EventStore.swift:54).

Comprehension pointed out that the concept's wording ("second tap within flash logs the NEXT set") can be read as the intended behaviour. The brief treats it as the defect to remove.

### 2. Inventive contradictions and resolutions

**C1. Fast advance vs. safe second tap.**
- Resolution: separate commit time from display time (inventive-catalyst).
- The write commits at once. The card keeps showing the just-logged set until the finger lifts, plus about 600-800 ms.
- Inside `logSet`, re-read `store.sets`. If `SetSequence.isLogged(p, in: logged)` is already true for that planned set, do nothing except pulse the confirmation again.
- A stray tap then becomes a second confirmation, not a second write.
- Design and implementation-readiness proposed the same pair: a short UI lock plus a domain check against fresh data. A time-based lock alone does not cover the stale-render case.
- The add-set menu (:181-189) needs the same freeze, because warm-ups and extras are not idempotent by slot.

**C2. Unmistakable confirmation vs. no demand for attention.**
- Resolution: move the confirmation onto a channel that needs no eyes, plus a receipt you can read back.
- Fire a `.success` haptic on commit.
- Build the message text from the persisted `SetView`, not from the input fields. The message then proves the write instead of echoing the input.
- Keep a "Just logged" stub above NOW until the next log, in place of the 1 s flash.
- Make a failed save louder than a successful one: `.error` haptic plus a red card state. Today failure is a footnote (:172), and Retry calls `logSet` again (:174), so the guard must cover Retry too.
- The haptic cannot be the only channel. It does nothing when the phone is muted or haptics are off.

**C3. Easy Undo vs. append-only log.** This is not a real conflict.
- `SetVoided` exists (Storage/Events.swift:132). The projector applies it (Projector.swift:87-89), and ProjectorTests.swift:20 covers it. History already appends it (HistoryView.swift:55).
- After a void, `isLogged` skips voided rows (SetSequence.swift:97), so the same set comes back as NOW automatically.
- Void exists only in Swift. The Rust core has no diary event types, so Undo needs no FFI change (codebase-details).
- The one gap: `append` returns `Void` (EventStore.swift:46, :81).
  - `lastEventId()` (EventStore.swift:86) returns whatever was appended last. That could be an activity save or an auto-appended `VersionActivated` (EventStore.swift:59-64). Nothing calls it today.
  - Make `append` return the record ids it created, and keep the id in the message's state.
- Inventive-catalyst suggested splitting the stub's actions. Undo is for the wrong set (`SetVoided`). Tap-to-edit is for a wrong value (`SetCorrected`). That covers part of success test 4 without a void plus re-log pair.

**C4. A prominent target vs. prominent entered values.**
- Prefilling reps to the low end (:263) makes the entered value equal the target on first view.
- Prefilled and typed values use the same bold style, and the placeholder is "–" (:201). So "suggested" cannot be told apart from "I typed this" (comprehension).
- Resolution: separate by condition.
  - Each field holds a small value type, e.g. `FieldValue { value, origin: .suggested(Source) | .edited }`. `Source` is `thisSession`, `lastTime`, `targetLow` or `restored`.
  - Suggested values render dim, with a caption. They turn full-bright once edited or saved.
  - The reps caption carries the target ("Reps · target 12–15"). The message reads "12 of 12–15".
- The target chip uses a circular-arrows icon (:155). Comprehension says it reads as "repeat".
- The slot note sits directly under the chip (:157-158), which is why the outside reviewer read it as a target. Label it ("From your sheet:" or "Note:"), or move it below the history line.
- Replace the separate "Last time" line (:161-165) with one source caption per field. Today, after set 1, the field holds this session's value while the label still says "Last time".

**C5. Ship UX fixes before M5 vs. not restarting the 2-week clock.**
- Leaving the double-tap defect in also breaks the no-data-loss gate. Delaying the pass protects nothing.
- Zoom-out noted that CHANGELOG.md:6 says version numbers start with the first TestFlight build. Design doc :93 (G7) ties the 2 weeks to a TestFlight build. If the clock counts from the first TestFlight build, a restart now costs nothing. If dev-build sessions count, it costs about 2 weeks (about 6 sessions on a Mon/Wed/Fri plan).
- Resolution: write one clock rule.
  - Changes to `Storage/`, `SetSequence`, `logSet` and its `append` callers, or to what prefill writes, restart the clock.
  - Display-only changes do not.
- Zoom-out, design, inventive-catalyst and implementation-readiness each proposed a version of this rule.

**C6. Four metrics stay vs. the primary card dominates.**
- Today the rings render above the resume card (HomeView.swift:43-44) at 150 pt (:122).
- The resume card is a static "Session in progress" (HomeView.swift:131-139).
- The Next card stays visible with Start dimmed, not hidden (:154-155).
- Resolution: one pure "focus session" summary function feeds the primary card, the sets ring and the tab-bar "+" (design, structural, inventive-catalyst).
  - Session open: that session's progress.
  - Session finished today: a done state.
  - Otherwise: the next day's 0/N, or a hidden goal.
- The card and the ring then cannot disagree. The rings can shrink to a strip without losing a metric.

### 3. "Sets today" is a labelling problem, not a counting bug

- The concept says the ring counts sessions *finished* today. The code counts prescribed sets in sessions *started* today, open or finished (WeekStats.swift:46-49).
- In the "20/21 next to Start Wednesday" case, `todays` is not empty. So the denominator is today's own plan (:58-59), not the next day's plan (codebase-details, implementation-readiness).
- The confusion comes from placing it next to a Next card for another day. "Wednesday" is an imported sheet label (fixture labels at WorkoutAppUITests.swift:20, :43), not the calendar day.
- The current behaviour follows the author's decision at design doc :1200.

Edge cases the reviewers found:

- A session started before midnight drops out of "today".
- With no session today, the goal falls back to the next day's plan (:56-57). So "0/20 sets today" reads as a quota the lifter is behind on.
- Extra sets are excluded (:49). That contradicts the field comment at WeekStats.swift:12 and design doc :478 ("Extra sets count as working sets").

No `WeekStatsTests.swift` exists.

### 4. Two counts disagree

- `prescribedLogged` (GuidedSetView.swift:48) counts every non-voided set, warm-ups and extras included, under the label "sets logged". It can reach 22 of 20.
- WeekStats.swift:49 counts prescribed sets only.
- The "4 of 20" card must use one shared helper: distinct planned sets covered by `SetSequence.isLogged`, over `plan.count`.
- The plan computation is duplicated today at WeekStats.swift:51-55 and GuidedSetView.swift:219.

### 5. Prefill overwrites typed input (not in the concept)

- `reload()` calls `prefill()` on every revision bump (:117, :225), not only when NOW changes (:118).
- Any write therefore wipes values the lifter typed but did not save. That includes logging an activity, Undo, or another append.
- After Undo, the voided set's values are lost unless they are restored explicitly.
- Three lenses flagged this as a threat to success test 2 (design, implementation-readiness, codebase-details).
- Fix: prefill only when the identity of the NOW set changes, and never over an `.edited` field.

### 6. Resume position is defined by the first gap

- `SetSequence.nowAndNext` returns the first unlogged planned set in plan order (SetSequence.swift:102-105). An out-of-order pick from "All sets" (:121) resumes at the earliest gap, not after the last logged set.
- The ad-hoc exercise is `@State` (GuidedSetView.swift:37) and is lost on relaunch.
- Success test 1 needs a written definition of "correct set".

### 7. Items that already exist

- **Tab bar "+".** It already offers all four actions (RootView.swift:47-52).
  - "Start next day" and "Start free session" both open the in-progress session when one exists (HomeView.swift:295, :299).
  - The only real change is to relabel the first row "Resume Full Body A" while a session is open, and to disable or explain the free-session row.
- **Prefill order.** It already uses this session first, then last time (GuidedSetView.swift:254-255). Only the source label is new.
- **Diary typo fix (test 4).** Correct already exists as a swipe action (HistoryView.swift:52-58, :84).
  - It edits weight and reps only. It keeps the note (:135).
  - There is no Correct for activities or inside the live session.
  - Correcting a voided set leaves it voided.

### 8. Words that mean different things

Comprehension found three meanings of "Week" on one screen:

- **Rotation wrap counter.** It goes up only after the last program day (Rotation.swift:26-28).
- **Calendar week.** Used by the Workouts ring and "This week" (WeekStats.swift:7, :20-24).
- **Spreadsheet week column.** Used by the note "Week 1 3×15" (`slotWeek`/`weekTemplate`, Models.swift:121).

Design also noted that `SetSequence.plan` always uses `weekTemplate: 0` (SetSequence.swift:57). So "Week 1, Day 2" on the card may not match the template actually being followed.

Other comprehension notes:

- The four metrics cover four periods: calendar week, day, calendar week, lifetime. They are three rings plus an XP bar (HomeView.swift:108-127, XPLegend at :369-395).
- The "preview" chip (:377) means nothing to an outsider.
- Undefined terms for an outside reader: A10, R1, rotation, void event, double progression, free session, "flash", "2-week clock".

### 9. Secondary trade-offs

- **Input lock.** It can block a genuinely fast second log. That is unlikely in real training. Keep it at about 700 ms.
- **Existing UI test.** WorkoutAppUITests.swift:23-28 taps Log three times back to back and expects "3 sets logged". A lock breaks it. The test must wait for NOW to advance between taps. Renaming the count label also breaks it (:28, :37).
- **Voided rows in the diary.** Undo leaves a struck-through row in History (HistoryView.swift:97). Hiding these rows needs a reason field, which is a schema change, so defer it.
- **No un-undo.** No un-void event exists (Projector.swift:89 only sets `voided = true`). Accept that Undo cannot itself be undone.
- **Main-thread cost (verify).** HomeView stays alive under the session screen. Its `.task(id: store.revision)` (HomeView.swift:82) re-runs `WeekStats.compute` on every set. That decodes program JSON through the Rust core (WeekStats.swift:53), which competes with the haptic and the toast. Measure in Instruments.
- **Dim suggested text.** On dark glass it needs a contrast check.
- **"Last time" is loose.** `lastTime` matches on exercise name and `setIndex` across any session, extras included (EventStore.swift:179-189). The "Last time" label may surface odd values.

### 10. Evidence for the M5 gate (codebase-details, inventive-catalyst)

- User voids and Undo are not logged anywhere. Only failed appends are (EventStore.swift:76).
- Add a `session` logger category in Support/Log.swift. Record SetLogged, Undo-void and duplicate-slot detection. Log ids and counts only, never weights (Log.swift:3-4).
- Optional: in TestFlight builds, compare the live projection against a hidden rebuild at launch, by set count. That turns "no data loss" from memory into evidence.

### Ideal Final Result

The lifter taps once. A haptic confirms a write that was read back from disk. The card advances only after the finger lifts, and a stray tap does nothing. A mistake is one tap from a void or correct event the log already supports. The pass adds no storage code and no event types. The only clock risk is the UI write call.

## Goals vs. Non-Goals

### In-Scope Goals

- **Double-tap guard.** A short input lock plus a check in `logSet` against freshly read sets. It also covers Retry and the add-set menu.
- **Save confirmation (D4).** A `.success` haptic plus a "Last logged" line built from the persisted set. It stays until the next successful log or the end of the session. Failure gets an `.error` haptic and a red state.
- **Undo (D4)** through the existing `SetVoided`, aimed at the exact record id returned by `append`. Undo opens the voided set with its saved values marked "Restored". Drafts typed for other sets stay attached to those sets.
- **Undo-correction hold on Resume (D5).** An optional `reason: "undo"` field on the void payload, so a relaunch can tell an Undo from a History Void.
- **Skip set (D5)** in All sets, written as the existing `SetLogged` status `skipped`.
- **Prefill trigger.** Prefill runs only when the NOW set changes, never over edited input.
- **Target vs. entered values (D8).** The target is the headline. The weight source caption clears when the lifter edits the weight. The slot note is labelled "Program note".
- **Home primary card (D3, D8).** One focus-session summary drives the active card, the completed card and the Next card. The Next card is hidden while a session is open.
- **One prescribed-set progress helper,** shared by Home, the session header and WeekStats. It counts planned sets only and excludes warm-ups, extras and skips.
- **"Sets today" keeps its count (D3),** with unit tests in a new `WeekStatsTests.swift`.
- **"Cycle" vocabulary (D6)** on the Next card, the active card and History.
- **History tap-to-correct (D7)** with a visible edit cue. Save is disabled while a field is blank or not a number.
- **Clock rule (D1).** A written rule for what restarts the 2-week clock after the first TestFlight upload, recorded in the design doc M5 row (:1155) and release gate (:1864-1867).
- **Tests.** Extend the force-quit UI test with a NOW-position assertion. Add double-tap, Undo, Undo-then-relaunch, skip and History-correct cases (see the acceptance tests below).

### Out-of-Scope Non-Goals

- Double-progression logic from the spreadsheet's 12-Week Roadmap sheet.
- Parsing the baseline weight from free-text notes.
- Planned weekdays (A10) and any rest-day state. These are deferred to PixelLift R1 (design doc :890, :1102-1106). The rotation stays calendar-independent (Rotation.swift:14-18, design doc :425).
- Any new event type, any `schemaVersion` bump, and any idempotency key on `SetLogged` before M5. This preserves rollback to an older build (design doc :789-790). Unknown events decode as `.unknown` (Events.swift:197). The optional `reason` field on the void payload is allowed: an older build's decoder ignores unknown keys, so it still reads the event.
- Hiding voided rows in History.
- Note editing and Correct for activities.
- Moving a set to another exercise, or adding a missed set to a finished session (D7). A separate decision after M5.
- Week-by-week target selection from the spreadsheet (D6). Week template stays 0.
- Pixel-art styling outside the logo. The visual style stays dark glass.
- XP and game-layer changes beyond keeping the existing preview.

## Alternatives Weighed

- **Double progression ("add weight when all sets reach top reps").** Rejected by author: out of scope before M5. It changes what gets prefilled and therefore what gets saved.
- **Parsing baseline weight from the notes column.** Rejected by author: the note is free text and a history record, not a target. Parsing it would make an unreliable value look authoritative.
- **A rest-day state or planned weekdays on Home.** Rejected by author: the rotation never reads the calendar (Rotation.swift:14-18). Weekdays are A10, deferred to PixelLift R1.
- **Dropping or merging ring metrics so the card dominates.** Rejected by author: the author looks at all four. The pass shrinks and reorders them instead.
- **Pixel-art styling for the new card or toast.** Rejected by author: an earlier decision reserves pixel art for the logo.
- **Deferring the write (hold the save about 5 s so Undo can delete it).** Rejected in review (design): it breaks the offline durability the M5 gate tests. Voided rows are accepted instead.
- **A new `SetUndone` event, or an idempotency key in `SetLogged`.** Rejected in review (implementation-readiness, design): an older build would decode either as `.unknown` (Events.swift:197) and break rollback (design doc :789-790). `SetVoided` already does the job.
- **Undo via `lastEventId()`.** Rejected in review (design, zoom-out, codebase-details): it returns the last record of any kind (EventStore.swift:86), which can be an activity or `VersionActivated`. Returning ids from `append` is safe.
- **A time-only debounce as the whole double-tap guard.** Rejected in review (design, implementation-readiness): it does not stop a tap on the stale render from logging the same planned set twice. A domain check against fresh data is also needed.
- **Empty reps field with the target as placeholder.** Rejected in review (design): it removes the confusion but costs a keystroke on every set. Dim suggested styling keeps one-tap logging.
- **Rebuilding the tab bar "+" menu.** Rejected in review (zoom-out, structural, codebase-details): all four actions already exist (RootView.swift:47-52). Only the Resume relabel is needed.
- **Starting the 2-week clock from dev-build sessions (D1, option B).** Rejected by author: the write-path fixes would reset it, so days logged before them only test code that is about to change.
- **Shipping only the write-path fixes before M5 (D2, zoom-out).** Rejected by author: with the clock starting at the first TestFlight build, putting everything in that build costs no clock time.
- **Switching "sets today" to the next day's 0/N once a session ends (D3, option c).** Rejected by author: the count stays as it is, and clearer card labels remove the confusion.
- **A 5-second "Set saved" message (D4).** Rejected by author: a lifter who puts the phone down during a rest never sees it. The line stays until the next log.
- **Resuming at the set after the last one logged (D5).** Rejected by author: it silently skips sets done out of order, and Undo would need a special case. Plan order plus Skip set covers deliberate skips.
- **Keeping "Week" for the rotation counter (D6).** Rejected by author: it clashes with the calendar week and the spreadsheet's week on the same screen.
- **Tap-to-edit on the "Last logged" line (D7).** Rejected by author: Undo already covers in-session corrections, and two ways to fix the same set in one place is confusing.
- **"Add missed set" to a finished session (D7).** Rejected by author for this pass: it writes to finished sessions, which the M5 gate tests, and changes past counts. Deferred to a decision after M5.
- **"Set saved · 100 lb × 12" and "Just logged · Set 2" (D8).** Rejected by author: "Last logged · Lat pulldown, set 2" reads naturally after a rest and names the Undo target when the card has moved to another exercise.
- **"As many reps as you can" for failure targets (D8).** Rejected by author: keep the sheet's instruction, "To failure".
- **A new design doc, or a new A16 entry, for this pass.** Rejected in review (structural): the A-series is the round 2 data-contract list (design doc :877-895). Use a "Review round 4 amendments" H3 with P1..Pn items, inserted before :1209, with pointer notes at :438, :439, :441, :474 and :1200, plus a CHANGELOG "Decided" entry.

## Key Decisions & Staging for Next Steps

### Decisions resolved by the author (2026-11-23)

1. **D1. Clock rule and start.** The 2-week clock starts with the first TestFlight build. No TestFlight build has shipped (CHANGELOG.md:6), so nothing in this pass costs clock time. After the first upload, changes to `Storage/`, `SetSequence`, `logSet` and its `append` callers, what prefill writes, the FFI or the Rust core restart the clock. Display-only changes do not. Record the rule in the design doc M5 row (:1155) and release gate (:1864-1867).
2. **D2. Batching.** One build. Everything in this pass, plus the debug-fixture exclusion, goes into the first TestFlight build. The reviewer split (zoom-out, structural, design/inventive-catalyst) no longer applies because D1 makes the restart free.
3. **D3. "Sets today" and progress wording.** The counting stays as it is (design doc :1200).
   - Active workout card: "4 of 20 sets logged".
   - After the session ends, under "Today's completed workout": "20 of 21 sets logged".
   - "Next workout" stays attached to the next day's card.
   - The active and completed cards use the shared helper: planned sets only, no warm-ups, extras or skips. The session header uses the same helper, so it can no longer show "22 of 20".
   - A session started before midnight counts toward the day it started. Accepted as rare.
4. **D4. Undo contract.**
   - The "Last logged" line stays until the next successful set log or until the session finishes. Saving an activity, or a failing retry, leaves it in place. A retry that succeeds is a successful log and replaces it.
   - Undo targets the saved set's exact record id, returned by `append`. Never `lastEventId()`.
   - Undo opens that set with its saved values and the "Restored" label. A draft already typed for another set stays attached to that set. After the correction is logged, the normal order resumes and the draft reappears.
   - Extra-set ids stay stable in the diary. The screen numbers them consecutively.
   - Prefill runs only when the NOW set changes, never over an edited field.
   - After a relaunch, the line is rebuilt from the diary (the last non-voided set in the open session). Drafts are kept in memory only and are lost if iOS terminates the app.
   - The line shows the set's current values, including a correction made from History while the session is open.
   - **Acceptance test:** log set 2 as 100 lb × 12, type a draft for set 3, lock the phone for a rest, unlock, Undo, correct set 2 to 100 lb × 11. The diary shows one active entry for set 2, and the set 3 draft is still there.
5. **D5. Resume position.** The first pending set in plan order, with one exception.
   - Exercises done out of order: Resume returns to the earliest pending set (Bench set 1 after the pulldown sets).
   - **Undo exception:** Undo opens the exact voided set, even when an earlier set is pending. If the app is closed before re-logging, Resume returns to that correction. The void payload gains an optional `reason: "undo"` field so a relaunch can tell an Undo from a History Void. The hold ends when the set is logged, skipped, or another set is picked in All sets.
   - **Skip set** in All sets writes `SetLogged` with status `skipped` (Events.swift:8). The row stays visible as "Skipped", and Resume moves past it. Skips count as not logged ("19 of 20 sets logged · 1 skipped"), do not count toward the 3 working sets a workout needs, and can be reversed with Undo. `SetSequence.isLogged` and `WeekStats` must read the status, because today they ignore it (SetSequence.swift:95-99, WeekStats.swift:49).
6. **D6. Vocabulary.**
   - Each pass through the rotation is a **Cycle**. The Next card shows "Cycle 3 · Day 1". History shows each session's recorded cycle.
   - "This week" keeps the Monday–Sunday workout count. The travel-week check: on return, Home shows "Cycle 3 · Day 1" next to "0 of 3 workouts this week". Both are accurate, and each label says what it counts.
   - The stored `week` field keeps its name. Week template stays 0. Week-by-week target selection is deferred.
   - Spreadsheet text such as "Week 1 3×15" appears under "Program note".
7. **D7. Typo fix (success test 4).** It means correcting a saved set's weight, reps or duration.
   - Tapping a History row opens Correct. A visible edit cue shows that rows can be edited. Swipe stays as a shortcut.
   - Save is disabled while a field is blank or not a number. Today a blank field saves `nil` (HistoryView.swift:126-130).
   - During a session, Undo handles the last saved set.
   - Moving a set to another exercise, or adding a missed set to a finished session, is a separate decision after M5.
   - **Acceptance test:** in a finished workout, tap the pulldown row showing 100 lb × 21, correct it to 100 lb × 12, then reopen the app offline. The same set shows 100 lb × 12, and the session's set count is unchanged.
8. **D8. Wording.**

   | Where | Wording |
   | --- | --- |
   | Active workout card | Full Body A · Cycle 3 · Day 1 · 4 of 20 sets logged · button **Resume** |
   | "+" menu while a session is open | first item **Resume Full Body A** |
   | Next workout card | **Next workout** · Full Body B · Wednesday · Cycle 3 · Day 2 · button **Start** |
   | Completed card | **Today's completed workout** · Full Body A · 20 of 21 sets logged (· 1 skipped) |
   | History session row | · cycle 2 |
   | Session header | 4 of 20 sets logged |
   | Set chip | Set 2 of 3 |
   | Weight source caption | From this session / From last time · Nov 16 / none. It clears when the lifter edits the weight. |
   | Spreadsheet note | **Program note:** 100 lb baseline; Week 1 3×15 |
   | Main button | **Log set** (the 1-second green flash is removed) |
   | After a save | **Last logged** · Lat pulldown, set 2 · 100 lb × 12 · **Undo** |
   | After Undo | **Restored** · edit and log again |
   | Add-set menu | **+ Warm-up or extra set** (items "Warm-up set", "Extra set") |
   | All sets | **Skip set**; row shows **Skipped** |
   | Reps target | Target 12–15 reps (en dash) |
   | Total-reps target | Exercise target · 50 reps total |
   | Seconds target | Target 30–45 sec |
   | Failure target | To failure |
   | No target | No target in your sheet |
   | Distance target | Target 400 m, using the parsed unit (m, km, ft, yd, mi) |
   | Unparsed target | Sheet says: <text> |
   | Drop set | Drop set · Target 8–10 reps |

   Notes on the author's D8 edits:
   - "Start early" is not used. The rotation never reads the calendar (Rotation.swift:3-4), so the next workout is always due. A due/early distinction needs planned weekdays (A10), which are deferred to PixelLift R1.
   - "Target 400 · unit unspecified" cannot occur. The parser stores distance with a required unit (core/src/model.rs:223, :230-236). A distance without a unit does not parse as a distance and shows as "Sheet says: <text>".
   - The weekday on the Next card ("Wednesday") is the sheet's day label, not the calendar day. It can read "Wednesday" on a Thursday. The author chose to keep it.

### Staging

1. **Docs, no code.** Record D1-D8 as "Review round 4 amendments" P1..Pn in the Epic 1 design doc, before :1209, with pointer notes at :438, :439, :441, :474 and :1200. Add a CHANGELOG "Decided" entry. Update the M5 row and release gate with the clock rule.
2. **Write-path changes.**
   - `append` returns record ids.
   - Prefill fires only on a NOW identity change, using `FieldValue` origins.
   - Double-tap guard: UI lock plus `isLogged` re-check, also covering Retry and the add-set menu.
   - Haptic plus the "Last logged" line with Undo via `SetVoided` (`reason: "undo"`), and an `.error` path for failures.
   - Skip set, and status-aware `isLogged` and `WeekStats`.
   - History tap-to-correct with blank-field validation.
   - A `session` logger category.
   - Rewrite WorkoutAppUITests.swift:23-28 to wait for NOW to advance.
3. **Read-path changes.**
   - Shared prescribed-progress helper.
   - Focus-session summary.
   - Active, completed and Next cards; Next hidden while a session is open.
   - `WeekStatsTests.swift`.
   - "Cycle" labels.
   - "+" Resume relabel.
   - All D8 wording.
4. **Release prerequisite.** Exclude the debug fixture from Release builds (design doc :996, :1155).
5. **Verify.** Run the full suite, the D4 and D7 acceptance tests, and the manual E2E pass (design doc :1860-1863). Measure the Home recompute cost under the session screen.
6. **Ship.** Upload the first TestFlight build. The 2-week clock starts (D1).

### Success tests to automated checks

| Test | Automated check | Manual only |
| --- | --- | --- |
| 1. Resume | Force-quit test asserts the active card text and the NOW exercise and set. Pulldown-first then relaunch lands on Bench set 1. Undo then relaunch lands on the voided set. The "Set n of m" chip needs an accessibility identifier. | Finding Resume without hunting |
| 2. One-tap log | Edit reps, tap once, assert the next set and an unchanged target. Two taps about 100 ms apart, assert count +1. D4 acceptance test. | Not mistaking the target for the result |
| 3. Offline reopen | Existing test (WorkoutAppUITests.swift:12-44), plus NOW position, Undo-then-relaunch and skip-then-relaunch | None |
| 4. Diary fix | D7 acceptance test: tap row, correct 21 to 12, relaunch, assert value and unchanged set count. Blank field keeps Save disabled. | Finding the edit cue |
