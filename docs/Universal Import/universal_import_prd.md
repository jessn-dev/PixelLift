<!-- Saved 2026-11-28 from two parts the author pasted in chat: the PRD (sections 1-12) and an end-to-end example
     (its own "5", "13" and "14" headings). The second part is kept as Appendix A with its original headings.
     Text unchanged; the product is now named PixelLift. -->

# PixelGrind – Universal Workout Program Import

## Product Requirements & Architecture Discussion

**Purpose:** Define how PixelGrind should accept, interpret, validate, and import workout programs from different sources and formats without requiring users or trainers to follow a predefined spreadsheet template.

---

# 1. Core Product Philosophy

PixelGrind should not require trainers or users to follow a specific spreadsheet layout when importing workout programs.

A trainer should be able to create a workout program using their preferred format and share it with a client. The client should be able to import that program into PixelGrind without manually rebuilding every workout.

The fundamental principle is:

**The input format should be flexible. The internal data model should be consistent.**

PixelGrind's responsibility is to interpret the workout program, extract the relevant information, and convert it into a standardized internal structure.

The original document's layout should never be a prerequisite for successful import.

# 2. Spreadsheet Layout Independence

PixelGrind should support different spreadsheet structures, including:

- Traditional tables with exercise, sets, reps, and weight columns.
- Workout programs organized by days of the week.
- Programs organized into multiple training phases or cycles.
- Spreadsheets with separate worksheets for each workout.
- Detailed programming with RPE, tempo, rest periods, and progression instructions.
- Custom formatting, merged cells, headings, and multiple tables.
- Programs with notes and instructions between exercises.

The application should identify the relevant workout information regardless of its location or presentation.

## Expected Data Fields

| Field | Requirement |
|---|---|
| Program name | Required |
| Workout name | Required |
| Workout day/order | Required |
| Exercise name | Required |
| Number of sets | Required |
| Repetitions | Required |
| Weight | Optional |
| Rest period | Optional |
| Tempo | Optional |
| RPE | Optional |
| Exercise notes | Optional |
| Superset relationships | Optional |
| Progression instructions | Optional |
| Training phase | Optional |
| Deload instructions | Optional |

The system should preserve additional programming information whenever possible instead of silently discarding it.

# 3. Universal Program Import

Users should be able to import workout programs regardless of where they obtained them.

Potential sources include:

- Programs provided by personal trainers.
- Workout programs downloaded from fitness websites.
- Purchased workout programs.
- Online training programs.
- Programs shared by friends.
- Programs exported from other fitness applications.
- Custom workout spreadsheets created by users.

## Supported Import Formats

| Format | Processing Approach |
|---|---|
| Excel (.xlsx) | Read worksheets, cells, tables, headers, and relationships. |
| Excel (.xls) | Parse legacy spreadsheet structures. |
| CSV | Extract structured workout data. |
| Text-based PDF | Extract text, tables, and page structure. |
| Scanned PDF | Use OCR to recognize text and tables. |
| Images | Use OCR and visual recognition. |
| Website URL | Retrieve accessible workout content and interpret its structure. |

Image and website importing can be introduced in later development phases. Downloaded PDF and spreadsheet files should remain the primary reliable import paths.

# 4. User Import Experience

PixelGrind should offer two primary entry points.

## A. Import From Another Application

Example:

1. User discovers a workout program online.
2. User downloads the PDF or Excel file.
3. User opens the iOS Share Sheet.
4. User selects PixelGrind.
5. PixelGrind analyzes the document.
6. PixelGrind extracts the workout information.
7. User reviews the detected program.
8. User confirms the import.
9. The program becomes available in the user's workout library.

## B. Import Directly Within PixelGrind

Example:

1. User opens PixelGrind.
2. Navigates to Programs.
3. Selects Import Program.
4. Chooses a document from the iOS Files application.
5. PixelGrind analyzes the document.
6. User reviews the extracted information.
7. User confirms the import.

