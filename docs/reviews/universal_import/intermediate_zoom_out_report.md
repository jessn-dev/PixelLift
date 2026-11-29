# Stage 8: Intermediate Zoom Out report

*   **Target:** `docs/Universal Import/universal_import_prd.md`, lines 1-695. It hasn't changed since Stage 5.
*   **Reviewer:** `egm-zoom-out`, using `zoom-out-standard.md`.
*   **What it read:** all three earlier reports, Epic 1 Alternatives E-L, and `core/src/{lib.rs, recognize/mod.rs, recognize/header_table.rs, sheet_score.rs, assemble.rs, grammar/exercise.rs}`.

**Verdict: re-scope before revising.**
*   Stages 5-7 raised about 90 findings. Applied to this document, they'd turn a vague vision into a long spec for work that's mostly deferred: OCR, URL import, `.xls`, progression, scheduling.
*   The tester's file needs one new recognizer, one new grammar notation and one change to sheet ranking, all inside the existing architecture.
*   Split the document first, then apply only the findings that belong to each part.

**Counts:** 2 Blocker, 9 Major, 3 Nit.

---

### B1. Blocker. Split the document before revising it

*   **Where:** the whole document. This concerns how to apply Critic D1, D2, D5, S1, S2 and S8, and Comprehension P2-P10.
*   **Problem:** the document mixes three things:
    *   a product direction ("trainers create programs their way")
    *   rules covering 7 formats (section 10)
    *   an appendix that specifies scheduling, progression and records

    Stage 7 asks for Alternatives, Risks, a format × layout × notation phase table and success bars, all on this whole scope. That means writing risk analyses for URL fetching, OCR and `.xls` parsing that nobody has asked for.
*   **Why it matters:** the length goes into deferred scope, and the one change that matters, the tester's file, stays buried. That breaks the "you aren't gonna need it" rule, and the standard's focus on the root problem.
*   **Direction:** split into two documents.
    1. **"Universal Import: direction and phases"**: short and non-binding. It holds:
        *   the principle (lines 15-25)
        *   "the canonical model is the existing `model.rs` Program" (Z1, C8, D4)
        *   "interpretation is deterministic recognizers plus the grammar, with no LLM", citing Epic 1 Alternative E (D3)
        *   a list of phases and non-goals
        *   the Epic 1 decisions it keeps (Alternatives E, H, I, K, L), as references, without re-arguing them
    2. **The phase 1 design:** where the feature-spec standard applies, with Problem, a CUJ, Design, Alternatives, Risks and Acceptance.
        *   The lightest form is a numbered round amendment to the Epic 1 design, like A1, which is how `HeaderTableRecognizer` was added.
        *   Later phases get their own designs when they start.
        *   Cut appendix Steps 6-8 and the scheduling parts of Steps 3-5. Section 13 (the OCR example) moves to the OCR phase.

### B2. Blocker. The minimal phase 1 isn't defined

*   **Where:** missing from the document; related to Z2, Z3 and C3.
*   **Phase 1: a day-row, packed-cell `.xlsx` recognizer**, described at the architecture level:
    1. **A new `Recognizer`, registered after `HeaderTableRecognizer`** (`recognize/mod.rs`, line 104). It accepts a header row with:
        *   a day column ("Day" already maps to `DayKey`)
        *   an exercise-list column, such as "Exercises"
        *   no Sets or Reps columns

        It also requires most lines in the packed column to split into a name plus a prescription that parses.
    2. **Split each cell into lines using `raw`, not the normalized `text`** (`text` has already turned newlines into spaces).
        *   For each line, find the prescription by matching from the right-hand end with the existing grammar. Whatever's left is the name.
        *   Emit one `RecognizedRow` per line, with `exercise_text` and `prescription_text` filled separately.
        *   `DraftRow` and `RowText` already keep those two fields apart (`assemble.rs`, lines 45-71). So the assembler, the review screen, the quick buttons and `build_program` work unchanged, and the exercise grammar's ` - ` superset split never sees "Squats – 3 × 12" whole.
        *   No new "line grammar" entry point is needed in `grammar/`.
    3. **Add `N × M` and `N x M` (sets times reps) to the prescription grammar**, and make sure the canonical-text writer round-trips them.
    4. **Drop no column:**
        *   Focus becomes the day title.
        *   Estimated Duration becomes a day note, or a program note.
        *   A line that doesn't parse becomes an Unsure or Unreadable row, and is never dropped.
    5. **Change sheet ranking** (see M8).
    6. **Acceptance:**
        *   The tester's file, or an anonymized copy with the same structure, imports with no lines dropped and every field correct.
        *   Every existing fixture and `insta` snapshot is unchanged, and the `personal_xlsx.rs` tests stay green.
        *   A test confirms that the two recognizers never both accept the same fixture.
    7. **Phase 1 non-goals:**
        *   new formats
        *   a fallback for unknown layouts
        *   OCR and URL import
        *   progression, scheduling and prescribed weight
        *   keeping the original file
        *   role or structural edits on the review screen
*   **Why it matters:** it's the smallest change that fixes the trigger without a regression, and it sets the pattern for later phases: one recognizer, one fixture, one gate.
*   **Direction:** write this, and only this, as the phase 1 design.

