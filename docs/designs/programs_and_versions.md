# My Programs: Names, Versions and Source Files

* **Author:** Jesse Ngolab
* **Date:** 2026-12-01
* **Status:** Locked (JBN-decision, 2026-12-01)
* **Related:** [workout_program_importer.md](./workout_program_importer.md) (RFC), [epic1_import_and_offline_logging.md](./epic1_import_and_offline_logging.md), `docs/recomendationsv1.docx` (My Programs, tab bar, calendar, strength)

iOS paths below are relative to `ios/WorkoutApp/WorkoutApp/`.

## Overview

Program management, program editing and keeping the source file are three separate capabilities. PixelLift builds only the first now. The priority is reliable imports, predictable program versions, and workout history that never changes after the fact. The import architecture stays as it is.

## Decisions

| Area | Decision |
|---|---|
| Program naming | Taken from the file name (extension removed) or the template name. |
| Renaming | Not supported yet. |
| Program editing | Import a new version. There is no in-place editing. |
| Version history | Every earlier parsed version is kept. |
| Original source file | Not kept. |
| Import metadata | File name, SHA-256 fingerprint, import date, import format. |
| Program data | The normalized, parsed program structure is kept. |
| Past workouts | Never rewritten when a program changes. |

### 1. Program names come from the import

* `Upper-Lower 4-day.xlsx` becomes "Upper-Lower 4-day".
* `PPL Program.pdf` becomes "PPL Program".
* A template uses its own name, for example "Full Body 3-day".

The import doesn't invent a new name for someone's program. A rename feature may come later. If it does, it changes only the displayed name, never the program's identity (`programId`) or its workout history.

### 2. Editing means importing a new version

An imported program is a series of versioned snapshots. When someone changes their spreadsheet and imports it again:

* PixelLift creates a new version and keeps the previous one.
* Completed workouts aren't rewritten.
* The new version becomes available for future workouts.
* Replacing the active version needs an explicit choice. The "Save as" question offers "New version of <program>" or "New program". "New version" then asks when it starts; nothing is preselected.
* A workout already in progress keeps the version it started with. A new import doesn't change it.

### 3. Original source files are not kept

PixelLift keeps the file name and its SHA-256 fingerprint, not the file. The reasons:

1. **Storage:** PDFs and spreadsheets can be large, and keeping every one adds up.
2. **Privacy:** documents can hold personal notes or a trainer's details.
3. **Complexity:** stored files need retention, backup, restore, deletion and migration rules.
4. **Not needed for workouts:** once a program is parsed, only the normalized program is used.

| Information | Kept? |
|---|---|
| Original file name | Yes |
| File fingerprint (SHA-256) | Yes |
| Import date | Yes |
| Import format | Yes |
| Parsed program structure | Yes |
| Original file contents | No |
| Original file attachment | No |

The fingerprint identifies and verifies a file, but it can't rebuild one. To import a newer version, the person provides the updated file.

A possible later option is "Keep a copy of my original imported file". It would be optional, built only if people ask for it, and kept separate from the workout backup and restore.

## Architectural requirement

Each completed workout keeps enough information about the program version and prescriptions it used. Reviewing an old workout never depends on whichever version is active today.

## How the current code meets this

Checked on 2026-12-01 against branch `feat/programs-nav-strength`:

| Requirement | Where |
|---|---|
| Name from file or template | `ProgramsView.displayName` (removes the extension, turns underscores into spaces); templates import as `<name>.txt` (`ImportFlow.importTemplate`). |
| Versions kept | `ProgramVersionSaved` events are append-only (`Storage/Events.swift`). Each one holds `programJson`, `dayLabels`, `sourceFileName`, `sourceSha256` and `parseReportJson`. |
| Import date | The timestamp on the event record. |
| Import format | From the `sourceFileName` extension. It isn't a separate field. |
| Explicit choice before replacing | `ReviewView.startSave` ("Save as"), then `VersionSwitchView` (nothing preselected). "Make active" in Programs asks for confirmation. |
| A workout in progress keeps its version | `GuidedSetView` loads the plan from the session's own `versionId`. `Projector.advance` moves the day rotation only when that session's version is still active. |
| Old workouts keep their prescriptions | Every `SetLogged` stores `versionId` and a `prescriptionSnapshot`. History's planned totals use the session's own `versionId` (`HistoryView.loadPlannedTotals`). |
| Switching keeps history | Unit test `StrengthTests.switchingProgramsKeepsHistory`. |

## Not building now

* Renaming programs.
* Editing a program in place.
* Keeping the original file.

Each waits until people show a need for it.
