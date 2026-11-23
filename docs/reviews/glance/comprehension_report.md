# Stage 6: Comprehension Test

* **Target:** `docs/designs/glance_log_put_down.md` (FeatureRange lines 1-483, DetailedRange lines 484-790)
* **Reviewer:** egm-comprehension (completed). It read only the target document: no reading list, no other repository files.
* **Result:** 0 Blockers, 7 Majors, 9 Nits. The reviewer could paraphrase every section.
* **Elephant note:** Finding 9 is wrong. The project file really is named `project.xcproj` (`ios/WorkoutApp/WorkoutApp.xcodeproj/project.xcproj`, in Xcode's JSON project format). The others stand.

## What this proposes

This is one pass over PixelLift, an offline iPhone workout log, and it ships in the first TestFlight build. That build starts a 2-week "no data loss" clock for milestone M5. The pass has four parts:

- **Home:** one state-dependent card comes first: the open workout with Resume, today's finished workout, or the next workout with Start. The progress rings move below it.
- **Session screen:** the target becomes the headline. Log set gives a success haptic and a persistent "Last logged ... Undo" line. A 700 ms lock plus a re-read of saved sets stops a double tap from saving twice. Typed values are kept as per-set drafts that later writes cannot wipe. A new Skip set action records a set as deliberately skipped.
- **History and wording:** History rows open Correct on tap, with a pencil cue. Rotation passes are renamed "Cycle", and the spreadsheet note gets the label "Program note".

How it is built: iOS-only changes with no Rust, FFI or parser change and no new event type. Undo appends the existing `SetVoided` event with a new optional `reason: "undo"`. On relaunch, an "Undo hold" is rebuilt from the diary so Resume returns to the undone set. One shared `SetProgress` module supplies every count. `HomeFocus` chooses the first card. A new `session` log category and a launch-time `DiaryCheck` compare the diary with the screens; the check runs on DEBUG and TestFlight builds only.

## How the existing system works, per this document

A SwiftUI app sits over a Rust core. It keeps an append-only diary of events (`EventRecord`, written only through `EventStore.append`). Screen data such as `SetView` rows is rebuilt from that diary by a "Projector", and Settings has a "Rebuild projections" action. Today, Log set flashes "Saved ✓" for 1 second, has no haptic, and leaves the button active while the card moves on. That lets a second tap save the next set with copied values. Every write also re-runs prefill, which wipes typed values. A program is a rotation of days with a `week` counter that is really a pass count. Sessions are either program sessions (planned sets) or free sessions (no plan). Home shows four rings above the workout card, and History correction is hidden behind a swipe.

## Findings

### 🟡 Major

1. **D1-D8 decisions are used everywhere but never stated** (lines 19, 61, 66, 137, 229, 246, 266-268, and most "Why:" lines 497-765).
   - **Problem:** a new reader cannot tell what D3, D5, D6, D7 or D8 decided. Most are only cited by number and point to `concepts_brief.md`. G7 and section 6 depend on "the D8 wording table", which this document does not contain. Section 6 lists the strings, but a reader cannot tell whether that list is the whole table. D5 is described only indirectly, through the "Accepted difference" note at line 229.
   - **Fix:** add a short table after "Decisions made while drafting" (line 137) with one line per D1-D8 decision. Either copy the D8 wording table in, or say that section 6 is the complete table.

2. **Core domain terms are never defined** (lines 11, 133, 165-167, 173, 203, 227, 233-247, 251, 286).
   - **Problem:** these terms carry the design but are never defined:
     - **Storage:** "diary", "projections" / "Projector", `EventRecord` vs `SetView` (and that `SetView` is a projection row keyed by `eventId`).
     - **Program structure:** "slot" / `slotRef` (block/index), "prescribed" set (as opposed to extra or warm-up), "active version" / program version, "rotation".
     - **Ad-hoc items:** "an added exercise" (line 203; `"adhoc:<name>"` at line 591).
     - **`VersionActivated` "on a wrap"** (line 173): what a wrap is, and why appending one event can add a second.

     A reader who knows event sourcing can guess most of these. But `DiaryCheck` ("logged minus voided" compared with non-voided `SetView` ids) and the Undo hold query only make sense once these are pinned down.
   - **Fix:** add a short "Terms" list after the Overview. One line each: diary/event, projection/`SetView`, slot, prescribed/extra/warm-up, program session vs free session, rotation (day index plus pass counter `week`), program version and wrap, added exercise.

3. **The `append` single-event return type contradicts itself** (line 173 vs line 503).
   - **Problem:** line 173 says "The single-event form returns the first id." Line 503 says "The single-event form returns `[UUID]` too." An implementer cannot tell which signature to write.
   - **Fix:** choose one and use it in both places.

4. **"The four progress rings" are never named** (lines 38, 50, 81, 263, 344).
   - **Problem:** G6 promises that the card, header and rings "cannot disagree". Section 4 changes "Sets today" and session qualification. But the reader never learns what the four rings measure. "Sets today", "This week" workouts and possibly XP can be inferred, but not confirmed. Line 710 also shows that the "Sets today" goal switches to the next day's plan when there is no session today, which is never explained in the feature range.
   - **Fix:** list the four rings once, with their numerator and denominator rules, and mark which ones this pass changes.

5. **Full Body A has inconsistent set totals across the journeys** (lines 40, 93, 111, 127-129).
   - **Problem:** CUJ 1 and CUJ 4 give Full Body A 20 planned sets ("4 of 20", "19 of 20 · 1 skipped"). CUJ 7 and the Problem section give it 21 ("20 of 21"). Counts are supposed to use "planned sets only" (G6), so a reader will think either the example is wrong or extras count toward the total.
   - **Fix:** use one total in every example. If 21 is deliberate (for example, a different program version), say so.

6. **The weekday on the Next card looks like a schedule** (lines 73, 129, 261, 336-338, 567).
   - **Problem:** the document says the rotation never reads the calendar and that planned weekdays are deferred. Yet the Next card reads "Next workout · Full Body B · Wednesday". Only by reading `DayLabel` closely does a reader see that "Wednesday" is free text split from the spreadsheet's day label. A reader, or a lifter, could take it as the date the workout is due.
   - **Fix:** in section 5 and CUJ 7, state that the weekday is text copied from the sheet's day label, not a date the app computes. Say whether that ambiguity on screen is accepted.

7. **"Design doc" is referenced by line number but not named until line 757** (lines 296, 407, 419, 472, 679).
   - **Problem:** "design doc `:996`, `:1155`", "the rollback rule at design doc `:789-790`" and "release gate (`:1864-1867`)" point at a file the feature range never names. The rollback rule's content is also never stated directly; a reader has to piece it together from Alternative P and line 468 ("an older build can open the store and read every event").
   - **Fix:** at first use, write "the Epic 1 design doc (`docs/designs/epic1_import_and_offline_logging.md`)". State the rollback rule in one sentence in Non-Functional Requirements.

### 🟢 Nit

8. **Path bases differ between the two ranges** (line 133 vs line 486).
   - **Problem:** line 133 says iOS paths are relative to `ios/WorkoutApp/WorkoutApp/`. Line 486 says `ios/WorkoutApp/`. The file names in each range are consistent with their own base, but a reader moving between the ranges can resolve a path wrongly.
   - **Fix:** use one base, or say clearly at line 486 that the base changes.

9. **The project file name looks wrong** (line 675). *(Elephant note: this finding is wrong; see the top.)*
   - **Problem:** `WorkoutApp.xcodeproj/project.xcproj` is not the usual Xcode file name. The standard name is `project.pbxproj`.
   - **Fix:** check and correct it.

10. **Q1-Q4 are cited but never shown** (line 85).
    - **Problem:** "Q1–Q3 were resolved as T3, T2 and T4" maps question numbers the reader never saw.
    - **Fix:** drop the Q numbers, or give each question in a few words.

11. **`TargetEvent` is introduced without saying it is the payload of `SetVoided`** (lines 141, 166, 221).
    - **Problem:** T1 says the field goes on "the `SetVoided` payload". Line 221 then says `TargetEvent` gains it, and that `ActivityVoided` writes nothing. A reader has to work out that `SetVoided` and `ActivityVoided` share the payload type `TargetEvent`.
    - **Fix:** add one clause at line 221 saying so.

12. **`HomeFocus` inputs differ between ranges** (line 251 vs line 561).
    - **Problem:** line 251 lists the rotation and the active version as inputs. The signature at line 561 has `progress:` and `hasProgram:` and no rotation. Yet `.active` carries cycle and day, and the Next card needs rotation data.
    - **Fix:** make the input list match, or say where the cycle and day values come from.

13. **Undo edge cases are left implicit** (lines 215-229, 553, 612-613).
    - **Problem:** a reader cannot answer these questions from the document:
      - **Undo of a skipped set:** the "restored" draft has no saved weight or reps, so what fills the fields?
      - **Undo hold for an extra or warm-up set:** after a relaunch, how does `UndoHold.find` behave for a voided set with no planned slot? It presumably returns nil, but the rule at line 553 does not say.
      - **Repeated Undo:** once a hold ends because the lifter picked another set, the Last logged line falls back to the previous non-voided set. Is it intended that a second Undo can then void an older set?
    - **Fix:** add one sentence for each case.

14. **Some behaviour appears only in the DetailedRange** (lines 615, 645, 672).
    - **Problem:** "Extra-set numbering on screen: consecutive among non-voided extras" is a visible behaviour change that the feature range never mentions. The `-in-memory-store` / `-run-diary-check` launch arguments are introduced only at line 672, but line 753 depends on them.
    - **Fix:** mention extra-set renumbering in section 6. Define the test launch arguments once.

15. **Minor undefined project shorthand** (lines 11, 73, 80, 242, 306, 313).
    - **Problem:**
      - "Epic 1", "M1–M4" and "PixelLift R1" are undefined project terms. M5 is defined.
      - "A10" is partly explained inline as planned weekdays.
      - "XP" / "XP preview" is never explained (presumably a gamification score).
      - "the zoom-out reviewer" and the other named reviewers are never introduced.
    - **Fix:** add a few words of explanation at first use, or add them to the Terms list from finding 2.

16. **The Home table's "Otherwise" row is hard to parse** (line 257).
    - **Problem:** "Otherwise | the Next card itself | first card" puts "first card" in the "Next card" column, which reads oddly.
    - **Fix:** write "Otherwise: the Next card is the first card; no separate focus card."
