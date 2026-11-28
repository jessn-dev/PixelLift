# Stage 6: Comprehension Test report

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md`, FeatureRange lines 1-380. DetailedRange: N/A.
*   **Reviewer:** `egm-comprehension`. It read the document alone: no background files, no figures, no document standard. The test is whether the document is self-contained.

## What this proposes

The document adds Adaptive Training to the workout app. The text calls it PixelGrind; line 4 says the product is now named PixelLift. The feature has two parts.

The first part is a Spreadsheet mode for a workout: a compact overview of every exercise, plus exercise tables you can expand, with inline editing, autosaved drafts and an explicit Log action.

The second part is an RPE-based recommendation engine. It suggests load and reps at three points:
*   before the workout, using readiness, intended RPE and history
*   after each logged working set
*   when the user asks for a recalculation

Every suggestion stays within the program's bounds and comes with a rationale. The user must accept, edit, reject or keep the original; the engine never changes anything silently. The original prescription, the suggestion and the actual result are stored separately.

Delivery runs in five milestones, M1 to M5. The recency weights and the numeric formula are left open until they're tested against real logs.

## How the existing system works, per this document

According to the document, the app already has these pieces:
*   It loads workout programs that the user imports. Each program prescribes exercises, sets, loads and rep ranges, and possibly "program metadata".
*   It has a Guided mode for running a workout one set at a time.
*   It has "sequence rules" that decide which set comes next on resume.
*   It has an "event/history model" with its own migration strategy.
*   Logging works offline, and it supports undo, correction, export and restore.

The document only names these pieces and never describes them, so this paraphrase is mostly inferred from passing mentions (lines 109, 233, 255, 260, 368).

## Findings (12 Major, 7 Nit)

### P1. Major. "Eligible future sets" is never defined

*   **Where:** section 4 (line 90), 6.1 (line 157), 7.2 (line 203), 9.3 (line 260), AT-10 (line 275), section 11 (line 291), M4 (line 359).
*   **Problem:** this is the key rule for reassessment and recalculation, but nothing in the text says what makes a set eligible. Line 90 hints that completed sets and "manually locked" values are excluded. Line 229 hints that only working sets count. No section states the rule.
*   **Why it matters:** a reader can't tell which sets a recalculation may change. M4's exit criterion ("only eligible future sets are affected") can't be tested as written.

### P2. Major. The decision tree exists only as an image

*   **Where:** 6.4 (lines 182-186).
*   **Problem:** the section says the tree "defines when the engine may suggest", but no text describes its branches. Read without the figure, the section says only that "a flow exists".
*   **Why it matters:** when the engine may suggest is core behavior. Right now it's missing for anyone reading the text, for screen readers, and in diffs.

### P3. Major. "Guided mode" is undefined

*   **Where:** section 5 (line 109), 5.3 (line 142), 11.1 (line 298), section 13 (line 333), section 14 (line 339).
*   **Problem:** Spreadsheet mode is presented as an alternative to Guided mode and is measured against it, but the document never says what Guided mode is or what state it holds.
*   **Why it matters:** switching between the two modes without losing state is a P0 regression gate, and the reader doesn't know what state has to survive the switch.

### P4. Major. Several existing systems are referenced but never described

*   **Where:**
    *   "existing PixelGrind architecture and migration strategy" (line 233)
    *   "existing PixelGrind sequence rules" (line 260)
    *   "existing event/history model" (line 368)
    *   the export/restore format (lines 48, 255)
    *   "configured equipment increments" (lines 128, 197)
*   **Problem:** the design depends on these, but none is summarized or linked. For example, the document never says where equipment increments are configured, or whether they exist yet.
*   **Why it matters:** resume behavior, undo and correction, and the fit with the data model all depend on rules the reader can't see.

### P5. Major. What an "imported program" contains is assumed

*   **Where:** lines 35, 43, 162, 203 ("when the program permits it"), 365 ("program metadata").
*   **Problem:** the engine needs programmed rep ranges, permission to adjust outside the range, and exercise categories. The document never says what an imported program contains or whether these fields exist. WorkoutPrescription (line 237) lists "planned reps/range" but has no permission or category fields.
*   **Why it matters:** the reader can't tell whether the constraints the engine relies on already exist, or are new work hidden inside the feature.

### P6. Major. The "session-level working plan" has no home in the data model

*   **Where:** section 4 (line 88), 9.1 (line 246), 11.1 (line 304, "current user-selected plan").
*   **Problem:** accepting a suggestion creates a working plan. That plan isn't a term in section 3, and section 9 has no object for it. Section 9.1 lists three states (original, suggested, actual); the working plan looks like a fourth, between suggested and actual.
*   **Why it matters:** the reader can't tell where accepted or edited values are stored, or what a recalculation starts from.

### P7. Major. "Conservative fallback" contradicts "preserve the original prescription"

*   **Where:** 7.1 (line 198) vs section 12 (line 322) and 6.3 (line 181).
*   **Problem:**
    *   Line 198: when evidence is insufficient or contradictory, the engine keeps the original.
    *   Line 322: for contradictory or sparse history, it uses a "conservative fallback".
    *   Line 181 treats that fallback as a separate source of recommendations.
    *   It's unclear whether the fallback is the original prescription or a reduced load.
*   **Why it matters:** a contradiction in a rule tied to safety.

### P8. Major. Pain reporting has no input path

*   **Where:** 7.3 (lines 205-207), section 12 (line 321).
*   **Problem:** the engine reacts when "the user reports pain", but the user journey, the expanded table's columns, the daily setup and the data model have no field or action for reporting it.
*   **Why it matters:** the reader can't tell how this safety behavior is triggered, or whether the input is in scope.

### P9. Major. RIR capture is inconsistent

*   **Where:** AT-09 (line 274) vs section 3 (line 73), 5.2 (lines 125-132), WorkoutSet (line 240).
*   **Problem:** AT-09 requires capturing "optional RIR", but section 3 treats RIR only as an explanation alongside RPE. The table has no RIR column, and WorkoutSet has no RIR field.
*   **Why it matters:** the reader can't tell whether RIR is stored data or only text in the interface.

### P10. Major. "Reject" and "keep original" aren't distinguished

*   **Where:** section 1.1 (line 46), 6.3 (line 179), AT-08 (line 273), RecommendationFeedback (line 242), 11.1 (line 304).
*   **Problem:** they're listed as separate actions and recorded as separate feedback values. Line 304 suggests rejecting may leave "the current user-selected plan" in place rather than the original, but no section defines either outcome.
*   **Why it matters:** both the feedback data and the plan's state after each action are ambiguous.

### P11. Major. The milestone order conflicts with the history inputs

*   **Where:** section 10 (AT-07 is P1, AT-12 is P2), section 15 (M3 vs M5), 6.1 (line 156).
*   **Problem:**
    *   The M3 initial recommendations use "available history" and the previous workout.
    *   Using the previous workout plus 3-5 sessions is deferred to M5 (P2).
    *   The document never says what history M3 uses.
    *   Also, line 7 says the priority column was rebuilt by matching rows in order, so the priority values may be misaligned.
*   **Why it matters:** the scope of M3 is unclear, and the priorities may not be what the author intended.

### P12. Major. "Manually locked values" and "overrides" are undefined

*   **Where:** section 4 (line 90), 11.1 (line 303), M4 (line 359), section 12 (line 316, "user-edited").
*   **Problem:** no locking mechanism is described, and it's unclear whether "locked", "override" and "user-edited" mean the same thing.
*   **Why it matters:** whether a recalculation must leave a value alone depends on this.

### P13. Nit. The "voided" status is vague

*   **Where:** 5.2 (line 131), "voided where supported".
*   **Problem:** voiding is never defined, and "where supported" doesn't say where. The correction flow (lines 254, 302) is also missing from the user journey.

### P14. Nit. Nothing marks a set as a working set

*   **Where:** lines 229 and 72.
*   **Problem:** the comparability checks need to know whether a set was a working set, but no field or flow marks sets as working or warm-up.

### P15. Nit. The scope of recalculation is worded inconsistently

*   **Where:** line 37 ("at any point") vs lines 158 and 276 (per exercise).
*   **Problem:** the summary implies a recalculation of the whole workout. The rest of the document says recalculation is per exercise.

### P16. Nit. The save model is vague

*   **Where:** 9.2 (line 250), "a clear and predictable save model".
*   **Problem:** the document never says when drafts are saved: on every keystroke, when a field loses focus, or on a timer.

### P17. Nit. The product name is inconsistent

*   **Where:** line 4 vs the rest of the document.
*   **Problem:** the text says PixelGrind throughout, while the header note says the product is now PixelLift.

### P18. Nit. A figure's placement is guessed

*   **Where:** lines 9-10 and 113.
*   **Problem:** the spreadsheet overview figure was placed by inference, so a reader can't be sure it illustrates section 5.1.

### P19. Nit. Readiness has no defined role in recommendations

*   **Where:** 4.1 (line 97), 6.2 (line 166), section 16.
*   **Problem:** readiness is an input, but the document gives no direction for how it may move a suggestion, and section 16's open decisions don't list this either.

## Review scope

The reviewer read only the target document and its persona file. It didn't open the linked figures, because it was told to read the document alone. No document standard applied.

## Conversion note (added by the orchestrating agent)

The reviewer raised two conversion concerns: P11's priority alignment, and P18's figure placement.

*   **P11:** the priority column was rebuilt from the PDF's own order. It lists P0 for AT-01, then on page 14 the sequence P0 ×4, P1 ×6, P2 ×3 for AT-02 to AT-14. That's 13 values for 13 rows, so the alignment is reliable.
*   **P18:** the figure placement still needs the author to confirm it against the PDF. It's on the answer sheet.
