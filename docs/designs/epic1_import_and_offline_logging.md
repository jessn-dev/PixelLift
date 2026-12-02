# Epic 1: Coach Program Import and Offline Logging

*   **Author:** Jesse Ngolab
*   **Status:** Proposed (amended 2026-11-18 and 2026-11-22)
*   **Date:** 2026-11-17
*   **RFC:** [workout_program_importer.md](./workout_program_importer.md)
*   **Related designs:** [pixellift_rpg_concepts.md](./pixellift_rpg_concepts.md) (habit layer and RPG layer, brainstorm); [epic1b_aws_backup.md](./epic1b_aws_backup.md) (Epic 1b AWS backup and restore). To be written: L1 LiftVault spreadsheets, L2 text-layer PDF.
*   **Supersedes these RFC points** (JBN-decision, 2026-11-17):
    1. Unknown `.ods` layouts are attempted by the generic recognizer, not refused.
    2. The Swift-to-Rust interface has 10 calls (see the Technical Plan), not 4.
    3. Events are stored in one `EventRecord` diary table with projections, and the upload cursor is `seq`.
    4. `Technique` has a `kind` enum, and `Program` has `notes`.
    5. `SetLogged` adds `set_kind`, stores the load as a decimal string, and has an optional `prescription_snapshot`.
    6. (2026-11-22) Epic 1 also imports the author's personal `.xlsx` table layout (round 2 A1). The RFC's "`.xlsx` is L1 only" no longer holds for that one layout; LiftVault `.xlsx` is still L1.
    7. (2026-11-22) The diary adds activities, free sessions, timed sets, `set_group_index` and an unknown-event case (round 2 A5-A9).
    8. (2026-11-22) **Coach `.ods` (group A) is removed from epic 1** (round 3). The author no longer has a coach; the program to import is the personal `.xlsx`.

--------------------------------------------------------------------------------

## Overview

An iOS app that reads the author's coach's workout program from an `.ods` spreadsheet and turns it into a program that can be logged set by set at the gym, with no network.

Epic 1 is the first of four planned pieces of work:

