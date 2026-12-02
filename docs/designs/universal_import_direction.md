# Universal Program Import: Direction and Phases

*   **Author:** Jesse Ngolab
*   **Status:** Accepted direction (2026-11-28). Non-binding: each phase gets its own design before work starts.
*   **Source:** [Universal Import PRD](../Universal%20Import/universal_import_prd.md), kept as source material.
*   **Review:** [consolidated report](../reviews/universal_import/consolidated_review_report.md) and [answers](../reviews/universal_import/review_answers.md) (Q1-Q10, plus the added principle).
*   **Builds on:** [Epic 1 design](./epic1_import_and_offline_logging.md) (the import pipeline, the `Recognizer` trait, the grammar, the review screen) and the [importer RFC](./workout_program_importer.md).

## Principle

> **Universal import is format-independent, not template-dependent.** PixelLift doesn't require trainers or users to follow one predefined spreadsheet layout.

The import system:

1.  Recognizes supported layouts automatically.
2.  Extracts the workout structure into PixelLift's existing program model.
3.  Preserves the original text and every meaningful piece of information.
4.  Validates the extracted data before import.
5.  Shows a preview of what will be imported.
6.  Clearly identifies anything it can't interpret.
7.  Eventually provides an editable fallback for unsupported layouts.

A trainer might send an Excel spreadsheet, a PDF or a photo of a handwritten workout. The app adds support for these sources progressively, without asking users to restructure their documents first.

**Supporting any format doesn't mean one enormous parser that understands everything.** It means a modular architecture, where new formats and layout recognizers are added without changing the workout data model unnecessarily.

## How it's built (decisions)

| # | Decision | From |
| :--- | :--- | :--- |
| 1 | **Deterministic interpretation: one recognizer per layout family, using the existing grammar. No AI.** The same file always gives the same result, and nothing is silently dropped. | Q3; Epic 1 Alternative E |
| 2 | **The canonical model is the existing program model** (`core/src/model.rs`: Program, WeekTemplate, Day, Block, Slot, SetGroup, with `Block::Raw` and notes as escape hatches, and the source text on every element). Fields are added only when a phase needs them. No second schema. | Q4 |
| 3 | **The pipeline already exists, and grows by extension:** a reader for each file type → the cell grid → sheet ranking → a `Recognizer` for each layout family → the grammar → assembly into a draft → the review screen → the program. New formats add a reader; new layouts add a recognizer. | Stage 5 Z1 |
| 4 | **Nothing is silently discarded.** A line the grammar can't read is marked for review, never filled in or dropped. | Principle 3, Q5 |
| 5 | **The original file isn't kept.** Every imported element keeps its original cell text, plus the file's SHA-256 fingerprint. | Q8 |
| 6 | **Import captures the prescribed program, and doesn't decide how to train.** Scheduling, progression logic and records stay in their own features. Progression and deload text is kept as a note. The rotation stays "next day in order". | Q7 |
| 7 | **Prescribed weights** are kept as note text until weight prescriptions get their own design (units, equipment). | Q9 |
| 8 | **Review edits stay text-based.** No column-role editor (Epic 1 Alternative I). The editable-text fallback (phase 2) covers structural fixes. | Q5 |
| 9 | **Recognizers don't overlap.** The first recognizer to accept a sheet wins, and a test checks that no fixture is accepted by two. A dispatcher that compares recognizers comes only if a real overlap appears. | Stage 8 M2 |
| 10 | **Every phase is gated on fixtures:** no rows silently dropped, all existing fixtures unchanged, and one file held back as an unseen test where possible. | Stage 8 M9 |

## Phases

