# PixelGrind Personal Records & Performance Progression

<!-- Converted from PixelGrind_PR_Performance_Progression_PRD.pdf (12 pages) on 2026-11-27 for review.
     The text is the PDF's, unchanged; the product is now named PixelLift.
     Conversion notes:
     - The PDF draws its mockups as styled cards. Their text is kept in fenced blocks under each mockup heading.
     - The section 9 diagram (page 8) was cut off in text extraction ("Sets · load · reps · ef",
       "Sessions · baselines ·", "Detect · preserve · rec"). Its labels are completed from Mockup 5 (page 9),
       which shows the same five boxes; the completed words are marked [completed].
     - Tables were rebuilt from extracted text; the section 12 "Priority" header was split across lines in the PDF. -->

**Product Requirements Document · Version 1.0**

A shared performance-history foundation for automatic PR recognition, workout baselines, and adaptive progression.

> **Product principle:** Every workout contributes to the user's training history. Every meaningful improvement is recognized. No achievement is lost.

*   **Document status:** Proposed requirements for product and engineering review. All sample weights, dates, exercise values, and dashboard counts in this document are illustrative, not user data.

## 1. Executive summary

PixelGrind will provide an integrated Personal Records (PR) and Performance Progression System. It will detect meaningful improvements automatically, retain a permanent history of achievements, establish exercise baselines, and use prior performance to recommend the next workout's weight and repetitions.

The system is not simply a trophy counter. It is foundational training infrastructure shared by workout logging, autoregulation, progression recommendations, analytics, and future rewards. PR detection and adaptive recommendations must use consistent, explainable performance data.

## 2. Goals and non-goals

### Goals

*   Automatically detect weight, repetition, volume, and estimated one-rep-max records.
*   Preserve each qualifying PR as a historical event; never overwrite earlier achievements.
*   Build exercise-specific baselines from completed workouts.
*   Recommend an initial target when no exercise history exists, using imported program prescriptions where available.
*   Use recent performance, rep targets, and effort/readiness context to inform future recommendations.
*   Recalculate current records when logged workout data is corrected or voided, while retaining an auditable history.

### Non-goals for the initial release

*   Social leaderboards or comparisons against other users.
*   Automatic claims that a user has achieved a safe or competition-standard lift.
*   Replacing coaching judgment or medical advice.
*   Requiring a PR to unlock progress, complete a program, or earn all rewards.

## 3. Terminology

| Term | Definition |
| :--- | :--- |
| Exercise identity | A normalized exercise plus variation/equipment attributes used to decide whether performances are comparable. |
| Performance event | A logged set or exercise result with load, repetitions, date, workout, and relevant context. |
| Baseline | A summary of the user's usable historical performance for a comparable exercise. |
| PR event | An immutable record that a performance exceeded a prior best under a defined PR category. |
| Current PR | The best valid performance currently calculated for a PR category. |
| Suggested target | A proposed load/repetition/set target for an upcoming workout; the user can accept or edit it. |

## 4. Functional requirements

### 4.1 Automatic PR detection

After a set is saved, PixelGrind evaluates the performance against the user's prior valid performances for the same comparable exercise and PR category. PR evaluation should happen automatically and should not require the user to open a separate screen.

| PR category | Detection rule | Example (illustrative) |
| :--- | :--- | :--- |
| Weight PR | Load exceeds the prior best valid load for the same exercise identity. | 400 lb → 410 lb, even if reps decrease. |
| Rep PR | Repetitions exceed the prior best at the same load (or under a clearly defined same-load comparison rule). | 200 lb × 8 → 200 lb × 10. |
| Volume PR | Exercise-session volume exceeds the previous comparable volume, calculated consistently as load × reps across included sets. | 4,000 lb → 4,500 lb. |
| Estimated 1RM PR | Estimated one-rep maximum exceeds the prior best using one consistent formula and eligible rep range. | Estimated 1RM 315 lb → 325 lb. |

PR categories are independent. A heavier set with fewer reps can be a weight PR without being a rep PR. A rep PR does not automatically imply a weight PR. The product should show which category was achieved and avoid vague messages such as "new PR" without specifying the record type.

