# Import Phase 1: One Row per Day, Exercises Packed in a Cell

*   **Author:** Jesse Ngolab
*   **Status:** Proposed (2026-11-28)
*   **Direction:** [Universal Program Import: Direction and Phases](./universal_import_direction.md), phase 1
*   **Review:** [consolidated report](../reviews/universal_import/consolidated_review_report.md), action items A2, A5, A6, A12, A22; [answers](../reviews/universal_import/review_answers.md) Q2, Q3, Q10
*   **Builds on:** [Epic 1 design](./epic1_import_and_offline_logging.md): the import pipeline, round 2 amendment A1 (how `HeaderTableRecognizer` was added), the grammar, the review screen
*   **Paths:** relative to the repo root

## The Problem

A TestFlight tester imported `12_day_workout_program.xlsx`, and PixelLift refused it with "This file's layout isn't supported yet." The author got the same error. The file is a valid `.xlsx`.

Its training sheet, "12-Day Plan", has one row per day:

| Day | Focus | Exercises | Estimated Duration |
| :--- | :--- | :--- | :--- |
| 1 | Full Body Strength | Squats – 3 × 12 ⏎ Push-ups – 3 × 10 ⏎ Glute bridges – 3 × 15 ⏎ Reverse lunges – 3 × 10 ⏎ Plank – 3 × 30 sec | 30–45 min |
| 7 | Rest Day | Rest ⏎ Optional gentle walk ⏎ Light stretching if desired | Rest / optional |

(⏎ is a line break inside the cell.) A second sheet, "Guidelines", holds seven lines of general advice.

**Why it's refused today:**
1.  **The only recognizer is `HeaderTableRecognizer`** (`core/src/recognize/mod.rs:103`). It needs Day, Exercise, Sets and Reps columns (`header_table.rs:47`). This sheet has "Exercises", and no Sets or Reps.
2.  **Normalization destroys the line structure.** `normalize_text` turns line breaks into spaces, and en dashes into `-` (`core/src/grid.rs:80`), so the exercise grammar would read "Squats - 3 x 12" as a superset of two exercises.
3.  **The grammar has no "N × M" form.** The set count needs the word "sets" (`core/src/grammar/prescription.rs:51`).
4.  **Sheet ranking favors only header tables.** Only `find_header` earns the +1000 boost (`core/src/sheet_score.rs:47`), so in a workbook with several sheets this layout may not rank first.

## Goals

*   **G1. The tester's layout imports.** Every exercise line becomes one exercise row, in order, under its day.
    *   *Check:* a fixture shaped like the tester's file imports with 100% of exercise lines present and every field as expected (an `insta` snapshot).
*   **G2. Nothing is silently dropped.**
    *   Focus becomes part of the day's label.
    *   Estimated Duration is kept as text on that day.
    *   Lines with no numbers become day notes.
    *   Lines with numbers that don't parse become "unsure" rows on the review screen.
    *   *Check:* the fixture's draft accounts for every non-empty line, and a test asserts the count.
*   **G3. No regression.** Every existing import behaves exactly as before.
    *   *Check:* all existing `insta` snapshots and `core/tests/personal_xlsx.rs` pass unchanged.
*   **G4. The recognizers don't overlap.** No fixture is accepted by both recognizers.
    *   *Check:* a test runs every fixture through both recognizers' `accepts()`.
*   **G5. Deterministic.** The same file always gives the same draft. No AI (Q3).

## Non-Goals

*   Other layouts, the fallback for unknown layouts (phase 2), and other file formats (phases 3-6).
*   Importing the "Guidelines" sheet. Phase 1 keeps today's behavior: only the selected sheet is imported, and the review screen still offers the other sheets. See Open Question 1.
*   Prescribed weights, scheduling, progression and records (direction decisions 6 and 7).
*   Structural edits on the review screen (direction decision 8).

## Technical Plan

### 1. A new recognizer: `PackedDayRowRecognizer`

A new file, `core/src/recognize/packed_day_rows.rs`, registered in `registry()` **after** `HeaderTableRecognizer`.

**Header roles.** It searches the first 10 rows for a header row, like `find_header`, using an extended role map:

| Header text (after `header_key`) | Role |
| :--- | :--- |
| `day`, `session`, `workout` | Day key (existing) |
| `exercises`, `workout plan`, `exercise list` | **Packed exercises** (new `ColumnRole::PackedExercises`) |
| `focus`, `title`, `theme` | **Day title** (new `ColumnRole::DayTitle`) |
| `estimated duration`, `duration`, `time`, `notes` | Note (existing role) |
| anything else | Ignored, but its non-empty cells are still kept as day text, so nothing is dropped |

**`accepts(sheet)` is true only when all of these hold:**
*   a header row has a day-key column and a packed-exercises column
*   there's no Sets or Reps column, so it never overlaps `HeaderTableRecognizer` (G4)
*   at least 70% of the packed lines that contain a digit split into a name and a prescription the grammar can parse (§2)

