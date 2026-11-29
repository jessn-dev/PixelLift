# Stage 6: Comprehension Test report

*   **Target:** `docs/Universal Import/universal_import_prd.md`, FeatureRange lines 1-695. DetailedRange: N/A.
*   **Reviewer:** `egm-comprehension`. It read the document alone, with no background files and no document standard.

## What this proposes

PixelGrind is an iOS workout app. The document proposes "Universal Program Import": one shared import pipeline that takes a workout program in any layout and turns it into one standard internal program model, so users never have to reformat a trainer's file.

*   **Inputs:** `.xlsx`, `.xls`, CSV, text PDFs and scanned PDFs (read with OCR), with images and website URLs later.
*   **Entry points:** the iOS Share Sheet, or Programs › Import Program.
*   **Pipeline:** six layers (input, document recognition, workout interpretation, normalization and validation, user review, the workout engine).
*   **Rules:**
    *   Keep the trainer's intent: rep ranges, RPE, AMRAP, progression, deloads.
    *   Keep the original file.
    *   Show a preview where the user fixes missing or ambiguous values.
    *   Ask rather than invent values.

Appendix A walks through two cases:
*   A 12-week Excel program with two workout templates is imported, scheduled by the user, logged offline, and tracked for progression and records.
*   An OCR misread ("4 × 68") is flagged for the user to correct.

## How the existing system works, per this document

The document says very little about the current system. It implies an iOS app that already has:
*   a Programs screen
*   a Home screen showing "Today's Workout"
*   a workout library
*   logging, progression, history and PR systems

Requirement 14 says imported programs must work with these, and requirement 15 says logging must work offline.

Line 459 mentions "predefined PixelGrind template[s]", and section 1 implies a fixed-layout import exists today, but neither is described. From the document alone it's impossible to say what today's import does, what today's data model looks like, or whether progression recommendations already exist.

## Findings (10 Major, 4 Nit)

### P1. Major. The product name conflicts

*   **Where:** lines 1-3 vs lines 5-695.
*   **Problem:** the header says "the product is now named PixelLift" and "Text unchanged", but every later line says PixelGrind.
*   **Why it matters:** a new reader can't tell whether PixelGrind is a different product, an old name, or part of PixelLift, and every requirement is written against "PixelGrind".

### P2. Major. The existing system isn't described

*   **Where:** section 10 requirement 14 (line 364), line 459, section 9 layer 6 (lines 334-345), section 4 (lines 107, 114).
*   **Problem:** the document relies on things it never explains:
    *   "existing logging, progression, history, and PR systems"
    *   a "predefined PixelGrind template"
    *   the "workout library"
    *   "Programs"
    *   the "Home screen"
*   **Why it matters:** a reader can't tell what's being replaced, what the current data model is, or how far the "canonical schema" (section 8) differs from what layer 6 uses today. Without that baseline, requirements 13-14 can't be judged.

### P3. Major. How interpretation works is waved away

*   **Where:** section 9 layer 3 (lines 308-322), section 2 (line 39), section 6 (line 169).
*   **Problem:**
    *   Layer 3 lists what it "identifies", but never how: heuristics, header synonyms, ML, or an LLM?
    *   It never explains, for example, how "Movement / Working Sets / Rep Target" (line 440) maps to exercise, sets and reps.
*   **Why it matters:** "identify the relevant workout information regardless of its location" and "understand what the trainer intended" are the core of the feature, and both read as "the system handles it". The document is titled an "Architecture Discussion" (line 7), yet its hardest component has no approach at all.

### P4. Major. How ambiguity is detected is undefined

*   **Where:** section 6 (line 193, "cannot confidently interpret"), section 7 (line 227), Appendix §13 (lines 657-661), requirement 10.
*   **Problem:**
    *   "Confidently" is never defined.
    *   It never says how the system knows "4 × 68" is suspicious: a plausibility range, an OCR confidence score, or something else.
    *   The three review states (extracted, missing, needs confirmation) have no criteria.
*   **Why it matters:** requirement 10 and success criterion 5 both depend on it.

### P5. Major. The appendix's progression rule contradicts "ask, don't invent"

