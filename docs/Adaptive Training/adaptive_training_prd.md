# PixelGrind Adaptive Training

<!-- Converted from PixelGrind_Adaptive_Training_PRD.pdf (18 pages) on 2026-11-27 for review.
     The text is the PDF's, unchanged; the product is now named PixelLift.
     Conversion notes:
     - Tables were rebuilt from extracted text. Section 4 (user journey) and the priority column of
       section 10 were laid out in columns in the PDF; their rows were matched by order.
     - Figures are linked to the PNG files in this folder. Their placement follows the PDF's
       section headings ("sample UI", "decision tree", "chart above"). The spreadsheet overview
       figure has no caption in the PDF text; it is placed under 5.1 by inference. -->

**Product Requirements Document & UX / Implementation Specification**

**Product thesis:** Your program gives you a direction. Your daily performance determines how you get there.

*   **Document status:** Proposed product specification
*   **Version:** 1.0
*   **Prepared:** November 24, 2026
*   **Scope:** Spreadsheet workout experience, RPE-based autoregulation, recommendation history, and safe persistence.

This document translates the agreed product decisions into a buildable feature specification. Interface images and training data examples are illustrative mockups, not screenshots of a released application or validated training prescriptions.

### Core decisions

| Decision area | Agreed direction |
| :--- | :--- |
| Workout layout | Compact overview of the full workout with expandable exercise-level set tables |
| Autoregulation timing | Initial adjustment before workout; reassessment after completed sets; manual recalculation on demand |
| Performance history | Use previous workout plus last 3–5 sessions, weighting recent performance more heavily |
| User control | User can accept, edit, or keep the original; no silent changes |
| Data integrity | Keep original prescription, recommendation, and actual result separate |

## 1. Executive summary

Adaptive Training helps a user follow a structured imported program while responding to day-to-day changes in readiness and actual performance. The feature combines a spreadsheet-style workout interface with effort targets expressed through RPE (Rate of Perceived Exertion) and optional RIR (Reps in Reserve) explanations.

The user can set an intended effort before training. PixelGrind then proposes changes to both load and repetitions within the exercise's programmed boundaries. During the workout, actual set results can inform suggestions for subsequent sets. Users may also manually request a recalculation at any point.

> **Product principle:** PixelGrind supports the user's training decisions. It does not take control of the workout, silently rewrite a program, or present uncertain estimates as facts.

### 1.1 Goals

*   Preserve the structure and intent of imported workout programs.
*   Make set entry efficient through a compact overview and expandable spreadsheet.
*   Support daily adjustment of weight and repetitions using effort and performance context.
*   Explain every recommendation and allow accept, edit, reject, or keep-original actions.
*   Learn from completed sets while maintaining a trustworthy historical record.
*   Work offline and preserve user-entered values across navigation, interruptions, undo, export, and restore.

### 1.2 Non-goals for initial release

*   Generating an entirely new training program or replacing coaching.
*   Diagnosing injury, illness, recovery status, or readiness.
*   Automatically increasing training volume or load solely because the user feels strong.
*   Making exact rep predictions from a subjective RPE selection alone.
*   Rewriting imported prescriptions when a daily adjustment is accepted.

## 2. Target users and key jobs

| User need | Job to be done | Product response |
| :--- | :--- | :--- |
| Fast gym logging | See the workout and enter sets without opening every set individually | Compact workout overview + expandable exercise table |
| Day-to-day flexibility | Train appropriately when fatigue or readiness differs | Readiness context + intended RPE + suggested load/reps |
| Control and trust | Understand and approve changes | Explainable suggestions with accept/edit/keep-original |
| Progress visibility | Compare planned work with what actually happened | Separate planned, suggested, and actual records |
| Reliable use in gym | Avoid losing typed data when hands are busy or the app is interrupted | Autosave drafts, explicit Log action, robust resume and undo |

## 3. Core concepts and terminology

| Term | Definition | UX guidance |
| :--- | :--- | :--- |
| RPE | User-reported rating of how difficult a working set felt, typically on a 1–10 scale | Capture after a set; distinguish actual RPE from target RPE |
| RIR | Estimated repetitions remaining before failure | Use as an explanatory companion to RPE, not as a perfectly interchangeable measurement |
| Readiness | User's subjective sense of preparedness today | Context for suggestions; not a diagnosis or direct performance measurement |
| Prescription | The original imported workout instruction | Immutable source baseline for that session |
| Recommendation | A proposed load/repetition adjustment | Versioned, explainable, and user-controlled |
| Actual result | What the user completed | Historical record; never overwritten by later recommendations |

