# Personal Records: v0 Short Design

<!-- Converted from docs/PR Progression/PixelLift_Personal_Records_v0_2_Revised.pdf (3 pages, the author's revised
     design, version 0.2, 2026-11-28). Text unchanged; tables rebuilt from extracted text. Version 0.1
     (PixelLift_Personal_Records_v0_Design.pdf) is superseded; its text is in git history. Review notes are tracked in
     docs/reviews/pr_progression/review_answers.md, not edited in here.
     Amended 2026-11-28 by the author's answers to the two remaining review notes: the eligibility rule and the
     weight-record tolerance (§4, §10, §11 and the final rule). -->

*   **Revised decision document** · Version 0.2 · 28 November 2026 · amended the same day (eligibility, weight-record tolerance)
*   **Source:** [PixelLift_Personal_Records_v0_2_Revised.pdf](../PR%20Progression/PixelLift_Personal_Records_v0_2_Revised.pdf). Supersedes [v0.1](../PR%20Progression/PixelLift_Personal_Records_v0_Design.pdf).
*   **Review:** [consolidated report](../reviews/pr_progression/consolidated_review_report.md) and [answers](../reviews/pr_progression/review_answers.md)

> **DECISION:** Ship a small Personal Records v0 immediately after the M5 gate. Do not wait for the full game skin or depend on the future after-Finish beats summary.

## 1. Problem statement

The original proposal combined records, a separate permanent PR-event store, in-workout notifications, dashboards, baselines, and recommendations. This duplicates diary history, conflicts with the established beats concept, and reopens decisions settled by the approved Effort-Aware design. v0 is limited to best-ever weight and rep records calculated from the diary and made accessible in a small exercise-level view.

## 2. Goals and non-goals

### Goals

*   Recognize best-ever weight and rep records.
*   Compare performances by exact exercise name.
*   Use diary data as the sole source of truth; derive records rather than store PR events.
*   Treat the first completed session as a reference, not a record.
*   Ship a small buildable version immediately after M5.

### Non-goals

*   No volume or estimated-1RM records.
*   No permanent PR-event ledger or authoritative PR cache.
*   No in-workout pop-up, global dashboard, trophies, or social comparisons.
*   No recommendations or changes to Effort-Aware logic.
*   No dependency on the unbuilt after-Finish beats summary.

## 3. Scope: exercise records vs set-position beats

**Personal Records v0:** weight and rep records are calculated per exercise name across valid diary history. The exercise record view answers the best-ever weight and best rep performance for that exercise.

**Existing beats rule:** "last time / 6-week best / best ever" remains per set position, comparing the corresponding set slot across sessions. It is not redefined by this exercise-level record feature.

These can differ: the best exercise load may come from set 1, while a beat for set 3 compares only set 3 with its corresponding prior set position.

## 4. Record definitions and comparison rules

| Record | Rule |
| :--- | :--- |
| Weight record | Highest valid completed load for the exact same exercise name. Repetitions need not match. A new weight record needs a load **more than 0.5 kg** above the previous best, after normalizing both to kg. |
| Rep record | Highest valid completed reps at a load within 0.5 kg of the comparison load, after unit normalization. |

**Comparability:** the app currently knows exercise names, not variation/equipment metadata. v0 therefore treats an exact same exercise name as comparable; different names are not compared. This is an explicit limitation.

**Same-load tolerance:** normalize kg/lb to a common unit before comparing. "Same load" for rep records means within 0.5 kg, inclusive. Display values in the user's preferred unit.

**First session:** the first completed session for an exercise establishes the reference values. It does not itself count as a PR or trigger record recognition. Later sessions may exceed that reference.

**Weight-record tolerance:** a new weight record is recognized only when the new weight is more than the previous best plus 0.5 kg, with both values normalized to kg first. Exactly 0.5 kg more does not qualify.

| Previous best | New weight | Result |
| :--- | :--- | :--- |
| 100 kg | 100.02 kg | No record |
| 100 kg | 100.3 kg | No record |
| 100 kg | 100.5 kg | No record |
| 100 kg | 100.6 kg | New record |

**Eligibility:** the app's set statuses are done and skipped. A set is eligible only when all of these hold:

*   It is marked Done. Skipped sets are excluded.
*   Its weight is nonblank.
*   It is not a warm-up set.
*   It is not voided.

This matches the existing "From last time" behavior, which already skips warm-up and voided sets. Do not introduce a failed status; none exists in the app.

## 5. Data and lifecycle

> The workout diary is the sole source of truth. Records are derived results, not separately persisted achievements.

*   Calculate current records from valid diary entries when the exercise record view opens or refreshes.
*   Do not store permanent PR-event rows, a parallel achievement history, or an authoritative PR cache.
*   Corrections and voids change diary data; the next calculation reflects the corrected history. A previous best can cease to be the current best if its source set is corrected or voided.
*   Existing diary audit, correction, void, and duplicate-protection behavior remains authoritative.

