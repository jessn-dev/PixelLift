# Review answers: Universal Program Import PRD

*   **Target:** `docs/Universal Import/universal_import_prd.md`.
*   **Full detail:** [consolidated_review_report.md](consolidated_review_report.md). Action items are A1-A24.

## How to answer

Write a letter, **Accept** (take the recommended option), **Discuss**, or your own words after each **Answer:** line. You can also reply in chat. The fastest form is: "Q6: …. Accept all others."

**Q6 is the only one without a recommendation.**

---

### Q1. One document or two? (A1)

The PRD mixes a long-term direction ("import any format") with what should ship first.

| Option | What happens |
| :--- | :--- |
| **A. Two documents: a short "direction and phases" note, plus a phase 1 design** (written like the Epic 1 amendments) | Phase 1 can be built and checked. Later phases get their own design when they start. |
| B. Revise this PRD in place | About 90 fixes applied to a document whose scope is mostly deferred |

**Recommended:** A.

**Answer:** A. A short direction-and-phases document, separate from the phase 1 design (JBN-decision, 2026-11-28).

### Q2. What does phase 1 fix? (A2)

**Example:** the tester's file has one row per day: "Day 1 | Full Body Strength | Squats – 3 × 12, Push-ups – 3 × 10, … | 30–45 min".
*   Under **A**, PixelLift reads it as Day 1, "Full Body Strength", with five exercise rows: Squats 3 × 12, Push-ups 3 × 10, and so on. "30–45 min" is kept as a note.
*   Today it's refused.

| Option | Scope | Cost |
| :--- | :--- | :--- |
| **A. One new recognizer for "one row per day, exercises packed in a cell", plus the `3 × 12` notation and sheet ranking; no change to how today's table imports** | The tester's file, and others shaped like it | Small. All in `core/`, after the M5 gate |
| B. A general "scan any sheet" recognizer in one go | Many layouts at once | Large, hard to test; the RFC judged a single guesser infeasible |

**Recommended:** A.

**Answer:** A. One recognizer for one row per day with exercises packed in a cell, the `3 × 12` notation, and sheet ranking.

### Q3. How does the app interpret a file? (A4)

| Option | How | Trade-off |
| :--- | :--- | :--- |
| **A. Deterministic rules: one recognizer per layout family, plus the existing grammar (no AI)** | The same file always gives the same result; works offline; testable with fixtures | Each new layout family needs a recognizer |
| B. An on-device AI model | Handles odd layouts | iPhone 15 Pro or later only; results can vary; hard to prove nothing was dropped |
| C. A hosted AI service | Most flexible | Needs a network and a server; costs money; your files leave the phone |

Epic 1 chose A ("no LLM of any kind"). B and C would reverse that.

**Recommended:** A.

**Answer:** A. Deterministic rules, one recognizer per layout family, using the existing grammar. No AI. The same file gives the same result, and nothing is silently dropped.

### Q4. The data model (A3)

| Option | What happens |
| :--- | :--- |
| **A. Keep the existing program model; add fields only when a phase needs them** | No migration; history, backup and the diary keep working |
| B. A new schema, as in the PRD's JSON | A second model and a data migration |

**Recommended:** A.

**Answer:** A. Keep the existing program model; add fields only when needed.

### Q5. What about layouts no recognizer understands? (A7)

**Example:** a trainer's file in a layout PixelLift has never seen.

| Option | What happens |
| :--- | :--- |
| **A. Phase 2: the app shows the program as editable text (day headings, one line per exercise), filled in from the file's cells; you fix it and import** | Any file can be imported, with some typing; no complex editor |
| B. A structure editor: assign columns and days by hand | Powerful, but a big screen to build (Epic 1 rejected it) |
| C. Keep refusing (with the clearer message from PR #18) | Nothing to build |

**Recommended:** A, as phase 2. Until then, C.

**Answer:** A as the phase 2 direction; C until then. The app must never silently discard information, or force users to rebuild a program by hand.

### Q6. Which sources do you actually have programs from? (A9)

This decides the order of phases 3 and onward. Pick any number:
*   **A.** Excel (`.xlsx`) from trainers or websites.
*   **B.** CSV exports from other apps.
*   **C.** Old Excel (`.xls`).
*   **D.** PDFs with selectable text.
*   **E.** Scanned PDFs or photos.
*   **F.** Website pages.

Recommended defaults if you don't care: A and B, then C, then D. E later. F is a non-goal (it needs a network and raises legal questions).

**Answer:** A (`.xlsx`, `.ods`, `.xls`), C, D, E and F (the JBN-decision, 2026-11-28). CSV (B) is to be considered too (the author's follow-up). Websites (F) are wanted, so URL import becomes a later phase with its own design, not a non-goal.

### Q7. Scheduling, progression and records in the import design? (A8)

The PRD's example assigns workouts to weekdays, turns "increase weight when you hit all reps" into a rule, and tracks records.

| Option | What happens |
| :--- | :--- |
| **A. Keep them out of import. The import keeps progression text as a note; your Effort-Aware and Personal Records designs cover suggestions and records; the rotation stays "next day in order"** | Import stays focused |
| B. Design them inside import | Overlaps the two designs you already approved |

**Recommended:** A.

**Answer:** A. Scheduling, progression logic and records stay outside import.

### Q8. Keep the original file after import? (A10)

| Option | What happens |
| :--- | :--- |
| **A. No, as today: every imported item keeps its original cell text, plus a fingerprint of the file** | No extra storage; private files don't linger |
| B. Keep the whole file | Storage and backup size; a delete option needed |

**Recommended:** A.

**Answer:** A. Don't keep the original file; keep the original cell text and a file fingerprint. Every meaningful piece of the source must be preserved.

### Q9. Weights written in a program (A18)

Some programs prescribe a weight ("Bench 135 lb").

| Option | What happens |
| :--- | :--- |
| **A. Not in phase 1; the weight text is kept as a note** | No model change now |
| B. Add a prescribed weight with its unit to the model | A model change, and the pre-fill logic needs a decision |

**Recommended:** A.

**Answer:** A. Prescribed weight text is kept as a note in phase 1; weight prescriptions get their own design (units, equipment).

### Q10. When does phase 1 start? (A21)

| Option | What happens |
| :--- | :--- |
| **A. After the M5 gate (about 2026-12-08)** | No risk to the gate |
| B. Now, on a branch that isn't merged until after the gate | Earlier start; the branch must stay off `main` |

**Recommended:** B. The design can be written now regardless.

**Answer:** B. Write the design now; development may happen on a separate branch, not merged into `main` until the M5 gate is complete.

---

## Added principle (JBN-decision, 2026-11-28)

Universal import is **format-independent, not template-dependent**. PixelLift doesn't require trainers or users to follow one predefined layout. The import system:

1.  Recognizes supported layouts automatically.
2.  Extracts the workout structure into PixelLift's existing program model.
3.  Preserves the original text and every meaningful piece of information.
4.  Validates the extracted data before import.
5.  Shows a preview of what will be imported.
6.  Clearly identifies anything it can't interpret.
7.  Eventually provides an editable fallback for unsupported layouts.

Supporting any format doesn't mean one enormous parser. It means a modular architecture, where new formats and layout recognizers are added without changing the workout data model unnecessarily.

Written into [`docs/designs/universal_import_direction.md`](../../designs/universal_import_direction.md). Phase 1 is [`docs/designs/import_phase1_packed_day_rows.md`](../../designs/import_phase1_packed_day_rows.md).
