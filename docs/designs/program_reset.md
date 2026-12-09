# Program Reset: Start the Active Program Over

*   **Author:** Jesse Ngolab
*   **Status:** **Decided** (JBN-decisions 2026-12-04, R1 to R4, all option A). The two follow-up details are Decided too (JBN-decisions 2026-12-04, see "Follow-up decisions"). Built 2026-12-08 on JBN's request ("build 6-8"), ahead of the M7 check that R4 named; not released. Releasing it restarts the M7 two-week check, because ProgramDetailView changes.
*   **Date:** 2026-12-04
*   **Source:** TestFlight feedback (Image #9, 2026-12-04): reset a program, start it from the beginning.
*   **Builds on:** [My Programs](./programs_and_versions.md) (Locked: history never changes), the rotation (design entry #54, `Domain/Rotation.swift`).
*   **Paths:** app paths are relative to `ios/WorkoutApp/WorkoutApp/`.

--------------------------------------------------------------------------------

## Overview

The active program's screen gets a "Start over at Day 1" action. After a confirmation, the next workout is Cycle 1, Day 1. Past sessions keep the day and cycle they were logged with. The reset is stored with the event PixelLift already writes for "Make active, start at Day 1".

## What exists today

*   Home shows "Cycle 7 · Day 3". The day moves on after each finished or skipped day; after the last day the cycle number goes up by one (`Rotation.advance`).
*   Home › Pick another day › Day 1 restarts the day order, but the cycle number keeps counting.
*   Programs › Make active, start at Day 1 (for a program that isn't active) writes `VersionActivated` with mode `startOver`. It resets the day but keeps the cycle number, so Cycle 7 of program A becomes Cycle 7 of program B.
*   The cycle number is shown on Home and saved on each session (`SessionStarted.week`). It doesn't choose which week of a multi-week program is used: PixelLift always uses the program's first week.

## Decisions (JBN, 2026-12-04)

| Question | Decision |
| :--- | :--- |
| R1. What does start over reset? | **A. Day 1 and Cycle 1.** Cycle 7 · Day 3 becomes Cycle 1 · Day 1. |
| R2. Where is the button? | **A. The active program's screen** (`Features/Program/ProgramDetailView.swift`), with a confirmation. |
| R3. How is it stored? | **A. Reuse `VersionActivated` with mode `startOver`** on the active version. `startOver` also sets the cycle to 1. No new event type. |
| R4. When to build? | **A. After the M7 check, 2027-01-01.** The build changes `ProgramDetailView`, a writer file, so it would restart the 2-week gate. |

**Rule:** a reset never deletes or rewrites history. Every past session keeps its original cycle and day.

## Design

### The action and its words (JBN, 2026-12-04)

On the active program's screen, a button **Start over at Day 1** opens a confirmation:

*   **Title:** Start program over?
*   **Message:** Your next workout will start at Cycle 1, Day 1. Your workout history will not be deleted.
*   **Buttons:** Cancel / Start over

### What it writes

`VersionActivated(programId: <active program>, versionId: <active version>, startDayIndex: 0, mode: .startOver)`, through `store.append` like every other diary entry.

### What changes in the rotation

`Rotation.activate` sets `week = 1` when the mode is `startOver`, besides `lastPosition = -1` as today. Because the "Make active, start at Day 1" switch writes the same mode, a switch to another program also starts at Cycle 1. That fixes the cycle number carrying over between programs (part of R3 A). `now` and `scheduled` keep today's behaviour.

### Older builds

An older build replaying the diary reads the same event and shows Day 1, but keeps the old cycle number, because it doesn't reset `week`. Only the Home label differs; no entry is lost or misread (Epic 1 G9).

## Follow-up decisions (JBN, 2026-12-04)

1.  **No reset during a workout.** While a workout is active (started and not finished or ended), "Start over at Day 1" is greyed out with the note "Finish or end your current workout before restarting this program." It is enabled again once the workout is finished or explicitly ended. Why: finishing a session moves the rotation to the day after that session's day, so a reset made during a Day 3 session would be overwritten when it finishes. Disabling the action avoids conflict rules in the diary.
2.  **A scheduled version switch stays scheduled.** A reset doesn't cancel another explicit choice. It sets the active program's next day to Day 1 and the cycle to 1; the scheduled switch stays pending and activates at the next cycle boundary after the reset, that is, at the end of the restarted Cycle 1. A reset never activates the new version at once. Example: on Cycle 7 with version B scheduled for the end of the cycle, a reset gives Cycle 1, Day 1, and B starts when Cycle 1 ends. This is what `Rotation.activate` already does when it re-activates the same version: it clears a pending switch only for the version being activated.

## Verification (when built)

*   `Rotation` unit test: `startOver` sets Day 1 and Cycle 1; `now` and `scheduled` don't change the cycle.
*   Projector replay test: sessions logged before a reset keep their cycle and day; the next session is Cycle 1, Day 1.
*   UI test: active program › Start over at Day 1 › Start over; Home shows "Cycle 1 · Day 1"; Cancel changes nothing.
*   UI test: with a workout in progress the action is greyed out and shows the note; after Finish it is enabled.
*   `Rotation` unit test: a reset with a scheduled switch keeps it pending, and the switch activates when the restarted cycle wraps.