Both workflows must use the same underlying import engine.

# 5. Document Interpretation

Different document formats require different extraction strategies.

## Excel

The application should recognize:

- Multiple worksheets.
- Different column arrangements.
- Different header names.
- Merged cells.
- Multiple workout tables.
- Workout sections and headings.
- Training phases.
- Notes and instructions.

The application should not assume that the first worksheet or first table contains the entire program.

## PDF

The application should recognize:

- Text-based PDFs.
- Scanned PDFs.
- Tables spanning multiple pages.
- Workout sections spanning multiple pages.
- Program overviews.
- Exercise instructions.
- Progression instructions.
- Deload weeks.

For example:

- Page 1: Program overview.
- Page 2: Monday workout.
- Page 3: Tuesday workout.
- Page 4: Progression instructions.
- Page 5: Deload week.

PixelGrind should understand that these pages belong to one program rather than treating each page as an independent workout.

# 6. Preserve Programming Intent

Extracting numbers alone is insufficient.

PixelGrind must understand what the trainer intended when creating the program.

Examples:

| Original Instruction | Expected Interpretation |
|---|---|
| 3 × 8–10 | Three sets, target range of 8–10 reps. |
| 3 × 5 @ RPE 8 | Three sets of five reps at target RPE 8. |
| 3 × 12, last set AMRAP | Three sets of 12 with the final set performed for as many reps as possible. |
| Increase weight by 5 lb weekly | Weekly progression instruction. |
| Week 4: Deload | Program-level deload instruction. |

The system must distinguish between:

- Fixed repetitions.
- Repetition ranges.
- AMRAP instructions.
- RPE targets.
- Percentage-based loading.
- Tempo instructions.
- Rest periods.
- Progression rules.
- Deload instructions.

If the application cannot confidently interpret an instruction, it should ask the user rather than inventing a value.

# 7. Import Review and Validation

Before importing a program, users should be presented with a preview.

Example:

**Detected Program: Full Body Program**

| Information | Detected |
|---|---:|
| Workout days | 4 |
| Exercises | 24 |
| Total sets | 76 |
| Missing information | 2 fields |

Example extracted workout:

| Exercise | Sets | Reps |
|---|---:|---:|
| Bench Press | 3 | 10 |
| Squat | 4 | 8 |
| Lat Pulldown | 3 | 12 |

The user should be able to:

- Edit exercise names.
- Correct sets and repetitions.
- Assign exercises to the correct workout day.
- Correct missing or incorrectly interpreted information.
- Review progression instructions.
- Confirm the complete program before importing.

The application should clearly distinguish between successfully extracted information, missing information, and information that requires user confirmation.

Importing should not silently produce an incomplete or incorrectly interpreted program.

# 8. Canonical Internal Workout Schema

Regardless of the original document structure, PixelGrind should normalize imported information into a consistent internal data model.

Example:

```json
{
  "program": {
    "name": "Full Body Program",
    "workouts": [
      {
        "name": "Day 1",
        "exercises": [
          {
            "name": "Bench Press",
            "sets": 3,
            "reps": {
              "min": 8,
              "max": 10
            },
            "weight": 135,
            "rest_seconds": 120
          }
        ]
      }
    ]
  }
}
```

This is illustrative rather than a finalized database schema.

The schema should eventually accommodate:

- Multiple weeks.
- Multiple workouts per week.
- Exercise variations.
- Individual set prescriptions.
- Repetition ranges.
- Weight prescriptions.
- RPE and intensity targets.
- Tempo.
- Rest periods.
- Supersets and exercise groupings.
- Progression rules.
- Deload instructions.
- Exercise notes.
- Program-level metadata.

The original imported document should remain available for reference.

# 9. Recommended Architecture

PixelGrind should implement one universal import pipeline.

## Layer 1: Input Layer

Accepts different sources:

- PDF.
- Excel.
- CSV.
- Images.
- Website content.