**Approximate RPE/RIR teaching guide:** RPE 10 ≈ 0 RIR; RPE 9 ≈ 1 RIR; RPE 8 ≈ 2 RIR; RPE 7 ≈ 3 RIR. This relationship is approximate and depends on exercise, experience, and reporting accuracy. PixelGrind should not imply that every user can estimate RIR precisely.

## 4. End-to-end user journey

| Stage | User action | System behavior |
| :--- | :--- | :--- |
| Open workout | Select today's scheduled session | Load original prescription and relevant exercise history |
| Configure day | Select readiness and intended RPE | Create daily workout settings; allow skip or reuse of prior settings |
| Review | Inspect suggested weights and reps | Show rationale, confidence/limitations, and original values |
| Start | Accept, edit, or keep original | Persist the chosen working plan without mutating the imported program |
| Log set | Enter actual load, reps, and optional RPE; explicitly log | Persist actual result and evaluate subsequent-set suggestion |
| Adjust | Accept, edit, reject, or manually recalculate | Update only eligible future suggestions; preserve completed and manually locked values |
| Finish | Complete or leave workout | Retain planned, suggested, and actual records for history and future recommendations |

### 4.1 Daily effort setup — sample UI

![Daily effort setup mockup](pixelgrind_daily_effort_mockup.png)

The setup should be brief and skippable. Readiness and intended effort are separate inputs: someone may feel fatigued yet choose a moderate target, or feel strong but intentionally keep the session easy. Do not force a mathematical mapping from readiness to RPE.

### 4.2 Readiness choices

*   **Low:** user reports fatigue, poor recovery, or low energy.
*   **Normal:** user reports feeling around their usual baseline.
*   **High:** user reports feeling strong or well recovered.

Keep labels plain and non-clinical. Consider allowing the user to skip readiness without blocking workout start.

## 5. Spreadsheet workout experience

The spreadsheet experience is an alternative interaction mode, not a replacement for Guided mode. It should support a compact full-workout scan and an expanded exercise-level table.

### 5.1 Compact full-workout overview

![Spreadsheet overview mockup](pixelgrind_spreadsheet_overview_mockup.png)

*   Show every exercise, set completion count, today's working suggestion, and status.
*   Allow tap-to-expand and collapse without navigating away from the workout.
*   Indicate whether values are original, suggested, or user-edited.
*   Provide clear progress and current workout context.
*   Do not make cell editing equivalent to set completion.

### 5.2 Expanded exercise-level table

![Expanded exercise mockup](pixelgrind_expanded_exercise_mockup.png)

| Column | Behavior |
| :--- | :--- |
| Set | Stable set index; completed sets remain visible |
| Weight | Inline editable; show units and equipment increment constraints |
| Reps | Inline editable; support a target range and actual completed count |
| RPE | Optional actual effort input after set completion; target shown separately |
| Status | Pending, logged, corrected, or voided where supported |
| Actions | Explicit Log, Undo, and exercise-level Recalculate |

### 5.3 Spreadsheet interaction rules

*   Editing a cell never logs a set by itself.
*   Use an explicit Log action with duplicate-submit protection.
*   Preserve typed weight/reps when the user expands/collapses, switches modes, opens another screen, or resumes.
*   Show suggested values with a distinct but accessible visual treatment; never make them look like completed values.
*   Allow horizontal scrolling or responsive column prioritization on narrow screens.
*   Maintain a practical touch target and avoid requiring precision gestures while the user is training.
*   Provide a clear way to return to Guided mode without losing state.

### 5.4 Recommendation card — sample UI

![Recommendation card mockup](pixelgrind_recommendation_mockup.png)

A recommendation should explain the signal that prompted it, show original and suggested values side by side, and provide explicit actions. The sample 135 lb to 125 lb change is illustrative only and must not be treated as an algorithmic rule.

## 6. Autoregulation behavior

### 6.1 Three recommendation moments

| Moment | Trigger | Expected behavior |
| :--- | :--- | :--- |
| Initial adjustment | Before workout starts | Use original prescription, readiness, intended RPE, and available history to propose a starting plan |
| Dynamic reassessment | After a completed working set | Evaluate actual load, reps, and reported RPE; propose a change for eligible future sets when useful |
| Manual recalculation | User explicitly requests it | Recompute a selected exercise using the latest available inputs and explain what changed |

