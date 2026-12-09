# Warm-up Sets in Programs

*   **Author:** Jesse Ngolab
*   **Status:** **Decided** (JBN-decisions 2026-12-07: W1 A, W2 B, W3 A, W4 A, W5 A), with three implementation requirements (JBN, 2026-12-07). Built 2026-12-08 on JBN's request ("build 6-8"), ahead of the M7 check that W5 named; not released. Releasing it restarts the M7 two-week check, because GuidedSetView and ProgramDetailView change.
*   **Date:** 2026-12-07
*   **Source:** item 5 of the remaining-work list (2026-12-04): "per-set weights and warm-up sets". Per-set weights shipped in build 18; this is the second half. Answered in the Claude Doc "PixelLift: Warm-up Sets: Decisions to Answer".
*   **Builds on:** [universal_import_direction.md](./universal_import_direction.md) decision 7 (prescribed weights), the "Write a program" form (`Features/Import/ProgramWriterView.swift`), the logging screen (`Features/Session/GuidedSetView.swift`).
*   **Paths:** app paths are relative to `ios/WorkoutApp/WorkoutApp/`.

--------------------------------------------------------------------------------

## Overview

A program can plan warm-up sets before an exercise's working sets. They come first on the set card, log with one tap as warm-ups, and never count as working sets.

## What exists today

*   **Logging:** "+ Warm-up or extra set" › Warm-up set logs `SetLogged` with `setKind: .warmup`, outside the plan.
*   **History:** warm-ups show greyed as "warm-up 1", "warm-up 2" (`Features/History/HistoryView.swift`).
*   **Excluded everywhere they should be:** personal records (`Domain/PersonalRecords.swift`), "Last time" (`EventStore.lastTime`), set progress (`Domain/SetProgress.swift`) and the heavier suggestion read working sets only.
*   **Program text:** a line starting "Warm up" or "Warm-up" is a program note (`NoteKind::WarmUp`, `core/src/assemble.rs`). No set group is a warm-up.

## Decisions (JBN, 2026-12-07)

| Question | Decision |
| :--- | :--- |
| W1. Syntax | **A. A leading part joined by "then":** `Squat - warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg`. The warm-up part can carry a weight list (`warm-up 2 x 5 @ 40, 60 kg`). A line without "warm-up" reads exactly as today. Warm-ups have reps or a time and an optional weight; no failure, drop set or RPE. |
| W2. Warm-up weight | **B. The program's weight the first time, then the lifter's history**, the same rule as working sets (JBN-decision 2026-12-02). No weight written leaves the field empty. |
| W3. In the workout | **A. Planned sets on the card:** "Warm-up 1 of 2 · 5 × 60 kg", then "Set 1 of 3". "Log set" logs it as a warm-up. "Skip warm-ups" jumps to set 1. |
| W4. Write a program form | **A. A "Warm-up sets" section with its own rows** (reps and weight), above Sets; "Add warm-up set". Empty rows write nothing. |
| W5. When to build | **A. After the M7 check, 2027-01-01**, in the same build as program reset and automated progression. W3 changes `GuidedSetView.swift`, a writer file, so it restarts the 2-week gate once for all three. |

**Fixed in every option** (already true for logged warm-ups): warm-ups never count toward records, "Last time", the heavier suggestion or sets left, and a skipped or missing warm-up never blocks Finish.

## Implementation requirements (JBN, 2026-12-07)

These clarify W1 to W5; they don't change them.

1.  **Warm-up identity.** Warm-up sets stay distinguishable from working sets in logging, storage, editing and history.
2.  **Set matching.** A warm-up's previous weight is matched by exercise and warm-up position (warm-up 1 to warm-up 1), never copied from the previous workout's first sets.
3.  **Editing during a workout.** Changing a planned warm-up never changes a warm-up already logged and never rewrites history.

## Design notes (Proposed; settled when built)

*   **Model:** `SetGroup` gets `warm_up: bool` (serde default `false`, skipped when false), so programs saved before it read unchanged. The grammar splits the line at ", then" into the warm-up groups and the working groups.
*   **Identity (requirement 1):** a planned warm-up logs `SetLogged` with `setKind: .warmup`, its `slotRef`, `setIndex` = its warm-up position (0, 1, …) and `prescriptionSnapshot`. A correction is a `SetCorrected` that keeps the target's kind. History, records and suggestions keep filtering on `setKind`.
*   **Matching (requirement 2):** the weight to fill in is the latest earlier warm-up with the same exercise name, `setKind: .warmup` and the same `setIndex`. With none, the program's weight; with no program weight, empty. A warm-up logged from the "+ Warm-up" menu outside the plan doesn't take a planned position.
*   **Editing (requirement 3):** a changed program is a new program version, as today; the diary only appends, so logged warm-ups and their snapshots stay as logged. The set card shows the plan of the version the session started with.
*   **Older builds:** they ignore `warm_up` and show planned warm-ups as working sets. Nothing is lost or misread (Epic 1 G9); only the extra sets show.

## Verification (when built)

*   Grammar tests: `warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg` gives two warm-up groups and one working group with their loads; a weight list on the warm-up part; a line without "warm-up" is unchanged; failure, drop set or RPE on a warm-up is an error.
*   Unit test: the warm-up weight comes from the program the first time, then from the same warm-up position last session, never from a working set or another position.
*   Unit test: a correction keeps `setKind: .warmup`; editing the program after logging leaves the logged warm-up and its snapshot unchanged.
*   UI test: the card shows "Warm-up 1 of 2" first; Log set, then Skip warm-ups goes to "Set 1 of 3"; Finish works with a skipped warm-up; History shows the warm-up greyed.
*   UI test: Write a program › Add warm-up set twice writes the warm-up part in "Reads as".