## 6. UX and release behavior

**Small v0 after M5:** add a Personal Records view accessible from the relevant exercise context. Show current best-ever weight and rep records, with source performance and date. This standalone exercise-level view is the initial shipped surface.

**Future beats integration:** the intended after-Finish beats summary is not yet built; Finish currently returns to Home. Therefore v0 must not depend on that summary. When the summary is implemented, integrate existing per-set-position beats and exercise-level best-ever callouts as follow-on UI work.

**No in-workout interruption:** no pop-up or toast after a set is logged. No dashboard or recommendation is added.

### Illustrative exercise record view

```text
BARBELL SQUAT
PERSONAL RECORDS
Best weight
102.5 kg × 5 reps · 24 Nov 2026
Best reps (within 0.5 kg)
100 kg × 8 reps · 17 Nov 2026
[ Diary history ]
```

## 7. Alternatives considered

*   **A. Original broad PRD:** separate permanent PR events, pop-ups, dashboard, volume/estimated-1RM categories, baselines, recommendations. *Rejected:* duplicates diary history and reopens settled designs.
*   **B. Wait for the full game skin and beats summary.** *Rejected:* accepted Q9 decision is a small release immediately after M5; current Finish behavior cannot be treated as an existing dependency.
*   **C. Recommended v0:** diary-derived exercise-level weight and rep records in a small view after M5; integrate into beats later. *Accepted.*

## 8. Risks and mitigations

| Risk | Mitigation |
| :--- | :--- |
| Same-name exercises may differ in variation/equipment. | Use exact same-name matching as accepted for v0; document limitation; do not infer unavailable metadata. |
| Unit rounding creates false records. | Normalize to kg. Rep records use an inclusive 0.5 kg same-load tolerance; weight records need more than 0.5 kg above the previous best. |
| Corrections leave stale records. | Derive from diary on view open/refresh; no authoritative PR events. |
| Beats summary is not built. | Ship standalone exercise record view after M5; beats integration follows later. |
| First session is mislabelled as a PR. | Treat first completed session as reference only. |

## 9. Dependencies and sequencing

*   M5 no-data-loss gate must pass first.
*   Ship the small exercise-level record view immediately after M5; do not wait for the full game skin.
*   Reuse diary entries, exercise names, set statuses, and existing correction/void behavior.
*   Do not modify approved Effort-Aware recommendation rules.
*   The future beats summary is follow-on integration and does not block v0.

## 10. Acceptance criteria

1.  Records are calculated per exact exercise name; different names are not compared.
2.  Existing beats remain per set position with last-time / 6-week-best / best-ever semantics.
3.  A later eligible set establishes a weight record only when its load is more than 0.5 kg above the previous best after unit normalization, regardless of reps.
4.  A later done set with more reps at a load within 0.5 kg may establish a rep record.
5.  kg/lb values are normalized before applying the 0.5 kg tolerance.
6.  First completed session establishes a reference and is not a record.
7.  Only completed (Done), non-warm-up, non-voided sets with a nonblank weight qualify. Skipped sets never qualify.
12. Both thresholds (the more-than-0.5 kg weight increase and the within-0.5 kg rep load) are applied the same way whether the user logs in pounds or kilograms.
8.  Corrections/voids change derived records on the next calculation.
9.  No separate PR-event store or authoritative PR cache is introduced.
10. Standalone exercise record view ships after M5 and does not depend on Finish/Beats summary.
11. No pop-up, dashboard, volume/estimated-1RM records, or recommendation logic is added.

## 11. Decision log

*   Record types: weight and rep only.
*   Comparability: exact same exercise name.
*   Rep load tolerance: within 0.5 kg after unit normalization.
*   First session: reference only, not a record.
*   Eligibility: Done, nonblank weight, not a warm-up, not voided; skipped excluded.
*   Weight-record tolerance: more than 0.5 kg above the previous best, after normalizing to kg; exactly 0.5 kg does not qualify.
*   Storage: diary-derived; no permanent PR events.
*   UX: small exercise record view; no pop-up/dashboard.
*   Timing: ship immediately after M5; future beats integration follows when available.
*   Recommendations: Effort-Aware remains unchanged.

## Final product rule

> After M5, ship a small exercise-level record view for best-ever weight and rep performance, derived from done, non-warm-up, non-voided diary sets with nonblank weights. Match by exact exercise name; require more than 0.5 kg for a new weight record and compare rep loads within 0.5 kg, both after unit normalization; treat the first completed session as reference only. Keep existing beats per set position and integrate with the future Finish summary when it exists.

*Basis: the supplied PRD and the six accepted-answer clarifications in the review feedback. The decisions above define the revised v0 scope.*