### 6.2 Recommendation input hierarchy

*   Original program prescription and allowed rep range.
*   Exercise identity and variation, equipment, units, and available load increments.
*   Previous workout for that exercise.
*   Recent 3–5 comparable sessions, with recent performance weighted more heavily.
*   Today's readiness and intended effort target.
*   Today's actual completed sets, including reported RPE when available.
*   User edits, accepted suggestions, and explicit overrides.

### 6.3 Recommendation output

| Output | Requirement |
| :--- | :--- |
| Suggested load | Valid for available equipment increments; show unit |
| Suggested reps | Respect programmed range and exercise constraints |
| Target effort | Display intended RPE/RIR where appropriate |
| Rationale | Brief human-readable reason tied to actual inputs |
| Source context | Indicate whether based on history, today's set, or a conservative fallback |
| User action | Accept, edit, reject, or keep original |
| Version | Record algorithm/version and input snapshot for traceability |

### 6.4 Decision tree

![Adaptive training decision tree](pixelgrind_adaptive_training_decision_tree.png)

The decision tree is a product-level flow. It deliberately leaves the numeric recommendation formula open for validation; it defines when the engine may suggest, not a universal training prescription.

## 7. Recommendation engine: rules and guardrails

### 7.1 Suggested decision policy

*   Start from the original prescription; never infer an unbounded new program.
*   Use prior performance as evidence, not as a guarantee of today's capacity.
*   Give the previous workout strong influence while using the last 3–5 comparable sessions as supporting context.
*   Consider load, reps, effort, exercise variation, and equipment together; do not average weight alone.
*   Prefer adjustments inside the programmed rep range before considering changes outside it.
*   Use conservative steps for heavy compound movements and respect configured equipment increments.
*   If evidence is insufficient or contradictory, preserve the original prescription and explain that there is not enough information.
*   Do not silently apply any recommendation. User confirmation is required.

### 7.2 Dynamic set-to-set logic

After a set is logged, compare the reported effort and completed repetitions with the intended target and the exercise's guardrails. A higher-than-target RPE can trigger a conservative suggestion for the next eligible set; a lower-than-target RPE may justify maintaining the plan or a cautious adjustment only when the program permits it. Normal fatigue across later sets is expected and should not automatically trigger a change.

### 7.3 Pain and unusual discomfort

If the user reports pain or unusual discomfort, stop ordinary progression recommendations for the affected exercise and show a neutral caution message. Do not diagnose. Encourage the user to stop or modify activity as appropriate and seek qualified advice when needed.

### 7.4 Confidence and uncertainty

Do not display false precision. Avoid statements such as 'the correct weight is 125 lb.' Prefer 'Suggested starting point: 125 lb' and a short explanation. If there is no reliable history, show the original prescription and gather a baseline rather than inventing an adjustment.

## 8. Performance history and recency weighting

The selected history strategy uses both the previous workout and the last 3–5 comparable sessions, with recent performance weighted more heavily. Do not finalize numeric weights for the history model until tested against real logs.

![Performance history chart](pixelgrind_performance_history_chart.png)

The chart above is an illustrative sequence of recorded working weights. It is not a strength estimate, e1RM model, or recommendation output.

| History signal | Intended role |
| :--- | :--- |
| Previous workout | Strongest short-term signal for the next session |
| Last 2–3 workouts | Context for recent trend and consistency |
| Older sessions within 3–5 window | Supporting context; lower influence |
| Older records outside window | Longer-term history, not primary input for initial version |
| Missing or non-comparable session | Exclude or down-weight; do not treat as zero performance |

Comparability checks should include exercise identity/variation, equipment, units, range of motion or setup where captured, and whether the set was a working set. Do not combine unlike variations as if they were identical.

## 9. Data model and persistence

The following are conceptual domain objects. They do not require a one-to-one mapping to database tables. The implementation should fit the existing PixelGrind architecture and migration strategy.

| Concept | Representative fields | Purpose |
| :--- | :--- | :--- |
| WorkoutPrescription | exercise ID, set index, planned load, planned reps/range, source/import ID | Immutable imported baseline |
| DailyWorkoutSettings | session ID, readiness, target RPE, created/updated timestamps | Today's context |
| SetRecommendation | exercise/set reference, suggested load/reps, rationale, input snapshot, algorithm version, status | Explainable proposal history |
| WorkoutSet | actual load, actual reps, actual RPE, completion timestamp, state | Canonical completed performance |
| SetDraft | pending load/reps/RPE, edit state, last saved timestamp | Preserve unsaved input |
| RecommendationFeedback | accepted, edited, rejected, kept original, user override | Understand user control and future tuning |

