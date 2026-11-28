# Stage 6: Comprehension Test report

*   **Target:** `docs/PR Progression/pr_progression_prd.md`, FeatureRange lines 1-291. DetailedRange: N/A.
*   **Reviewer:** `egm-comprehension`. It read the document alone: no background files and no document standard. The test is whether the document is self-contained.

## What this proposes

The document proposes one shared exercise-performance history, which two features read from: automatic PR detection, and suggestions for the next workout's weight and reps.

**PR detection:**
*   After each saved set, the app checks four independent PR categories (weight, rep, volume, estimated 1RM) against earlier valid performances of a comparable "exercise identity".
*   A qualifying PR becomes an append-only, immutable PR event, and a "current PR" is recomputed from those events.
*   Corrections, voids and deletions trigger recalculation, but keep an audit trail.

**Suggestions:**
*   Baselines come from completed sessions.
*   With no history, the first target comes from the imported program's prescription, or else from a starting load the user confirms.

**UI:** a non-blocking PR notification during the workout, a PR timeline per exercise, and a PR dashboard.

**Priorities:**
*   P0: history, weight and rep PRs, permanent events, and suggestions when there's no history.
*   P1: adaptive suggestions, the notification and the dashboard.
*   P2: rewards.

## How the existing system works, per this document

The document never separates what exists today from what's new. From indirect references, the app (PixelGrind, renamed PixelLift per line 4) appears to have:
*   logging of sets with load, reps and effort/RPE
*   imported programs that prescribe rep ranges, set counts and sometimes loads
*   an "audit model" for voids and corrections (line 227)
*   "readiness" data, "where available"
*   an "adaptive workout engine" and "autoregulation", referenced as if they already exist (lines 24, 178)
*   trophies and character unlocks, planned for the future

It's unclear whether the adaptive engine, warm-up marking or voiding exist today or are part of this scope.

## Findings (12 Major, 8 Nit)

### P1. Major. No description of the current state

*   **Where:** the whole document, especially lines 24, 178-181 and 227.
*   **Problem:** autoregulation, the adaptive engine, imported programs, readiness, the audit model and voiding are all used as known prerequisites, but none is described or linked.
*   **Why it matters:** a reader can't tell what this PRD builds and what it plugs into, so the P0/P1 split can't be judged.

### P2. Major. Recommendation engine vs. adaptive engine: one component or two?

*   **Where:** 6.1 "recommendation engine" (line 105), section 9 "adaptive engine" (lines 178-219), section 12 P1 (line 252).
*   **Problem:** section 6 specifies the recommendation behavior in detail, as if it's in scope. Section 9 frames it as "integration with" a separate engine, as if it's external.
*   **Why it matters:** ownership and scope of the recommendation logic are ambiguous.

### P3. Major. "Valid" is never defined

*   **Where:** lines 59, 63, 113, 235, 260, 278, 283.
*   **Problem:** every detection rule depends on "valid performance", but the term isn't in the section 3 terminology. The reader has to assemble it from sections 10 and 11:
    *   not voided, not deleted
    *   completed and saved
    *   not failed
    *   warm-ups excluded by default, but only for some categories
*   **Why it matters:** it's the central filter for every PR category, and it's never stated in one place.

### P4. Major. The volume PR has two contradictory comparison points

*   **Where:** 4.1 Volume PR row (line 65) vs section 11 (line 235) and section 14 (line 278).
*   **Problem:** line 65 compares against "the previous comparable volume", while sections 11 and 14 compare against the best valid performance, "not automatically against the previous calendar week". "Included sets" is also undefined.
*   **Why it matters:** one category, two contradictory baselines.

### P5. Major. When volume is evaluated

*   **Where:** 4.1 (line 59) vs the volume PR.
*   **Problem:** evaluation runs "after a set is saved", but volume is a total for the exercise across the session. Is it checked after every set, where a running total could fire several times per session, or only when the exercise or session ends? Line 78's "small volume fluctuation" hints at the issue but doesn't resolve it.
*   **Why it matters:** both the trigger and the number of notifications depend on it.

### P6. Major. The rep PR's "same-load comparison rule" is never defined

*   **Where:** 4.1 Rep PR row (line 64).
*   **Problem:**
    *   "Or under a clearly defined same-load comparison rule" points to a rule that's never defined.
    *   It's unclear what "same load" means after unit conversion (90 kg vs. 200 lb) or across equipment increments.
*   **Why it matters:** rep PR is P0 (line 249) and acceptance criterion 2, yet its rule is open, and section 14 doesn't list it.