### 4.2 Comparability and exercise identity

Records must only be compared when the exercise variation and equipment are meaningfully comparable. A barbell back squat must not automatically be compared with a Smith-machine squat. Unilateral and bilateral variants, machine models where relevant, grip/stance variants, and units should be handled explicitly in exercise identity or comparison metadata.

Unit conversions must be normalized before comparison. The original user-entered value and unit should remain available for display and audit. Bodyweight-only exercises and assisted exercises require category-specific rules before being included in load PR comparisons.

### 4.3 PR feedback during a workout

When a set qualifies for a PR, show a compact, dismissible achievement notification. It should identify the exercise, record category, new value, previous value, improvement, and date of the prior record when available. It must not block set logging or interrupt the workout flow. Avoid excessive celebration for every small volume fluctuation; consider a restrained visual hierarchy for secondary PR types.

## 5. UI mockups

### Mockup 1 — Automatic PR notification

The notification appears after the qualifying set is saved. It is celebratory but compact, and it confirms that the achievement was added to the user's history.

```text
PIXELGRIND TRAINING LOG
NEW PERSONAL RECORD
BARBELL SQUAT
410 lbs
NEW WEIGHT RECORD
Previous record      400 lbs
Improvement          +10 lbs
Previous record: Nov 17, 2026
Achievement saved to PR history
Keep training — no interruption required
```

Behavior: dismissible; does not interrupt the active workout; supports a route to view PR history; identifies the specific PR category. Example: 410 lb squat is a new weight PR compared with 400 lb.

## 6. Baselines and starting recommendations

### 6.1 Existing exercise history

When comparable history exists, the recommendation engine should use the user's recent completed performances, with more recent sessions weighted more heavily. It should consider the program's prescribed rep range, number of sets, prior successful completion, reported effort/RPE, readiness where available, and recent missed-rep or reduced-load outcomes.

Recommendations should be explainable. Example rationale: "Suggested increase based on recent successful sets at 185 lb × 8." Do not recommend a load increase solely because a calendar week has passed.

### 6.2 No prior exercise history

When an exercise has no usable baseline, use the following order: (1) imported program prescription if it includes a load and reps; (2) program target rep range and a conservative starting-load assessment if no load is prescribed; (3) user confirmation or adjustment before the first working set is logged. Never present an illustrative or guessed weight as a proven working weight.

After the first completed session, save its valid performance as the initial baseline. The recommendation should be marked as a starting suggestion, not a PR or evidence of prior strength.

### 6.3 Recommendation interaction

Display suggested weight and reps in the workout flow, with a clear source label such as "Suggested from recent performance" or "Program prescription." The user must be able to accept or edit the suggestion. A suggestion is not a command and must not overwrite the imported program or historical data.

### Mockup 2 — First-session recommendation

```text
PIXELGRIND TRAINING LOG
FIRST SESSION
BARBELL SQUAT
95 lbs × 8
ILLUSTRATIVE STARTING TARGET
Target repetitions   8
Recommended sets     3
Starting load        95 lbs
Confirm or adjust before logging.
Use program prescription when available
Otherwise assess a conservative working load
```

The sample 95 lb × 8 target is illustrative only. In production, the initial load must come from the imported prescription or a user-validated assessment.

## 7. Permanent PR history

Every PR achievement must be preserved as a distinct historical event. A new PR updates the current best for its category but does not delete, replace, or mutate the previous PR event. Users should be able to browse records by exercise and category and see the date, value, repetitions, and originating workout.

History should distinguish the current record from prior records. Users should be able to open the originating workout when available. Dates should use the user's locale and timezone. The UI should not imply that a PR was achieved on a date different from the underlying logged performance.

### Mockup 3 — Exercise PR timeline

```text
PIXELGRIND TRAINING LOG
SQUAT · PR HISTORY
Weight records · newest first
410 lbs × 3 reps     NOV 24, 2026
400 lbs × 5 reps     NOV 17, 2026
385 lbs × 5 reps     NOV 10, 2026
375 lbs × 6 reps     NOV 03, 2026
Older records remain available
New PRs never overwrite prior achievements
```