### 9.1 Required data distinctions

Keep three states separate: original prescription, suggested prescription, and actual completed performance. Accepting a suggestion creates a session-level working plan; it must not mutate the source program.

### 9.2 Persistence requirements

*   Persist drafts as users edit, with a clear and predictable save model.
*   Persist recommendation inputs and outputs sufficiently to explain past suggestions.
*   Completed set records must be idempotent under repeated taps or retries.
*   Undo must reverse the intended event without erasing unrelated drafts.
*   Corrections must update actual history while preserving original prescription and recommendation audit context.
*   Export/restore must preserve original, suggested, actual, and pending draft state where applicable.
*   Offline behavior must not depend on network access for logging or viewing already available history.

### 9.3 Resume behavior

Resume should return the user to the first eligible unlogged set according to the existing PixelGrind sequence rules. If a set is undone, resume should return to that set. Spreadsheet expansion state and typed drafts should be restored when safe and feasible.

## 10. Functional requirements

| ID | Requirement | Priority |
| :--- | :--- | :--- |
| AT-01 | Compact overview lists all exercises, progress, and suggested values | P0 |
| AT-02 | Expand/collapse exercise rows with all sets visible | P0 |
| AT-03 | Inline edit weight and reps; editing does not log | P0 |
| AT-04 | Preserve drafts across view changes, navigation, and app resume | P0 |
| AT-05 | Explicit set logging with duplicate-submit protection | P0 |
| AT-06 | Daily readiness and intended RPE setup; skippable | P1 |
| AT-07 | Generate initial explainable load/rep suggestions | P1 |
| AT-08 | Accept, edit, reject, or keep original | P1 |
| AT-09 | Capture actual set RPE and optional RIR | P1 |
| AT-10 | Reassess eligible future sets after each completed set | P1 |
| AT-11 | Manual exercise-level recalculation | P1 |
| AT-12 | Use previous + recent 3–5 session history with recency weighting | P2 |
| AT-13 | Show planned vs suggested vs actual in History | P2 |
| AT-14 | Record algorithm version and recommendation input snapshot | P2 |

## 11. User stories and acceptance criteria

| User story | Acceptance criteria |
| :--- | :--- |
| As a user, I want to scan the entire workout | All exercises and completion states are visible in compact overview; no exercise data is hidden from the overview |
| As a user, I want to expand an exercise | Expansion reveals its sets and editable fields without losing current drafts |
| As a user, I want to edit load/reps quickly | Cell edits are saved as drafts and do not create completed sets |
| As a user, I want to set today's effort | Readiness and target RPE can be selected independently; setup can be skipped |
| As a user, I want to understand suggestions | Every suggestion shows original, proposed values, and a rationale |
| As a user, I want control | Accept/edit/reject/keep-original actions are explicit; no silent changes |
| As a user, I want set-to-set guidance | After a logged set, only eligible future sets can receive a new suggestion |
| As a user, I want to recalculate | Manual recalculation is available per exercise and does not alter completed sets |
| As a user, I want reliable history | History distinguishes planned, suggested, and actual values |

### 11.1 Critical regression tests

*   Expand/collapse an exercise with partially typed values; verify no data loss.
*   Switch Guided ↔ Spreadsheet with pending drafts; verify exact values and focus/resume behavior.
*   Rapidly tap Log; verify one completed set only.
*   Force-quit during an active spreadsheet session; restore the session and drafts.
*   Undo a completed set; verify correct set sequence and no unrelated draft loss.
*   Correct a historical set; verify original prescription and recommendation audit remain unchanged.
*   Recalculate after a set; verify completed sets and manual overrides remain unchanged.
*   Reject a suggestion; verify the original or current user-selected plan remains available.
*   Export and restore a workout; verify all state distinctions survive.
*   Use feature offline; verify logging, editing, undo, and available recommendations work.

## 12. Edge cases and expected behavior