1. **This document:** import, review and offline logging for one coach layout (the author's coach template, called group A in the RFC).
2. **Epic 1b:** a push-only backup to AWS.
3. **L1:** LiftVault `.xlsx` spreadsheets.
4. **L2:** PDFs with a text layer.

Pieces 2-4 get their own design documents. This one fixes the parts they all depend on: the program data model, the format of logged sets, and the parser layers.

The app is SwiftUI on top of a Rust library. The Rust library reads the file and produces the program; it stores nothing. Swift stores everything on the phone with SwiftData. The project is also a learning project for Rust and Swift, which is why the parser is in Rust rather than Swift.

## The Problem

The author's coach sends programs as `.ods` spreadsheets. The sample set has 5 distinct versions written between 2021 and 2024 (`Jesse-Ngolab-V2` to `V6`). Using them at the gym today means one of two things:

*   **Reading the spreadsheet while logging somewhere else.** Switching between a spreadsheet app and a notes app or tracker during a session breaks the flow, and the spreadsheet itself has no place to record what was lifted.
*   **Retyping the program into a generic tracker.** Each version has about 20-25 exercise rows over 5 training days. The coach also rewrites the program every few months.

Generic trackers also can't represent what the coach writes. Prescriptions are free text in one cell, and the notation changes between versions:

*   Reps listed per set: `4sets 12,10,8, 6 reps`.
*   Rep ranges: `4sets 12-15reps`.
*   Two or three exercises done back to back, in one cell: `BB Row - Wide Lat Pull Down`, `SUPERSET:Leg Extension - DB Walking Lunges`, `Seated V-bar Row - Wide Lat pull Down - Reverse Grip Lat pulldown - 7reps each`.
*   An extra drop set added after the main sets: `4sets 12,10,8, 6 reps - 1 Dropset (15reps)`.
*   Reps written inside the exercise name: `Cable Cross Over (15 reps High) & (15 reps Low) Total of 30 reps`.

A tracker that flattens these into "4 x 10" loses what the coach asked for.

**Proposed solution:** the user picks the `.ods` file on the phone. A deterministic Rust parser (same input, same output, no LLM) turns it into a structured program. The user checks it on a review screen, where anything the parser could not read is highlighted and nothing is silently dropped. The user then saves it. At the gym, the app suggests the next training day in order and the user logs each set. All of it works in airplane mode. Each logged set is stored as an event that never changes once written, in a format epic 1b can later upload without converting it.

## Goals

*   **G1 — Import the coach template.** *(Replaced, round 3: G1 is now "import the author's personal `.xlsx` with 100% of counted fields correct". The group A bar below no longer gates epic 1.)* Import all 5 group A files (V2-V6) from `.ods` into the program model. Meet the accuracy bar:
    *   0 rows silently dropped in V2-V6.
    *   Every unreadable item listed in the ParseReport (the list of everything the importer skipped, could not read, or was unsure about).
    *   At least 95% of prescription fields correct on V2-V5, the files the parser is built against.
    *   V6 is kept back as an unseen test. Its errors, and the parser changes needed to fix them, are reported separately.
    *   At most 5 review edits per file. Reps written inside an exercise name are expected to be flagged and don't count against this.
    *   *(Added, round 2 A12)* Import the author's personal `.xlsx` (A1) with 100% of counted fields correct.
*   **G2 — Support group A's notation.** *(Round 3: the grammar already reads this notation and keeps its unit tests, but no coach file gates epic 1.)* Every parsed element keeps its raw source text. The parser handles:
    *   **Straight sets:** a single rep target (`4sets 15reps`), reps listed per set (`4sets 12,10,8, 6 reps`, `5sets 20, 15, 12, 10,8`), and rep ranges (`4sets 12-15reps`).
    *   **Supersets and giant sets:** 2 or 3 exercises in one cell with a shared set count. Separators are ` - `, `-`, ` & ` and `, `. There may be a `SUPERSET:` prefix and an `N reps each` suffix.
    *   **Drop sets added after the prescription** (`- 1 Dropset (15reps)`). Each is stored as one extra set group labeled "drop set".
    *   **Reps written inside the exercise name.** These are kept as a note on the exercise, with the target marked unparsed, and flagged for review.
    *   **Program-wide notes:** the rest rule (`Rest: one minute`), the warm-up note, and the banner row (`DROPSETS and SUPERSETS`).
    *   **Day headings** (`Monday:Chest Day`, `Thursday: Shoulder`) and **section labels** (`BICEPS:`, `BICEPS - TRICEPS`). Section labels are never read as supersets.
*   **G3 — Review before saving.**
    *   Every parsed value shows its source cell.
    *   Unreadable and low-confidence items are highlighted.
    *   Only a fixed list of edits is allowed:
        *   change which sheet is imported
        *   edit a row's text, with a live preview and quick buttons (last set to drop set, sets −/+, split superset, merge with next row)
        *   delete a row
        *   add a missing row
    *   Saving creates a program version that never changes. When a program already exists, the user must choose when and where the new version starts.
*   **G4 — Log offline.**
    *   Logging needs no network and no sign-in.
    *   No logged set is lost on app kill, reboot or a long time offline.
    *   The app suggests the next training day in order. The user can pick a different day or mark one as skipped.
    *   Each logged set copies the prescription it was done against.
    *   A mistake is fixed by adding a correction or void event, never by editing the original.
    *   The user can log an exercise that isn't in the program.
    *   The user can add warm-up sets (shown greyed out, excluded from "Last time") and extra working sets to any exercise.
    *   Weights are shown in the unit chosen in Settings (kg or lb), converted automatically. Each set keeps the unit it was entered in.
    *   The whole diary can be exported to one JSON file, and restored from that file into an empty app.
*   **G5 — Epic 1b ready.** Logged-set events, IDs (generated on the phone) and `schema_version` fields are in their final form, so epic 1b can upload them without a data migration. *(Amended, round 2: this includes the event changes in A5-A9.)*
*   **G6 — Learning stack works end to end.**
    *   The Rust library is called from SwiftUI through UniFFI, with a scripted XCFramework build.
    *   Every Rust call returns a `Result`, and a parser panic never crashes the app.
*   **G7 — Real use.** A TestFlight build runs for about 2 weeks of the author's real sessions with no data loss.

## Non-Goals

*   **Other file types and layouts.**
    *   `.xlsx` and PDF import: covered by the L1 and L2 designs. Epic 1 refuses those files with a clear message. *(Amended, round 2 A1/A4: the author's personal `.xlsx` table layout is imported in epic 1; LiftVault `.xlsx` and PDF are still refused.)*
    *   Guaranteed support for coach layouts other than group A's template. Other `.ods` layouts go through the generic recognizer and are imported if it finds at least one day with an exercise. Their accuracy isn't measured in epic 1.
    *   Editing column roles or row types on the review screen. A wrong guess is fixed in the parser.
    *   Apple Numbers files, Google Sheets links, scanned PDFs, photos, screenshots, handwriting and OCR.
*   **AI and prescription extras.**
    *   Any LLM, hosted or on-device.
    *   Prescribed loads, and suggested loads calculated from a 1RM.
*   **Notation not in group A**, even though the data model allows it:
    *   RPE, set types (Power/Muscle/Burn), set ranges, time, distance, alternatives, and prescriptions that change by week. *(Amended, round 2 A9: time targets in seconds are in epic 1.)*
    *   A1/A2 superset labels, RIR and 4-digit tempo.
    *   Set schemes with their own session rules: Myo-Reps, EMOM, Tabata, circuits, AMRAP.
*   **Exercises.** No exercise database matching, aliases or images. Exercise names stay exactly as the coach wrote them, typos included.
*   **Backup and devices.**
    *   Any network feature: AWS backup, sign-in and restore belong to epic 1b.
    *   iPad, Apple Watch, Android and multi-device use.
*   **Editing and features.**
    *   A general program builder or editor.
    *   Rest timers, tempo timers, plate calculator, charts, analytics and notifications.
    *   Progression suggestions, PR detection, session summaries, and the food, sleep and weight diary.
    *   The coach's Nutrition sheet in group A. It is skipped, though the diary epic may use it later.
*   **Distribution.** No App Store release. Distribution is TestFlight only.

## Open Questions

All product questions for epic 1 are answered. These items remain:

*   **Moved to the epic 1b design:** should Swift and the Rust Lambda share golden event JSON test files, or should Rust build the upload payload through one FFI call? Epic 1 doesn't need the answer: it stores events as JSON, and the export file gives 1b real test data.
*   **Facts to verify before or during implementation:**
    *   **SwiftData:** its handling of enums with associated values (avoided by storing JSON documents).
    *   **UniFFI:** the current version, and how its generated Swift code behaves under Swift 6 strict concurrency.
    *   **`.ods` type registration:** whether iOS already declares the type `org.oasis-open.opendocument.spreadsheet`, or the app must import the type declaration.
    *   **TestFlight:** whether data survives a delete and reinstall, and the current Beta App Review rules for external testers.

## Critical User Journeys (CUJs)

### CUJ 1: Import the coach's program for the first time

*(Round 3: read "the author's personal `.xlsx`" for "the coach's program".)*

*   **Given:** the app is installed and empty, the iPhone is in airplane mode, and `Jesse-Ngolab-V6.ods` is saved in the Files app.
*   **When:** the user taps Import and picks the file.
*   **Then:**
    *   The app preselects the `Training_#1` sheet and skips `Reminders`, `Nutrition`, `Split_Training` and `food_reminder_sheet`.
    *   The review screen shows 5 days: Monday Chest through Friday Arms.
    *   The giant sets appear as grouped exercises with a shared set count.
    *   The `Cable Cross Over ... 7reps for Upper Chest - ...` row is highlighted as needing review.
    *   The ParseReport lists every item the parser could not read.
    *   After the user taps Save, version 1 of the program exists and the app suggests Monday.

### CUJ 2: Log a full session offline, surviving a force-quit

*   **Given:** a saved program, the next suggested day is Monday, and the phone is in airplane mode.
*   **When:**
    1. The user starts the session.
    2. The guided screen shows one set at a time. For a superset it alternates between the two exercises, round by round. The user logs weight and reps for each set.
    3. The user force-quits the app after the third set.
    4. The user reopens the app, logs the remaining sets, and taps Finish session.
*   **Then:**
    *   All sets logged before the force-quit are still there.
    *   Each logged set holds a copy of its prescription.
    *   The session is marked done, and the next suggestion is Tuesday.

### CUJ 3: Fix a mistyped weight

*   **Given:** a finished session where one set was logged as 1000 kg instead of 100 kg.
*   **When:** the user opens the session history and corrects that set to 100 kg.
*   **Then:**
    *   The app stores a correction event that points at the original.
    *   History shows 100 kg.
    *   The original event is still stored and unchanged.

### CUJ 4: Log an exercise that isn't in the program

*   **Given:** an open session for Wednesday (legs).
*   **When:** the user taps Add exercise, types "Hip Thrust", and logs 3 sets.
*   **Then:** the 3 sets are stored with the typed name and no prescription. They appear in the session history.

### CUJ 5: Miss a gym day, then swap days

*   **Given:** Tuesday's workout was finished, and the user didn't train for the next 3 days.
*   **When:** the user opens the app.
*   **Then:**
    *   The app still suggests Wednesday, because the next day in order doesn't depend on the calendar.
    *   The user can pick Friday instead.
    *   After Friday is finished, the next suggestion follows from Friday. Wrapping past Friday adds 1 to the week counter.

### CUJ 6: Open a file epic 1 doesn't support

*   **Given:** the user has a LiftVault `.xlsx` file or a PDF program. *(Round 2 A4: the author's personal `.xlsx` layout is not this case; it is imported.)*
*   **When:** the user tries to import it.
*   **Then:**
    *   The app refuses it with a message that names the file type and says support is planned.
    *   Nothing is saved, and the app doesn't crash.

### CUJ 7: The coach sends a new version

*(Round 3: read "the author updates the `.xlsx`" for "the coach sends a new version". The version-switch flow is unchanged.)*

*   **Given:** a program saved from V5, with 2 weeks of logged sessions.
*   **When:** the user imports V6, reviews it, and taps Save.
*   **Then:**
    *   The save screen shows the V5 days finished this week next to V6's days, warns if V6 reorders the days, and requires one choice, with nothing preselected:
        *   switch now and continue at the next position
        *   finish this week on V5 and start V6 at Day 1 next week
        *   switch now and start at Day 1
    *   V6 is saved as version 2 of the same program, and the choice is stored as an event.
    *   With "next week", V5 stays active until the rotation wraps, and the user can change or cancel the switch until then.
    *   The earlier sessions still show the V5 prescriptions they were logged against.

### CUJ 8: A tester's file is read wrongly

*   **Given:** a tester imports an `.ods` from a different coach, and the generic recognizer treats the reps column as exercise names.
*   **When:** the tester taps "Export diagnostics" and agrees to the consent dialog.
*   **Then:**
    *   A JSON file with the cell text, the recognition result, the ParseReport and the app and core versions is shared through the Share Sheet.
    *   Nothing is sent automatically.
    *   The author fixes the recognizer in a later build. Role edits are not offered on the phone.

## Technical Plan (Architecture)

### Decisions this plan is built on

| Decision | Choice |
| :--- | :--- |
| Parser structure | Layered pipeline with a `Recognizer` trait. Epic 1 ships only a **generic recognizer**. A recognizer written for group A is added only if the generic one misses the accuracy bar on V2-V5. |
| Wrong column-role or row-type guesses | No role edits on the review screen. A wrong guess is a parser bug. The user sends a diagnostics export, and the fix ships in the next build. |
| Unknown `.ods` layouts | Every `.ods` goes through the generic recognizer. A file is refused only if no day containing at least one exercise row is found. |
| State storage | **Every state change is an immutable event** with a rising sequence number. The screens read projections (summary tables) that can be rebuilt from the events. Epic 1b uploads the events numbered after the last one the server accepted. |
| A new version from the coach | Saved as a new version of the same program. The save screen requires a choice of when and where V6 starts, with nothing preselected. |
| Review editing | The coach's text with a live preview, plus quick buttons. Every button rewrites the text, and Rust parses it again. The text is the single version of the truth. |
| Session screen | **Guided:** one large "NOW" set with the next set below it. Supersets and giant sets alternate exercise by exercise. A full list is one tap away for jumping or logging out of order. |
| Storage engine | SwiftData (iOS 17+). Rust stores nothing. |

### Components

```text
┌──────────────────────────── iOS app (Swift / SwiftUI) ─────────────────────────────┐
│                                                                                     │
│  Import            Review                  Session                History           │
│  (.fileImporter,   (day list, row editor,  (guided NOW set,       (sessions,        │
│   Open in…)         quick buttons, sheet    full list, add         correct / void)  │
│                     picker, version-switch  exercise, skip/pick                     │
│                     sheet, ParseReport)     day, finish)                            │
│        │                 │   ▲                    │                    │            │
│        │ bytes           │   │ previews           │ commands           │            │
│        ▼                 ▼   │                    ▼                    ▼            │
│  ┌──────────── CoreBridge (Swift wrapper over UniFFI) ───────┐  ┌── EventStore ──┐  │
│  │ every call returns Result; errors mapped to UI messages   │  │ append(event)  │  │
│  └──────────────────────────┬────────────────────────────────┘  │ seq counter    │  │
│                             │                                    │ projections    │  │
│                             │                                    │ rebuild()      │  │
│                             │                                    └──────┬─────────┘  │
│                             │                                           │ SwiftData   │
└─────────────────────────────┼───────────────────────────────────────────┼────────────┘
                              │ UniFFI (XCFramework)                       ▼
┌─────────────────────────────▼──────────── Rust ────────┐      ┌─ SwiftData store ───┐
│ workout-ffi   (thin UniFFI layer, catch_unwind)         │      │ EventRecord (diary) │
│ workout-core                                            │      │ Meta (last seq)     │
│   reader ─▶ grid ─▶ sheet scorer ─▶ Recognizer ─▶       │      │ projections:        │
│   grammar ─▶ assembler ─▶ ImportDraft + ParseReport     │      │  ProgramView,       │
│   model (Program, Block, Slot, SetGroup …)              │      │  VersionView,       │
│   codec  (program JSON, schema upgrade)                 │      │  SessionView,       │
│   rewrite (quick-button text rewrites)                  │      │  SetView, Rotation  │
└─────────────────────────────────────────────────────────┘      └─────────────────────┘
```

### Repository layout

One repository, kept **private**, because the test fixtures come from the author's coach files and third-party programs.

```text
core/            Rust crate workout-core  (parser, model, codec, rewrite)
ffi/             Rust crate workout-ffi   (UniFFI bindings, proc-macro style)
ios/             Xcode project            (SwiftUI app, SwiftData, tests)
fixtures/        private test inputs and expected snapshots (git-ignored subfolder for raw coach files)
scripts/         build-xcframework.sh, holdout scoring script
docs/designs/    RFC and design documents
```

### Rust core: the import pipeline

The pipeline has five layers. Each takes a plain data structure and returns one, so each layer can be tested on its own.

**Layer 1 — Reader.**
*   Input: file bytes and the file name.
*   The file type is detected from the zip's `mimetype` entry (`application/vnd.oasis.opendocument.spreadsheet`), not the extension.
*   Epic 1 accepts only `.ods`. An `.xlsx` or PDF gets `CoreError::UnsupportedFileType { detected }`. *(Amended, round 2 A1: `.xlsx` is read; it is parsed only if `HeaderTableRecognizer` accepts it, otherwise `UnsupportedLayout`.)*
*   Size limits: files over 25 MB are refused, and decompressed size and the number of zip entries are capped, which guards against zip bombs.
*   `calamine::open_workbook_auto_from_rs` reads each sheet into a **Grid**: a list of non-empty cells with row, column, text and cell kind.
*   Text is normalized: non-breaking spaces become spaces, en and em dashes become `-`, line breaks become spaces, and runs of spaces collapse to one. The original text is kept next to the normalized text.
*   ODS dates and durations, which arrive as ISO strings, are kept as text and flagged in the ParseReport.

**Layer 2 — Sheet scorer.**
*   Each sheet gets a score from its content: the number of rows that look like day headings (a weekday or `Day N` followed by `:` or ` - `), plus the share of cells that the grammar reads as prescriptions.
*   Sheets are returned in score order, and the top one is preselected. For group A that is `Training_#1`. `Split_Training` scores low, because its cells are cardio sentences, not prescriptions.
*   The user can change the selection on the review screen. The app then calls the parser again with the chosen sheet names.

**Layer 3 — Recognizer (trait), generic implementation.**
*   `trait Recognizer { fn recognize(&self, grid: &Grid) -> Recognition }`. `Recognition` holds a role for each row, a role for each column, and a confidence score.
*   **Column roles** are inferred from content. A column where at least 70% of non-empty cells parse as prescriptions is the *prescription* column. The leftmost mostly-text column that isn't a prescription column is the *exercise* column. Other columns are *ignored*, and their non-empty cells go into the ParseReport. In group A, column 1 is the exercise column and column 2 the prescription column.
*   **Row roles**, checked in this order:
    1. *Blank*.
    2. *Day heading:* a weekday or `Day N`, with an optional `:` and title.
    3. *Program note:* starts with `Rest:` or `Warm up:`.
    4. *Section label:* text only in the exercise column, no prescription, and either ends with `:` or is in capital letters. Examples: `BICEPS:`, `BICEPS - TRICEPS`.
    5. *Banner:* a capital-letter line before the first day heading, such as `DROPSETS and SUPERSETS`.
    6. *Title:* the first row, such as `training #1`.
    7. *Exercise row:* a non-empty exercise cell, with or without a prescription.
    8. *Noise:* anything else, which goes into the ParseReport.
*   **Header-row splitting:** when a row's cells are known column words (`Exercise`, `Sets`, `Reps`, `Rest`), the recognizer starts a new table segment and takes column roles from those words. Group A has no header row, so no epic 1 gate tests this. The LiftVault report tests it (see Verification). *(Round 2 A1: the personal `.xlsx` layout is handled by a separate `HeaderTableRecognizer`, which has its own gate.)*
*   The row role is decided **before** the grammar runs. That is why `BICEPS - TRICEPS` is never split into a superset.

**Layer 4 — Grammar** (`winnow` parser combinators).
*   **Exercise cell, giving one or more slots:**
    *   Strip a leading `SUPERSET:` prefix.
    *   Split into members on ` - ` or on a `-` with a space on at least one side (`Row -DB Front Raise`), plus ` & ` and `, `.
    *   Never split on a `-` with no space on either side, so hyphenated names like `V-bar Row`, `T-Bar Row` and `Push-Up` stay whole. Never split inside brackets (`Close grip lat pull down (V-Bar)`).
    *   A trailing `N reps each` / `Nreps each` sets the target for all members.
    *   If the cell holds rep numbers inside the name (`(15 reps High)`, `7reps for Upper Chest`), the whole cell becomes one slot. The slot's note keeps the text, its target is `Unparsed`, and an item is added to the ParseReport.
*   **Prescription cell, giving set groups:**
    *   `N sets` / `Nsets` followed by:
        *   a rep list (`12,10,8, 6`), giving one set group of 1 set per listed number
        *   a range (`12-15`), giving N sets with target `Reps{lo:12,hi:15}`
        *   a single number (`15`), giving N sets of 15
    *   `reps` / `rep` is optional.
    *   A trailing ` - N Dropset (Mreps)` adds one more set group: count N, target M reps, technique drop set on the last set.
    *   If the list length doesn't match N, the parser keeps N, flags the mismatch, and uses the list as given.
    *   A prescription cell with only `Nsets`, where the exercise cell carries the reps, is accepted.
*   **Canonical form:** the grammar also accepts the form the quick buttons write, for example `4sets 20,15,12,10 reps + 1 dropset 15`. Coach variants and the canonical form parse to the same model.

**Layer 5 — Assembler.**
*   Builds the program draft:
    *   `Program`, with notes for the rest rule, warm-up, banner and title.
    *   One `WeekTemplate` with an open week range (group A repeats one week).
    *   One `Day` per day heading, in order.
    *   One `Block::Exercises` per exercise row. A section label becomes the title of the blocks that follow it.
*   The program-wide rest rule is copied into each block.
*   Every element keeps `src`: sheet name, row, column and raw text.
*   It also builds the **ParseReport**: a list of items, each with severity (info, warning, unreadable), location, raw text and message. Message example: "Row 10: could not read reps in 'Cable Cross Over (15 reps High) & (15 reps Low) Total of 30 reps'".
*   It refuses the import with `CoreError::NoProgramFound` if no day contains an exercise row.

### Program model

This is the counted-group model from the RFC. Epic 1 fills only part of it, but L1 and L2 use the rest without changing it.

```text
Program      { schema_version, title, notes: [Note], default_rest: Option<Rest>, weeks: [WeekTemplate], src }
WeekTemplate { applies_to: WeekRange (Open in epic 1), days: [Day] }
Day          { label, rest_day: bool, blocks: [Block], src }
Block        = Exercises { title: Option<String>, slots: [Slot], rest: Option<Rest> }   // 2+ slots = superset / giant set
             | Raw { text }
             | Unknown { kind, raw }                                                 // kept by older readers
Slot         { options: [ExerciseName] (1 in epic 1), sets: [SetGroup], note: Option<String>, src }
SetGroup     { count: Count, target: Target, per_side: bool, intensity: Option<Intensity>,
               label: Option<String>, technique: Option<Technique>, src }
Count        = Exact(n) | Range(lo, hi) | Open
Target       = Reps(Qty) | TotalReps(Qty) | Failure | Seconds(Qty) | Distance(Qty, Unit) | None | Unparsed(text)
Technique    { applies_to: AllSets | LastSet, kind: DropSet | RestPause | Negatives | Other(text) }
Qty          { lo, hi }   // lo == hi for an exact number
```

*   **Program document:** a saved version is stored as a JSON document (serde) with `schema_version: 1`. `program_from_json` upgrades older documents when it reads them. An unknown `Block` kind is kept as `Unknown`, not dropped.
*   **No prescribed load:** no group A cell prescribes a weight.

### Review screen and text editing

*   The review screen shows the `ImportDraft`: the selected sheet, days, blocks and slots, each marked ✅ (understood), ⚠️ (unsure) or 🟥 (could not read), plus the ParseReport.
*   **The row editor** shows the row's text: exercise cell and prescription cell, each in its own text field. The parsed result is shown under the fields. Each keystroke calls `preview_exercise_cell` or `preview_prescription`; Rust parses the text and returns the result or an error with its position.
*   **Quick buttons** call `apply_quick_action(text, action)`. Rust returns **new text** in canonical form, and the preview updates from that text. Actions in epic 1:
    *   Last set to drop set
    *   Sets − / +
    *   Split superset at position
    *   Merge with next row (the editor passes both rows' text)
    *   Delete row
*   **Allowed edits:** change which sheet is imported, edit row text (directly or through the buttons), delete a row, and add a missing row. Nothing else.
*   **Saving** sends the draft and the edited rows to `build_program`, which re-parses every row and returns the program JSON, the final report JSON and the day labels. The app then appends a `ProgramVersionSaved` event.
*   **If a program already exists,** the save screen first shows the version-switch sheet.
*   **The version-switch sheet** has nothing preselected, and Save stays disabled until a choice is made. It shows the old version's days finished this week (✓) next to the new version's day names and first exercises. If the new version's day at the current position has a different name, a warning appears ("V6 reorders the days. Day 3 is now Chest"). The choices:
    1. **"Switch now, continue at Day N"** (next position)
    2. **"Finish this week on the current version, start the new one at Day 1 next week"**
    3. **"Switch now, start at Day 1"**

    Choice 2 stores a `VersionSwitchScheduled` event. It takes effect when the rotation wraps, and can be changed or cancelled from the program screen until then.

### Events and storage (SwiftData)

**Diary: `EventRecord`** (SwiftData `@Model`)
*   `seq: Int`: unique and rising. It is assigned from `Meta.lastSeq + 1` in the same save.
*   `id: UUID` (UUIDv7, generated on the phone)
*   `type: String`
*   `schemaVersion: Int`
*   `payload: Data` (JSON)
*   `createdAtUTC: Date`
*   `tzOffsetMinutes: Int`

Event types in version 1:

| Event | Payload |
| :--- | :--- |
| `ProgramVersionSaved` | program_id, version_id, version_no, program_json, source_file_name, source_sha256, parse_report_json |
| `VersionActivated` | program_id, version_id, start_day_index, mode: now / startOver |
| `VersionSwitchScheduled` | program_id, version_id (takes effect at the next wrap, starting at Day 1) |
| `VersionSwitchCancelled` | program_id, version_id |
| `SessionStarted` | session_id, version_id, day_index, week |
| `SetLogged` | session_id, version_id, day_index, slot_ref?, member_index?, round_index, set_index, set_kind: prescribed / warmup / extra, exercise_name, performed {reps?, load? (decimal string), unit: kg / lb, duration?, distance?, rpe?, status: done/skipped, note?}, prescription_snapshot? (raw + parsed JSON; empty for warm-up, extra and off-program sets) |
| `SetCorrected` | target_event_id, performed {…} |
| `SetVoided` | target_event_id |
| `DaySkipped` | version_id, day_index, week |
| `DayPicked` | version_id, day_index (a manual override of the next suggestion) |
| `SessionFinished` | session_id |

*(Round 2 amendments: A5 unknown events, A6 `ActivityLogged` / `ActivityCorrected` / `ActivityVoided`, A7 optional `version_id` / `day_index` for free sessions, A8 `set_group_index` and `technique_kind` on `SetLogged`, A9 `duration_seconds`. A10, A14 and A15 are specified for PixelLift R1.)*

*   **The user can log an exercise that isn't in the program.** Its `SetLogged` has no `slot_ref`, `member_index` or `prescription_snapshot`, and carries the typed `exercise_name`.
*   **Projections** are SwiftData models the screens read: `ProgramView`, `VersionView`, `SessionView`, `SetView` (current values after corrections and voids) and `RotationState` (active version, last finished position, week counter, pending switch).
*   **`EventStore`** is a Swift actor that owns one `ModelContext`. `append(event)` assigns the next `seq`, inserts the `EventRecord`, updates the projections by applying the event, and calls `save()` once. The event and its projection change are therefore written together or not at all.
*   **`rebuild()`** deletes all projections and replays every event in `seq` order. It runs from a hidden debug action, after a migration, and in tests.
*   **Immutability:** there is no update or delete code path for `EventRecord`. A unit test checks this through a wrapper that refuses those operations.
*   **Migrations:** `VersionedSchema` (`SchemaV1`) and a `SchemaMigrationPlan` exist from the first release. The store file is copied before any migration runs.
*   **Store location:** the SwiftData store sits in Application Support, which is included in iCloud backup. Each logged set is saved immediately, so a force-quit loses nothing already logged.
*   **Epic 1b link:** the backup uploads `EventRecord`s with `seq` greater than the last value the server accepted. Epic 1 stores nothing extra for it.

### Rotation: which day comes next

*   `RotationState` is derived only from events.
*   The next suggestion is the day after the last `SessionFinished` or `DaySkipped`, using that version's day order. If a `DayPicked` came later, the suggestion continues from the picked day after it is finished.
*   Going past the last day wraps to Day 1 and adds 1 to the week counter. *(Review round 4: the screens call this counter "Cycle"; "week" means only the calendar week. The stored field keeps its name.)* If a `VersionSwitchScheduled` is pending at that moment, the scheduled version is activated (stored as `VersionActivated`) and starts at Day 1.
*   The calendar weekday is never used. Day names like "Monday" are only labels. *(Round 2: free sessions (A7) never advance the rotation; planned weekdays (A10) are read only by the habit layer.)*
*   A session finished with skipped sets still counts as done.

### Session screen (guided)

*(Review round 4: the logging card, Undo, Skip set, drafts and the double-tap guard are redesigned in [Glance, Log, Put Down](./glance_log_put_down.md).)*

*   **Order of sets:**
    *   A straight set runs set 1, set 2, and so on.
    *   A superset or giant set alternates: member 1 round 1, member 2 round 1, then member 1 round 2, and so on.
    *   A drop set group comes right after the set it belongs to.
*   **The "NOW" card** shows:
    *   the exercise, round and set
    *   the prescribed target, for example `12-15 reps` or `set 2 of 4: 10 reps`
    *   "Last time", taken from the most recent `SetView` for the same exercise name and position
    *   weight and reps fields, prefilled from the previous round
    *   a **✓ Log set** button

    Below it, "Next: …" shows the following set.
*   **Show all sets** opens the full list for the day. Any set can be logged from there, in any order.
*   **Add exercise** asks for a name and logs sets with no prescription.
*   **Finish session** appends `SessionFinished`. Unlogged sets stay unlogged; no events are invented for them.
*   **Skip day** (from the home screen) appends `DaySkipped`.

### Import drafts and the import inbox

*   **Receiving a file.** Files arrive through the Files picker (Import button) or through "Open in" / the Share Sheet from Mail, Messenger and other apps. Either way, the file is first copied to `Caches/ImportInbox/<draft-id>.<ext>`, because iOS removes its own temporary copy of an "Open in" file soon after handing it over.
*   **Accepted types.** The picker accepts `.ods`, `.xlsx` and PDF, so that the "not supported yet" message can be shown for the last two. "Open in" is declared for `.ods` only. *(Amended, round 2 A4: "Open in" is declared for `.ods` and `.xlsx`.)*
*   **Drafts.**
    *   Review is always required, even when every row is ✅.
    *   An unfinished review is kept as a **draft**: a JSON file in `Application Support/Drafts/<draft-id>.json`.
    *   The draft holds the file name, its SHA-256, the path to the cached file, the selected sheets, the `ImportDraft` returned by Rust, and the rows the user edited.
    *   Drafts are **not** diary events, because nothing has happened to the user's training yet.
    *   The home screen lists unfinished drafts with **Resume** and **Discard**.
*   **Cleanup.**
    *   On a successful Save, or on Discard, both the draft file and the cached file are deleted. The original stays in the user's mail or messages app, and the saved version keeps only the cell text and the SHA-256.
    *   If iOS has cleared the cache while a draft exists, the draft and its edits survive. Changing the sheet selection then asks the user to pick the file again.
    *   On launch, cached files older than 30 days with no matching draft are deleted.

### Export and restore

*   **Settings → Export my data** writes one JSON file and opens the Share Sheet. The file contains `format: "workout-diary"`, `format_version: 1`, the app and core versions, the export time, and every `EventRecord` in `seq` order (seq, id, type, schemaVersion, createdAtUTC, tzOffsetMinutes, payload). It is the same event shape epic 1b will upload.
*   **Settings → Restore from file** imports the file, but **only into an empty app** (no events). The steps:
    1. Check `format` and `format_version`, that every event's `schemaVersion` is known, that IDs are unique, and that `seq` values are strictly rising.
    2. Ask the user to type `RESTORE` to confirm.
    3. Insert the events with their original `seq` and `id`, set `Meta.lastSeq`, and run `rebuild()`.

    Any check failure aborts with nothing written. This replay path is the one epic 1b restore will reuse.

### Warm-up and extra sets

*   **"+ Add set" on the NOW card** offers **Warm-up** or **Extra set**:
    *   A warm-up is inserted before the next prescribed set of that exercise.
    *   An extra set is placed after the exercise's last prescribed set.
*   Both are logged as `SetLogged` with `set_kind` = `warmup` or `extra`, attached to the same slot, with no prescription snapshot.
*   Warm-ups are shown greyed out and are excluded from "Last time". Extra sets count as working sets.

### Weight units

*   **Settings → Units: kg / lb**, with the default taken from the phone's region (`Locale.current.measurementSystem`).
*   Every logged set stores the number exactly as typed, as a decimal string, together with the unit it was typed in. Changing the setting never changes stored data.
*   Display conversion uses 1 lb = 0.45359237 kg and rounds to the nearest 0.5 in the display unit. Prefilled weights ("Last time", the previous round) are converted and rounded the same way. A newly logged set is stored in the current unit.

### Distribution

*   TestFlight only. The author is an **internal tester**, so builds are available as soon as processing finishes. One **external tester** is invited by email; the first build of each new version needs Beta App Review (verify the current rules).
*   A new build must be uploaded before the 90-day expiry.
*   The "What to Test" notes and review contact details are kept in the repository.

### Swift-to-Rust interface (UniFFI)

The Rust side stores no state between calls. Every function returns `Result<_, CoreError>` and runs inside `catch_unwind`, so a panic becomes `CoreError::Internal { message }` and never crashes the app.

| Function | Purpose |
| :--- | :--- |
| `parse_spreadsheet(bytes, file_name, sheet_names: Option<[String]>) -> ImportDraft` | Full import. With no sheet names, the scorer chooses. `ImportDraft` carries `draft_json`, written by Rust, for saving drafts. |
| `import_draft_from_json(json) -> ImportDraft` | Resuming a saved draft |
| `preview_exercise_cell(text) -> ExercisePreview` | Live preview in the row editor |
| `preview_prescription(text) -> PrescriptionPreview` | Live preview in the row editor |
| `apply_quick_action(rows: [RowText], action) -> [RowText]` | Quick buttons; returns rewritten canonical text |
| `build_program(draft_json, rows: [RowText]) -> BuiltProgram { program_json, report_json, day_labels }` | Saving a version. Re-runs the grammar on every edited row and reassembles the days in row order. |
| `program_from_json(json) -> Program` | Displaying a saved version; upgrades older schema versions |
| `slot_snapshot_json(program_json, slot_ref) -> String` | The prescription copy stored with each logged set |
| `diagnostics_bundle(bytes, file_name) -> String` | JSON with the grid, recognition and ParseReport, for the consent-only export |
| `core_version() -> String` | Shown in settings and included in diagnostics |

`CoreError` = `UnsupportedFileType { detected }`, `TooLarge`, `NotASpreadsheet`, `NoProgramFound`, `InvalidText { position, message }`, `Internal { message }`. *(Round 2 A1 adds `UnsupportedLayout { detected }`; A11 adds `sheet_names` to `diagnostics_bundle`.)*

### Diagnostics export

*   The Import and Review screens have an "Export diagnostics" action.
*   It first shows a consent dialog that says what is shared: the file's cell text, the parser's result, the ParseReport and the app and core versions. It warns that the coach's text is included.
*   It then opens the Share Sheet with a JSON file. Nothing is sent automatically.
*   This is the only way a tester's wrong import can reach the author, since role edits were ruled out.

### Data flow: importing and logging

```text
Files app ──bytes──▶ CoreBridge.parse_spreadsheet ──▶ ImportDraft + ParseReport
                                                          │
                     Review screen ◀──────────────────────┘
                       │  edit text ──▶ preview_* / apply_quick_action ──▶ new text + preview
                       │  Save ──▶ build_program ──▶ (version-switch sheet if a program exists)
                       ▼
                 EventStore.append(ProgramVersionSaved, VersionActivated | VersionSwitchScheduled)
                       │
                       ▼   projections updated in the same save
Home: "Next: Day 3 – Leg Day" (from RotationState)
                       │ Start
                       ▼
                 EventStore.append(SessionStarted) ─▶ guided NOW set ─▶ append(SetLogged) per set
                       │ Finish
                       ▼
                 EventStore.append(SessionFinished) ─▶ RotationState advances
```

### Error handling

| Situation | What the user sees |
| :--- | :--- |
| `.xlsx` or PDF picked | "Excel/PDF files aren't supported yet. Support is planned." Nothing is saved. *(Amended, round 2 A4: only an `.xlsx` with another layout, or a PDF.)* |
| Not a spreadsheet, or a damaged file | "This file couldn't be read as a spreadsheet." |
| File over 25 MB | "This file is too large (limit 25 MB)." |
| No day with exercises found | "No workout days were found in this file." The diagnostics export is offered. |
| Rust panic | "Something went wrong reading this file." The diagnostics export is offered, and the app keeps running. |
| SwiftData save fails while logging | The set stays on screen as "not saved" with a Retry button. It is never shown as logged until the save succeeds. |

## Alternatives Considered

Alternatives for epic 1b (AWS write path, sign-in, guardrail), L1 and L2 are recorded in the RFC. They will be repeated in those designs, not here.

### Platform and stack

#### Alternative A: Swift only, with CloudKit

*   **Pros:**
    *   The least work.
    *   Sync and sign-in are built in, at $0.
    *   No Rust toolchain or UniFFI build.
*   **Cons:** it gives up the goals of learning Rust and AWS.
*   **Reason for Rejection:** Rejected by author: the project is a Rust and AWS learning project as well as an app. Kept as the fallback if the UniFFI/XCFramework build is still not working after a set time box.

#### Alternative B: Flutter, React Native, Tauri, or a Rust UI framework (Dioxus)

*   **Pros:** one codebase for iOS and Android, or more of the code in Rust.
*   **Cons:**
    *   None of them use SwiftUI, so the Swift learning goal is lost.
    *   Rust UI frameworks are immature on mobile.
*   **Reason for Rejection:** Rejected by author: the app is iOS only, and learning Swift is a goal.

#### Alternative C: Rust owns local storage (`rusqlite`)

*   **Pros:**
    *   One language owns the data, so the program schema and the events can't drift apart.
    *   More Rust learning.
    *   The future Lambda could share the same types.
*   **Cons:**
    *   Slower to build SwiftUI screens on top of it, because there's no SwiftData observation.
    *   More code in the Swift-Rust interface.
*   **Reason for Rejection:** Rejected by author: SwiftData was chosen for faster iOS-only development. To limit the drift risk, Rust still owns the program schema, stored as a JSON document.

#### Alternative D: Map the program model onto SwiftData attributes

*   **Pros:** programs could be queried in SwiftData directly.
*   **Cons:**
    *   It defines the program schema twice, in Rust and in Swift.
    *   SwiftData has had bugs storing enums with associated values in Codable attributes (verify).
*   **Reason for Rejection:** Rejected during drafting: a saved version is stored as a Rust-produced JSON document, and Swift asks Rust to decode it for display.

### Parsing

#### Alternative E: LLM-based parsing (hosted, bring-your-own key, or Apple on-device Foundation Models)

*   **Pros:** handles messy and unfamiliar layouts with no hand-written rules.
*   **Cons:**
    *   Results aren't deterministic, so "no row silently dropped" can't be proved by tests.
    *   Hosted models cost money per call.
    *   Bring-your-own key only suits developers.
    *   The on-device model needs an iPhone 15 Pro or later and has about a 4,096-token context window.
*   **Reason for Rejection:** Rejected by author: epic 1 parsing must work with no LLM of any kind. The on-device model stays a candidate for the later scan and handwriting work.

#### Alternative F: One hand-written recognizer for group A only

*   **Pros:** the least code and the easiest debugging.
*   **Cons:**
    *   Nothing is shaped for other layouts, so L1 has to restructure it.
    *   Every structural change to the coach's template needs a code change.
*   **Reason for Rejection:** Rejected by author in favor of a layered pipeline with a generic recognizer. A recognizer specific to group A may still be added behind the same trait if the generic one misses the bar.

#### Alternative G: Group A recognizer chosen by fingerprint, with the generic recognizer as fallback

*   **Pros:**
    *   Dependable accuracy on the author's files.
    *   Unknown layouts get a best-effort import.
*   **Cons:**
    *   Two recognizers to build in epic 1.
    *   Fallback imports would need role edits to be fixable.
*   **Reason for Rejection:** Rejected by author: generic first, with a group A recognizer only if needed.

#### Alternative H: Run every recognizer and let a score pick

*   **Pros:**
    *   No fingerprint is needed.
    *   The generic recognizer is measured on every file.
*   **Cons:** when two results score close together, a scoring bug can pick the worse one without anyone noticing.
*   **Reason for Rejection:** Rejected by author in favor of generic first.

#### Alternative I: Column-role and row-type edits on the review screen (always, or only when confidence is low)

*   **Pros:**
    *   A wrong guess can be fixed on the phone, without waiting for a new build.
    *   Unknown layouts become usable.
*   **Cons:**
    *   It adds an editing view that users may not understand.
    *   The low-confidence version hides the fix when a guess is confident but wrong.
*   **Reason for Rejection:** Rejected by author: a wrong guess is treated as a parser bug and reported through the diagnostics export. A tester with a misread layout waits for the next build.

#### Alternative J: Template profiles saved per coach (header fingerprint plus confirmed column roles)

*   **Pros:** later imports from the same coach could need no review edits.
*   **Cons:**
    *   Group A has no header row to fingerprint, and the template changed from V2 to V6.
    *   Profiles need versioning.
*   **Reason for Rejection:** Rejected during ideation for epic 1. It doesn't fit the generic recognizer without role edits.

#### Alternative K: Paste-text import or a canonical program JSON format

*   **Pros:**
    *   A fallback for layouts the parser can't read.
    *   A single grammar.
    *   Useful for tests.
*   **Cons:** more input paths to build and explain in epic 1.
*   **Reason for Rejection:** Deferred: epic 1 imports `.ods` only. The canonical text form the quick buttons write could be exposed as a paste import later.

### Scope

#### Alternative L: All 11 audited files (groups A-D, F-H) in epic 1

*   **Pros:** serves users with other coaches from the first release.
*   **Cons:** 3 file types, 7 layouts, about 15 notations and PDF row rebuilding, for a solo developer learning Rust and Swift at once.
*   **Reason for Rejection:** Rejected by author: group A ships first. LiftVault becomes L1 and PDF becomes L2.

#### Alternative M: A1/A2 superset labels, RIR and 4-digit tempo in epic 1

*   **Pros:** common in coaching programs in general.
*   **Cons:** no audited file uses them, so there are no tests.
*   **Reason for Rejection:** Rejected by author: add them when a file that uses them turns up.

#### Alternative N: Exercise database matching (free-exercise-db), fuzzy suggestions and aliases

*   **Pros:** exercise images and cues, and history grouped across spellings.
*   **Cons:**
    *   Name matching is an open-ended problem.
    *   Coach typos (`Roamnian Deadlift`) make it worse.
    *   It would block imports if it were required.
*   **Reason for Rejection:** Deferred: epic 1 keeps raw names.

#### Alternative O: AWS backup inside epic 1

*   **Pros:** delivers the AWS learning goal sooner.
*   **Cons:** six new technologies before the first usable gym session.
*   **Reason for Rejection:** Rejected by author: moved to epic 1b. Epic 1 stores events in their final upload format instead.

#### Alternative P: iPad, Apple Watch, or two-way multi-device sync

*   **Pros:** logging from the wrist or a larger screen.
*   **Cons:** multi-device conflicts and more scope.
*   **Reason for Rejection:** Rejected by author for now.

### Storage and history

#### Alternative Q: Only logged sets are events; programs and sessions are plain records with no upload cursor

*   **Pros:** the simplest storage in epic 1.
*   **Cons:**
    *   A later restore could bring back sets but not programs, sessions, skipped days or the place in the rotation.
    *   Adding that later needs a migration that invents history.
    *   It would reverse "next day is worked out from the log".
*   **Reason for Rejection:** Rejected by author in favor of storing every state change as an event.

#### Alternative R: Every state change as an event, plus an outbox table

*   **Pros:**
    *   The upload state is easy to see (pending = outbox rows).
    *   No "last accepted" value to track.
*   **Cons:**
    *   Two writes per event.
    *   The event and its outbox row must be in the same save, or an upload is lost or duplicated.
*   **Reason for Rejection:** Rejected by author in favor of a rising sequence number used as a bookmark.

#### Alternative S: Editable logged sets (overwrite on correction)

*   **Pros:** fewer event types.
*   **Cons:**
    *   It loses what was originally logged.
    *   Epic 1b would need to track "changed since upload".
*   **Reason for Rejection:** Rejected by author: corrections and voids are separate events.

### New coach versions

#### Alternative T: A new version carries the day position over automatically

*   **Pros:** no interruption and no question at import.
*   **Cons:** if the coach reorders the days, the app suggests the wrong workout.
*   **Reason for Rejection:** Rejected by author in favor of an explicit, required choice. The choice includes "start next week at Day 1".

#### Alternative U: A new version becomes a separate program that starts at Day 1

*   **Pros:**
    *   The simplest rule.
    *   Matches a new training cycle.
*   **Cons:**
    *   Switching mid-week repeats or skips muscle groups.
    *   History is split across programs.
*   **Reason for Rejection:** Rejected by author. Option 3 of the required choice ("switch now, start at Day 1") covers the fresh-start case within one program.

### Review and session screens

#### Alternative V: Review editing through text with live preview only, no buttons

*   **Pros:** the least to build.
*   **Cons:** every fix needs typing in the coach's notation on a phone.
*   **Reason for Rejection:** Rejected by author: quick buttons cover the frequent fixes.

#### Alternative W: Review editing through form fields for each notation

*   **Pros:** no syntax to learn.
*   **Cons:**
    *   About 8 forms in epic 1, and more in L1 and L2.
    *   Rows that fit no form (reps inside the exercise name) can't be edited.
*   **Reason for Rejection:** Rejected by author.

#### Alternative X: Session screen as a rounds view, or one card per exercise

*   **Pros:**
    *   The rounds view matches the superset flow.
    *   Cards reuse the straight-set layout and handle sets done out of order.
*   **Cons:**
    *   In the rounds view, sets done out of order look odd.
    *   With cards, the user scrolls between them on every set.
*   **Reason for Rejection:** Rejected by author in favor of the guided one-set-at-a-time screen, which has a full list one tap away.

--------------------------------------------------------------------------------

## Non-Functional Requirements

*   **Privacy:**
    *   Coach files and logged training stay on the phone. There are no network calls in epic 1.
    *   The diagnostics export and the diary export are sent only through the Share Sheet, after the user acts. The diagnostics export first shows a consent dialog that says the coach's text is included.
    *   The repository must stay **private**, because `fixtures/` contains the author's coach files, third-party programs, and snapshots of their text.
*   **Untrusted input:**
    *   Imported files are capped at 25 MB, and the zip's entry count and total decompressed size are capped as well.
    *   The parser and grammar are fuzzed.
    *   A Rust panic becomes `CoreError::Internal` and never crashes the app.
*   **Durability:**
    *   Each event and its projection change are written in one SwiftData save.
    *   A set is shown as logged only after the save succeeds.
    *   The store sits in Application Support, which is included in iCloud backup.
*   **Performance:**
    *   Importing one group A file (about 9 KB, 5 sheets) should take under 200 ms on device.
    *   A live preview call should take under 5 ms, and previews are debounced by 150 ms.
    *   Logging a set should show as saved within 100 ms.
    *   Rebuilding projections from about 32,000 events (one year) should take under 5 seconds.

    These are targets to measure, not guarantees.
*   **Rollout and rollback:**
    *   TestFlight builds only. A bad build is rolled back by expiring it in App Store Connect and re-enabling the previous one.
    *   Data written by a newer build must open read-only in an older build rather than be corrupted. SwiftData migrations only run forward, and the store is copied before each migration.

--------------------------------------------------------------------------------

### Additional Resources

*   RFC: [workout_program_importer.md](./workout_program_importer.md). It holds the file audit, both Goldfish review rounds, and the epic 1b, L1 and L2 decisions.
*   Sample files: `workout_samples/`. Group A is `Jesse-Ngolab-V2` to `V6`.

### Future Improvements

*   **Epic 1b:** a push-only AWS backup that uploads `EventRecord`s after the last accepted `seq`, with restore reusing the replay path built here.
*   **L1:** LiftVault `.xlsx` (groups B-D), exercising the generic recognizer's header-row segmentation.
*   **L2:** text-layer PDF (groups F-H) through PDFKit positioned text.
*   **Exposing the canonical text form as a paste-text import**, for layouts the parser can't read.
*   **Exercise database matching and images,** progression, PRs, and the food, sleep and weight diary (including the coach's Nutrition sheet).

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Review round 1 amendments (accepted 2026-11-18)

These decisions come from the Stage 9 readiness review (`goldfish_review_report.md`, Items 1-7, E1 and E2). Where they conflict with an entry below, **this section wins**. Items 8-78 of that report are still open, and will be decided when the work reaches them.

1. **Rebuilding the program from edited rows (Item 1).**
    *   `build_program(draft_json, rows: Vec<RowText>) -> BuiltProgram { program_json, report_json, day_labels }` replaces `program_to_json` (#8, #18, #31, #32). It re-runs the grammar on every row and reassembles the days in row order.
    *   `DraftRow` gains `row_id: u32`, `day_index`, `block_title`, `kind: Exercise | DayHeading | SectionLabel | Note` and `origin: Parsed | Added`.
    *   `RowText = { row_id, kind, exercise_text, prescription_text, acknowledged }`.
    *   **Add row** inserts after the selected row, in the same day, as `kind = Exercise`, with empty text and status Unreadable until edited, and a `Src` with no row or column.
2. **Program JSON schema (Item 2).** #10 must define every type, with fields, Rust types and serde attributes:
    *   **Enums:** `#[serde(tag = "kind", rename_all = "snake_case")]` on `Block`, `Target`, `Count`, `Intensity`, `WeekRange` and `TechniqueKind`.
    *   **`Qty`:** `{ lo: u32, hi: u32 }`.
    *   **`Src`:** `{ sheet, row: Option<u32>, col: Option<u32>, raw }`, with rows and columns 1-based.
    *   **`Note`:** `{ kind: RestRule | WarmUp | Banner | Title | Other, text, src }`.
    *   **`Rest`:** `{ seconds: Option<u32>, raw }`, using a word table: one to ten mean 1-10; `minute(s)` or `min` means ×60; `sec(s)` or `second(s)` means ×1.
    *   **`WeekRange`:** `Open | Range { lo, hi }`.
    *   **`Intensity`:** `Rpe(Qty) | PercentEffort(Qty)`.
    *   **`Unit`:** `M | Km | Ft | Yd | Mi`.
    *   **`Block::Unknown`:** `{ kind: String, raw: serde_json::Value }`, carried as a `String` across the FFI.
    *   A golden JSON example for V5 row 7 is committed as a fixture.
3. **Event and diary-file JSON (Item 3).**
    *   `type` is the PascalCase event name. `payload` is the bare payload struct, with explicit snake_case `CodingKeys`.
    *   Add a payload table per event (field, Swift type, JSON key, required).
    *   `slot_ref = { week_template, day, block, slot }`, all integers, valid within one `version_id`.
    *   Decimal loads are strings with a `.` separator, no exponent and no trailing zeros.
    *   Dates use `yyyy-MM-dd'T'HH:mm:ss.SSS'Z'`, and keys are written with `.sortedKeys`.
    *   `DiaryFile.events[].payload` is embedded as a JSON object, not base64.
    *   One golden JSON file per event type goes in `ios/WorkoutAppTests/Fixtures/events/`.
4. **Rust owns all persisted JSON (Item 4).**
    *   `ImportDraft` carries `draft_json`, restored with `import_draft_from_json`.
    *   `slot_snapshot_json(program_json, slot_ref)` produces the prescription snapshot.
    *   Swift defines its own `Codable` mirror of `RowText` only.
    *   Drafts store the cache **file name** only, relative to `Caches/ImportInbox/`.
    *   The interface has 10 calls: `parse_spreadsheet`, `import_draft_from_json`, `preview_exercise_cell`, `preview_prescription`, `apply_quick_action`, `build_program`, `program_from_json`, `slot_snapshot_json`, `diagnostics_bundle` and `core_version`.
5. **Scheduled switch at wrap (Item 5).** When a `SessionFinished` or `DaySkipped` causes a wrap while a switch is pending, `EventStore` appends `[that event, VersionActivated(mode: scheduled, start_day_index: 0)]` in one batch. The Projector never activates a version by itself. `VersionActivated.mode` = `now | startOver | scheduled`. A `ProjectorTests` case checks that a rebuild equals the step-by-step result across a scheduled switch.
6. **Accuracy metric and expected outputs (Item 6).**
    *   Rows are matched by `(sheet, src.row)`.
    *   The counted fields per row are each slot's name, then each set group's count, target and technique, then the row status.
    *   Accuracy = correct ÷ expected fields, per file. A missing or extra row counts all its fields wrong.
    *   The gate fails if any of V2-V5 is below 95%.
    *   Expected files are **JSON**, `fixtures/group_a/expected/V2.json` to `V6.json`, read with `serde_json`. This replaces the YAML in #39, #24 and #25.
    *   G1's "prescription fields" means these counted fields.
7. **Phases and exit checks (Item 7, E2).**

    | Phase | Entries | Done when |
    | :--- | :--- | :--- |
    | M1 build spike | #1-#4, `git init` plus a private remote, #30, #31 (`core_version` only), #33-#35, the bindings package, #41, #43, #44 | `scripts/build-xcframework.sh` succeeds, and the app shows `core_version()` on the simulator and on the author's iPhone. **No time box** (JBN-decision). Alternative A is kept for reference only, with no automatic trigger. |
    | M0 expected outputs (in parallel with M1) | #37-#40 | `V2.json`-`V6.json` are written by the author. `V6.json` is not opened by the parser author. |
    | M2 parser | #7-#29 | `cargo test --workspace` passes, with at least 95% on each of V2-V5 and no row silently dropped. *(Replaced by M2a and M2b, round 2 A2.)* |
    | M3 logging | #45-#57, #63-#66, #68, #71, `ios/WorkoutApp/Features/Settings/DebugFixtureLoader.swift` (DEBUG-only "Load fixture program" that parses the bundled V5 and saves it without review) | The unit tests pass, the force-quit UI test passes, and a full session is logged in airplane mode. |
    | M4 review screen | #58-#62, #67, #69 | All 5 group A files can be imported, reviewed and saved, with 5 or fewer review edits each. |
    | M5 TestFlight | #73 | The release gate passes. |
8. **Repository cleanup (E1).**
    *   #5: delete `main.py` and `.venv/` (author approved).
    *   #6 also moves `concepts_brief.md` and `design_draft.md` to `docs/archive/`. (This refers to the Epic 1 brainstorm brief, already archived as `docs/archive/concepts_brief.md`. The later PixelLift brief lives at `docs/designs/pixellift_rpg_concepts.md` and is not moved.)
    *   #74 is Modify.

### Review round 2 amendments (accepted 2026-11-22)

These come from the PixelLift brainstorm and its Goldfish review ([pixellift_rpg_concepts.md](./pixellift_rpg_concepts.md), section "Epic 1 amendments", A1-A15). They change Epic 1 for two reasons:

*   The author's **current** program is a 3-day `.xlsx` (`Jesse_12_Week_Muscle_Building_Program.xlsx`, started 2026-11-16), not a coach `.ods`. Epic 1 must import it, so real training can be logged.
*   The diary format freezes for epic 1b (G5). Activities, free sessions, timed sets and the unknown-event case have to be in it before real sessions are logged.

Where this section conflicts with round 1 or with an entry below, **this section wins**. Round 1 items stay valid unless named here.

**Build now or later.** A5 lets an older build keep and skip an event type it doesn't know. Because of that, event types used only by the PixelLift layers can be added later without breaking anything. A10, A14 and A15 are therefore **specified here but built in PixelLift R1**. Everything else is built in Epic 1.

| # | Change | Built in |
| :--- | :--- | :--- |
| A1 | `.xlsx` personal table layout: reader, `HeaderTableRecognizer`, sheet scoring | Epic 1 M2a |
| A2 | M2 split into M2a (`.xlsx`) and M2b (group A `.ods`); both gate M2 | Epic 1 |
| A3 | `fixtures/personal_xlsx/`, trimmed | Epic 1 M0 / M2a |
| A4 | Places that said "`.xlsx` refused" | Epic 1 (this section, plus the inline notes) |
| A5 | Unknown-event case | Epic 1 M3 |
| A6 | `ActivityLogged`, `ActivityCorrected`, `ActivityVoided` | Epic 1 M3 |
| A7 | Free sessions | Epic 1 M3 |
| A8 | `set_group_index` and `technique_kind` on `SetLogged` | Epic 1 M3 |
| A9 | Timed sets (seconds) | Epic 1 M2a (grammar) and M3 (logging) |
| A10 | Planned weekdays | Specified; PixelLift R1 |
| A11 | Diagnostics export limited to the selected sheets | Epic 1 M2a |
| A12 | Non-goal changes | This section |
| A13 | PixelLift brief renamed (done 2026-11-22) | Done |
| A14 | Pause events | Specified; PixelLift R1 |
| A15 | `GameEnabled` event (revised in round 4) | Specified; PixelLift Epic 2 E2.1 |
| A16 | `GameDisabled` event (round 4) | Specified; PixelLift Epic 2 E2.1 |
| A17 | `JourneyStarted` event (round 4) | Specified; PixelLift Epic 2 E2.1 |

#### A1. The personal `.xlsx` table layout

**The layout.** `Training_#1` in the author's `.xlsx` is one table:

| Session | Exercise | Sets | Rep target | Starting guidance | Actual weight | Actual reps |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Monday · Full Body A | Barbell bench press | 3 | 5–8 | 135 lb baseline; Week 1 was 3×5 | | |
| Monday · Full Body A | Plank | 2 | 60 sec | Week 1 completed 2×60 sec | | |
| Wednesday · Full Body B | Romanian deadlift | 3 | 8–10 | Start light and learn hip hinge | | |

The day is a value repeated on every row, not a heading row. Sets and reps are in separate cells. LiftVault files are different: each day is a heading row ("Day 1 - Chest and Side Delts") followed by its own header row and table, with no day column. That difference is how the two are told apart.

**Reader (#13).**
*   `.xlsx` is accepted with the default features. Type detection, the 25 MB limit and the zip entry and size checks apply to `.xlsx` exactly as to `.ods`.
*   An `.xlsx` is parsed only if `HeaderTableRecognizer` accepts its chosen sheet (below). Otherwise it is refused with `CoreError::UnsupportedLayout { detected: "xlsx" }`, a new error case. This keeps LiftVault files refused until L1 (JBN-decision, OQ-LIFTVAULT).
*   PDF is still always refused.
*   Excel may store a range such as `10-12` as a date. A date cell in the reps column is reported as a warning ("Row 9: the reps cell holds a date; check the range"), and its displayed text is kept.

**Choosing a recognizer (#15).** This is a structural check on the sheet, not a per-coach fingerprint (Alternative G stays rejected):
*   **Personal table header:** within the first 10 non-empty rows of a sheet, a row whose cells (normalized, case-insensitive) include all four of:
    *   a day word: `Session`, `Day` or `Workout`
    *   an exercise word: `Exercise`
    *   a sets word: `Sets`
    *   a reps word: exactly `Rep target`, `Reps`, `Rep range` or `Target reps`
*   A sheet with a column headed `Date`, or whose first data column holds date cells, is a **log**, not a plan. It never matches. This keeps `Workout Log` out.
*   If the chosen sheet has a personal table header, `HeaderTableRecognizer` runs. Otherwise the generic recognizer runs, for `.ods` only.

**`HeaderTableRecognizer` (new file `core/src/recognize/header_table.rs`).**
*   **Column roles from the header words:**

    | Role | Header words |
    | :--- | :--- |
    | DayKey | `Session`, `Day`, `Workout` |
    | Exercise | `Exercise` |
    | Sets | `Sets` |
    | Reps | `Rep target`, `Reps`, `Rep range`, `Target reps` |
    | Note | `Starting guidance`, `Guidance`, `Notes`, `Cue` |
    | Ignored | anything else, for example `Actual weight` and `Actual reps` |

*   **Ignored columns** are reported once per column, as info: "Column F 'Actual weight' ignored". Not once per cell.
*   **Rows** below the header: a row with a non-empty Exercise cell is an exercise row. Blank rows are skipped. Anything else is noise, reported.
*   **Days:** a new `Day` starts whenever the DayKey value changes (after normalization). A blank DayKey takes the value above it (fill-down). The day label is the DayKey text ("Monday · Full Body A"). Days keep the order of first appearance. A DayKey value that reappears after a different one starts a new day and adds a warning.
*   **Canonical prescription text:** the Sets and Reps cells are joined into the text the existing grammar reads, so preview, review, quick buttons and `build_program` work unchanged:

    | Sets | Reps | Canonical text |
    | :--- | :--- | :--- |
    | 3 | 5–8 | `3sets 5-8 reps` |
    | 2 | 12 | `2sets 12 reps` |
    | 2 | 60 sec | `2sets 60sec` (A9) |
    | (blank) | 10–12 | `10-12 reps`, flagged "sets missing" |

    The row editor shows this joined text in its prescription field. `Src.raw` keeps both original cells, joined with ` | `.
*   **Note column:** the text goes into `Slot.note` unparsed ("135 lb baseline; Week 1 was 3×5", "Each side"). Prescribed loads stay a non-goal, and `per_side` stays false. The user still sees the hint at the gym.
*   **Program notes:** the two banner rows above the header ("TRAINING · 3-DAY FULL BODY", "Week 1: 2 working sets if needed…") become `Note { kind: Banner }` and `Note { kind: Other }`.
*   **Confidence** is the share of non-blank rows below the header that got a role other than noise.

**Sheet scorer (#14).** A sheet with a personal table header gets +1000, so it always ranks first. A log sheet (above) gets 0. For the author's file, `Training_#1` is preselected. `Split_Training`, `12-Week Roadmap` and `Workout Log` rank below it.

**Tests (new `core/tests/personal_xlsx.rs`):**
*   **Gate:** 100% of counted fields correct on `fixtures/personal_xlsx/` (25 exercise rows, so no holdout is needed).
*   `Training_#1` is preselected, and `Workout Log` doesn't match the personal header rule.
*   Fill-down, a repeated day value, a blank Sets cell, and a date cell in the reps column, each on a small generated sheet.
*   The three LiftVault files return `UnsupportedLayout` (moves the `.xlsx` case of #27 here).

**As built in M2a (2026-11-22).** These details differ from the entries below or add to them:
*   **Reader (#13):** one file, `core/src/reader/mod.rs`, with no separate `ods.rs`. calamine reads both formats. The size check uses the sizes declared in the zip directory.
*   **Recognizer interface (#15):**
    *   The trait has `accepts(&Sheet) -> bool` as well as `recognize`.
    *   `ColumnRole` adds `Sets`, `Reps`, `DayKey` and `Note`.
    *   Each `RecognizedRow` carries the texts the assembler needs (exercise, joined prescription, note, day label), so the assembler doesn't depend on which recognizer ran.
*   **Generic recognizer (#16):** moved out of epic 1 (round 3). An `.ods` without a personal table header returns `UnsupportedLayout { detected: "ods" }`.
*   **`DraftRow`:** adds `note` (the slot note) and `note_kind`, so `build_program` keeps both. Rows created by a quick action have `row_id` 0, and the app assigns a new id.
*   **Extra function:** `import_draft_to_json(&ImportDraft)` writes the draft JSON that `import_draft_from_json` reads back (round 1 Item 4).
*   **Canonical form:** reps are written as `N reps` with a space (`3sets 5-8 reps`) and seconds as `Nsec` (`2sets 60sec`), and they always parse again.
*   **Tests:** `core/tests/personal_xlsx.rs` (the gate, scoring 100%), `codec.rs`, `limits.rs`, and `core/tests/common/mod.rs` for the shared accuracy scorer. The expected output is `fixtures/personal_xlsx/expected/program.json`, written from the source cells. The 3 LiftVault files are copied to `fixtures/liftvault/` (#40).

#### A2. Milestones

Round 1's M2 row is replaced by:

| Phase | Entries | Done when |
| :--- | :--- | :--- |
| M2a personal `.xlsx` | #7, #9, #10, #12, #13, #14, #15, `recognize/header_table.rs`, #17 (including A9 seconds), #18-#22, `core/tests/personal_xlsx.rs`, #26, #27 | The personal `.xlsx` gate passes at 100%, and `cargo test --workspace` passes. |
| M2b group A `.ods` | #16, #23-#25, #28, #29 | At least 95% on each of V2-V5 and no row silently dropped. |

*   M2 is done only when **both** pass. M2a is built first, so the author's real program can be logged as early as possible.
*   In M3, `DebugFixtureLoader.swift` loads the personal `.xlsx` fixture instead of V5.
*   M4's gate adds: the personal `.xlsx` can be imported, reviewed and saved with 0 review edits.

**As built in M3 (2026-11-22).** These details differ from the entries below or add to them:
*   **Paths:** app sources live in `ios/WorkoutApp/WorkoutApp/` (the folder Xcode created), not `ios/WorkoutApp/`. Tests live in `ios/WorkoutApp/WorkoutAppTests/` and `WorkoutAppUITests/`. The project uses folder-synced groups, so new files need no project edit.
*   **FFI (#31, #32):** all 10 calls are exported, plus mirror types in `ffi/src/types.rs`. `Target::None` is mirrored as `NoTarget`. `debug_trigger_panic` exists only in debug Rust builds; the XCFramework is built in release, so the Swift panic test is replaced by a Rust test of the `catch_unwind` guard.
*   **`EventStore` (#51):** a main-actor `@Observable` class using the container's main context, not a Swift actor. Writes are a few small rows, and one context avoids merging between contexts. `failNextSave` exists for the rollback test.
*   **JSON (#48):** keys are converted to snake_case by the encoder (`convertToSnakeCase`), with sorted keys and millisecond UTC dates, instead of hand-written `CodingKeys`.
*   **`ProgramVersionSaved`:** the payload adds `day_labels`, so projections and the rotation don't need an FFI call per event.
*   **Projections (#49):** add `ActivityView` (A6). `SessionView` keeps `day_label`.
*   **Home (#58):** a minimal version is pulled into M3 (next day with Start, Skip and Pick; free session; Log activity; History; Settings; the debug loader button). Drafts and Import stay in M4.
*   **Deferred to M4:** `ImportDraftStore` (#52), `ImportInbox` (#53), `ImportInboxTests` and `MigrationTests`.
*   **UI test (#72):** loads the personal program through the debug loader and logs 3 sets. The personal program has no superset, so superset order is covered by a unit test instead. Then force-quit, relaunch, check, finish, and check that the next day is Wednesday.
*   **Debug fixture:** `ios/WorkoutApp/WorkoutApp/DebugFixtures/personal_program.xlsx` is bundled in every build. **Exclude it from Release before the M5 TestFlight build.**

#### A3. Fixture

*   `fixtures/personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx`, made by the author from the file in `workout_samples/`.
    *   Kept: `Training_#1`, `Split_Training`, `12-Week Roadmap` and `Workout Log`. The scorer test needs `Workout Log`.
    *   Removed: `Reminders` (gym name, starting body weight), `Nutrition`, `food_reminder_sheet` and `Body Progress` (body weight, body-fat estimates).
*   `fixtures/personal_xlsx/expected/program.json`: hand-written, same format as group A (round 1 Item 6).
*   `fixtures/README.md` (#37) notes the trimming and why. The name avoids "group C", which the RFC uses for Power Muscle Burn.

#### A4. Places that said "`.xlsx` refused"

Each place below now reads as stated. Inline notes in the Technical Plan point here.

| Place | Now |
| :--- | :--- |
| Non-Goals, "`.xlsx` and PDF import" | Only the personal table layout (A1) is in epic 1. LiftVault `.xlsx` and PDF are L1 and L2, refused with a clear message. |
| CUJ 6 | The user has a LiftVault `.xlsx` or a PDF. |
| Layer 1 Reader | See A1. |
| Layer 3, "Header-row splitting" | The generic recognizer's header splitting still has no gate. The personal layout is handled by `HeaderTableRecognizer`, which does have one. |
| Import inbox, "Accepted types" | The picker accepts `.ods`, `.xlsx` and PDF. "Open in" is declared for `.ods` and `.xlsx` (`org.openxmlformats.spreadsheetml.sheet`). |
| Error table | `.xlsx` with another layout, or PDF: "This Excel layout / PDF isn't supported yet. Support is planned." `.xlsx` is no longer refused by type alone. |
| #7 `core/Cargo.toml` | Feature `xlsx-report` now means only "let LiftVault files through the generic recognizer for the report test". |
| #27 `limits.rs` | Keeps the size and zip-bomb cases, adding one `.xlsx` zip bomb. The LiftVault case moves to `personal_xlsx.rs`. |
| #42 `Info.plist` | `CFBundleDocumentTypes` adds `org.openxmlformats.spreadsheetml.sheet` (`LSHandlerRank = Alternate`). |
| #71 `CoreBridgeTests.swift` | The personal `.xlsx` parses through the FFI. A LiftVault `.xlsx` returns `UnsupportedLayout`. |
| RFC | Listed under "Supersedes these RFC points" in this document's header. The RFC itself is not edited. |

#### A5. Unknown events

*   `DiaryEvent` (#48) gets `case unknown(type: String, schemaVersion: Int, payload: Data)`.
    *   Any event whose `type` this build doesn't know, or whose `schemaVersion` is higher than it knows, decodes to `.unknown`.
    *   It is kept byte-for-byte.
*   **Projector (#50):** skips `.unknown`.
*   **Export:** writes it back unchanged.
*   **Restore (#57):** accepts unknown types and versions instead of refusing them. Duplicate IDs, out-of-order `seq` and a wrong `format` are still refused.
*   When a store holds unknown events, Settings shows "Some entries come from a newer version of the app."
*   **Tests:**
    *   `DiaryFileTests`: a restore file with an unknown event succeeds, and re-export gives the identical payload.
    *   `ProjectorTests`: an unknown event changes no projection.

#### A6. Activities (cardio and recovery)

**Events** (#48, with golden JSON fixtures per round 1 Item 3):

| Event | Field | Type | Required |
| :--- | :--- | :--- | :--- |
| `ActivityLogged` | `activity_id` | UUIDv7 | yes |
| | `session_id` | UUID | yes (every activity belongs to a session; see A7) |
| | `kind` | `cardio` / `recovery` / `other` | yes |
| | `duration_minutes` | Int, 1-600 | yes |
| | `note` | String | no |
| `ActivityCorrected` | `target_event_id` | UUID | yes |
| | `kind`, `duration_minutes`, `note` | as above | at least one |
| `ActivityVoided` | `target_event_id` | UUID | yes |

*   There is no calories, incline or speed field (JBN-decision).
*   There is no separate date: the date comes from the event's `createdAtUTC` and `tzOffsetMinutes`. Backdating is not in epic 1, the same as for sets.
*   A `source` field (manual or planned) was proposed. It is left out until something can create planned activities, and can be added later as an optional field.

**Projection (#49, #50):** `ActivityView { activity_id, session_id, kind, duration_minutes, note, voided }`, with values after corrections.

**Screens:**
*   **New `ios/WorkoutApp/Features/Session/AddActivityView.swift`.**
    *   Kind: Cardio, Recovery or Other.
    *   Duration typed as minutes, or as hours and minutes, stored as whole minutes (hours × 60 plus minutes). A decimal hours entry (1.5) rounds half up to the minute.
    *   Values outside 1-600 can't be saved.
*   **GuidedSetView (#63):** "Add activity", for the coach's daily treadmill after lifting. It attaches to the current session.
*   **HomeView (#58):** "Log activity" quick-log (A7).
*   **SessionDetailView (#66):** lists activities, with Correct and Void.

**Tests:** `ProjectorTests` cover activity correct and void. `DiaryFileTests` round-trip activities.

#### A7. Free sessions

*   **`SessionStarted`:** `version_id`, `day_index` and `week` become optional. A session with `day_index: null` is a **free session**. It holds Saturday cardio and abs, home workouts and off-plan days, and lets a friend log with no program imported.
*   **`SetLogged`:** `version_id` and `day_index` become optional. They are null for sets in a free session. Those sets are off-program sets: no `slot_ref` and no snapshot.
*   **Rotation (#54):** ignores free sessions completely. Starting or finishing one never advances or wraps the rotation.
*   **HomeView (#58):**
    *   **Start free session** opens the session screen with no planned sets: Add exercise, Add activity and Finish.
    *   **Log activity** writes `[SessionStarted(free), ActivityLogged, SessionFinished]` in one `append` batch.
*   **Tests:** `RotationTests`: a free session between two program sessions doesn't change the next suggestion. `ProjectorTests`: a quick-log batch is all-or-nothing.

#### A8. Set group and technique on logged sets

*   `SetLogged` gains:
    *   `set_group_index: Int?`: the index in the slot's `sets` array of the set group this set belongs to.
    *   `technique_kind: String?`: copied from that set group's technique (`drop_set`, `rest_pause`, `negatives`, `other`).
*   Both are null for warm-up, extra and off-program sets.
*   **SetSequence (#55)** already knows the set group when it builds the order, and fills both fields in.
*   **Why:** later layers need to tell which logged set was a drop set or a superset member. The whole-slot snapshot doesn't say which set group a logged set came from.

#### A9. Timed sets

*   **Grammar (#17):**
    *   A prescription accepts a time target: `N sets M sec`, `Nsets Msec`, and `M sec` alone in a reps cell. The units `sec`, `secs`, `s`, `second` and `seconds` mean ×1; `min` and `minute(s)` mean ×60. A range like `30-60 sec` is allowed.
    *   These give `Target::Seconds(Qty)`.
    *   Canonical form: `2sets 60sec`.
    *   The `Rest:` note keeps its own parser; this only affects prescription cells.
*   **`SetLogged.performed`:** `duration` becomes `duration_seconds: Int?`.
*   **GuidedSetView (#63):** when the target is seconds, the NOW card shows a seconds field instead of reps. Weight is optional (weighted plank). "Last time" shows seconds.
*   **AddExerciseView (#65):** a "Timed" toggle switches the set entry to seconds, for abs on Wednesday and Saturday.
*   **Tests:**
    *   `grammar.rs`: each unit spelling, a range, and `60 sec` in a reps cell.
    *   `SetSequenceTests`: the personal `.xlsx` Monday plank.

#### A10. Planned weekdays (specified; built in PixelLift R1)

*   **New event `PlannedWeekdaysSet { version_id, weekdays: [Int] }`**, ISO weekday numbers 1 (Monday) to 7 (Sunday). An empty list means "not set". The latest event per version wins.
*   **Prefill:** a day whose label starts with an English weekday name gets that weekday. Group A gives Monday to Friday; the personal `.xlsx` gives Monday, Wednesday and Friday. The user confirms with 7 toggles.
*   **Read only by the habit layer.** The rotation never reads it, and "the calendar weekday is never used" stays true for the rotation.
*   **Epic 1:** `Split_Training` is not parsed. When the chosen file has a sheet named like `Split_Training` or `Weekly split`, the ParseReport adds an info item: "Sheet 'Split_Training' (weekly schedule) not imported."

#### A11. Diagnostics export

*   `diagnostics_bundle(bytes, file_name, sheet_names: Option<[String]>)` (#22, #31) includes the grid of the selected sheets only, plus the **names** of the other sheets. With no sheet names, the scorer's choice is used.
*   The consent dialog (#69) lists the sheets that will be included by name.
*   **Why:** the personal `.xlsx` holds body weight, body-fat estimates and the gym name on sheets that are never imported.

#### A12. Non-goal changes

*   **No longer non-goals in epic 1:** the personal `.xlsx` table layout (A1), and time targets in seconds (A9).
*   **Still non-goals in epic 1:** notifications, PR detection, session summaries and loads in notes. The PixelLift design overrides them for its own layers only.
*   G1 gains a bullet: "Import the author's personal `.xlsx` (A1) with 100% of counted fields correct."
*   G5 now covers the event types in A5-A9.

#### A13. Brief renamed

Done on 2026-11-22. The PixelLift brief is `docs/designs/pixellift_rpg_concepts.md`. Round 1's cleanup step (#6) only moves the old Epic 1 brief, which is already archived.

#### A14. Pause events (specified; built in PixelLift R1)

*   `PauseStarted { pause_id: UUIDv7, reason: injury / illness / travel / other, until_date: "yyyy-MM-dd" }`. `until_date` is at most 21 days after the event's local date.
*   `PauseEnded { pause_id }` ends a pause early. Reaching `until_date` ends it with no event.
*   Their effect (no quota, no reminders, a success-window extension) is defined in the PixelLift design. The rotation ignores them.

#### A15. Game-enabled event (specified; built in PixelLift R1)

*   `GameEnabled {}`. The event's `createdAtUTC` is the moment the game skin was first switched on. XP, level and class count from it (JBN-decision: always start at level 1).
*   It is written once. Switching the game off and on later doesn't write another one. *(Revised in round 4: A15 is now written on every switch-on.)*

### Review round 4 amendments (accepted 2026-12-02)

These come from [pixellift_rpg_amendment_1.md](./pixellift_rpg_amendment_1.md) (JBN-decisions D3 and D7, 2026-12-02). They are **specified here and built in PixelLift Epic 2, milestone E2.1** ([epic2_pixellift_rpg.md](./epic2_pixellift_rpg.md)). The code waits for the Epic 1b M7 gate (check 2027-01-01), because it touches protected code. Writing them here does not permit shipping them. Older builds keep and skip them as unknown events (A5), and the backup stores them unchanged.

#### A15 (revised). Game-enabled event

*   `GameEnabled {}` is now written **every time** the game skin is switched on.
*   The **first** `GameEnabled` stays the start date for XP, level and class (level 1), and it starts the first journey.
*   A later `GameEnabled` ends the off period that the matching `GameDisabled` began.

#### A16. Game-disabled event

*   `GameDisabled {}`. The event's `createdAtUTC` is the moment the game skin was switched off.
*   Time from a `GameDisabled` to the next `GameEnabled` is left out of vitality and cannot cause decline or death.
*   Switching the game back on resumes the same journey. Nothing is reset.
*   A `GameDisabled` while the game is already off, or a `GameEnabled` while it is already on, has no effect. The scorer ignores it.

#### A17. Journey-started event

*   `JourneyStarted { journey_id: UUIDv7 }`. The event's `createdAtUTC` is the moment the user started a new character.
*   It closes the previous journey. A death becomes final only when this event is written; before that, a diary correction can restore the character.
*   It is user intent. The scorer cannot compute it, so it lives in the diary like A14 and A15.
*   The first journey needs no `JourneyStarted`: it begins at the first `GameEnabled`.
*   Workout events are never deleted or moved by a new journey. Legacy is scored from each closed journey's slice of the diary.

### Review round 3 amendments (accepted 2026-11-22)

**Coach `.ods` (group A) leaves epic 1.** The author no longer works with the coach, and the program to import is the personal `.xlsx` (round 2 A1). Where this conflicts with anything above, this section wins.

*   **Removed from epic 1:**
    *   **M0**: the group A expected outputs `V2.json`-`V6.json` (#39).
    *   **M2b**: the generic recognizer (#16), the group A gate (#24), the V6 holdout (#25, #36), the group A fixtures (#38) and the LiftVault coverage report (#28, #75). They move to a later epic about other people's files (with L1), for when friends with other layouts join.
*   **Kept:**
    *   The grammar still reads group A notation (supersets, drop-set tails, reps inside names) and keeps its unit tests. Quick buttons and previews depend on it.
    *   `.ods` files are still read. An `.ods` in the personal table layout imports through `HeaderTableRecognizer`. Any other `.ods` gets `UnsupportedLayout`, the same as LiftVault `.xlsx`.
    *   The LiftVault files stay in `fixtures/liftvault/` for the refusal tests.
*   **Milestones:**

    | Phase | Done when |
    | :--- | :--- |
    | M2 parser | Done: the M2a gate (personal `.xlsx` at 100%). |
    | M3 logging | Built; one check left: a full session on the iPhone in airplane mode. |
    | M4 review screen | The personal `.xlsx` imports, reviews and saves with 0 edits. A test `.xlsx` with deliberately broken rows (missing sets, unreadable reps, a date in the reps column, an empty exercise name) shows each ⚠️/🟥 state and can be fixed with the row editor and quick buttons. |
    | M5 TestFlight | The release gate passes, and the debug fixture is excluded from Release. The 2-week clock starts with the first TestFlight build; after it, a change to `Storage/`, `core/`, `ffi/` or a confirmed diary-writer file restarts it (proved by a checksum inventory in the CHANGELOG at each upload; see [Glance, Log, Put Down](./glance_log_put_down.md) §9). |

*   **Goals:** G1 becomes "import the personal `.xlsx` with 100% of counted fields correct". G2 stays as grammar coverage, not a gate.
*   **Error message:** a non-matching `.ods` or `.xlsx` shows "This file's layout isn't supported yet."

### As built in M4 (2026-11-22)

*   **Gate met:** the personal `.xlsx` imports, reviews and saves with 0 edits. The broken test file `fixtures/review_broken/broken_program.xlsx` (made by `scripts/make-broken-fixture.py`) shows every state: ok, sets missing ⚠️, unreadable reps 🟥, a date in reps 🟥, reps inside the name 🟥, and a row with no exercise name (reported). Save stays disabled until each 🟥 row is fixed or kept as is. A UI test covers each path.
*   **Files:**
    *   `Storage/ImportInbox.swift` and `Storage/ImportDraftStore.swift` (#52, #53, with a Codable `RowTextDTO` mirror)
    *   `Features/Import/ImportFlow.swift` (an `ImportCoordinator`)
    *   `Features/Review/ReviewView.swift`, `RowEditorView.swift`, `VersionSwitchView.swift` (#60-#62)
    *   `Features/Program/ProgramDetailView.swift` (#67)
    *   `Features/Diagnostics/DiagnosticsExport.swift` (#69)
    *   `Domain/ReviewRows.swift` (row status)
    *   `ios/WorkoutApp/Info.plist`, merged with the generated plist through `INFOPLIST_FILE`. It is kept outside the synced folder (#42).
*   **Row status on the review screen** is worked out in Swift with the same preview calls the grammar uses, so no 11th FFI call is needed. `build_program` still re-parses everything on Save.
*   **"Keep as is"** is the acknowledge control for 🟥 rows: the row saves as written and is marked unreadable.
*   **Split superset** splits after the first member. **Merge** is offered when the next row is an exercise.
*   **"Open in"** is declared for `.xlsx` and `.ods` and handled with `onOpenURL`. Opening a file switches to Home and runs the same flow as the picker.
*   **DEBUG `-debug-import <name>`** launch argument imports a bundled fixture through the real flow. It is used by the UI tests.
*   **The floating tab bar** shows only on the Home root, so it never covers Save program or Finish session.
*   **Tests:**
    *   32 Swift unit tests: inbox, drafts, review statuses, the broken-file statuses, and a store reopen (migration harness)
    *   4 UI tests: force-quit, a 0-edit import, broken-file fixes, and the second import asking when the new version starts
    *   45 Rust tests

### Visual design (accepted 2026-11-22)

*   **8-bit pixel style is for the PixelLift logo only.** The app screens follow a dark mockup style the author supplied: dark background, blue gradient header, frosted glass cards, progress rings, stat tiles, and a floating tab bar with a centre **+**.
*   **The style only.** The mockup is a third-party concept for an app called "SnapSets". Its name, logo and stock exercise photos are not used.
*   **Content mapped to Epic 1 decisions** (author accepted):

    | Mockup element | PixelLift version |
    | :--- | :--- |
    | Rings: workouts, duration, volume, sets | Outer ring: gym sessions this week out of the program's planned gym days. Inner rings: sets today out of planned, and activity minutes. |
    | "Your PRs" (with 1RM and kcal) | Epic 1: **Recent sessions**. "New records" (the beat tiers) come later with the PixelLift game skin. |
    | "Streak Goal 3/7 days" | **"This week 2/3"**, the weekly quota. No daily streaks. |
    | Bell icon | Left out until the habit layer. |
    | Tabs: Home, Progress, Rank, Profile | **Home, History, +, Settings.** The **+** starts the next day, a free session or an activity. |
    | Exercise photos | Exercise name plus set and rep chips. No photos. |

*   **Glass effect:** native glass on iOS 26 and later; the standard blur material on iOS 17-25.
*   **The NOW logging card** follows the same style, with large numbers, large tap targets and enough contrast to read mid-set.
*   **Ring details (JBN-decisions, 2026-11-22):**
    *   "Sets today" counts **today's program sessions only**. With no session today, it shows 0 out of the next day's plan. *(Review round 4: counts done prescribed sets only; a skipped set never counts.)*
    *   The activity ring's goal defaults to **60 min a week** (two recovery walks), adjustable in Settings (10-600, steps of 10).
*   **XP preview (JBN-decision, option b):** a fourth item under the rings shows the level and XP, labelled "preview". The rules are attendance-only:
    *   +100 per gym session (finished, program day, at least 3 working sets, one per date)
    *   weekly quota +100 at ceil(P/2) sessions and +150 more at P
    *   level cost 300 + 50 × (L−1)

    It is calculated from the diary in Swift (`Domain/XPPreview.swift`) and never stored. This pulls a small part of the PixelLift game skin into epic 1. The full rules (R0b) and the Rust scorer replace it later, and the numbers may change.

The work follows the milestones from the RFC.

*   **M0** expected outputs, in parallel with **M1** the build spike.
*   **M2** the parser.
*   **M3** logging, with storage, rotation and export/restore.
*   **M4** the review screen, drafts and the inbox.
*   **M5** TestFlight.

Paths are relative to the repository root. No production code is written in this design.

### Review round 4: Glance, Log, Put Down (2026-11-23)

A pre-M5 pass on Home, the session screen and History, designed and reviewed in [glance_log_put_down.md](./glance_log_put_down.md). It ships in the first TestFlight build. Decisions, one line each:

*   **D1–D2:** the 2-week clock starts with the first TestFlight build; the whole pass is in that build.
*   **D3:** "Sets today" keeps its count; Home cards say "4 of 20 sets logged" and "Today's completed workout".
*   **D4:** a haptic plus a "Last logged · … · Undo" line until the next log; Undo voids the exact record and restores its values; drafts stay with their set.
*   **D5:** Resume opens the first pending set in plan order, except an Undo correction in progress; Skip set in All sets.
*   **D6:** a rotation pass is a "Cycle"; "week" means the calendar week; week template stays 0.
*   **D7:** tapping a History row opens Correct (weight, reps or duration).
*   **D8:** on-screen wording (glance design §6).
*   **T1:** Undo voids carry an optional `reason: "undo"` key (no new event type, no schema change).
*   **T2:** a 700 ms lock plus a freshness check stops a double tap from saving twice.
*   **T3:** suggested values look like typed ones, with source captions ("From this session", "Suggested · low end of target").
*   **T4 / E2:** a `session` log category and an automatic launch diary check (mismatch reports, Rebuild in all builds).
*   **E1:** the Undo hold survives a relaunch, for prescribed sets only.
*   **E3:** skipped sets can be corrected; "timed" comes from the planned target.
*   **E4:** G6 narrowed to one counting rule (`SetProgress`).
*   **E5:** the Next card is headed "Next in your program" and shows the full sheet label; other cards show the title only.
*   **E6:** the clock rule is proved by a checksum inventory in the CHANGELOG at each upload.

New files (they extend the iOS target-file list below): `Domain/SetProgress.swift`, `Domain/UndoHold.swift`, `Domain/HomeFocus.swift`, `Domain/DayLabel.swift`, `Domain/DraftBook.swift`, `Storage/DiaryCheck.swift`, `Support/DiaryCheckStatus.swift`, and the tests `UndoHoldTests`, `SetProgressTests`, `HomeFocusTests`, `TargetTextTests`, `SessionLogicTests`, `DiaryCheckTests`, `SessionLoggingUITests`.

### Target Files to Create/Modify

#### Repository root

##### 1. `.gitignore` (Create)

*   **Type / Scope:** Repository configuration.
*   **Proposed Changes:** ignore:
    *   `target/`
    *   `ios/build/` and `DerivedData/`
    *   `ios/Frameworks/*.xcframework`, which is built by a script
    *   `ios/WorkoutApp/Generated/`, the UniFFI output, also built by a script
    *   `.venv/`, `.idea/` and `*.profraw`

    `fixtures/` is **committed**, because the repository is private. The reason is stated in `fixtures/README.md`.

##### 2. `README.md` (Create)

*   **Type / Scope:** Documentation.
*   **Proposed Changes:**
    *   What the project is, with a link to the RFC and this design.
    *   Prerequisites: Rust toolchain with the iOS targets, Xcode, an Apple Developer account.
    *   Build steps: `scripts/build-xcframework.sh`, then open `ios/WorkoutApp.xcodeproj`.
    *   How to run the Rust and Swift tests.
    *   The privacy rule: the repository must stay private.

##### 3. `Cargo.toml` (Create)

*   **Type / Scope:** Rust workspace manifest.
*   **Proposed Changes:**
    *   Workspace members `core`, `ffi` and `core/fuzz` (the fuzz crate excluded from default builds).
    *   Shared dependency versions: `calamine`, `winnow`, `serde`, `serde_json`, `zip` (for the size checks), `thiserror`, `insta` (dev).
    *   `uniffi` and its bindgen pinned to the **same exact version**.
    *   A release profile with `panic = "unwind"`, because `catch_unwind` needs it.

##### 4. `rust-toolchain.toml` (Create)

*   **Type / Scope:** Toolchain pin.
*   **Proposed Changes:** pin one stable Rust version, with the targets `aarch64-apple-ios` and `aarch64-apple-ios-sim` and the components `clippy`, `rustfmt` and `llvm-tools-preview`.

##### 5. `main.py`, `.venv/` (Delete)

*   **Type / Scope:** Cleanup.
*   **Proposed Changes:** remove the PyCharm sample script and virtual environment. Neither is used by the project. Confirm with the author before deleting.

##### 6. `brainstorm.md`, `aws-plan.md` → `docs/notes/brainstorm.md`, `docs/notes/aws-plan.md` (Move)

*   **Type / Scope:** Documentation.
*   **Proposed Changes:** move the author's ideation notes out of the root. Content unchanged.

#### Rust core library: `core/`

##### 7. `core/Cargo.toml` (Create)

*   **Type / Scope:** Crate manifest for `workout-core`, a library.
*   **Proposed Changes:**
    *   Dependencies from the workspace.
    *   A Cargo feature `xlsx-report`, **off by default**. It lets `reader` accept `.xlsx` for the non-gating LiftVault report test only.

##### 8. `core/src/lib.rs` (Create)

*   **Type / Scope:** Public API of the core.
*   **Proposed Changes:**
    *   Declares the modules.
    *   Exposes plain-Rust functions that mirror the FFI table: `parse_spreadsheet`, `preview_exercise_cell`, `preview_prescription`, `apply_quick_action`, `import_draft_from_json`, `build_program`, `program_from_json`, `slot_snapshot_json`, `diagnostics_bundle`, `core_version`.
    *   Contains no UniFFI types, so the core can be tested without the bindings.

##### 9. `core/src/error.rs` (Create)

*   **Type / Scope:** Error type.
*   **Proposed Changes:** `CoreError` with the variants `UnsupportedFileType { detected }`, `TooLarge { limit_bytes }`, `NotASpreadsheet`, `NoProgramFound`, `InvalidText { position, message }` and `Internal { message }`, using `thiserror`.

##### 10. `core/src/model.rs` (Create)

*   **Type / Scope:** Program model.
*   **Proposed Changes:**
    *   The types `Program`, `Note`, `WeekTemplate`, `WeekRange`, `Day`, `Block`, `Slot`, `ExerciseName`, `SetGroup`, `Count`, `Target`, `Intensity`, `Technique` (with `TechniqueKind`), `Qty`, `Rest`, `Unit` and `Src` (sheet, row, column, raw text), as in the Technical Plan.
    *   All of them derive `serde` and `Clone`.
    *   `Block::Unknown { kind, raw }` keeps unrecognized block kinds.

##### 11. `core/src/codec.rs` (Create)

*   **Type / Scope:** Program JSON encoding and decoding.
*   **Proposed Changes:**
    *   `to_json(&Program)` writes `schema_version: 1`.
    *   `from_json(&str)` reads `schema_version` first, applies upgrade steps in order (none exist in version 1, but the chain is in place), then decodes.
    *   A custom deserializer for `Block` turns any unknown `kind` into `Block::Unknown`, keeping the raw JSON, instead of failing.

##### 12. `core/src/grid.rs` (Create)

*   **Type / Scope:** Neutral cell grid.
*   **Proposed Changes:**
    *   `Workbook { sheets: Vec<Sheet> }`, `Sheet { name, cells: Vec<Cell> }`, and `Cell { row, col, raw, text, kind: Text | Number | DateIso | DurationIso | Bool }`.
    *   `normalize_text()`: turn non-breaking spaces into spaces; turn en dashes, em dashes and minus signs into `-`; turn line breaks into spaces; collapse runs of spaces; trim.

##### 13. `core/src/reader/mod.rs` and `core/src/reader/ods.rs` (Create)

*   **Type / Scope:** File reading.
*   **Proposed Changes:**
    *   **File type detection:** read the zip's `mimetype` entry, or `[Content_Types].xml` to recognise `.xlsx`, or the `%PDF` header. Anything else is `NotASpreadsheet`.
    *   **Size limits:** files over 25 MB are refused. Using the `zip` crate, the reader then checks the total entry count (at most 500) and the total uncompressed size (at most 100 MB), and refuses with `TooLarge` before `calamine` runs.
    *   **Reading:** for `.ods`, call `open_workbook_auto_from_rs` and convert every non-empty cell into a `Cell`. `.xlsx` is accepted only under the `xlsx-report` feature, and PDF is always refused in epic 1.

##### 14. `core/src/sheet_score.rs` (Create)

*   **Type / Scope:** Choosing the training sheet.
*   **Proposed Changes:** score each sheet as (number of day-heading rows × 10) + (percentage of cells that parse as a prescription), and return the sheets in score order. Day-heading pattern: a weekday name (English, case-insensitive) or `Day <n>`, optionally followed by `:` or ` - ` and a title.

##### 15. `core/src/recognize/mod.rs` (Create)

*   **Type / Scope:** The recognizer interface.
*   **Proposed Changes:**
    *   `trait Recognizer { fn name(&self) -> &str; fn recognize(&self, sheet: &Sheet) -> Recognition; }`.
    *   `Recognition { column_roles, rows: Vec<(row, RowRole)>, segments, confidence }`.
    *   The enums `RowRole` (Blank, DayHeading, ProgramNote, SectionLabel, Banner, Title, Exercise, Header, Noise) and `ColumnRole` (Exercise, Prescription, Ignored).
    *   A registry that epic 1 fills with only the generic recognizer.

##### 16. `core/src/recognize/generic.rs` (Create)

*   **Type / Scope:** Generic recognizer.
*   **Proposed Changes:**
    *   **Column roles** from content, using the 70% prescription rule, as described in the Technical Plan.
    *   **Row roles** checked in a fixed order: blank, day heading, program note (`Rest:`, `Warm up:`), section label, banner, title, header, exercise, noise.
    *   **Header-row segmentation** using the known header words `Exercise`, `Sets`, `Reps`, `Rest` and `Technique`.
    *   **Confidence** = the share of non-blank rows that got a role other than Noise.

##### 17. `core/src/grammar/mod.rs`, `grammar/exercise.rs`, `grammar/prescription.rs`, `grammar/canonical.rs` (Create)

*   **Type / Scope:** `winnow` grammars.
*   **Proposed Changes:**
    *   **`exercise.rs`:**
        *   Strip the `SUPERSET:` prefix.
        *   Split on ` - `, on a `-` with a space on at least one side, on ` & ` and on `, `, never inside brackets and never on a `-` with no spaces.
        *   Read the `N reps each` suffix.
        *   Detect reps inside the name and return one slot with `Target::Unparsed` and a note.
    *   **`prescription.rs`:**
        *   `N sets` / `Nsets`, followed by a rep list, a range or a single number, with optional `reps` / `rep`.
        *   An optional ` - N Dropset (Mreps)` tail.
        *   A list whose length doesn't match the set count is flagged.
        *   The canonical `+ N dropset M` tail is also accepted.
    *   **`canonical.rs`:** writes a slot or prescription back as canonical text, used by `rewrite` (for example `4sets 20,15,12,10 reps + 1 dropset 15`, `A - B`).
    *   Every function returns the parsed value with byte positions, or an error with a position.

##### 18. `core/src/assemble.rs` (Create)

*   **Type / Scope:** Building the program draft.
*   **Proposed Changes:**
    *   Walks the recognized rows in order and builds a `Program` with one open-range `WeekTemplate`.
    *   Starts a new `Day` at each day heading, and sets the title of the following blocks at each section label.
    *   Turns program notes into `Program.notes`, and copies the rest rule into each block.
    *   Puts `Src` on every element.
    *   Returns `ImportDraft { program, sheet_ranking, selected_sheets, rows: Vec<DraftRow { src, exercise_text, prescription_text, status: Ok|Unsure|Unreadable }> , report }`.
    *   Returns `NoProgramFound` if no day contains an exercise row.

##### 19. `core/src/report.rs` (Create)

*   **Type / Scope:** ParseReport.
*   **Proposed Changes:**
    *   `ParseReport { items: Vec<ReportItem { severity: Info|Warning|Unreadable, location: Src, raw, message }> }`.
    *   Message templates name the row and quote the raw text.

##### 20. `core/src/preview.rs` (Create)

*   **Type / Scope:** Live preview.
*   **Proposed Changes:** `preview_exercise_cell(text)` and `preview_prescription(text)` run the grammar on one cell and return the parsed slots or set groups, plus a short readable summary (for example "4 sets: 12, 10, 8, 6 reps + 1 drop set: 15 reps"), or an `InvalidText` error with its position.

##### 21. `core/src/rewrite.rs` (Create)

*   **Type / Scope:** Quick-button text rewrites.
*   **Proposed Changes:**
    *   `apply_quick_action(rows: Vec<RowText>, action: QuickAction) -> Vec<RowText>`.
    *   The actions:
        *   `LastSetToDropSet`: the last listed set becomes the drop-set tail.
        *   `SetsIncrement` / `SetsDecrement`: adjust N; a rep list grows by repeating its last value, or shrinks by dropping its last value.
        *   `SplitSuperset { at_char }`
        *   `MergeWithNext`: joins two rows' exercise text with ` - ` and keeps the first row's prescription.
        *   `DeleteRow`
    *   The output is always canonical text that parses again without error.

##### 22. `core/src/diagnostics.rs` (Create)

*   **Type / Scope:** Diagnostics bundle.
*   **Proposed Changes:** `diagnostics_bundle(bytes, file_name)` returns JSON holding `core_version`, the file name, the SHA-256, the full grid (raw and normalized text), the `Recognition`, the `ImportDraft` and the `ParseReport`.

##### 23. `core/tests/grammar.rs` (Create)

*   **Type / Scope:** Unit tests, table-driven.
*   **Proposed Changes:** one case per notation in G2, using the exact group A strings. Includes:
    *   separator cases: ` - `, `-` with one space, ` & `, `, `, `SUPERSET:`, `N reps each`
    *   hyphenated names that must not split: `V-bar Row`, `T-Bar Row`, `Push-Up`, `(V-Bar)`
    *   section labels that must not split: `BICEPS - TRICEPS`
    *   the drop-set tail
    *   rep list length mismatches
    *   reps inside the name, which must be flagged
    *   canonical round trips: `canonical(parse(x))` parses to the same value

##### 24. `core/tests/group_a.rs` and `core/tests/snapshots/` (Create)

*   **Type / Scope:** Golden snapshot tests (`insta`, YAML).
*   **Proposed Changes:**
    *   For each of V2-V5: parse `fixtures/group_a/Jesse-Ngolab-V{n}.ods` and snapshot the `ImportDraft` and the `ParseReport`.
    *   Assert that no row was silently dropped: every non-blank cell in the training sheet appears in either the program or the report.
    *   Compute field accuracy against the hand-written expected output in `fixtures/group_a/expected/V{n}.yaml`, and fail below 95%.

##### 25. `core/tests/holdout_v6.rs` (Create)

*   **Type / Scope:** Unseen-file test, `#[ignore]` by default.
*   **Proposed Changes:**
    *   Runs the same checks on V6 against `fixtures/group_a/expected/V6.yaml`.
    *   Prints the accuracy and the list of wrong fields.
    *   Runs only through `scripts/score-holdout.sh`.

##### 26. `core/tests/codec.rs` (Create)

*   **Type / Scope:** Unit tests.
*   **Proposed Changes:**
    *   A program survives `to_json` followed by `from_json` unchanged.
    *   An unknown block kind is kept as `Unknown` and written back out unchanged.
    *   A document with a missing or future `schema_version` gives a clear error.

##### 27. `core/tests/limits.rs` (Create)

*   **Type / Scope:** Untrusted-input tests.
*   **Proposed Changes:**
    *   Rejection cases: a 26 MB file, a zip with 1,000 entries, a zip bomb (small file, huge uncompressed size), random bytes, an empty file.
    *   Refused with `UnsupportedFileType`: a LiftVault `.xlsx` and a PDF, with the default features.

##### 28. `core/tests/liftvault_report.rs` (Create)

*   **Type / Scope:** Non-gating report (`#[ignore]`, needs `--features xlsx-report`).
*   **Proposed Changes:** runs the generic recognizer on the three LiftVault files in `fixtures/liftvault/`, and writes coverage (rows understood versus reported, per file) to `docs/reports/liftvault_generic.md`. It never fails a build.

##### 29. `core/fuzz/Cargo.toml`, `core/fuzz/fuzz_targets/grammar.rs`, `core/fuzz/fuzz_targets/reader.rs` (Create)

*   **Type / Scope:** `cargo-fuzz` targets.
*   **Proposed Changes:**
    *   **`grammar.rs`:** feeds random strings to both grammars, and asserts no panic and that `canonical` output parses again.
    *   **`reader.rs`:** feeds random bytes to `parse_spreadsheet`, and asserts no panic and limits enforced.

#### FFI layer: `ffi/`

##### 30. `ffi/Cargo.toml` (Create)

*   **Type / Scope:** Crate manifest for `workout-ffi`.
*   **Proposed Changes:** `crate-type = ["staticlib", "lib"]`, with dependencies on `workout-core` and on `uniffi` at the pinned version.

##### 31. `ffi/src/lib.rs` (Create)

*   **Type / Scope:** UniFFI exports, proc-macro style.
*   **Proposed Changes:**
    *   `uniffi::setup_scaffolding!()`.
    *   One `#[uniffi::export]` function per row of the FFI table. Each wraps its core call in `std::panic::catch_unwind`, maps a panic to `FfiError::Internal`, and returns `Result<_, FfiError>`.
    *   A debug-only `debug_trigger_panic()`, compiled under `cfg(debug_assertions)`, so the Swift tests can check the panic path.

##### 32. `ffi/src/types.rs` (Create)

*   **Type / Scope:** UniFFI mirror types.
*   **Proposed Changes:**
    *   `#[derive(uniffi::Record)]` and `#[derive(uniffi::Enum)]` copies of the model, `ImportDraft`, `DraftRow`, `ParseReport`, the preview results, `QuickAction` and `RowText`.
    *   `FfiError` with `#[derive(uniffi::Error)]`.
    *   `From` conversions to and from the core types.
    *   This keeps the core free of UniFFI.

##### 33. `ffi/uniffi.toml` (Create)

*   **Type / Scope:** Bindgen configuration.
*   **Proposed Changes:** Swift module name `WorkoutCore`, and FFI module name `WorkoutCoreFFI`.

##### 34. `ffi/src/bin/uniffi-bindgen.rs` (Create)

*   **Type / Scope:** Bindgen binary.
*   **Proposed Changes:** the standard `uniffi::uniffi_bindgen_main()` entry point, built from the same pinned `uniffi` version, so the bindings and the library always match.

#### Scripts: `scripts/`

##### 35. `scripts/build-xcframework.sh` (Create)

*   **Type / Scope:** Build script (bash).
*   **Proposed Changes:**
    1. Set `IPHONEOS_DEPLOYMENT_TARGET=17.0`.
    2. Run `cargo build --release -p workout-ffi` for `aarch64-apple-ios` and for `aarch64-apple-ios-sim`.
    3. Generate the Swift bindings into `ios/WorkoutApp/Generated/` with the bindgen binary.
    4. Assemble `ios/Frameworks/WorkoutCoreFFI.xcframework` with `xcodebuild -create-xcframework`, using the two static libraries and the generated headers and modulemap.
    5. Exit with an error if any step fails.

##### 36. `scripts/score-holdout.sh` (Create)

*   **Type / Scope:** Holdout scoring (bash).
*   **Proposed Changes:**
    *   Refuses to run if `docs/reports/holdout_v6.md` already exists, unless `--force` is given.
    *   Runs `cargo test -p workout-core --test holdout_v6 -- --ignored --nocapture`.
    *   Writes the accuracy, the wrong fields, the date and the git commit to `docs/reports/holdout_v6.md`.

    This enforces "score V6 once before fixing".

#### Fixtures: `fixtures/`

##### 37. `fixtures/README.md` (Create)

*   **Type / Scope:** Documentation.
*   **Proposed Changes:**
    *   Where each file came from: group A from the author's coach; LiftVault and Muscle & Strength from public sites.
    *   The rule that the repository stays private.
    *   The rule that V6 is the holdout: don't open its expected output while building the parser.
    *   How expected outputs are written.

##### 38. `fixtures/group_a/Jesse-Ngolab-V2.ods` … `V6.ods` (Create, copied from `workout_samples/`)

*   **Type / Scope:** Test inputs.
*   **Proposed Changes:** copy the 5 unique group A files. The byte-identical `V2 2` to `V2 5` copies are not included.

##### 39. `fixtures/group_a/expected/V2.yaml` … `V6.yaml` (Create)

*   **Type / Scope:** Hand-written expected output (M0).
*   **Proposed Changes:**
    *   For each exercise row: day, block title, the slots with their exercise names, the set groups (count, target, technique), and the expected status (Ok, Unsure or Unreadable).
    *   For each file: the expected program notes.
    *   These are the ground truth for the accuracy bar.

##### 40. `fixtures/liftvault/*.xlsx` (Create, copied from `workout_samples/`)

*   **Type / Scope:** Inputs for the non-gating report.
*   **Proposed Changes:** the three in-scope LiftVault files: the 8 Week Mass Building Hypertrophy, Power Muscle Burn and Barbell Medicine programs. Dan John is excluded.

#### iOS app: `ios/`

##### 41. `ios/WorkoutApp.xcodeproj` (Create)

*   **Type / Scope:** Xcode project.
*   **Proposed Changes:**
    *   Targets: `WorkoutApp` (iOS 17.0, iPhone only), `WorkoutAppTests` (unit tests) and `WorkoutAppUITests`.
    *   Links `Frameworks/WorkoutCoreFFI.xcframework`.
    *   A Run Script build phase that checks the framework exists and points to `scripts/build-xcframework.sh` if it doesn't.
    *   The `Generated/` folder compiled in Swift 5 language mode if the UniFFI output raises Swift 6 concurrency errors (verify). Swift 6 everywhere else.
    *   Bundle identifier set by the author.

##### 42. `ios/WorkoutApp/Info.plist` (Create)

*   **Type / Scope:** App configuration.
*   **Proposed Changes:**
    *   `CFBundleDocumentTypes` declares `org.oasis-open.opendocument.spreadsheet` with `LSHandlerRank = Alternate`, for "Open in".
    *   `UTImportedTypeDeclarations` for that type, if iOS doesn't already declare it (verify).
    *   `LSSupportsOpeningDocumentsInPlace = NO`, so files are always copied in.
    *   `ITSAppUsesNonExemptEncryption = NO`, so TestFlight doesn't ask about export compliance.

##### 43. `ios/WorkoutApp/WorkoutApp.swift` (Create)

*   **Type / Scope:** App entry point.
*   **Proposed Changes:**
    *   `@main`, creating a `ModelContainer` for `SchemaV1` with `WorkoutMigrationPlan`, stored at `Application Support/Workout.store`.
    *   Creates the `EventStore` actor and injects it.
    *   `.onOpenURL` passes incoming files to `ImportInbox`.
    *   On launch, runs the inbox cleanup.

##### 44. `ios/WorkoutApp/Core/CoreBridge.swift` (Create)

*   **Type / Scope:** Swift wrapper over the generated bindings.
*   **Proposed Changes:**
    *   `async` methods for each FFI function, run off the main actor.
    *   Maps `FfiError` to `UserFacingError` with the messages from the Technical Plan's error table.
    *   Logs each call through `Log.ffi`.

##### 45. `ios/WorkoutApp/Storage/Schema.swift` (Create)

*   **Type / Scope:** SwiftData schema versioning.
*   **Proposed Changes:**
    *   `enum SchemaV1: VersionedSchema` listing `EventRecord`, `Meta` and the projection models.
    *   `enum WorkoutMigrationPlan: SchemaMigrationPlan` with `schemas = [SchemaV1]` and no stages yet.
    *   A helper that copies the store file before a migration.
    *   If the store is newer than the app, it is opened read-only and a banner is shown.

##### 46. `ios/WorkoutApp/Storage/EventRecord.swift` (Create)

*   **Type / Scope:** SwiftData model for the diary.
*   **Proposed Changes:** `@Model final class EventRecord` with `@Attribute(.unique) seq: Int`, `@Attribute(.unique) id: UUID`, `type`, `schemaVersion`, `payload: Data`, `createdAtUTC` and `tzOffsetMinutes`. It has no mutating methods.

##### 47. `ios/WorkoutApp/Storage/Meta.swift` (Create)

*   **Type / Scope:** SwiftData model, one row.
*   **Proposed Changes:**
    *   `lastSeq: Int` and `createdAt`.
    *   Epic 1b does not add `lastUploadedSeq` or any other field here (superseded by [epic1b_aws_backup.md](./epic1b_aws_backup.md), D9). The upload position lives in `Application Support/Backup/state.json` as a cache, and the server's high-water mark is the source of truth. 1b makes no SwiftData schema change.

##### 48. `ios/WorkoutApp/Storage/Events.swift` (Create)

*   **Type / Scope:** Event payload types.
*   **Proposed Changes:**
    *   `enum DiaryEvent: Codable` with one case per event type in the Technical Plan, and payload structs with the listed fields.
    *   `SetKind`: prescribed, warmup, extra. `WeightUnit`: kg, lb. Loads are stored as a decimal string.
    *   UUIDv7 generation for the event, session and program IDs.
    *   JSON encoding uses sorted keys and ISO-8601 UTC dates.

##### 49. `ios/WorkoutApp/Storage/Projections.swift` (Create)

*   **Type / Scope:** SwiftData models for the projections.
*   **Proposed Changes:**
    *   `ProgramView` (id, title, active version).
    *   `VersionView` (id, version number, program JSON, day labels, saved date).
    *   `SessionView` (id, version, day index, week, started, finished).
    *   `SetView` (event ID, session, slot reference, member, round, set, set kind, exercise name, current values after corrections, voided flag, unit).
    *   `RotationState` (active version, last position, week, pending scheduled version).

##### 50. `ios/WorkoutApp/Storage/Projector.swift` (Create)

*   **Type / Scope:** Applying events to projections.
*   **Proposed Changes:**
    *   `func apply(_ event: DiaryEvent, in context: ModelContext)`, with one handler per event type.
    *   `SetCorrected` updates the target `SetView`'s values, and `SetVoided` marks it voided.
    *   Rotation updates call `Rotation.advance`.

##### 51. `ios/WorkoutApp/Storage/EventStore.swift` (Create)

*   **Type / Scope:** Actor that owns all writes.
*   **Proposed Changes:**
    *   `append(_ event:)`: read `Meta.lastSeq`, assign `+1`, insert the `EventRecord`, call `Projector.apply`, then `try context.save()`. On failure it rolls back and throws.
    *   `rebuild()`: delete all projection rows and replay every event in `seq` order.
    *   `allEvents()`: used for export.
    *   `restore(from: DiaryFile)`: inserts with the original `seq` and `id`, then rebuilds.
    *   It exposes no update or delete for `EventRecord`.

##### 52. `ios/WorkoutApp/Storage/ImportDraftStore.swift` (Create)

*   **Type / Scope:** Draft persistence, as JSON files.
*   **Proposed Changes:**
    *   Save, load, list and delete `ImportDraftFile` in `Application Support/Drafts/`. The file holds the draft ID, file name, SHA-256, cached file path, selected sheets, `ImportDraft` and edited rows.
    *   Writes are atomic (write to a temporary file, then rename).

##### 53. `ios/WorkoutApp/Storage/ImportInbox.swift` (Create)

*   **Type / Scope:** Incoming file handling.
*   **Proposed Changes:**
    *   `receive(url:)` copies the file to `Caches/ImportInbox/<draft-id>.<ext>`, using security-scoped access for picker URLs, computes the SHA-256 with CryptoKit, and returns the bytes and the new draft ID.
    *   `delete(draftID:)` removes the cached file.
    *   `cleanup()` removes files older than 30 days that have no matching draft.

##### 54. `ios/WorkoutApp/Domain/Rotation.swift` (Create)

*   **Type / Scope:** Next-day logic.
*   **Proposed Changes:** pure functions over `RotationState` and the active version's day count:
    *   `next()`
    *   `advance(after: finished | skipped dayIndex)`, which wraps and adds 1 to the week counter
    *   `pick(dayIndex)`
    *   `applyScheduledSwitchOnWrap()`

    The calendar weekday is never used.

##### 55. `ios/WorkoutApp/Domain/SetSequence.swift` (Create)

*   **Type / Scope:** Guided set order.
*   **Proposed Changes:**
    *   Builds the ordered list of planned sets for a day from the decoded program:
        *   straight sets in order
        *   supersets and giant sets alternating member by member, round by round
        *   drop-set groups right after their parent set
    *   Inserts logged warm-up and extra sets in their positions.
    *   Reports the "NOW" and "Next" items given the logged `SetView`s.

##### 56. `ios/WorkoutApp/Domain/Units.swift` (Create)

*   **Type / Scope:** Weights and units.
*   **Proposed Changes:**
    *   `struct Weight { value: Decimal; unit: WeightUnit }`.
    *   `converted(to:)` uses 0.45359237 and rounds to the nearest 0.5.
    *   A `UnitSetting` backed by `@AppStorage("weightUnit")`, defaulting from `Locale.current.measurementSystem`.

##### 57. `ios/WorkoutApp/Domain/DiaryFile.swift` (Create)

*   **Type / Scope:** Export and restore format.
*   **Proposed Changes:**
    *   `struct DiaryFile: Codable` with `format`, `format_version`, `app_version`, `core_version`, `exported_at` and `events`.
    *   `validate()` checks the format, known schema versions, unique IDs and strictly rising `seq`.
    *   Errors are readable messages.

##### 58. `ios/WorkoutApp/Features/Home/HomeView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:**
    *   A "Next: Day N – <label>" card with **Start**, **Skip day** and **Pick another day**.
    *   A pending version switch, if any, with a link to change it.
    *   Unfinished import drafts with **Resume** and **Discard**.
    *   An **Import** button.

##### 59. `ios/WorkoutApp/Features/Import/ImportFlow.swift` (Create)

*   **Type / Scope:** SwiftUI flow.
*   **Proposed Changes:**
    *   `.fileImporter` allowing `.ods`, `.xlsx` and PDF.
    *   Routes picked or opened files through `ImportInbox`, then calls `CoreBridge.parseSpreadsheet`.
    *   On success: create a draft and open `ReviewView`. On error: show the mapped message and offer the diagnostics export where the error table says so.

##### 60. `ios/WorkoutApp/Features/Review/ReviewView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:**
    *   A sheet picker listing all sheets in score order.
    *   The days, with rows marked ✅ ⚠️ 🟥 and their source cells.
    *   An expandable ParseReport list.
    *   **Add row** and **Delete row**.
    *   **Save**, enabled only when no row is 🟥 or each 🟥 row has been acknowledged. Leaving the screen autosaves the draft.
    *   Save opens `VersionSwitchView` if a program exists. Otherwise it appends `ProgramVersionSaved` and `VersionActivated(start_day_index: 0)`, then deletes the draft and the cached file.

##### 61. `ios/WorkoutApp/Features/Review/RowEditorView.swift` (Create)

*   **Type / Scope:** SwiftUI editor.
*   **Proposed Changes:**
    *   Exercise and prescription text fields.
    *   A live preview, with a 150 ms debounce, calling `previewExerciseCell` and `previewPrescription`. An error is shown at its position.
    *   A hint line with canonical examples.
    *   Quick buttons calling `applyQuickAction` and replacing the text.
    *   **Done** updates the draft row.

##### 62. `ios/WorkoutApp/Features/Review/VersionSwitchView.swift` (Create)

*   **Type / Scope:** SwiftUI sheet.
*   **Proposed Changes:**
    *   Two columns: this week's finished days on the current version, and the new version's day labels with their first exercises.
    *   A reorder warning when the labels at the next position differ.
    *   Three choices, with nothing selected and Save disabled until one is chosen:
        1. Switch now at the next position, saved as `VersionActivated(mode: now)`.
        2. Next week at Day 1, saved as `VersionSwitchScheduled`.
        3. Switch now at Day 1, saved as `VersionActivated(mode: startOver)`.

##### 63. `ios/WorkoutApp/Features/Session/GuidedSetView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:**
    *   The NOW card: exercise, round and set, target, "Last time" (excluding warm-ups, converted to the current unit), and weight and reps fields prefilled from the previous round.
    *   **✓ Log set**, which appends `SetLogged` and shows "saved" only after `append` returns.
    *   "Next: …", **+ Add set** (Warm-up or Extra), **Show all sets**, **Add exercise** and **Finish session**.
    *   A failed save keeps the values with **Retry**.

##### 64. `ios/WorkoutApp/Features/Session/SessionListView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:** every planned and logged set for the day, grouped by block. Tapping a set logs it or jumps the guided view to it.

##### 65. `ios/WorkoutApp/Features/Session/AddExerciseView.swift` (Create)

*   **Type / Scope:** SwiftUI sheet.
*   **Proposed Changes:** a free-text exercise name. Its sets are logged with no slot and no prescription.

##### 66. `ios/WorkoutApp/Features/History/HistoryView.swift` and `SessionDetailView.swift` (Create)

*   **Type / Scope:** SwiftUI screens.
*   **Proposed Changes:**
    *   The session list, by date and week, showing the version used.
    *   The detail view shows each set's current values, its unit converted for display, warm-ups greyed out, and voided sets struck through.
    *   **Correct** appends `SetCorrected`, and **Void** appends `SetVoided`.

##### 67. `ios/WorkoutApp/Features/Program/ProgramDetailView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:**
    *   The versions list.
    *   The active version's days and blocks, decoded through `programFromJson`.
    *   A pending switch with **Change** and **Cancel**. Cancel appends `VersionSwitchCancelled`, and Change cancels and schedules again.

##### 68. `ios/WorkoutApp/Features/Settings/SettingsView.swift` (Create)

*   **Type / Scope:** SwiftUI screen.
*   **Proposed Changes:**
    *   **Units** (kg / lb).
    *   **Export my data**, which shares the `DiaryFile` JSON.
    *   **Restore from file**, enabled only when the store has no events. It validates, asks the user to type `RESTORE`, then calls `EventStore.restore`.
    *   The app and core versions.
    *   A hidden debug section with **Rebuild projections**.

##### 69. `ios/WorkoutApp/Features/Diagnostics/DiagnosticsExport.swift` (Create)

*   **Type / Scope:** SwiftUI component.
*   **Proposed Changes:** a consent dialog that lists what is included and warns that the coach's text is shared. It then calls `CoreBridge.diagnosticsBundle` with the cached bytes and presents a `ShareLink` with a `.json` file. If the cached file is gone, it asks the user to pick the file again.

##### 70. `ios/WorkoutApp/Support/Log.swift` (Create)

*   **Type / Scope:** Logging.
*   **Proposed Changes:** `os.Logger` instances for the subsystem with the categories `import`, `ffi`, `db` and `review`. Coach text and weights are never logged at levels above debug.

##### 71. `ios/WorkoutAppTests/` (Create)

*   **Type / Scope:** Unit tests (XCTest or Swift Testing).
*   **Proposed Changes:**
    *   **`EventStoreTests.swift`:** `seq` is strictly rising across appends; event and projection are saved together, and a forced save failure leaves neither; no API mutates `EventRecord`.
    *   **`ProjectorTests.swift`:** a random sequence of events applied step by step equals `rebuild()`. Covers corrections, voids, warm-ups and extras.
    *   **`RotationTests.swift`:** next day, finish, skip, pick, wrap with the week counter, the scheduled switch taking effect on wrap, cancel, and a finish with skipped sets.
    *   **`SetSequenceTests.swift`:** straight sets, a superset of 2, a giant set of 3, the drop-set tail, warm-up and extra insertion, against the group A V5 and V6 days.
    *   **`UnitsTests.swift`:** the conversion and rounding examples (100 kg → 220.5 lb, 135 lb → 61.0 kg), and that the stored unit is never changed.
    *   **`DiaryFileTests.swift`:** export and restore round trip; refused when the store isn't empty, for an unknown format, for duplicate IDs, and for out-of-order `seq`.
    *   **`ImportInboxTests.swift`:** copying, deletion after save and after discard, and the 30-day cleanup.
    *   **`CoreBridgeTests.swift`:** parsing the V5 fixture through the FFI; `.xlsx` refused; `debug_trigger_panic` returns an error and doesn't crash.
    *   **`MigrationTests.swift`:** opening a `SchemaV1` store saved as a fixture, plus a harness for future schema versions.

##### 72. `ios/WorkoutAppUITests/GuidedSessionUITests.swift` (Create)

*   **Type / Scope:** UI tests.
*   **Proposed Changes:**
    *   Import the V5 fixture, review, and save.
    *   Start Monday and log 3 sets, including both members of a superset.
    *   `app.terminate()`, relaunch, and check that the 3 sets are present.
    *   Finish the session and check that the next suggestion is Tuesday.

##### 73. `ios/TestFlight/WhatToTest.md` (Create)

*   **Type / Scope:** Release notes source.
*   **Proposed Changes:**
    *   The "What to Test" text for each build.
    *   The Beta App Review notes: there's no login, the app is offline-only, and how to import the sample file.
    *   A reminder to upload a new build before day 90.

#### Documentation: `docs/`

##### 74. `docs/designs/epic1_import_and_offline_logging.md` (Modify)

*   **Type / Scope:** Design document.
*   **Proposed Changes:** the final version of this draft, written in the finalization step.

##### 75. `docs/reports/holdout_v6.md` and `docs/reports/liftvault_generic.md` (Create, generated)

*   **Type / Scope:** Measurement reports.
*   **Proposed Changes:** written by `score-holdout.sh` and by the LiftVault report test. They record how well the generic recognizer generalizes.

### Verification Plan

*   **Compilation/Build:**
    *   `cargo build --workspace`
    *   `scripts/build-xcframework.sh`
    *   `xcodebuild -project ios/WorkoutApp.xcodeproj -scheme WorkoutApp -destination 'platform=iOS Simulator,name=iPhone 16' build`
*   **Unit Tests:**
    *   `cargo test --workspace` (grammar, group A V2-V5 snapshots and the accuracy bar, codec, limits)
    *   `xcodebuild … test` (WorkoutAppTests and WorkoutAppUITests)
*   **Accuracy bar:**
    *   `core/tests/group_a.rs` fails below 95% field accuracy, or if any row was silently dropped, on V2-V5.
    *   `scripts/score-holdout.sh` is run once for V6, and the result is recorded in `docs/reports/holdout_v6.md`.
    *   Review edits per file are counted by hand during M4, and must be 5 or fewer.
*   **Static Analysis & Linting:**
    *   `cargo fmt --check`
    *   `cargo clippy --workspace -- -D warnings`
    *   The Xcode build with warnings treated as errors for app code. The generated bindings are excluded.
*   **Fuzzing:** `cargo fuzz run grammar` and `cargo fuzz run reader`, 10 minutes each before each TestFlight build, with no crashes.
*   **Test Coverage Requirement:**
    *   At least 85% line coverage (`cargo llvm-cov`) for `core/src/grammar`, `recognize` and `rewrite`.
    *   At least 85% for `Rotation`, `SetSequence`, `Units`, `DiaryFile` and `Projector`, in the Xcode coverage report.
*   **E2E / manual:**
    *   On a real iPhone in airplane mode: import V6 through the Files picker, and import V5 through "Open in" from Mail.
    *   Log a full session with a superset, a warm-up and an extra set, and force-quit during it.
    *   Correct a set, export the diary, delete and reinstall the app, then restore from the file and check that history and the next day match.
*   **Release gate (M5):**
    *   About 2 weeks of the author's real sessions with no data loss. After each session: Settings › Check diary now reports a match for the current data.
    *   The clock starts with the first TestFlight build and restarts on a change to a protected path or a confirmed diary-writer file (checksum inventory per upload, no git).
    *   The external tester installs through TestFlight and imports a file.
    *   A new build is uploaded before day 90.

--------------------------------------------------------------------------------

*Drafted with EGM*