## Layer 2: Document Recognition

Responsible for:

- Spreadsheet parsing.
- PDF text extraction.
- OCR.
- Table detection.
- Document structure recognition.
- Page and worksheet relationships.

## Layer 3: Workout Interpretation

Identifies:

- Programs.
- Training weeks.
- Workout days.
- Exercises.
- Sets.
- Repetitions.
- Weights.
- RPE.
- Tempo.
- Rest periods.
- Progression instructions.

## Layer 4: Normalization and Validation

Converts the extracted information into PixelGrind's canonical workout schema.

Validates required fields, detects ambiguities, and identifies missing information.

## Layer 5: User Review

Allows users to review and correct the extracted information before importing.

## Layer 6: Workout Engine

Uses the normalized data for:

- Workout logging.
- Set tracking.
- Weight and repetition progression.
- Personal records.
- Workout history.
- Program tracking.

The workout engine should not depend on the original spreadsheet or PDF layout.

# 10. Important Product Requirements

The following requirements should guide implementation.

1. PixelGrind must be spreadsheet-layout agnostic.
2. Users must not be required to reformat trainer-provided spreadsheets.
3. The application must support PDF and Excel importing.
4. Multiple worksheets and multi-page documents must be supported.
5. The application must recognize different workout structures.
6. The application must preserve programming intent.
7. The application must support multi-week training programs.
8. The application must provide an import preview.
9. Users must be able to correct extracted information.
10. Ambiguous instructions must require clarification rather than fabricated values.
11. Original imported files should remain available for reference.
12. Importing must not silently discard information.
13. All successfully imported programs must use the same canonical internal data model.
14. Imported programs must work with PixelGrind's existing logging, progression, history, and PR systems.
15. Once imported, workout logging must remain fully functional offline.

# 11. Future Considerations

The architecture should allow additional import sources without requiring changes to the workout engine.

Potential future capabilities include:

- Importing workout screenshots.
- Photographing printed workout programs.
- Importing directly from public website URLs.
- Supporting more document formats.
- Importing programs from other fitness applications.
- Recognizing exercise illustrations.
- Detecting exercise substitutions.
- Supporting advanced periodization structures.

Website importing should handle inaccessible, login-protected, and paywalled content gracefully. Downloaded files should remain a reliable alternative.

# 12. Final Product Direction

PixelGrind should not force users to adapt their workout programs to the application.

Instead, PixelGrind should adapt to the workout programs users already have.

A personal trainer should be able to create a program using their preferred spreadsheet or PDF format. A user should be able to download a workout from a website and import it. Both should result in a structured program that works seamlessly within PixelGrind.

**The defining product principle: Trainers create programs their way. Users import programs their way. PixelGrind makes them work.**

The feature should be treated as a core capability called:

**Universal Program Import**

Rather than developing separate, incompatible PDF and Excel import systems, PixelGrind should maintain one extensible import pipeline that supports multiple input formats and produces one standardized workout structure.

---

# Appendix A (pasted separately): Realistic End-to-End Example

## 5. Realistic End-to-End Example: Importing a Trainer's Workout Program

### Scenario

A user finds a 12-week muscle-building program on a fitness website. The program was created by a personal trainer and is available as a downloadable Excel spreadsheet.

The trainer created the spreadsheet using their own preferred layout. It was not designed specifically for PixelGrind.

The user downloads the file and wants to use PixelGrind to follow the program, log workouts, track progression, and monitor personal records.

### Step 1: User Downloads the Program

The user downloads:

**12-Week Hypertrophy Training Program.xlsx**

The spreadsheet contains three worksheets:

- Overview: Program description, training schedule, and general instructions.
- Workout A: Upper-body workout.
- Workout B: Lower-body workout.

The trainer has formatted the spreadsheet as follows:

**Overview worksheet**

