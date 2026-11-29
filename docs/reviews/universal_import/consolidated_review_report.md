# Universal Program Import PRD: consolidated review report

*   **Target:** `docs/Universal Import/universal_import_prd.md` (695 lines), saved on 2026-11-28 from two parts the author pasted.
*   **Mode:** consolidated, run without stopping. The document wasn't edited between stages.
*   **Background given to reviewers** (all stages except 6): the Epic 1 design (`docs/designs/epic1_import_and_offline_logging.md`) and the importer RFC (`docs/designs/workout_program_importer.md`).

| Stage | Reviewers | Report |
| :--- | :--- | :--- |
| 5. Initial Zoom Out | Zoom Out, Inventive Catalyst | [zoom_out_report.md](zoom_out_report.md) (Z1-Z12, C1-C8) |
| 6. Comprehension | Comprehension | [comprehension_report.md](comprehension_report.md) (P1-P14) |
| 7. Critic | Design, Structural, Style | [critic_report.md](critic_report.md) (D1-D20, S1-S17, Y1-Y29) |
| 8. Intermediate Zoom Out | Zoom Out | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) (B1-B2, M1-M9, N1-N3) |
| 9. Implementation Readiness | Not run | The document has no implementation-plan section |

*   **Decisions for you:** [review_answers.md](review_answers.md).

## Overall verdict

**The direction is right: a fixed spreadsheet template won't do. The document isn't ready, and should be split before revising.**

1.  **Most of the pipeline already exists.** The pipeline it proposes is already in the app:
    *   reader, grid and sheet scoring
    *   a pluggable `Recognizer` system
    *   a grammar that already reads "3 × 8–10"-style notation, RPE and AMRAP
    *   a canonical program model with typed escape hatches for unknown text
    *   the review screen

    The PRD redefines all of this under new names, and its JSON schema would become a second model next to `model.rs`.
2.  **The tester's file needs a small fix, not a new architecture.** The fix is one new recognizer for "one row per day, exercises packed in one cell", one grammar notation (`3 × 12`), and one change to sheet ranking. The reason today's importer fails: line breaks become spaces, and "–" becomes "-", which the grammar reads as a superset (Stage 5 Z3 and C3, Stage 8 B2 and M8).
3.  **The scope has no bound.** Every requirement is a "must" across 7 formats, with OCR, URLs, `.xls`, scheduling, progression and records mixed in. The PRD has no first phase, no Alternatives section, no Risks section, and no measurable success bar.
4.  **It silently reopens Epic 1 decisions:**
    *   parsing with an LLM (Alternative E)
    *   structural review edits (Alternative I)
    *   keeping the original file
    *   calendar scheduling
    *   prescribed loads

**Recommended phases** (Stage 8):

| Phase | Content |
| :--- | :--- |
| **1** | A recognizer for the tester's day-row, packed-cell layout, plus `N × M` notation and sheet ranking through the registry, with no regression to the existing import |
| **2** | A fallback for unknown layouts: show the draft as editable program text |
| **3** | More `.xlsx` layouts (L1), CSV, and `.xls` (`calamine` already reads it) |
| **4** | Text-layer PDF (L2) |
| **Later** | OCR and scans, progression rules, exercise identity, calendar scheduling |
| **Non-goals** | URL import, keeping original files, an LLM for interpretation |

All of it touches `core/`, so it starts after the M5 gate.

## Counts

| Stage | Blocker | Major | Nit |
| :--- | :--- | :--- | :--- |
| 5. Zoom Out | 2 | 6 | 4 |
| 5. Inventive Catalyst | 0 (advisory mode) | 8 | 0 |
| 6. Comprehension | 0 | 10 | 4 |
| 7. Design | 4 | 12 | 4 |
| 7. Structural | 2 | 9 | 6 |
| 7. Style | 0 | 10 | 19 |
| 8. Intermediate Zoom Out | 2 | 9 | 3 |
| **Raw total** | **10** | **64** | **40** |

After merging duplicates there are **24 action items**: 6 Blocker, 12 Major and 6 Nit.

---

## 🔴 Blockers

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A1 | **Split** into a short, non-binding "direction and phases" document and a phase 1 design. The phase 1 design can be a numbered round amendment to the Epic 1 design, the way `HeaderTableRecognizer` was added. | B1 (Stage 8), Z2, D5, S8, P8, Y5, N1 (Stage 8) | Q1 |
| A2 | **Define phase 1:** a day-row, packed-cell `.xlsx` recognizer, registered after `HeaderTableRecognizer`. It splits each cell on `raw`, matches each line's prescription from the right, and emits one row per line. It adds `N × M` to the grammar, keeps Focus as the day title and Duration as a note, marks lines it can't parse instead of dropping them, and ranks sheets through the registry. | B2 (Stage 8), Z3, C3, M8 (Stage 8) | Q2 |
| A3 | **The canonical model is the existing `model.rs` Program.** List only the additions it needs. No second schema. | Z1, C8, D4 (model), S10, P2 | Q4 |
| A4 | **The interpretation approach is deterministic recognizers plus the grammar, with no LLM** (Epic 1 Alternative E kept). The intermediate located-text form is deferred to the PDF phase. | D3, P3, Y7, C2, M1 (Stage 8) | Q3 |
| A5 | **Alternatives for the phase 1 decision only:** a new recognizer (chosen); widening the header-table recognizer (rejected); paste text only (deferred to phase 2); role edits (stays rejected). | D1, S1, M6 (Stage 8) | |
| A6 | **Risks for phase 1 only:** exercise names containing numbers ("21s") when splitting from the right; the two recognizers overlapping; picking the wrong sheet; the M5 freeze. The existing 25 MB and zip-bomb caps already apply. | D2, S2, M6 (Stage 8) | |

