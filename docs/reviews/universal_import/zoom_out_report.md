# Stage 5: Initial Zoom Out report

*   **Target:** `docs/Universal Import/universal_import_prd.md`, lines 1-695.
*   **Reviewers:** `egm-zoom-out` (using `zoom-out-standard.md`) and `egm-inventive-catalyst`.
*   **Background given:** `docs/designs/epic1_import_and_offline_logging.md` and `docs/designs/workout_program_importer.md` (the RFC), plus the tester's refused file, described in the prompt.
*   **What Zoom Out also read:** `README.md` and the core code: `recognize/mod.rs`, `recognize/header_table.rs`, `grammar/prescription.rs`, `grid.rs`, `reader/mod.rs`, `model.rs`.

**Verdict (Zoom Out): does not pass.**
*   **Context check:** passes. The goal is clear: accept programs in any layout, normalize them, and review before saving.
*   **Root-problem focus, simplicity and reuse:** fails all three.
*   The document is written as if nothing exists yet. It restates the shipped pipeline and model under new names, and it bundles OCR, URL import, progression, records and scheduling into one set of "must" rules.
*   The real trigger is missing: the tester's packed-cell `.xlsx` is refused with `UnsupportedLayout`.

---

## Part A: Zoom Out findings (2 Blocker, 6 Major, 4 Nit)

### Z1. Blocker. It rebuilds the import pipeline and program model that already exist

*   **Where:** section 8 "Canonical Internal Workout Schema" (lines 231-281), section 9 "Recommended Architecture" (lines 283-345), section 12 (line 398).
*   **Problem:** section 9 proposes a 6-layer pipeline, and section 8 a new canonical JSON (`reps: {min,max}`, `weight`, `rest_seconds`). The code already has both:
    *   **The pipeline:** the reader, the grid, `sheet_score`, the `Recognizer` trait (`recognize/mod.rs`, lines 94-105), the grammar, and assembly into an `ImportDraft` with a `ParseReport`. Then the review screen and `build_program`.
    *   **The model (`model.rs`):** Program, WeekTemplate (WeekRange), Day, Block, Slot and SetGroup. It already has `Target::Reps(Qty{lo,hi})`, `Intensity::Rpe | PercentEffort`, `Rest{seconds,raw}`, `Technique`, `Note{NoteKind}` and `Block::Raw`, with `src` (the source text) on every element. Most of the list at lines 264-279 is already in it.
*   **Why it matters:** "one universal pipeline" already exists in the code. Built literally, the document's JSON shape would become a second schema next to `model.rs` and its program JSON codec, which Swift, the events and Epic 1b already depend on through `ProgramVersionSaved.program_json`.
*   **Direction:**
    *   Say "canonical schema = the existing `model.rs` Program", and list only the additions (for example prescribed weight, Z9, or progression notes).
    *   Say "universal import = new `Recognizer` implementations, grammar extensions and reader formats, behind the current trait".
    *   Drop layers 1-6 as new components, and map each to the module that exists.

### Z2. Blocker. No first slice and no limit on scope: every requirement is "must", across 7 formats

*   **Where:** the section 3 table (lines 77-89), section 10 requirements 1-15 (lines 351-365), section 14 (lines 682-695).
*   **Problem:**
    *   The requirements are absolute ("layout agnostic", "regardless of its location", several sheets and pages, multi-week programs). Nothing says what ships first, which files must pass, or what's out of scope.
    *   The project already decided the staging: L1 for LiftVault `.xlsx`, L2 for PDFs with a text layer, no OCR, no LLM, and an accuracy bar gated on fixtures (Epic 1 goals, non-goals, Alternative L). The PRD neither cites those decisions nor replaces them.