| Phase | Scope | Gate | Status |
| :--- | :--- | :--- | :--- |
| **1** | One row per day with exercises packed in a cell (the TestFlight tester's file); `N × M` notation; sheet ranking through the recognizer list | [Phase 1 design](./import_phase1_packed_day_rows.md) | Designed 2026-11-28; built on a branch, merged after the M5 gate |
| **2** | Fallback for unknown layouts: the draft as editable program text (day headings, one line per exercise), seeded from the file's cells; a partial import keeps unreadable parts as raw rows | A refused fixture imports through the text with nothing lost | **Built 2026-11-29** (`core/src/recognize/fallback.rs`): two LiftVault files that were refused now import with nothing lost (the gate test in `core/tests/personal_xlsx.rs`); a sheet with no readable exercise is still refused. The grammar also reads set ranges (`2-4sets 3-5 reps`) |
| **3** | More spreadsheet layouts (`.xlsx`, `.ods`), one recognizer and fixture at a time; legacy `.xls` (`calamine` already reads it; needs file-type detection); CSV through a small grid adapter | One fixture and gate per layout | **Partly built 2026-11-29:** CSV (`,` `;` tab, quotes) and `.xls` detection; the grammar reads `@ RPE` (one value, or a list with `(1 set each)` / `then RPE 8 x 2 sets`), `x N sets` after the target, and a trailing note in brackets; the fallback reads `Week N` headings. The Strongman fixture now imports. **Built 2026-12-02 (JBN-decisions):** as many reps as possible (`3 x AMRAP`, `3 sets to failure`, `3 x max reps`) reads as a to-failure target; `max reps in 60 sec` and `reps in 60 secs` read as to failure with the window as the label; `3 x 5+` reads as 2 × 5 then 1 × to failure labeled "at least 5"; distances (`4 x 20 m`, `3 x 40 yd`, `120 ft`, `5 km`, `1 mile`) read as distance targets, logged as weight × reps; a distance or to-failure line needs no set count. A time-capped `AMRAP 20 min` stays a note. A text-only sheet (the tester's "Guidelines") becomes program notes |
| **4** | PDFs with a text layer. Decide here whether the PDF reader produces the same cell grid, or needs a richer located-text form | Gated on fixtures | **Built 2026-11-29** (see below) |
| **5** | Scanned PDFs and photos, through on-device text recognition (Apple Vision, offline). Confidence and plausibility signals live here (for example "4 × 68" flagged) | Gated on fixtures | **Built 2026-11-29** (see below); plausibility flags not yet |
| **6** | Website URLs. Needs its own design: a network, fetch limits, content extraction, login walls and the legal position | Its own design | **Built 2026-11-29** (see below): paste/share text and URL fetch |

**Since phase 2 (2026-11-29):** unknown layouts are read line by line, and the review screen says so. Only a sheet with no readable exercise is refused, with the message that explains the layouts PixelLift reads best.

## Phases 4-6 as built (2026-11-29)

**JBN-decision:** the iPhone extracts the text, the core reads it. One core entry, `parse_text` (`core/src/lib.rs`), turns text into a one-sheet grid (`core/src/reader/text.rs`: one row per line, columns split on tabs, ` | ` or gaps of two or more spaces) and runs the same recognizers and line-by-line fallback as a spreadsheet. The draft's `file_kind` says where the text came from: `pdf`, `photo`, `text` or `web`. The original file is kept only as its SHA-256, as before.

| Source | How the text is extracted (`Features/Import/TextExtractor.swift`) |
| :--- | :--- |
| Text PDF | PDFKit's text layer, page by page. A PDF with under 20 visible characters counts as a scan. |
| Scanned PDF, photo | Vision text recognition on the device (accurate, no language correction, offline), at most 20 pages. Pieces are put back into lines by their vertical position, left to right, with a wide gap between them so the core reads columns. |
| Pasted text | As typed, through **Import text or link** › Text. |
| Web link | Fetched once: GET only, `http`/`https` only, an ephemeral session with no cookies, a 15-second timeout, at most 2 MB, HTML or plain text only. No JavaScript runs. Scripts, styles and comments are dropped, block ends become line breaks, table cells become columns, entities are decoded. Pages behind a login or built by scripts give little or nothing, and the message says to paste the text instead. The fetch is one request the lifter starts, like opening the page in a browser; nothing is crawled or stored beyond the draft. |

**Since 2026-11-30:** the `PixelLiftShare` share extension saves a Safari link or selected text to the App Group inbox, and the app imports it when it becomes active. Photo text gets misread digits fixed and odd numbers flagged (`core/src/reader/ocr.rs`).

**Not yet:** plausibility flags beyond sets, reps and seconds for recognized numbers (phase 5's "4 × 68"), and multi-column PDF reading order beyond what PDFKit gives.

## Not part of import

*   An AI or LLM interpreter (decision 1).
*   Keeping the original file (decision 5).
*   Calendar scheduling, progression rules, records, and exercise-name aliases. Each belongs to its own feature or epic.

## Sequencing

All phases change `core/`, which is frozen on `main` until the M5 gate passes (about 2026-12-08). Per Q10, designs are written now, and phase 1 may be built on a separate branch that isn't merged into `main` until the gate is complete.
