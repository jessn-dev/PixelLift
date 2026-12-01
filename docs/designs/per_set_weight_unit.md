# Per-Set Weight Unit: Type kg or lb on Any Set

*   **Author:** Jesse Ngolab
*   **Status:** Accepted (JBN-decisions 1A, 2A, 3A, 2026-11-28)
*   **Date:** 2026-11-28
*   **Builds on:**
    *   [Epic 1 design](./epic1_import_and_offline_logging.md), entry #56 (weights and units)
    *   [Glance, Log, Put Down](./glance_log_put_down.md) (the NOW card, drafts, the write path)
*   **Related:** [Personal Records v0](./personal_records_v0.md) (compares in kg) and [Effort-Aware Set Suggestions](./effort_aware_set_suggestions.md) (pre-fills)
*   **Paths:** app source paths are relative to `ios/WorkoutApp/WorkoutApp/`.

## Overview

PixelLift has one weight unit for the whole app (Settings › Units › Weight, `UnitSetting`). Every set is saved in that unit, and every screen shows weights converted to it (`Weight.converted(to:)`, exact 0.45359237 kg per lb, rounded to the nearest 0.5).

This change lets the lifter type a set's weight in the other unit, without changing the app setting. The set is saved exactly as typed, with its unit. Every other screen keeps showing the app's unit, as today.

## The Problem

The author's own case (2026-11-28):
*   The app is set to lb.
*   Today's gym shows kg on its plates and machines.
*   The lifter benches 60 kg.

Today they must convert in their head and type 132.5, which saves "132.5 lb": a number they never lifted, and a rounding step they didn't choose.

## Goals

*   **G1. Type in either unit.** The weight field on the NOW card has a `kg | lb` switch. It starts on the app's unit.
*   **G2. Save what was typed.** Log saves `Performed.load = "60"` and `Performed.unit = kg`. Both fields already exist (`Storage/Events.swift`), so there's no schema change, and the backup contract already carries `unit`.
*   **G3. Show in the app's unit elsewhere.** History, the Last logged line and the "From last time" line show the set converted to the app's unit, as today. When the set was typed in the other unit, they show the original next to it: "132.5 lb (60 kg)".
*   **G4. Compare exactly.** Personal records and any rule that compares weights convert to kg with the exact factor and no display rounding. This is the inclusive 0.5 kg tolerance in `personal_records_v0.md` §4.
*   **G5. Correct in either unit.** The History Correct sheet gets the same switch. A correction keeps the set's unit unless the lifter changes it.

## Non-Goals

*   **A converter screen or calculator.** The switch on the field covers the need.
*   **A unit remembered per exercise across sessions** (Decision 2). The pre-fill uses last time's unit instead (Decision 3).
*   **Changing the app-wide setting or past sets.** Stored values never change (entry #56).
*   **Plates, or equipment increments.**

## Decisions (JBN-decision, 2026-11-28)

**Rule:** switching the unit changes the unit used for entry and display. It never changes an existing saved weight or any historical record. Each set is saved as typed, with its unit, and the diary behaves as before.

1.  **Display precision: A, the nearest 0.5** (today's rule). 60 kg shows as 132.5 lb, and 100 kg as 220.5 lb. This matches practical plate loading, and leaves every existing converted display unchanged.
2.  **Unit switch: A, for that exercise, for the rest of the session.** Switch Bench Press to kg, and later Bench Press sets in that workout start in kg. Gyms can mix equipment units, so the lifter shouldn't switch before every set. Other exercises aren't affected. The next session starts from Decision 3.
3.  **Pre-fill unit: A, last time's unit.** If Bench Press was last logged at 60 kg, the card pre-fills 60 kg. That avoids conversion and taps on the same equipment. At an lb gym, the lifter switches Bench Press to lb for that session.

Open Questions: none.

## Technical Plan

| Part | Change |
| :--- | :--- |
| NOW card (`Features/Session/GuidedSetView.swift`) | A `kg \| lb` switch next to the weight field; a "≈ 132.5 lb" helper under the field when it differs from the app's unit; the draft holds the unit; Log writes `Performed.unit` from the draft, not from `UnitSetting.current`; `PendingRetry.log` carries the unit |
| Drafts (`Domain/DraftBook.swift`) | A unit next to the weight in each draft, plus the session's per-exercise unit choice (Decision 2), held in memory like other drafts |
| Pre-fill (`Suggestion`) | Uses last time's unit (Decision 3) |
| History rows and Correct (`Features/History/HistoryView.swift`) | Rows show "app unit (original)" when they differ; Correct gets the switch and keeps the set's unit |
| `Domain/Units.swift` | A new `Weight.kilograms` (exact, unrounded) for comparisons; `converted(to:)` stays as it is for display |
| Diary schema | **No change.** `Performed.unit` already exists for every set |

## Risks and mitigations

| Risk | Mitigation |
| :--- | :--- |
| Logging in the wrong unit without noticing (typing 60 meaning lb while the switch is on kg) | The switch and the "≈" helper sit next to the field; Last logged shows "60 kg (132.5 lb)"; Undo and Correct fix it |
| The previous build reads a set saved in the other unit | Already supported: every set carries its unit, and older builds convert for display |
| Comparisons drift from display rounding | Comparisons use the exact `Weight.kilograms`, never the rounded display value (G4) |

## Sequencing

`GuidedSetView.swift` and `HistoryView.swift` are writer files under the M5 freeze, so this ships **after the M5 gate** (about 2026-12-08), alongside Effort-Aware v0 if convenient. Both touch the NOW card.

## Verification

*   **Unit tests:**
    *   a set typed in kg is saved as kg while the app is set to lb
    *   Retry keeps the unit
    *   a correction keeps or changes the unit
    *   `Weight.kilograms` is exact (220.5 lb gives 100.0171 kg)
*   **UI test:** with the app set to lb, switch to kg, log 60, and check that History shows "132.5 lb (60 kg)".
*   **Rollback check:** a diary with mixed-unit sets opens in the previous build.