Example timeline values are illustrative. The timeline is chronological and retains each earlier record, even after a later achievement becomes current.

## 8. PR dashboard

Provide a dedicated Personal Records destination. At minimum, the dashboard should show total PR events, recent PRs, exercise name, category/value, date, and improvement relative to the previous record where meaningful. Users should be able to filter by exercise and PR category. A "current records" view and a chronological "all achievements" view may be separate tabs or filters.

### Mockup 4 — Personal Records dashboard

```text
PIXELGRIND TRAINING LOG
PERSONAL RECORDS
24 TOTAL PRs          5 NEW THIS WEEK
RECENT ACHIEVEMENTS
BARBELL SQUAT     410 lbs × 3 reps     +10 lbs
DB BENCH PRESS    40 lbs × 12 reps     +5 lbs
LAT PULLDOWN      120 lbs × 15 reps    +2 reps
Filter by exercise, date, and PR category
```

Dashboard totals must have clear definitions. For example, "Total PRs" counts qualifying PR events, not the number of exercises with a current record. "New this week" uses the user's local calendar week and should be consistent with the rest of the app.

## 9. Integration with the adaptive workout engine

PR detection and adaptive progression should share a canonical exercise-performance history. Avoid separate competing calculations or duplicated records. The shared history supplies prior sessions and baselines to the adaptive engine and receives newly logged performance events from workout logging.

```text
WORKOUT LOG          Sets · load · reps · ef[fort] [completed]
   ↓
PERFORMANCE HISTORY  Sessions · baselines · [PR events] [completed]
   ↓
PR ENGINE            Detect · preserve · rec[ognize] [completed]
   ↓
ADAPTIVE ENGINE      Evaluate · recommend
   ↓
NEXT SESSION         Suggested weight + reps

Corrections and voids trigger recalculation; historical events remain auditable.
```

**Expected loop**

1.  User logs a set or completes a workout.
2.  The app persists the performance event.
3.  PR evaluation checks the event against comparable history.
4.  A qualifying PR event is appended; current PR projections are updated.
5.  Adaptive logic evaluates recent sessions, target reps, effort/readiness context, and the program prescription.
6.  The next workout displays an updated suggested weight and rep target.
7.  The user accepts or edits the suggestion and continues training.

### Mockup 5 — Integrated performance loop

```text
PIXELGRIND TRAINING LOG
PERFORMANCE LOOP
WORKOUT LOGGING        Load · reps · sets · effort
PERFORMANCE HISTORY    Sessions · baselines · PR events
PR ENGINE              Detect and preserve achievements
ADAPTIVE ENGINE        Recommend next weight and reps
One shared source of exercise performance data
NEXT WORKOUT           Updated, explainable target
```

The flow is conceptual. Engineering may implement it through separate services/modules, but the underlying performance data and record definitions must remain consistent.

## 10. Data and lifecycle requirements

| Event / situation | Required behavior |
| :--- | :--- |
| New qualifying PR | Append a new PR event; update the current best for that category; preserve all prior PR events. |
| Workout correction | Recompute affected PR categories and current-best projections using corrected source data; preserve an audit trail of the correction. |
| Set voided | Exclude the voided set from active PR calculations and adaptive baselines; retain the original event and void/correction history according to the app's audit model. |
| Workout deleted or invalidated | Recalculate affected exercise records and recommendations; do not leave a stale current PR. |
| Exercise variation changed | Do not silently merge incomparable records. Require an explicit mapping or treat it as a distinct exercise identity. |
| Unit preference changed | Convert for comparison/display without changing the underlying measurement meaning. |
| Imported program has no load | Use rep target plus a user-confirmed starting-load process; do not fabricate a known baseline. |

## 11. Business rules and edge cases