---

### M1. Major. The located-text intermediate form (C2) is premature

*   **Where:** C2, on section 9's layers 2-3.
*   **Problem:**
    *   For spreadsheets, `grid::Sheet` already is the format-neutral form: the cells, `raw` with line breaks kept, and each cell's position.
    *   Spans with bounding boxes and OCR confidence only matter for PDFs and scans, which phase 1 doesn't need.
*   **Why it matters:** designing and versioning a new form now is speculative, and it would touch every reader and recognizer during the M5 freeze.
*   **Direction:**
    *   Defer it to the L2 (text PDF) design, which decides whether the PDF reader produces a `Sheet` or needs a richer form.
    *   The `Recognizer` trait taking `&Sheet` doesn't block later expansion.

### M2. Major. The dispatcher with a disagreement screen (C4) reverses Alternative H, for a problem that doesn't exist yet

*   **Where:** C4, on section 9.
*   **Problem:**
    *   Two recognizers whose accept rules can't both match (one needs Sets and Reps columns, the other forbids them) can never disagree.
    *   The proposal adds a function to compare drafts, a new review element, and a "run them all" rule that Epic 1 rejected.
*   **Direction:**
    *   For now, keep the rule that the first recognizer to accept wins, and add a test that no fixture is accepted by more than one recognizer.
    *   Revisit only if a real fixture is accepted by two. Record this in the phase 1 Alternatives.

### M3. Major. Confidence and plausibility signals (C6, D11, Y9, P4) belong with OCR, not now

*   **Where:** section 13 (lines 642-676), section 6 (line 193), C6 and D11.
*   **Problem:**
    *   Two of the three signals depend on OCR, or on a statistic across the whole table.
    *   The "4 × 68" case only happens with OCR, which is a non-goal.
    *   Phase 1 already has the existing Ok, Unsure and Unreadable statuses.
*   **Direction:**
    *   Move section 13 and the signal design to the scan/OCR phase.
    *   In the direction document, keep one rule: "values the grammar can't parse are marked, never filled in".
    *   A single plausibility bound (for example reps above 50) can come later, if a fixture shows the need.

### M4. Major. Progression templates, exercise identity, scheduling, prescribed weight and records drift outside import

*   **Where:**
    *   Appendix Steps 3-8 (lines 488-490, 531-541, 550-553, 563-638)
    *   requirement 14 (line 364)
    *   section 2 "Weight" (line 51)

    These correspond to C7, D8, D9, D10, D15, P5, P6, P7, S10 and Z9.
*   **Problem:** each of these is its own epic, and Stage 7's fixes (rule templates, schedule modeling, alias dependencies) would design them inside an import PRD:
    *   progression rules: no progression system exists
    *   exercise-name aliases: Alternative N, deferred
    *   calendar scheduling: contradicts the shipped rotation
    *   prescribed loads: an Epic 1 non-goal
*   **Direction:**
    *   Cut Steps 6-8 to one line: "the imported program logs through the existing session flow".
    *   Keep progression and deload text as a `Note`.
    *   Remove the weekday assignment.
    *   Change requirement 14 to "existing logging and history".
    *   Don't adopt C7 or D15 here.

### M5. Major. URL fetching and keeping the original file should be non-goals, not designed

*   **Where:**
    *   URL import: section 3 (line 87), line 295, section 11 (line 382)
    *   the original file: line 281, requirement 11 (line 361), lines 559 and 638

    These correspond to D14, D13, Z8 and P14.
*   **Problem:**
    *   Stage 7 asks for a fetch design (redirects, terms of service, paywalls), and for a policy on keeping originals (a size cap, backup, upload).
    *   No user asked for either, and both reverse decisions already made: no network in the parse path, and delete the file on Save.
*   **Direction:**
    *   List URL import as a non-goal, with the reason.
    *   Replace requirement 11 with "the source cell text (`src.raw` on every element) plus `source_sha256` is the reference".
    *   Write no storage design.

### M6. Major. Scope the Alternatives and Risks sections to the phase 1 decision

*   **Where:** D1, D2, S1 and S2, the Blockers Stage 7 raised.
*   **Problem:** these sections are needed, but in the phase 1 design. Written for "universal import", they'd weigh an LLM, OCR on the device or a server, and URL hardening, all of which are deferred.
*   **Direction:**
    *   **Phase 1 Alternatives:**
        *   **(a)** a new recognizer (chosen)
        *   **(b)** widen `HeaderTableRecognizer` to accept a packed column. Rejected: it couples the two layouts and risks a regression.
        *   **(c)** a paste-text fallback only. Rejected for now: the tester would have to rewrite the file.
        *   **(d)** role edits (Alternative I). Kept rejected.
    *   **Phase 1 Risks:**
        *   exercise names containing numbers ("21s", "3-way raise") when splitting from the right
        *   the two recognizers overlapping
        *   picking the wrong sheet (M8)
        *   the M5 freeze

        The existing caps (25 MB, zip-bomb checks) already apply. Risks for each new format go in that format's phase design.