| Field | Value |
|---|---|
| Program | 12-Week Hypertrophy |
| Duration | 12 weeks |
| Schedule | 4 days per week |
| Goal | Muscle development |
| Progression | Increase weight when all prescribed reps are achieved |

**Workout A worksheet**

| Movement | Working Sets | Rep Target | Rest |
|---|---:|---:|---:|
| Barbell Bench Press | 3 | 8–10 | 120 sec |
| Incline DB Press | 3 | 10–12 | 90 sec |
| Lat Pulldown | 3 | 10–12 | 90 sec |
| Seated Cable Row | 3 | 10–12 | 90 sec |
| Lateral Raise | 3 | 12–15 | 60 sec |
| Triceps Pushdown | 2 | 12–15 | 60 sec |

**Workout B worksheet**

| Movement | Working Sets | Rep Target | Rest |
|---|---:|---:|---:|
| Barbell Squat | 4 | 6–8 | 180 sec |
| Romanian Deadlift | 3 | 8–10 | 120 sec |
| Leg Press | 3 | 10–12 | 120 sec |
| Leg Curl | 3 | 12–15 | 90 sec |
| Standing Calf Raise | 3 | 12–15 | 60 sec |

The trainer's spreadsheet does not match any predefined PixelGrind template.

That should not matter.

### Step 2: User Imports the Spreadsheet

The user opens PixelGrind and navigates to:

Programs → Import Program → Select File.

Alternatively, the user can share the downloaded spreadsheet directly from the iOS Files application to PixelGrind.

PixelGrind receives the document and begins analyzing it.

### Step 3: PixelGrind Analyzes the Document

The import engine identifies:

- Program name: 12-Week Hypertrophy.
- Program duration: 12 weeks.
- Training frequency: 4 days per week.
- Two workout templates.
- Multiple exercises.
- Sets and repetition ranges.
- Rest periods.
- Program-level progression instructions.

It recognizes that the two worksheets represent different workouts belonging to the same program.

It also recognizes that the program lasts 12 weeks, even though the trainer has only defined two distinct workout templates.

PixelGrind should not automatically create 48 unique workout definitions. It should preserve the distinction between reusable workout templates and scheduled workout instances.

### Step 4: PixelGrind Displays the Import Preview

The user sees:

**12-Week Hypertrophy Training Program**

Program information:

| Field | Detected |
|---|---|
| Duration | 12 weeks |
| Workout templates | 2 |
| Training frequency | 4 days/week |
| Total exercises | 11 |
| Progression instructions | Detected |

Detected workouts:

**Workout A – Upper Body**

| Exercise | Sets | Reps |
|---|---:|---:|
| Barbell Bench Press | 3 | 8–10 |
| Incline DB Press | 3 | 10–12 |
| Lat Pulldown | 3 | 10–12 |
| Seated Cable Row | 3 | 10–12 |
| Lateral Raise | 3 | 12–15 |
| Triceps Pushdown | 2 | 12–15 |

**Workout B – Lower Body**

| Exercise | Sets | Reps |
|---|---:|---:|
| Barbell Squat | 4 | 6–8 |
| Romanian Deadlift | 3 | 8–10 |
| Leg Press | 3 | 10–12 |
| Leg Curl | 3 | 12–15 |
| Standing Calf Raise | 3 | 12–15 |

The application also identifies that the spreadsheet does not explicitly specify which days each workout should occur.

Rather than assuming a schedule, PixelGrind asks the user to configure the weekly workout order.

The user chooses:

- Monday: Workout A
- Tuesday: Workout B
- Thursday: Workout A
- Friday: Workout B

The user reviews and confirms the program.

### Step 5: PixelGrind Normalizes the Program

The original spreadsheet is converted into PixelGrind's canonical workout structure.

The resulting program contains:

- One program definition.
- Twelve program weeks.
- Two reusable workout templates.
- Four scheduled workout instances per week.
- Individual exercise prescriptions.
- Set and repetition targets.
- Rest periods.
- Progression instructions.

The original Excel file remains associated with the imported program for reference.