*   **Why it matters:** a solo developer can't build or check this as one deliverable, and requirement 1 can't be tested as written.
*   **Direction:**
    *   Add a Scope section with phases. Phase 1 is the tester's day-row, packed-cell `.xlsx` (Z3); later phases are L1 and L2, as already planned.
    *   Make "layout agnostic" the direction, not the pass/fail test. Each layout passes against fixtures, using the existing bar: no rows silently dropped, a set share of fields correct, and one file held back for testing.

### Z3. Major. The case that started this is missing, and the work it needs goes unnamed

*   **Where:** the whole document. The closest places are section 2 (lines 27-39) and section 6 (lines 171-179, which shows "3 × 8–10").
*   **Problem:** the real cause is that `registry()` holds only `HeaderTableRecognizer`. It requires Day, Exercise, Sets and Reps headers (`header_table.rs`, lines 47-50), so a file headed "Day | Focus | Exercises | Estimated Duration" is refused. Supporting it is a narrow, well-defined change:
    *   **A second `Recognizer`** for one row per day with a packed exercise cell. "Day" already maps to `ColumnRole::DayKey`.
    *   **Split lines on the cell's `raw` text.** `normalize_text` turns `\n` into a space in `text` (`grid.rs`, lines 80-86), but keeps `raw`.
    *   **Split "Exercise – prescription" inside the recognizer**, before the exercise grammar runs. Normalization turns en dashes into `-`, so "Squats – 3 × 12" becomes "Squats - 3 x 12". The exercise grammar treats ` - ` as a superset separator, so without this step the line is misread as a superset.
    *   **Extend the grammar to read `N × M` and `N x M`.** `prescription.rs` needs a `sets` keyword (`sets_part`, lines 51-52), and has no "×" or "x" form.
    *   **Keep the extra columns:** Focus as the day title and Estimated Duration as a note, so requirement 12 (nothing silently dropped) holds.
*   **Why it matters:** the document aims at a general capability, and never mentions the specific bug that started this work. That bug can be fixed inside the current architecture.
*   **Direction:** add a "Current state / Problem" section. Name the refused file as CUJ 1 and as the first acceptance fixture, and describe the fix at the architecture level only: a new recognizer, a grammar notation, and a line split in the recognizer layer.

### Z4. Major. Nothing happens when no recognizer accepts a file, which is the failure users actually hit

*   **Where:** section 7 (lines 227-229), requirement 10 (line 360), Appendix §13 (lines 642-676).
*   **Problem:**
    *   The document covers wrong values (the OCR "68"), but never says what happens when no recognizer accepts the layout. Today that's `UnsupportedLayout`, and a dead end.
    *   "Never refuse" is promised (line 25, lines 384-392) with no way to deliver it.
    *   Epic 1 already deferred a cheap answer (Alternative K): paste text, or the canonical text that the quick buttons write. The model already has `Block::Raw`.
*   **Why it matters:** more recognizers will always miss some layout. A generic fallback serves "a trainer who has never heard of PixelGrind" (line 695) better than an ever-growing list of recognizers.
*   **Direction:**
    *   Make one minimal fallback a requirement: either import the cells as `Raw` or unparsed rows into the existing review screen, or offer to paste canonical text. Pair it with the existing diagnostics export.
    *   Also say whether the review screen allows structural edits (Z7).

### Z5. Major. Speculative formats are listed as supported

*   **Where:** the section 3 table (lines 77-89), section 9 layers 1 and 2 (lines 291-295, 303), section 5 PDF (lines 146-147), section 11 (lines 369-382).
*   **Problem:**
    *   Scanned PDFs with OCR, images, website URLs, other apps' exports, recognizing exercise illustrations and detecting substitutions are all in the "Supported" table and the layer 1 inputs.
    *   Line 89 and section 11 then call them later work, so the document contradicts itself. It also conflicts with the project's no-OCR non-goal.
    *   No fixture or user asks for them.