**`recognize(sheet)`**, for each data row below the header:
*   **The day label** is the day key, as "Day 1", with the title appended when present: "Day 1 · Full Body Strength". Emitted as a `DayHeading` row.
*   **Rest days:** if the title is "Rest Day", or every packed line lacks a digit, the day is marked as a rest day (`Day.rest_day`, which already exists in the model).
*   **Packed lines:** each line is split per §2 and emitted as one `Exercise` row with `day_label`, `exercise_text` and `prescription_text` filled separately. `DraftRow` and `RowText` already keep the exercise and the prescription apart (`core/src/assemble.rs:45-71`), so assembly, the review screen, the quick buttons and `build_program` need no change.
*   **Note and ignored columns:** their text is kept on the day, for example "Estimated duration: 30–45 min", through the row role that assembly turns into day-level raw text (`Block::Raw`).

### 2. Splitting a packed cell

*   **Split on the cell's `raw` text**, at line breaks, before normalization. `Cell.raw` keeps them (`core/src/grid.rs:41`).
*   **For each trimmed, non-empty line:**
    1.  Find the **last** separator, one of " – ", " — ", " - " or ": " with its surrounding spaces, such that the text to its right parses as a prescription. The left part is the exercise name. The right part is the prescription. Splitting only at a separator with spaces keeps hyphenated names whole: "Push-ups" stays one word.
    2.  **A per-side suffix** ("each leg", "each side", "per side", "each arm") is read by the grammar (§3) and sets the existing `SetGroup.per_side` flag (`core/src/model.rs`). "Lunges – 3 × 10 each leg" becomes Lunges, 3 sets of 10, per side.
    3.  **A line with no digit** ("Rest", "Optional gentle walk") becomes a day note, not an exercise.
    4.  **A line with a digit that doesn't split or parse** becomes an exercise row whose prescription is the remaining text, with a warning. The review screen shows it as unsure, so it's never dropped and never filled in.

### 3. Grammar: the "N × M" form

`core/src/grammar/prescription.rs` gains a sets-times-target form. Note that normalization does **not** map "×" (`grid.rs:80` maps only dashes and spaces), so the grammar matches the character itself.

| Input | Parses as |
| :--- | :--- |
| `3 × 12`, `3 x 12`, `3x12`, `3 X 12` | 3 sets of 12 reps |
| `3 × 30 sec`, `3 × 30 s` | 3 sets of 30 seconds (existing unit words) |
| `3 × 8-10` | 3 sets of 8 to 10 reps (existing range) |
| `3 × 10 each leg`, `3 × 8 per side`, `3 × 10 each arm` | 3 sets of 10 with `per_side = true`. The field exists in the model, but no grammar phrase sets it today |
| `20 min`, `15-20 min` | open count of 20 minutes (or 15 to 20). **Already parses today** |

*   Checked against the current parser on 2026-11-28: every "×" form, and every per-side phrase, fails to parse today. "20 min" and "15–20 min" already parse, as an open count of seconds.
*   The `x` form needs a digit on both sides, so exercise names containing "x" are unaffected.
*   The canonical text writer (`core/src/grammar/canonical.rs`) keeps writing its existing canonical form. `canonical_round_trips` gains the new inputs.

### 4. Sheet ranking through the recognizer list

`score_sheet` (`core/src/sheet_score.rs`) gives the +1000 boost to a sheet that **any** recognizer in `registry()` accepts, instead of calling `header_table::find_header` directly. Ranking of header-table sheets is unchanged, and a packed-day-row sheet now ranks above sheets like "Guidelines".

### 5. Error message

Unchanged: PR #18's message still describes the header table. Once phase 1 ships, it can also mention "or one row per day with exercises listed in a cell". That's a one-line follow-up in `Core/CoreBridge.swift`.

## Implementation notes (2026-11-28, branch `feat/import-phase1-packed-day-rows`)

Built and tested. It differs from the plan above in three places:

1.  **Day text becomes program notes, prefixed with the day.** Assembly has no day-level notes: note rows become program notes (`core/src/assemble.rs`, `build_from_rows`). So the extra columns and the no-digit lines are kept as program notes such as "Day 1 · Full Body Strength · Estimated Duration: 30-45 min". The day prefix also stops a note that starts with "Rest" from being read as a rest-between-sets rule (`note_kind_for`).
2.  **A rest day becomes one note, not a day.** The Swift rotation doesn't read `Day.rest_day`, so an empty day would be offered as a workout with no sets. A day with no exercise lines is kept as one note instead: "Day 7 · Rest Day: Rest; Optional gentle walk; …".
3.  **One continuous bout becomes one set** (the author's decision, 2026-11-28: "normalize clear information, not invent missing workout structure").
    *   "Brisk walking – 20 min" imports as 1 set of 20 minutes.
    *   It applies only when the prescription is a single duration or duration range, with no set count, reps, per-side or technique.
    *   It doesn't apply when the exercise name suggests intervals or rounds (interval, round, circuit, EMOM, AMRAP, Tabata, HIIT, repeat). Those keep an open count and stay unsure for review.
    *   Explicit sets ("3 × 30 sec") are kept.
    *   It lives only in this recognizer (`one_bout_prescription`), so the header-table import is unchanged.

**Results:**
*   **The tester's real file:** 11 workout days and 49 exercises, with every line accounted for (49 exercises, plus 3 rest-day lines in a note). After decision 3, every row reads cleanly.
*   **The synthetic fixture:** `core/tests/packed_day_rows.rs`, 5 tests, uses explicit expected values (the repo has no `insta`).
*   **Existing tests:** all pass unchanged, including the 11 personal `.xlsx` tests.
*   **The recognizer-overlap test** covers all 6 fixtures.
*   **Checks:** clippy is clean, the XCFramework builds, and the iOS unit tests pass (68 of 68).

## Alternatives Considered

| Alternative | Decision |
| :--- | :--- |
| **A. A new recognizer for this layout family** | **Chosen.** It follows the existing extension point, is testable alone, and leaves the header-table path untouched. |
| B. Widen `HeaderTableRecognizer` to accept a packed column | Rejected: it couples two layouts in one recognizer, and risks regressing the personal `.xlsx` (G3). |
| C. Only a paste-text fallback | Deferred to phase 2: the tester would have to retype the program. |
| D. Let the user assign column roles on the review screen | Stays rejected (Epic 1 Alternative I, direction decision 8). |
| E. Rewrite "3 × 12" into "3 sets 12 reps" inside the recognizer, instead of extending the grammar | Rejected: the review screen should accept what the lifter types, and "3x12" is common in row edits too. |

## Risks and Mitigations

| Risk | Mitigation |
| :--- | :--- |
| Exercise names that contain numbers or dashes ("21s", "3-way raise", "T-bar row") split wrongly | Split only at a separator with spaces, and only where the right side parses; "T-bar" has no spaces. A fixture line covers each. |
| The two recognizers both accept a sheet | Mutually exclusive accept rules (packed column and no Sets/Reps, vs. Sets/Reps required), plus the G4 test |
| The wrong sheet is chosen | Ranking through the registry (§4); the review screen still lets the lifter change the sheet |
| The new grammar form changes existing parses | It only adds a form that today fails to parse; all existing snapshots must stay unchanged (G3) |
| The M5 freeze | Built on a branch that isn't merged into `main` until the gate passes (Q10) |
| The tester's file is private | The committed fixture is synthetic, with the same structure: the header, en dashes, "×", line breaks in cells, a rest day, a second sheet |

## Open Questions

1.  **The "Guidelines" sheet.** Its seven lines (warm-up, rest between sets, stop if you feel pain) are useful advice. Phase 1 leaves unselected sheets out, as today. Should a later phase import a text-only sheet as program notes? The author decides when phase 3 is designed.
2.  ~~**Timed lines without a set count.**~~ Decided 2026-11-28: one continuous bout becomes one set (implementation note 3).

## Detailed Implementation Plan

Branch: `feat/import-phase1-packed-day-rows`, from `main`. Not merged before the M5 gate passes.

1.  **Fixture:** `fixtures/packed_day_rows.xlsx`, synthetic, with the tester's structure, including the rest day, a "3 × 10 each leg" line, minute targets, and a second notes sheet. Generated by a script in `scripts/`, like the existing fixture helpers.
2.  **Grammar:** the "N × M" form in `core/src/grammar/prescription.rs`, with unit tests for every row of the §3 table, plus `canonical_round_trips` cases.
3.  **Recognizer:** `core/src/recognize/packed_day_rows.rs`, the two new `ColumnRole` variants, and registration in `core/src/recognize/mod.rs`. Unit tests for the line splitter, covering each §2 rule and each Risks fixture line.
4.  **Sheet ranking:** `core/src/sheet_score.rs` uses the registry. A test confirms the packed sheet outranks the notes sheet, and that the personal `.xlsx` ranking is unchanged.
5.  **Integration test:** `core/tests/packed_day_rows.rs`. It parses the fixture end to end, takes an `insta` snapshot of the draft, asserts the line count (G2), and runs the overlap test across every fixture (G4).
6.  **Regression:**
    *   `cargo test --workspace` passes, with every existing snapshot unchanged (G3).
    *   `scripts/build-xcframework.sh` succeeds.
    *   The iOS unit tests pass.
7.  **Manual check:** import the tester's real file on the simulator from the branch build, and confirm 12 days and every exercise line in review.
8.  **After the M5 gate:** merge, update `CHANGELOG.md`, add the one-line message follow-up (§5), and upload a TestFlight build for the tester.