### M7. Major. The editable program-text fallback (C5, Alternative K) is needed, but in phase 2

*   **Where:** C5, Z4 and D7, on section 7 (lines 218-225) and requirement 9.
*   **Problem:**
    *   More recognizers will always miss some layout. Showing the draft as canonical program text (generated from the raw cell text when a file is refused) is the one generic answer.
    *   It also allows structural fixes without a role-editing screen, so Alternative I stays rejected.
    *   But it doesn't fix the tester's file without the tester retyping it, so it isn't the phase 1 fix.
*   **Direction:**
    *   Make it phase 2, ahead of any new formats.
    *   Until then, the direction document says plainly: "structural edits stay out; unknown layouts are refused with the improved message (shipped in `4ed3bb8`) plus the diagnostics export".
    *   Drop "Assign exercises to the correct workout day" from section 7 for phase 1.

### M8. Major. Sheet ranking is tied to the header-table recognizer

*   **Source:** a new finding, from the code.
*   **Where:** `core/src/sheet_score.rs`, lines 7 and 47-49. It isn't named in the document, Z3 or C3.
*   **Problem:**
    *   `score_sheet` gives +1000 only when `header_table::find_header` matches. Otherwise it counts first-column day headings, and cells that contain "set" and parse as a prescription.
    *   A packed cell like "Squats - 3 x 12 Lunges - 3 x 10" won't parse whole. So in a workbook with several sheets, the day-row sheet may not rank first, and the tester's file could still fail, or pick the wrong sheet.
*   **Direction:**
    *   In phase 1, rank any sheet that a recognizer in `registry()` accepts above the others, instead of calling `find_header` directly.
    *   State this at the interface level in the phase 1 design: "sheet choice uses the registry".

### M9. Major. There's no regression gate for the shipped header-table import

*   **Where:** section 14 (lines 680-695) and D6.
*   **Problem:** the success criteria cover only the new capability, with no requirement not to break existing imports. Both new grammar notations and changes to sheet ranking touch the existing path.
*   **Direction:** phase 1 acceptance must include all three:
    *   the existing fixture snapshots are unchanged
    *   `personal_xlsx.rs` passes
    *   a test that the recognizers' accept rules never overlap

    Reuse the `insta` approach, and skip the per-format accuracy matrix until those formats arrive.

---

### N1. Nit. Don't polish text you're about to cut

*   **Where:** S3-S17 and Y11-Y29 (headings, wording, "Example:" labels, the slogan, inconsistent UI labels).
*   **Direction:** apply the style and structure fixes only to what survives B1. The naming fix applies to both documents: one product name throughout (Z11, P1, S4, Y1).

### N2. Nit. The tester's file is private

*   **Where:** the phase 1 acceptance fixture.
*   **Direction:** commit an anonymized or synthetic copy with the same structure: the "Day | Focus | Exercises | Estimated Duration" header, en dashes, the × sign, and line breaks inside cells. This follows Epic 1's privacy rule for fixtures.

### N3. Nit. Sequencing against the M5 freeze

*   **Where:** missing from the document (Z12).
*   **Direction:** every phase 1 change lands in `core/`, which is frozen on `main` until about 2026-12-08 (today is 2026-11-28). State in the phase 1 design: "start after the M5 gate, or on a branch that doesn't merge before it".

---

## Phase plan from altitude

| Phase | Content | Gate |
| :--- | :--- | :--- |
| 1 | Day-row, packed-cell recognizer; `N × M` notation; line split using `raw`; sheet ranking through the registry; Focus and Duration kept | The tester's fixture at 100% with no drops; all existing snapshots unchanged; accept rules never overlap |
| 2 | Fallback for unknown layouts: editable canonical program text, seeded from raw cells, plus partial import of `Raw` rows (Alternative K promoted; Alternative I stays rejected) | A refused fixture can be imported through the text with no data lost |
| 3 | L1, as already planned: LiftVault `.xlsx` recognizers, one fixture at a time; a CSV grid adapter; `.xls` through file-type detection (`calamine` already reads it) | One fixture and gate per layout; one file held back as an unseen test |
| 4 | L2, text-layer PDF. Decide the intermediate form here (C2). PDF hardening risks belong here | Gated on fixtures, as in Epic 1 |
| Later, with their own epics | OCR and scans (with confidence and plausibility signals, C6); a dispatcher across recognizers, only if overlap is ever seen (C4); progression rules (C7); exercise identity (Alternative N); calendar scheduling | Not part of import |
| Non-goals | URL import; keeping original files; an LLM for interpretation | None |

**By standard section:**

| Standard section | Verdict |
| :--- | :--- |
| 0. Context | Passes |
| 1. Root problem | Fails until the phase 1 definition (B2) is written |
| 2. YAGNI | The Stage 6-7 additions make it worse unless they're triaged per M1-M7 |
| 3. Altitude | The phase 1 design should stay at the level of the recognizer, the grammar notation and sheet ranking |
| 4. Reuse | `Recognizer`, `Sheet.raw`, the separate `DraftRow` fields, `Block::Raw`, the Unsure and Unreadable statuses, the review screen, and `calamine` for `.xls` cover the need, with no new components |