*   Compare against the user's best valid performance for that category, not automatically against the previous calendar week. This supports missed sessions, irregular schedules, and program rotations.
*   A PR is earned from completed, saved performance data, not from an uncommitted field value.
*   Warm-up sets should be excluded from working-set PRs unless the user explicitly configures otherwise. The product must define whether warm-up sets can qualify for absolute weight records; recommended default is to exclude them from workout progression and rep/volume records, while any all-time load record policy should be explicit.
*   Failed or incomplete sets must not be counted as completed reps. If the user logs partial reps, the app needs an explicit representation before those can be compared.
*   Bodyweight, assisted, and band-resisted exercises need separate calculation rules; do not treat unknown assistance or resistance as a directly comparable external load.
*   Duplicate set saves must not create duplicate PR events. Idempotency should be based on the source performance event.
*   Changing the user's exercise name or display label must not break the stable exercise identity.
*   A recommendation should be bounded by sensible load increments and the exercise's available equipment increments. The user remains in control.

## 12. Suggested implementation priorities

| Priority | Capability | Reason |
| :--- | :--- | :--- |
| P0 | Canonical exercise performance history and baseline tracking | Required foundation for PRs and progression. |
| P0 | Automatic weight and rep PR detection | Core user-facing value. |
| P0 | Permanent PR event history and current-record calculation | Prevents loss of achievements and supports auditability. |
| P0 | Initial recommendations when no baseline exists | Supports new programs and first-time exercises. |
| P1 | Adaptive recommendations using recent performance and effort | Builds on reliable history. |
| P1 | In-workout PR notification and PR dashboard | Makes achievements visible and useful. |
| P2 | PR milestones integrated with trophies/character unlocks | Adds motivation without making progression dependent on rewards. |

## 13. Acceptance criteria

The release is acceptable when all of the following can be demonstrated:

1.  A heavier valid set than the prior best creates a weight PR even when repetitions are lower.
2.  More reps at the same load creates a rep PR without falsely creating a weight PR.
3.  Higher qualifying exercise volume creates a volume PR under the defined calculation rule.
4.  A qualifying estimated 1RM improvement creates an estimated 1RM PR using the same formula and eligibility rules as historical comparisons.
5.  Every new PR is visible in history and prior PRs remain unchanged and accessible.
6.  The dashboard identifies recent achievements and current records accurately.
7.  A new exercise uses the imported program prescription when present; otherwise it asks the user to validate a starting load and does not invent a baseline.
8.  Existing exercise history can inform suggested weight and reps, with a concise rationale and editable values.
9.  Correcting or voiding a set recalculates current records and excludes invalid data without silently erasing the audit trail.
10. Incomparable variations are not merged automatically.
11. Duplicate saves do not create duplicate PR events.
12. A PR notification does not block workout logging or require a navigation detour.

## 14. Open product decisions

| Decision | Recommended default for initial release |
| :--- | :--- |
| What counts as a PR? | Track weight, reps, volume, and estimated 1RM as independent categories. |
| Calendar week vs prior performance | Compare against the best valid historical performance; use recent sessions for recommendation context. |
| Initial weight with no history | Prefer imported program load; otherwise require user validation of a conservative starting assessment. |
| Warm-up sets | Exclude from progression and rep/volume PRs by default; define absolute-load handling explicitly. |
| Estimated 1RM formula | Select one formula and supported rep range; apply consistently to all historical and future calculations. |
| Exercise variation matching | Use stable exercise identity plus variation/equipment metadata; no silent cross-variation comparisons. |
| Correction policy | Keep source event/audit history; recalculate derived current records from valid source data. |

## 15. Product principle and future opportunities

The PR system should recognize more than heavier weights. Consistent training, additional repetitions, improved volume, and stronger estimated capacity can all represent meaningful progress. Future trophy and character-unlock rewards can build on these achievements, but rewards should not encourage unsafe attempts or make a user feel unsuccessful when they maintain load, recover, or train within a prescribed effort target.

> **Guiding principle:** Every workout contributes to the user's training history, every meaningful improvement is recognized, and no achievement is lost.

*End of document · PixelGrind PR & Performance Progression System · Version 1.0*