The original formatting does not need to be reproduced inside PixelGrind.

### Step 6: User Starts the First Workout

On Monday, the user opens PixelGrind.

The Home screen displays:

**Today's Workout: Upper Body – Workout A**

The user enters the workout.

PixelGrind displays the exercises and prescribed sets.

Example:

**Barbell Bench Press**

| Set | Target Reps | Weight | Completed Reps |
|---|---:|---:|---:|
| 1 | 8–10 | 135 lb | 10 |
| 2 | 8–10 | 135 lb | 9 |
| 3 | 8–10 | 135 lb | 8 |

The user logs each set.

All completed sets are saved locally so the user can continue training without an internet connection.

### Step 7: PixelGrind Tracks Progression

The trainer's original progression instruction was:

"Increase weight when all prescribed reps are achieved."

PixelGrind interprets this as a progression rule requiring the user to achieve the upper end of the prescribed repetition range across all working sets before recommending an increase.

In this example:

- Set 1: 10 reps.
- Set 2: 9 reps.
- Set 3: 8 reps.

The user has not achieved 10 repetitions across all three sets.

PixelGrind therefore does not automatically recommend increasing the weight based on this rule.

After a subsequent workout, the user achieves:

- Set 1: 10 reps.
- Set 2: 10 reps.
- Set 3: 10 reps.

PixelGrind can now recommend increasing the weight for the next workout.

The recommendation should remain distinguishable from a trainer-prescribed weight or a confirmed user-selected weight.

### Step 8: Workout History and Personal Records

After several weeks, PixelGrind maintains a history of completed workouts.

For example:

| Date | Exercise | Weight | Reps |
|---|---|---:|---:|
| Nov 2 | Bench Press | 135 lb | 10 |
| Nov 9 | Bench Press | 135 lb | 10 |
| Nov 16 | Bench Press | 140 lb | 10 |
| Nov 23 | Bench Press | 145 lb | 10 |

PixelGrind can use this history to:

- Track improvements in strength.
- Identify personal records.
- Recommend future weights.
- Compare performance across workouts.
- Display progress throughout the 12-week program.

The original imported spreadsheet is no longer needed to operate the workout logging or progression systems.

---

## 13. What Happens When the Import Is Not Perfect?

Consider a second example.

A user downloads a PDF containing the following:

**Workout 1**

| Exercise | Prescription |
|---|---|
| Bench Press | 3 × 8–10 |
| Squat | 4 × 6 |
| Deadlift | 3 × 5 @ RPE 8 |
| Shoulder Press | 3 × 10 |

However, the PDF has a scanned page, and the OCR system interprets the squat prescription as `4 × 68` instead of `4 × 6`.

PixelGrind should not silently import four sets of 68 repetitions.

Instead, it should flag the ambiguous prescription.

Example:

**Review required**

- Bench Press: Successfully interpreted.
- Squat: Repetition target requires confirmation.
- Deadlift: Successfully interpreted, including RPE 8.
- Shoulder Press: Successfully interpreted.

The user corrects the squat prescription to four sets of six repetitions.

The program is then validated and imported.

This is an important distinction: PixelGrind should prioritize data integrity over making every import appear successful.

---

## 14. End-to-End Success Criteria

An import is considered successful when:

1. The user can import a program without changing the original document's layout.
2. PixelGrind correctly identifies the program's structure.
3. Exercises, sets, reps, and additional programming instructions are extracted accurately.
4. Multi-week programs and reusable workout templates are represented correctly.
5. Ambiguous or missing information is presented for user review.
6. The user can correct extracted information.
7. The program is normalized into the canonical data model.
8. The user can immediately start logging workouts.
9. Workout history, progression, and PR tracking work normally.
10. Workout logging continues to work offline.

**The ultimate test:** A user should be able to download a workout program created by a trainer who has never heard of PixelGrind, import it, review it, and start training without having to rebuild the program manually.