*   **Why it matters:** they inflate the architecture now (an OCR layer, URL fetching, paywall handling at line 382) for needs nobody has shown.
*   **Direction:**
    *   Move them to Non-Goals. The extension point already exists: the reader's file-type dispatch plus the `Recognizer` trait cover "add sources without changing the workout engine" (line 369), without building anything now.
    *   **Reuse:** the reader already uses `calamine::open_workbook_auto_from_rs` (`reader/mod.rs`, line 105), which reads `.xls`. Legacy `.xls` mostly needs file-type detection in the reader plus fixtures, not a new parser. CSV needs only a small grid adapter.

### Z6. Major. The appendix adds features outside import, and contradicts shipped rotation decisions

*   **Where:** Appendix Steps 4-8 (lines 531-541, 563-638), requirement 14 (line 364), section 9 layer 6 (lines 336-343).
*   **Problem:**
    *   **(a) Scheduling:** weekday scheduling ("Monday: Workout A", "Today's Workout" on Monday) and "scheduled workout instances" (lines 490, 553) contradict Epic 1's rotation, where the next day follows the program order, never the calendar weekday.
    *   **(b) Progression and records:** Step 7 adds a progression-rule interpreter and weight suggestions, and Step 8 adds PR detection. Epic 1's non-goals exclude both, and their own designs (`personal_records_v0.md`, `effort_aware_set_suggestions.md`) are only proposed.
    *   **(c) Systems that don't exist:** requirement 14 says "existing ... progression ... and PR systems", but no progression system exists in the code.
*   **Why it matters:** an import PRD that quietly specifies scheduling, progression and records blocks those designs, and widens the scope.
*   **Direction:**
    *   Cut Steps 6-8 to "the imported program logs through the existing session flow".
    *   Keep progression text as a preserved `Note` (`NoteKind::Other`, or a new kind), not an interpreted rule.
    *   Drop weekday assignment, or reconcile it explicitly with the rotation and the planned-weekday habit layer (A10).
    *   Change requirement 14 to "existing logging and history".

### Z7. Major. The review-screen requirements reopen Epic 1 decisions without saying so

*   **Where:** section 7 (lines 218-225), requirement 9 (line 359), Appendix line 533.
*   **Problem:**
    *   "Assign exercises to the correct workout day", and the schedule question at import, are structural edits.
    *   Epic 1 fixed the allowed edits as change sheet, edit row text, delete row and add row. It rejected role and row-type edits (Alternative I: a wrong guess is a parser bug, fixed through the diagnostics export).
*   **Why it matters:** with more unknown layouts this gets more pressing, so the document should decide it deliberately, not imply it in passing.
*   **Direction:** reuse the existing review screen. Call out any new kind of edit as a reversal of Alternative I and justify it with the fallback case (Z4), or leave it out.

### Z8. Major. "Keep the original file" conflicts with the shipped design

*   **Where:** section 8 (line 281), requirement 11 (line 361), Appendix lines 559 and 638.
*   **Problem:** Epic 1 deletes the cached file on Save, partly for privacy (fixtures and coach files are private). It keeps only the cell text (`src.raw` on every element) and `source_sha256` in `ProgramVersionSaved`. Keeping the file adds storage, backup and Epic 1b upload questions.
*   **Why it matters:** it reverses a decision, and adds a storage path the document never names.
*   **Direction:** say whether the raw text on every element plus the SHA-256 counts as "available for reference". If the whole file must be kept, call it a reversal, and say where it's stored and whether it's backed up.

### Z9. Nit. Prescribed weight is added with no unit and no model change

*   **Where:** the section 2 table, "Weight | Optional" (line 51); the section 8 JSON `"weight": 135` (line 252); Appendix line 581 ("135 lb" shown as a target).
*   **Problem:** the model has no prescribed load, and Epic 1's non-goals exclude prescribed loads. The JSON gives no unit, while `per_set_weight_unit.md` already handles units for logged sets.
*   **Direction:** list "prescribed load (with unit)" as an explicit model addition, or leave it out of phase 1.