## 🟡 Major

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A7 | **Fallback for unknown layouts = phase 2:** editable canonical program text, seeded from the raw cells, plus partial import as `Raw` rows. Structural role edits stay out (Alternative I). Until then: the improved refusal message (PR #18) and the diagnostics export. | Z4, C1, C5, D7, Z7, M7 (Stage 8), P9, Y6 | Q5 |
| A8 | **Out of import:** calendar scheduling, progression rules and suggestions, records, prescribed loads, and exercise identity. Progression and deload text is kept as a `Note`. Requirement 14 becomes "existing logging and history". | Z6, Z9, D8, D9, D10, D15, C7, P5, P6, P7, M4 (Stage 8), Y2, Y8 | Q7 |
| A9 | **A format phase table:** `.xlsx` layouts first; CSV and `.xls` in phase 3; text PDF in phase 4; OCR and images later; URL import a non-goal. | Z5, D5, D14, M5 (Stage 8), P8, P10, Y5, S8 | Q6 |
| A10 | **The original file isn't kept.** `src.raw` on every element plus `source_sha256` is the reference, as Epic 1 decided. | Z8, D13, P14, M5 (Stage 8) | Q8 |
| A11 | **Confidence and plausibility signals move to the OCR phase.** The rule for now: "values the grammar can't parse are marked, never filled in". | C6, D11, P4, Y9, M3 (Stage 8) | |
| A12 | **Measurable acceptance, plus a regression gate:** the tester's fixture imports at 100% with no lines dropped; existing `insta` snapshots and `personal_xlsx.rs` are unchanged; a test that the recognizers' accept rules never overlap. | D6, Y4, Y10, M9 (Stage 8), S6 | |
| A13 | **Keep "first recognizer to accept wins"**, with a test that no fixture is accepted twice. No dispatcher or disagreement screen until a real overlap appears. | C4, M2 (Stage 8) | |
| A14 | **"Required" means "required to save, possibly supplied during review".** Sets and reps are "a target of some kind", since timed, distance, failure and open counts are already modeled. | D16, S11, Y3 | |
| A15 | **A problem statement built on the current state:** what imports today (the header table), which file failed (the tester's), and who the users are (the author plus TestFlight testers). | S7, D18, P2, Z3 | |
| A16 | **Parser capability claims tagged** verified, to verify, or infeasible: merged cells, fonts and colors, PDF word positions, tables across pages. | D12 | |
| A17 | **Ambiguous examples fixed:** no weight invented in Step 6, and no silent reading of a progression rule in Step 7. Moot once A8 cuts those steps. | D10, M6 (Design), P6, Y8 | |
| A18 | **Units:** prescribed weight, when it's ever added, carries a unit. Not in phase 1. | Z9, P13, Y23 | Q9 |

## 🟢 Nit

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A19 | One product name (PixelLift) in both new documents. | Z11, P1, S4, Y1, D17 | |
| A20 | Structure, for whatever survives the split: one H1, an appendix numbered A.1-A.3, front matter, Open Questions, the wording fixes. | S3, S5, S12-S17, Y11-Y29, P11, P12 | |
| A21 | Sequencing: start after the M5 gate, or on a branch that doesn't merge before it. | Z12, N3 (Stage 8) | Q10 |
| A22 | The tester's file is private, so commit an anonymized or synthetic fixture with the same structure. | N2 (Stage 8) | |
| A23 | Share Sheet means "Open in, copy to the inbox, parse in the app". Re-import uses the existing version-switch flow. | D19, D20 | |
| A24 | Don't polish text that the split removes. | N1 (Stage 8) | |

---

## Traceability matrix (raw finding to action item)

| Raw findings | Action |
| :--- | :--- |
| Z1, C8, S10 | A3 |
| Z2, D5, S8, P8, Y5 | A1, A9 |
| Z3, C3 | A2, A15 |
| Z4, C1, C5, D7, Z7, P9, Y6 | A7 |
| Z5, D14, P10 | A9 |
| Z6, Z9, D8, D9, D15, C7, P5, P7, Y2 | A8 |
| Z8, D13, P14 | A10 |
| Z10, Y4 | A12 |
| Z11, P1, S4, Y1, D17 | A19 |
| Z12 | A21 |
| C2 | A4 |
| C4 | A13 |
| C6, D11, P4, Y9 | A11 |
| P2 | A3, A15 |
| P3, Y7, D3 | A4 |
| P6, D10, Y8 | A17, A8 |
| P11, P12 | A20 |
| P13, Y23 | A18 |
| D1, S1 | A5 |
| D2, S2 | A6 |
| D4 | A3 |
| D6, Y10, S6 | A12 |
| D12 | A16 |
| D16, S11, Y3 | A14 |
| D18, S7 | A15 |
| D19, D20 | A23 |
| S3, S5, S12, S13, S14, S15, S16, S17 | A20 |
| S9 | A2 (data flow through the existing modules), A3 |
| Y11-Y22, Y24-Y29 | A20 |
| Stage 8 B1 | A1 |
| Stage 8 B2 | A2 |
| Stage 8 M1 | A4 |
| Stage 8 M2 | A13 |
| Stage 8 M3 | A11 |
| Stage 8 M4 | A8 |
| Stage 8 M5 | A9, A10 |
| Stage 8 M6 | A5, A6 |
| Stage 8 M7 | A7 |
| Stage 8 M8 | A2 |
| Stage 8 M9 | A12 |
| Stage 8 N1 | A24 |
| Stage 8 N2 | A22 |
| Stage 8 N3 | A21 |
