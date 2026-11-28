# Personal Records: v0 Short Design

<!-- Converted from docs/PR Progression/PixelLift_Personal_Records_v0_Design.pdf (4 pages, the author's design,
     2026-11-28). Text unchanged; tables rebuilt from extracted text. Review gaps are tracked in
     docs/reviews/pr_progression/review_answers.md ("Check of the author's design"), not edited in here. -->

*   **Product decision and implementation scope** · 28 November 2026 · Version 1.0
*   **Source:** [PixelLift_Personal_Records_v0_Design.pdf](../PR%20Progression/PixelLift_Personal_Records_v0_Design.pdf)
*   **Review:** [consolidated report](../reviews/pr_progression/consolidated_review_report.md) and [answers](../reviews/pr_progression/review_answers.md)

> **Decision:** ship a small, diary-derived record feature after the M5 gate. Reuse the existing game-design "beats" presentation; do not introduce a second PR experience.

## Decision summary

Q1: A, B — weight records and rep records only. Accept all other v0 recommendations: calculate from diary data on demand; show records only after Finish and in an exercise-level record list; no in-workout pop-up, dashboard, or recommendations; defer release until after M5.

## 1. Problem statement

The proposed PRD combines several different jobs: recognizing records, preserving a separate PR-event ledger, building baselines, recommending future loads and reps, and adding dashboards and workout notifications. That scope overlaps with decisions already made elsewhere in PixelLift and conflicts with the existing game-design rule for "beats." It also duplicates work already settled by the approved Effort-Aware design.

The v0 problem is narrower: when a user finishes a workout, they should be able to see whether their performance represents a best-ever weight or rep result, and later review those records for an exercise. The feature must use the existing workout diary as its source of truth and must not disrupt logging.

## 2. Goals and non-goals

### Goals

*   Recognize best-ever weight records and rep records for comparable exercises.
*   Present those records using the established "beats" concept and timing.
*   Make the current record history inspectable per exercise.
*   Derive results from valid diary entries so corrections and voids are reflected automatically.
*   Keep the feature small enough to ship after the M5 no-data-loss gate.

### Non-goals for v0

*   No volume PRs or estimated 1RM records.
*   No permanent, separately stored PR-event objects or PR ledger.
*   No notification or pop-up while logging a set.
*   No dedicated PR dashboard, global totals, trophies, leaderboards, or social comparison.
*   No weight/repetition recommendations, new baselines, or changes to Effort-Aware logic.
*   No changes to imported program prescriptions or workout progression behavior.

## 3. Product decision: one record model, one presentation

PixelLift game design already defines records as "beats": last time, 6-week best, and best ever. They are shown only after the user taps Finish. Personal Records v0 extends the existing best-ever concept with two supported record categories; it does not create a competing notification model.

The after-Finish summary remains the primary moment of recognition. The exercise record list provides a quiet place to review the current bests and the performances that support them. The 6-week best and last-time comparisons remain part of the existing beats design; this PR feature does not redefine them.

## 4. Record definitions and rules

| Record | Definition | Example |
| :--- | :--- | :--- |
| Weight record | The highest valid completed working-set load recorded for the same comparable exercise identity. | Previous best 100 kg; new valid set 102.5 kg. |
| Rep record | The highest valid completed repetitions at the same load for the same comparable exercise identity. | Previous best 80 kg × 8; new valid set 80 kg × 9. |

### Comparison rules

*   Compare against the best valid historical performance for that record category, not merely the previous calendar week. This supports missed sessions and irregular training schedules.
*   A weight record and a rep record are independent. A heavier set with fewer reps may set a weight record without setting a rep record. More reps at the same load may set a rep record without setting a weight record.
*   Compare only like-for-like exercise identities. Do not silently combine materially different variations or equipment (for example, barbell squat and Smith-machine squat).
*   Use the diary's existing completed/working-set semantics. Uncommitted fields, failed sets, voided sets, and warm-up sets excluded by current diary rules do not establish records.
*   Respect the diary's stored units and the app's existing unit-conversion/display behavior; do not change the underlying measurement.

## 5. Data and lifecycle

> The workout diary is the sole source of truth. Personal Records are derived results, not a second event store.

*   Do not persist "permanent PR events," a PR-event table, or a parallel history beside the diary.
*   Compute the current weight and rep records from valid diary entries when the summary or exercise record list is displayed (or use a disposable cache only if engineering requires it and it can be safely invalidated; no cache becomes authoritative).
*   A correction or void changes the underlying diary data. The next calculation naturally reflects the corrected valid history. A previous record may cease to be the best-ever record if its source set is corrected or voided.
*   Preserve audit and duplicate-protection behavior in the existing diary. Do not add a second audit trail or duplicate-save mechanism for PRs.
*   Because records are derived, there is no contradiction between "immutable PR events" and recalculation: v0 has no immutable PR-event objects.

## 6. UX behavior