### Z10. Nit. Absolute wording that can't be tested

*   **Where:** line 25 ("should never be a prerequisite"), line 39 ("regardless of its location or presentation"), line 686 ("extracted accurately"), line 685 ("correctly identifies").
*   **Direction:** link each to a measurable bar, or soften it into a direction.

### Z11. Nit. Product name and section numbers

*   **Where:** the header comment (lines 1-3, which says PixelLift) vs. the title (line 5) and body (PixelGrind). The appendix headings "5", "13" and "14" (lines 404, 642, 680) clash with the main section 5.
*   **Direction:** use one name throughout, and renumber the appendix A.1-A.3.

### Z12. Nit. No sequencing against the M5 freeze

*   **Where:** nowhere in the document.
*   **Problem:** `core/` and `ffi/` are frozen on `main` until about 2026-12-08 (README), and any edit there restarts the M5 gate. Every phase 1 change in Z3 lands in `core/`.
*   **Direction:** add a one-line dependency: work starts after the M5 gate, or on a branch that doesn't touch `main`.

**Verdict by standard section:**

| Standard section | Verdict |
| :--- | :--- |
| 0. Context | Passes: the goal and the reason are clear |
| 1. Root problem | Fails: it never names the cause (one recognizer, `UnsupportedLayout`), and ignores documented decisions |
| 2. Simplicity / YAGNI | Fails: OCR, URL import, progression, records and scheduling with no evidence of need |
| 3. Altitude | Mostly fine, but too high: no interfaces or data flow tied to the real components |
| 4. Leverage existing | Fails: the pipeline, model, review screen and `ParseReport` are redefined instead of reused |

---

## Part B: Inventive Catalyst findings (8 Major; advisory mode, so no Blockers)

Reviewer: `egm-inventive-catalyst`. It read the target plus the Epic 1 pipeline, model, review screen, Alternatives E-K and the round 2 amendments. C1 and C3 come closest to blocking, because the tester's file depends on them.

**One part has no false compromise:** the appendix's split between reusable templates and scheduled instances (lines 488-490, 550-553) is already balanced.

### C1. Major. Flexibility and data integrity are stated as two absolutes, with no contract for files the app can't read

*   **Where:** section 1 (line 25), section 10 requirements 1-2 (lines 351-352), section 14 criterion 1 (line 684), the "ultimate test" (line 695). These conflict with section 6 (line 193), section 7 (line 229) and section 13 (line 676).
*   **False compromise:** the PRD promises that layout is "never a prerequisite", and also that the app will "never invent a value", but never says what happens when a layout isn't understood. The shipped answer is a refusal (`UnsupportedLayout`), which breaks requirements 1 and 2 as written. The tester's day-per-row `.xlsx` falls exactly into that gap, so the PRD quietly accepts "refuse, and wait for a new build".
*   **Proposed transform** (Blessing in Disguise plus Self-Service): define three outcomes.
    1. **Recognized:** the file goes to review.
    2. **Partly recognized:** rows that can't be read become `Raw` blocks, marked unsure or unreadable, not dropped.
    3. **Not recognized:** keep the file in the import inbox, save a diagnostics bundle, offer the text fallback (C5), and re-parse it automatically when an update adds a recognizer that accepts it.

    Replace the absolute success criteria with a fixture set that grows, with one gate per layout, as Epic 1 already does (100% on the personal `.xlsx`, 95% on V2-V5).
*   **Secondary liabilities:**
    *   Keeping refused user files raises storage and privacy questions.
    *   Re-parsing on upgrade needs version tracking for each draft.
    *   The product message has to admit that "universal" grows over time.

### C2. Major. "One universal pipeline" has no format-neutral contract between reading and interpreting