*   **Where:** Appendix Step 7 (lines 593-595) vs section 6 (line 193) and requirement 10.
*   **Problem:**
    *   The system silently reads "Increase weight when all prescribed reps are achieved" as "the top of the range on every set". That's one of several possible readings, and it's chosen without asking the user.
    *   It never says how much to increase, or whether the engine that produces recommendations exists today or is new work.
*   **Why it matters:** a reader can't tell when interpretation may infer, and when it must ask.

### P6. Major. The weight in appendix Step 6 is unexplained

*   **Where:** line 581, vs lines 440-457.
*   **Problem:** the imported spreadsheet has no weight column, yet the first workout shows "135 lb". The source (user entry, history, a default) is never stated.
*   **Why it matters:** weight is "Optional" (line 51), and line 615 separates prescribed, recommended and user-selected weights.

### P7. Major. Templates, instances and weeks are missing from the canonical model

*   **Where:** section 8 (lines 237-279) vs Appendix Steps 3 and 5 (lines 488-490, 550-553).
*   **Problem:**
    *   The appendix's main example requires "reusable workout templates", "scheduled workout instances" and "twelve program weeks".
    *   The section 8 schema has only program › workouts › exercises, and says multiple weeks will "eventually" be supported.
    *   The main body never defines a template or an instance.
*   **Why it matters:** a reader can't tell whether week and schedule modeling is in the first release (which requirement 7 and success criterion 4 suggest) or deferred (which section 8 suggests).

### P8. Major. The first release's scope contradicts itself

*   **Where:** the section 3 table and line 89, section 9 layer 1 (lines 289-295), section 11 (lines 373-375), requirement 3.
*   **Problem:**
    *   Images and website URLs are listed both as "Supported Import Formats" and layer 1 inputs, and as "later development phases" and "future capabilities".
    *   Requirement 3 names only PDF and Excel, so CSV, `.xls` and scanned PDFs have no clear status.
*   **Why it matters:** a reader can't tell what ships first.

### P9. Major. Information that can't be mapped has no home

*   **Where:** section 2 (line 61, "whenever possible") vs requirement 12 (line 362, "must not silently discard").
*   **Problem:**
    *   It never says where unrecognized content goes, and the section 8 schema has no catch-all field.
    *   The two statements also differ in strength.
*   **Why it matters:** "not silently discard" could mean a warning, a free-text notes field, or a pointer to the original file.

### P10. Major. Where processing runs, and whether it needs a network, is unstated

*   **Where:** section 9, section 10 requirement 15, section 3 (OCR, websites).
*   **Problem:** the offline requirement covers only logging after import. It never says whether parsing, OCR and interpretation run on the device or on a server, or whether importing needs a connection.
*   **Why it matters:** that choice drives the architecture and privacy, and decides whether the Share Sheet flow works offline.

### P11. Nit. The appendix's section numbers collide with the main body

*   **Where:** lines 404, 642, 680.
*   **Problem:** the appendix headings "5", "13" and "14" clash with section 5, and continue after section 12 as if they were part of the body. The header explains why, but "Section 5" is still ambiguous.

### P12. Nit. Domain abbreviations aren't expanded

*   **Where:** lines 35, 176, 187, 364.
*   **Problem:**
    *   AMRAP is explained (line 177), but RPE, deload and "PR" are never expanded.
    *   "PR" is used on line 364, while line 341 says "Personal records".
    *   "Percentage-based loading" doesn't say a percentage of what. If it's a one-rep max, the app needs that value from somewhere.

### P13. Nit. Weight units are undefined

*   **Where:** the section 8 schema (line 252), section 6 (line 178).
*   **Problem:** `"weight": 135` has no unit, and every example uses lb. Nothing says how kg or lb is detected, stored or converted.

### P14. Nit. Where the original file is stored is unspecified

*   **Where:** line 281, requirement 11, line 559.
*   **Problem:** "remain available for reference" doesn't say where the file is stored, how the user reaches it, or whether it stays on the device.

**Reviewer's summary:** no Blocker, and every section could be paraphrased. The main comprehension risks, in order:
1. The empty description of the existing system (P2).
2. The unexplained interpretation and ambiguity detection (P3, P4).
3. The gaps between the appendix and the main body (P5-P7).
4. The unclear scope (P8).