| Scenario | Expected behavior |
| :--- | :--- |
| No history for exercise | Use original prescription as baseline; gather actual performance; do not fabricate a suggestion |
| User skips readiness | Proceed using remaining inputs |
| User skips RPE after set | Keep completed reps/load; mark effort unavailable |
| RPE entered outside expected range | Validate input and offer correction; do not silently clamp |
| Manual edit after suggestion | Mark future value as user-edited; do not overwrite without explicit action |
| Exercise variation changes | Treat history as non-comparable unless mapping is explicitly supported |
| Equipment increment unavailable | Round only to a valid increment and explain; never exceed safe constraints |
| App interruption during edit | Restore latest persisted draft or clearly disclose unsaved state |
| Undo after recommendation | Undo set event and recompute eligibility without deleting recommendation audit |
| Pain/discomfort reported | Stop normal progression suggestions for that exercise and show caution |
| Contradictory or sparse history | Use conservative fallback and explain uncertainty |

## 13. Visual design and interaction guidance

*   Use clear hierarchy: workout name, progress, exercise names, set values, and actions.
*   Differentiate original, suggested, edited, and completed values through text labels as well as color.
*   Do not rely on color alone for status.
*   Use large, stable touch targets and avoid tiny spreadsheet controls.
*   Keep the most frequently edited fields reachable with minimal taps.
*   Show units consistently and make equipment increments discoverable.
*   Keep recommendation rationale short by default, with more detail available on demand.
*   Allow the user to choose Guided or Spreadsheet mode and remember the last-used view.

## 14. Metrics and validation plan

| Metric | Definition / success signal |
| :--- | :--- |
| Set logging time | Median time from opening a set row to successful log; compare Guided and Spreadsheet |
| Data loss | Zero lost entered values in interruption and navigation tests |
| Duplicate logs | Zero duplicate set records under rapid repeated input |
| Recommendation acceptance | Share of suggestions accepted or edited; interpret alongside user feedback |
| Manual override rate | Track why users edit/reject suggestions; high rate may signal poor logic or poor explanation |
| Workout completion | Compare completion and abandonment without assuming causation |
| History correctness | Planned, suggested, and actual values remain distinct after correction/undo/export/restore |
| In-gym usability | Observe one-handed use, visibility, time-to-log, and errors while phone-down behavior is simulated |

### 14.1 Validation approach

Run moderated gym-context tests with both experienced lifters and people unfamiliar with RPE. Validate spreadsheet efficiency separately from recommendation trust. Start with deterministic, conservative rules and a small internal test cohort before tuning recency weights or introducing more complex estimates.

## 15. Phased delivery plan

| Milestone | Scope | Exit criteria |
| :--- | :--- | :--- |
| M1 — Spreadsheet foundation | Compact overview, expandable exercise rows, inline draft editing, explicit logging, persistence | No-data-loss and duplicate-log gates pass; users can finish a session in either view |
| M2 — Effort data | Daily readiness/target RPE and per-set actual RPE capture | Inputs are optional, understandable, and reliably persisted |
| M3 — Initial recommendations | Explainable starting load/rep suggestions; accept/edit/reject/keep original | Recommendations respect program constraints and never silently apply |
| M4 — Dynamic + manual recalculation | After-set suggestions and exercise-level recalculation | Only eligible future sets are affected; overrides and completed sets remain intact |
| M5 — History intelligence | Previous workout + recent 3–5 sessions with recency weighting | Comparability, sparse data, and uncertainty handling validated |

## 16. Open implementation decisions

*   Exact recency weighting coefficients and recommendation formula — validate with real logs; do not hardcode arbitrary percentages now.
*   Exercise-specific adjustment bounds and rep-range policies — define by exercise category and program metadata.
*   Whether RPE is mandatory for any user segment — default to optional until usability testing supports otherwise.
*   How confidence is communicated — use plain-language evidence labels rather than a false-precision numeric score.
*   How to version recommendation outputs and migrate them alongside the existing event/history model.

## 17. Definition of done

*   All P0 spreadsheet and persistence requirements pass regression tests.
*   Original prescription, recommendation, and actual performance are independently recoverable.
*   Every recommendation is explainable and user-controlled.
*   Offline logging and resume behavior work reliably.
*   Undo, correction, export, and restore preserve state and history.
*   Gym-context usability tests show the spreadsheet mode is faster or meaningfully more convenient for its intended users.
*   Recommendation behavior has been validated against real workout examples and reviewed for conservative safety boundaries.

*End of specification · PixelGrind Adaptive Training · Version 1.0*