*   **Where:** section 9 layers 2-3 (lines 297-322), section 5 (lines 123-163), section 12 (line 398).
*   **False compromise:** supporting N layouts in M formats while staying deterministic and testable looks as if it needs either one huge interpreter or N×M special cases. The PRD lists capabilities, but never says how the layers divide the work.
*   **Proposed transform** (Intermediary plus Inversion):
    *   Every reader (xlsx, ods, csv, PDF text, OCR) produces one intermediate form: located text spans. Each span carries its source (sheet or page, row and column, or a bounding box), the raw text with line breaks kept, and the OCR confidence where there is one.
    *   Layout recognizers only decide **where** text is, and which program, week, day or section owns it.
    *   The single grammar decides what every prescription **means**.
    *   Epic 1 already does this in one place: `HeaderTableRecognizer` joins the Sets and Reps cells into canonical text (Epic 1 design, lines 941-950). Make that the rule for the whole architecture.
*   **Secondary liabilities:**
    *   The intermediate form must carry enough geometry for PDF tables that span pages.
    *   The intermediate form needs a version.
    *   Recognizers that need feedback from the grammar (as the sheet scorer already does) need a defined route back to it.

### C3. Major. Text normalization destroys the structure a packed-cell layout depends on (the tester's case)

*   **Where:** section 2 (lines 29-37; the list of layouts doesn't include "one row per day, all exercises in one cell"), section 9 layer 2 (lines 299-306; nothing requires keeping the structure inside a cell), section 6 (line 175, which expects `3 × 8–10` to be read).
*   **False compromise:** normalization makes matching more reliable, but erases the boundaries this layout needs:
    *   Line breaks become spaces, and en and em dashes become `-` (Epic 1 design, line 287).
    *   The exercise-cell grammar then splits on ` - ` as a superset (line 313), so `Squats – 3 × 12` reads as a superset of "Squats" and "3 × 12".
    *   No `N × M` form is among the grammar's forms (lines 317-326). This reviewer took that from the design; Zoom Out confirmed it in `prescription.rs` (Z3).
*   **Proposed transform** (Segmentation):
    *   Split a cell into lines **before** normalizing, then normalize each line.
    *   Add a line-grammar entry point, `name SEP prescription`, that matches the prescription from the right-hand end. Whatever is left is the name, so the separator (`–`, `-`, `:`, `,`) never has to be guessed up front.
    *   Add `N × M` and `NxM` to the prescription grammar.
    *   Add a day-row recognizer. It accepts a sheet with one column of day keys and another of multi-line cells, at least 70% of whose lines parse with the line grammar. Each line becomes a `RecognizedRow` with canonical text, so the review screen, quick buttons and `build_program` work unchanged.
    *   Name this layout in section 2.
*   **Secondary liabilities:**
    *   Matching from the right is ambiguous for names that contain numbers, such as "21s" or "3-way raise".
    *   The new recognizer needs its own fixture and gate.
    *   Its `accepts()` may overlap with `HeaderTableRecognizer` (C4).

### C4. Major. The more recognizers there are, the higher the risk of silently picking the wrong one

*   **Where:** section 9 (line 285), section 12 (line 398) vs section 7 (line 229). Epic 1 rejected Alternatives G and H, and the first structural `accepts()` match wins today.
*   **False compromise:** each recognizer adds coverage, but once several accept the same sheet, the first match or a score decides without anyone seeing it. Line 229 forbids exactly that.
*   **Proposed transform** (Intermediary, with Blessing in Disguise): a dispatcher runs every recognizer that accepts the sheet.
    *   If only one accepts, continue as today.
    *   If several accept and their drafts differ on counted fields, show the disagreement on the review screen ("read as A / read as B") instead of letting a score pick.
*   **Secondary liabilities:**
    *   A draft-comparison function, and a new review element.
    *   Recognizers must stay deterministic.
    *   Parsing costs a little more on the phone.

### C5. Major. The promised review edits conflict with the shipped "no structural edits" decision

*   **Where:** section 7 (lines 218-225, "Assign exercises to the correct workout day", "Correct… incorrectly interpreted information") and requirement 2 (line 352), vs Epic 1 Alternative I (a wrong guess is a parser bug, and the tester waits for the next build).
*   **False compromise:** the shipped design gave up fixing structure on the phone, to keep tests deterministic and the UI simple. The PRD promises that fix without saying how.
*   **Proposed transform** (Inversion): express structural fixes as text in the canonical form, which the Epic 1 design already treats as the single source of truth (line 227).
    *   Show the whole draft as editable program text: day headings, plus one line per exercise. Generate it from what was recognized, or from the raw cell text for a refused file. This is Alternative K, promoted from deferred.
    *   The same grammar re-parses it, so no column-role screen is needed.
    *   The tester could then fix their refused file on the phone.
*   **Secondary liabilities:**
    *   A small syntax to learn.
    *   Long programs are tiresome to edit on a phone.
    *   Imports fixed by hand mustn't count toward recognizer coverage.

### C6. Major. The PRD assumes ambiguity can be detected, but a misread value can still be valid syntax

*   **Where:** section 13 (lines 657-668), section 7 (line 227).
*   **False compromise:** `4 × 68` is a well-formed prescription, and the PRD demands a "flag" with no way to detect the error. The real tension is between less review friction and never importing a wrong value.
*   **Proposed transform** (Beforehand Cushioning): mark an item as unsure using three signals together:
    *   per-token OCR confidence, carried in the C2 intermediate form
    *   plausibility bounds, for example reps above 30 or sets above 10
    *   consistency with the rest of the table, for example when the other rows sit at 5-10
*   **Secondary liabilities:**
    *   False positives tire the reviewer.
    *   The bounds need tuning.
    *   Real high-rep work, such as band or bodyweight finishers, gets flagged.

### C7. Major. Turning free-text progression into an executable rule needs either interpretation or invention

*   **Where:** Appendix A Step 7 (lines 591-615), vs section 6 (line 193), requirement 10 (line 360) and Epic 1 Alternative E (no LLM).
*   **False compromise:** turning "Increase weight when all prescribed reps are achieved" into "top of the range on every set" means either understanding natural language (not deterministic), or the app inventing a rule. The PRD does this silently, while also saying "ask rather than invent".
*   **Proposed transform** (Segmentation):
    *   Always keep the original text as a program note (requirement 12).
    *   Separately, offer a closed set of named rule templates: double progression to the top of the range, linear +X per week, deload in week N.
    *   The grammar matches a template only for narrow phrasings, and the user confirms the match at review. Anything unmatched stays a note only.
*   **Secondary liabilities:**
    *   A limited rule vocabulary.
    *   A template engine to maintain.
    *   Recommendations must still be shown as separate from prescribed weights (line 615).

### C8. Major. The illustrative schema departs from the shipped model

*   **Where:** section 8 (lines 235-279), requirements 12-13 (lines 362-363).
*   **False compromise:** the flat JSON plus the "should eventually accommodate" list suggest a schema rewrite is needed both to "preserve everything" and to keep "one consistent model". The shipped model already settles this (Epic 1 design, lines 343-359):
    *   a structured core: SetGroup, Target, Technique
    *   typed escape hatches: `Block::Raw`, `Block::Unknown`, notes
    *   `src` provenance on every element
*   **Proposed transform** (Extraction): make the shipped model canonical by reference. Anything without a structured home is kept as Raw, Unknown or a note, with its `src`. That meets requirement 12 with no schema change.
*   **Secondary liabilities:** content in the escape hatches is invisible to progression, records and suggestions, and the review screen must make that visible.

**Suggested order to fix:**
1. C3 and C5 unblock the tester's file directly.
2. C1 and C2 give the PRD an honest, testable contract.
3. C4 and C6 keep that contract safe as coverage grows.
4. C7 and C8 are scope cleanup.