### After Finish

The completed-workout summary uses the existing beats pattern. It may show the existing last-time and 6-week comparisons plus best-ever record callouts for qualifying weight and rep records. The presentation appears only after Finish, never during set entry.

### Exercise record list

Each exercise has a record view/list showing its current best-ever weight and rep records, with the supporting date and performance details available from the diary. This is an exercise-scoped history view, not a global PR dashboard or a separate achievement feed.

### Illustrative compact layout

```text
WORKOUT COMPLETE
FULL BODY A
BEATS
Last time        4 sets matched
6-week best      2 improvements
Best ever
• Squat — 102.5 kg × 5 · Weight record
• Bench press — 80 kg × 9 · Rep record
[ View exercise records ]
```

The values above are illustrative only. The interface should use the existing PixelLift visual language and the already approved beats layout rather than introducing a new modal, celebration system, or dashboard.

## 7. Alternatives considered

*   **A. Keep the original PRD scope** — separate permanent PR events, in-workout pop-ups, dashboard, volume/estimated-1RM categories, baselines, and recommendations. *Rejected:* duplicates diary history, conflicts with beats timing, expands scope, and reopens Effort-Aware decisions.
*   **B. Add a permanent PR-event ledger but recalculate it after corrections.** *Rejected:* creates two competing representations of history and an unnecessary synchronization/audit problem.
*   **C. Put PR recognition directly into set logging.** *Rejected:* conflicts with the settled rule that beats appear only after Finish and risks interrupting the gym logging flow.
*   **D. Recommended v0** — diary-derived best-ever weight and rep records, surfaced through beats after Finish and in each exercise's record list. *Accepted:* smallest coherent extension of the existing product design.

## 8. Risks and mitigations

| Risk | Mitigation |
| :--- | :--- |
| Incomparable exercises are merged. | Use stable exercise identity and existing variation/equipment distinctions; do not silently merge. |
| Corrections leave stale records. | Derive records from valid diary data; recalculate when the view is rendered or refreshes. |
| Record logic diverges from beats. | Treat beats as the established presentation contract; add only weight and rep best-ever values. |
| Feature destabilizes logging or M5 work. | No changes to set-save flow or diary schema; ship only after M5 gate passes. |
| Ambiguous warm-up/failed-set eligibility. | Follow current diary classification and completion rules; do not invent new classifications for v0. |

## 9. Dependencies and sequencing

*   M5 no-data-loss gate must pass before this feature ships. Records must not compromise diary durability, correction, void, undo, or recovery behavior.
*   Reuse existing diary data, exercise identity, set classification, and beats presentation.
*   Do not modify the approved Effort-Aware design or its weight/repetition suggestion rules. Recommendations are explicitly outside this feature.
*   Epic 1 already places records later with the PixelLift game skin. This v0 follows that sequencing; it is not pulled forward into the core logging gate.

## 10. Acceptance criteria

1.  A valid completed working set that exceeds the prior best load for the same comparable exercise is recognized as a weight record.
2.  A valid completed working set that exceeds the prior rep best at the same load is recognized as a rep record.
3.  Weight and rep records are evaluated independently.
4.  Records are shown in the existing beats area only after Finish; no PR pop-up appears while logging.
5.  The user can view current best-ever weight and rep records in the relevant exercise record list.
6.  The displayed result is derived from diary data; no separate permanent PR event is stored.
7.  Correcting or voiding a source set changes the derived record on the next calculation, without leaving a stale best.
8.  Duplicate set saves remain governed by existing diary idempotency and do not create duplicate history entries.
9.  Incomparable exercise variations are not automatically combined.
10. No PR dashboard, recommendation logic, new baseline system, volume PR, or estimated 1RM PR is included.
11. The feature is not released until the M5 gate has passed.

## 11. Decision log — answers to the review

| Review concern | Decision |
| :--- | :--- |
| Duplicates decided beats design | Use the existing beats rule: last time, 6-week best, best ever; show after Finish only. |
| Separate permanent PR events conflict with diary | Diary is the sole source; calculate records on demand; store no separate PR events. |
| Reopens weight suggestions | No recommendation behavior in this feature. Approved Effort-Aware design remains authoritative. |
| Missing problem / alternatives / risks | Added explicit sections in this short design. |
| Epic 1 says records come later | Respect the existing sequencing; ship after M5, with the later PixelLift game-skin work. |
| Q1: what records are wanted? | A, B — weight records and rep records. Other proposed v0 recommendations accepted. |

## Final product rule

> Recognize best-ever weight and rep performance from the diary, present it through the existing beats experience after Finish, and keep the record list attached to each exercise. Do not create a second history system or change how PixelLift recommends the next set.

*Source basis: user-provided PixelGrind Personal Records & Performance Progression PRD (v1.0), plus the product decisions and review direction supplied in this conversation. Where the PRD proposed broader functionality, this document records the narrower approved v0 scope.*