### P7. Major. The comparability model is inconsistent

*   **Where:** section 3 "Exercise identity" (line 48), 4.2 (line 72), section 14 (line 282).
*   **Problem:**
    *   The terminology puts variation and equipment inside the identity.
    *   Line 72 says variants go "in exercise identity or comparison metadata".
    *   Line 282 treats them as separate: "stable exercise identity plus variation/equipment metadata".
    *   The "explicit mapping" at line 229 never says who creates it, or how.
*   **Why it matters:** the reader can't tell what key PRs are compared by.

### P8. Major. What a "baseline" holds is undefined

*   **Where:** section 3 "Baseline" (line 50), 6.2 (line 113), section 12 (line 248).
*   **Problem:** a "summary of usable historical performance": the best set, a recent average, one per rep range? It isn't stated.
*   **Why it matters:** baseline tracking is P0 and feeds the suggestions.

### P9. Major. Is a first performance a PR?

*   **Where:** 6.2 (lines 111-113), section 13 item 1 (line 260), section 8 "Total PRs" (line 176).
*   **Problem:** with no prior best to exceed, does the first performance of an exercise create PR events? Line 113 says the *suggestion* is "not a PR", but that's about the suggestion, not the logged set.
*   **Why it matters:** the dashboard totals and the first-session notifications depend on the answer.

### P10. Major. The "conservative starting-load assessment" is never described

*   **Where:** lines 111, 132, 135, 231, 266, 279.
*   **Problem:** it's named six times but never described: a calibration set, a questionnaire, a percentage rule, or manual entry?
*   **Why it matters:** it's a P0 path (line 251) and acceptance criterion 7, and the reader can't picture the flow.

### P11. Major. The warm-up rule assumes a capability, and contradicts itself

*   **Where:** section 11 (line 237), section 14 (line 280).
*   **Problem:**
    *   It assumes sets are already marked as warm-up or working, without saying whether logging records this, or how.
    *   The bullet says "should be excluded ... unless configured", then "the product must define whether".
*   **Why it matters:** an unstated prerequisite in the logging model, plus a rule that's still unresolved.

### P12. Major. "Readiness" is undefined

*   **Where:** lines 34, 105, 202.
*   **Problem:** no source (a check-in, a wearable, a derived number) and no meaning.
*   **Why it matters:** it's listed as a suggestion input, with no way to tell what it contributes.

### P13. Nit. "Successful" is undefined

*   **Where:** 6.1 (lines 105, 107).
*   **Problem:** all prescribed reps hit? A target RPE reached? It's the main trigger for a load increase.

### P14. Nit. The diagram's data dependency is ambiguous

*   **Where:** section 9 diagram (lines 182-191) vs line 180.
*   **Problem:** the linear chain implies the adaptive engine consumes PR output, while the text says history feeds the engine directly. The disclaimer at line 219 softens this.

### P15. Nit. "Projection" isn't in the terminology

*   **Where:** lines 201, 226.
*   **Problem:** "current PR projections" and "current-best projections" use a term of art that's missing from section 3.

### P16. Nit. The dashboard mockup doesn't match the text

*   **Where:** Mockup 4 (lines 170-173) vs 4.1 (line 68) and section 8 (line 161).
*   **Problem:** the rows show no PR category, though 4.1 says always name the record type. The mockup also offers a date filter the text doesn't require.

### P17. Nit. Is the set count suggested?

*   **Where:** section 3 "Suggested target" (line 53) vs 6.3, section 9, section 13 item 8.
*   **Problem:** the terminology includes a set count, but the rest of the document mentions only weight and reps. Mockup 2 does show "Recommended sets 3".

### P18. Nit. "Character" is undefined

*   **Where:** lines 254, 287.
*   **Problem:** it apparently means a game avatar. Low impact, since it's P2 and future.

### P19. Nit. The product name

*   **Where:** the title, lines 1-4, and throughout.
*   **Problem:** PixelGrind throughout, while the note says PixelLift. A reader may wonder whether these are two products.

### P20. Nit. The e1RM formula is deferred

*   **Where:** section 14 (line 281) vs 4.1 (line 66) and section 13 item 4 (line 263).
*   **Problem:** it's rightly listed as open, but acceptance criterion 4 can't be checked until it's decided.

**Reviewer's summary:** no Blocker, and every section could be paraphrased. The gaps are:
*   undefined central terms: valid, baseline, readiness, and the starting-load assessment
*   an unclear scope boundary: recommendation vs. adaptive engine, and what exists vs. what's new
*   one direct contradiction: the volume PR's comparison point
