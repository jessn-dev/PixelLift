# Fixtures

Test inputs and hand-written expected outputs. This repository must stay **private**.

## `personal_xlsx/`

* `Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx`: the author's current 3-day program (Epic 1 round 2 amendment A3), used by the `HeaderTableRecognizer` gate.
* **Trimmed on purpose.** It was made from the original in `workout_samples/` (git-ignored) with `scripts/trim-personal-xlsx.py`:
    * kept: `Training_#1`, `Split_Training`, `12-Week Roadmap`, `Workout Log` (the sheet-choice test needs it as a decoy)
    * removed: `Reminders` (gym name, starting body weight), `Nutrition`, `food_reminder_sheet`, `Body Progress` (body weight, body-fat estimates)
    * the "Suggested training window" row is replaced with "Weekly split", and document metadata is stripped
* Re-run the script whenever the program file changes. Never commit the untrimmed file.
* `expected/program.json` (to write): the hand-written expected output.

Other fixtures (group A `.ods`, LiftVault `.xlsx`) are added in M0 and M2, as described in the Epic 1 design (#37-#40).
