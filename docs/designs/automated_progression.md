# Automated Progression Rules

*   **Author:** Jesse Ngolab
*   **Status:** **Decided** (JBN-decisions 2026-12-04): Q1 B (RPE required), Q2 to Q6 A, and the six rules in "Decisions". The pain-flag rule for the deload streak is Decided too (rule 6). Built 2026-12-08 on JBN's request ("build 6-8"), ahead of the M7 check that Q6 A named; not released. Releasing it restarts the M7 two-week check, because GuidedSetView and ProgramDetailView change. JBN asked for this design on 2026-12-04 (option D), with the progression pages of another lifting app as the reference for the mechanics.
*   **Date:** 2026-12-04
*   **Builds on:**
    *   [Effort-Aware Set Suggestions](./effort_aware_set_suggestions.md): the heavier pre-fill (§5), the pain flag (§6), readiness (§4). Built and live.
    *   [My Programs: Names, Versions and Source Files](./programs_and_versions.md): **Locked**. A program changes only by importing a new version.
    *   [Glance, Log, Put Down](./glance_log_put_down.md): the NOW card and its pre-fill.
*   **Gate:** any build that ships this changes `GuidedSetView`, a diary writer, so it restarts the M7 2-week real-use gate. Building starts after the M7 check (2027-01-01) unless JBN overrides that.
*   **Paths:** app paths are relative to `ios/WorkoutApp/WorkoutApp/`.

--------------------------------------------------------------------------------

## Overview

Today PixelLift suggests one step heavier (5 lb or 2.5 kg) for set 1 of an exercise in one case only: last time, every working set reached the top of a rep range at the same weight, every set has an RPE, and each RPE is 8 or less (`Domain/HeavierSuggestion.swift`). Otherwise it pre-fills last time's weight.

This design lets the lifter choose a progression rule per exercise in a program. The rule says when the weight goes up, by how much, and when it comes down. The reference app offers three rule types (linear, top set, rep total), an optional deload ("drop 10% after 3 failed workouts in a row"), a preview, and a way to skip the change during a workout.

JBN answered every question on 2026-12-04. The rule's result is a pre-fill that needs an RPE on every set (like Heavier v1), the program never changes, rules are kept in the diary, each rule has its own step, and a deload is optional and off by default.

## Decisions (JBN, 2026-12-04)

| Question | Decision |
| :--- | :--- |
| Q1. Up without RPE? | **B. RPE required, as Heavier v1.** A missing RPE is not evidence of an easy workout: no increase. |
| Q2. Program or pre-fill? | **A. Pre-fill only.** The imported program never changes. |
| Q3. Where is a rule kept? | **A. A diary event per program and exercise name.** It survives restarts, backup and restore, a new imported version, and a new iPhone. |
| Q4. Step per exercise? | **A. A step per rule**, default 5 lb or 2.5 kg, any multiple of 0.5. |
| Q5. Deload? | **A. Optional per rule, off by default.** 10% after 3 missed targets in a row; both settable. |
| Q6. When to build? | **A. After the M7 check, 2027-01-01.** |

**Rules that come with these decisions (JBN, 2026-12-04):**

1.  **Progression respects autoregulation.** Pain, Low readiness and an RPE above the limit each stop an increase.
2.  **A missing RPE means no increase.** The effort check never assumes a set was easy.
3.  **A deload is a suggestion.** It pre-fills like any other result and never changes the program.
4.  **A workout started with Low readiness is not a miss.** It doesn't count toward the deload streak, so a bad day isn't punished.
5.  **Pain comes before progression.** A pain flag stops an increase (as Heavier v1 today).

6.  **A pain-flagged workout is left out of the deload streak** (JBN-decision 2026-12-04). It neither adds a miss nor resets the streak, and it isn't judged for progression; the pain rules apply on their own. The streak counts consecutive eligible workouts without a pain flag.

    | Workout | Result | Deload streak |
    | :--- | :--- | :--- |
    | 1 | Missed target | 1 |
    | 2 | Missed target | 2 |
    | 3 | Pain flagged | 2 |
    | 4 | Missed target | 3 |
    | 5 | | Deload suggested |

## The Problem

*   **Lifters who don't log RPE never get a heavier suggestion.** Heavier v1 needs an RPE on every set. A lifter who skips the RPE chips keeps last time's weight forever, which is need D in the effort design ("Know when to go heavier").
*   **One rule for every exercise.** A squat at 3 × 5 and a curl at 3 × 10-12 progress differently. Heavier v1 has one step, and it only fires on rep ranges (fixed reps like 3 × 5 never fire).
*   **No way down.** Nothing reduces the weight after repeated misses. "Suggesting a lighter weight" is a recorded non-goal of the effort design (need A wasn't reported).

## Goals

*   **P1. The lifter picks a rule per exercise**, or none. With no rule, nothing changes: Heavier v1 works as today.
*   **P2. The rule's result is a pre-fill with a reason**, like Heavier v1: labelled, never silent, Log counts as acceptance, one tap restores last time's weight (effort design G5).
*   **P3. Past workouts and saved program versions never change** (My Programs, Locked).
*   **P4. The rule is a pure function** of the diary, the program and the rule, so any past suggestion can be recomputed (effort design Q6). No suggestion is stored.
*   **P5. Pain and Low readiness still hold a heavier suggestion back** (effort design G6).

## Non-Goals

*   A rule that writes new numbers into the program after each workout. See Q2.
*   Percent-of-1RM rules. Percentages aren't loads in PixelLift (JBN-decision 2026-12-02).
*   Describing a rule in words and having it generated, or a scripting language for rules.
*   Sharing or reusing a rule across programs (the reference app's saved rules). Revisit after v1.

## Already built (not part of this design's decisions)

| Part | Where | Behaviour |
| :--- | :--- | :--- |
| Heavier pre-fill | `Domain/HeavierSuggestion.swift`, `Features/Session/GuidedSetView.swift` | Set 1 only. Range `lo-hi` with `hi > lo`; every working set last time at `hi` reps, same weight; every RPE ≤ 8 (or ≤ the program's target RPE). Adds 5 lb or 2.5 kg. |
| Pain flag | `Performed.pain` | No heavier suggestion for the exercise today or in its next session. |
| Readiness | session start | Low holds back a heavier suggestion; High never adds one. |
| Program weights | core grammar, `@ 100 kg` (JBN-decision 2026-12-02) | The program's weight pre-fills the first time the lift is logged (`WeightSource.program`). |
| Write a program | `Features/Import/ProgramWriterView.swift` (2026-12-04, option B) | A form that writes program text, including one weight per exercise. |

## Design (Decided 2026-12-04)

### The rule types

Each rule reads last time's working sets of the exercise (the same "last time" as today's pre-fill) and gives one of three results: **up** (last weight + step), **same**, or **down** (deload).

| Rule | Goes up when | Example (3 × 8-10 at 100 kg) |
| :--- | :--- | :--- |
| **Linear** | Every working set reached the top of its target (top of the range, or the fixed reps) | 10, 10, 10 → 102.5 kg. 10, 10, 9 → 100 kg. |
| **Top set** | The first working set reached its top | 10, 8, 7 → 102.5 kg |
| **Rep total** | The reps of all working sets add up to at least a total the lifter sets | Total 28: 10, 9, 9 = 28 → 102.5 kg |
| **None** | Never; Heavier v1 still applies | as today |

**Deload (optional, any rule):** after N workouts in a row with no "up" and at least one set below the bottom of the range (a workout started with Low readiness doesn't count; a workout with a pain flag on the exercise neither counts nor resets the streak), suggest the last weight minus a share (default 10%, N = 3), rounded down to the step. This is the first "go lighter" behaviour, so it supersedes an effort-design non-goal (see Q5).

**Step:** default 5 lb or 2.5 kg (today's fixed step). Per-exercise steps would supersede the effort-design non-goal "Equipment increments as settings" (see Q4).

**Effort check (Q1 B):** a rule goes up only when every working set it reads has an RPE at or below the limit: 8, or the top of the program's target RPE, as Heavier v1. A missing RPE, a pain flag, or Low readiness today means no increase.

### What the lifter sees

*   **Setting a rule.** On the program, per exercise: "Progression: None / Linear / Top set / Rep total", the step, and the deload switch. The rule shows as a sentence: "Adds 2.5 kg when every set reaches 10 reps."
*   **During a workout.** Set 1's weight shows the rule's result with its reason, styled like Heavier v1: "Linear: every set reached 10 reps last time". "Use 100" restores last time's weight for this workout. Nothing is crossed out or written back: the next workout recomputes from what was logged.
*   **Preview.** Under the rule: "Next time: 102.5 kg if every set reaches 10 reps". No practice workout (the reference app has one) is needed, because nothing is written.

### How it fits Heavier v1

When an exercise has a rule, the rule replaces Heavier v1 for that exercise. Pain and Low readiness still turn an "up" into "same" (P5). With no rule, Heavier v1 runs unchanged.

## Questions (answered 2026-12-04)

Each question keeps its scenario and options for the record. JBN's answer is under each heading.

### Q1. May a rule go up without RPE?

**Decided (JBN-decision 2026-12-04): B.** RPE required, as Heavier v1. This keeps the effort design's rejection of double progression without RPE.

The effort design rejected "double progression without RPE" as an alternative: "Ignores how hard the sets were. A grinding top-rep set would trigger the same jump as an easy one." The reference app's Linear rule is that rule.

*Scenario:* last week, bench 3 × 8-10 at 100 kg: 10, 10, 10, with the last set a grind. No RPE logged.

| Option | What the app suggests | Effect |
| :--- | :--- | :--- |
| **A. RPE optional, used when present** | 102.5 kg. If RPEs were logged and any is above the limit (8, or the target), 100 kg. | Lifters without RPE get progression; lifters with RPE keep the effort check. Supersedes the rejected alternative for exercises with a rule. |
| B. RPE required, as Heavier v1 | 100 kg (no RPE, no rule result) | Keeps the effort design as is; lifters without RPE still get nothing. |
| C. RPE never used | 102.5 kg, even at RPE 10 | Simplest; drops the effort check the author asked for (need B). |

### Q2. Does the rule change the program, or only the pre-fill?

**Decided (JBN-decision 2026-12-04): A.** Pre-fill only.

The reference app writes the new numbers into the template when the workout finishes. PixelLift's program decision is Locked: editing means importing a new version, and versions are kept.

*Scenario:* 12 weeks of 3 workouts a week, 5 exercises with rules.

| Option | Program versions after 12 weeks | Effect |
| :--- | :--- | :--- |
| **A. Pre-fill only** | 1 (unchanged) | No new events, no version churn, recomputable (P4). The program keeps its starting weight; the suggestion moves on from the diary. |
| B. New version after each workout | up to 36 | Breaks the Locked decision's intent; History's version list fills with automatic versions; a backup and restore carries all of them. |

### Q3. Where is the rule kept?

**Decided (JBN-decision 2026-12-04): A.** A diary event per program and exercise name.

*Scenario:* the lifter sets "Linear, 2.5 kg" on squat, then imports an updated spreadsheet as a new version.

| Option | After the new import | Cost |
| :--- | :--- | :--- |
| **A. A diary event per program and exercise name** (new event, for example `ProgressionRuleSet`) | The rule still applies: it follows the exercise name, not the version. Backed up and restored with the diary. | One new event type. Older builds ignore it (A5 unknown-event rule). Writer change: M7 restart. |
| B. In the program text (a grammar addition such as `(+2.5 kg)`) | Lost unless the new file has it too | Core grammar change; rules typed by hand; travels with shared programs. |
| C. A phone setting | Kept on this iPhone only; lost on a new iPhone | No diary change, but not backed up. |

### Q4. Per-exercise step?

**Decided (JBN-decision 2026-12-04): A.** A step per rule. This supersedes the effort-design non-goal "Equipment increments as settings" for exercises with a rule.

*Scenario:* curls at 12.5 kg; the fixed 2.5 kg step is a 20% jump.

| Option | Effect |
| :--- | :--- |
| **A. Step per rule** (default 5 lb or 2.5 kg; any multiple of 0.5) | Supersedes the effort-design non-goal "Equipment increments as settings". |
| B. Fixed step | Keeps the non-goal; small lifts jump too much. |

### Q5. Deload?

**Decided (JBN-decision 2026-12-04): A.** Optional per rule, off by default, with the safeguards in "Decisions". This supersedes the effort-design non-goal "Suggesting a lighter weight" where the lifter turns a deload on.

*Scenario:* squat at 140 kg, three workouts in a row at 5, 4, 3 against 3 × 5.

| Option | Fourth workout | Effect |
| :--- | :--- | :--- |
| **A. Optional per rule, off by default** (10% after 3 misses, both settable) | 125 kg (140 − 14, rounded down to 2.5) | Supersedes the effort-design non-goal "Suggesting a lighter weight" for exercises where the lifter turns it on. |
| B. No deload | 140 kg | Keeps the non-goal. |

### Q6. When to build?

**Decided (JBN-decision 2026-12-04): A.** After the M7 check, 2027-01-01.

| Option | Effect |
| :--- | :--- |
| **A. After the M7 check (2027-01-01)** | No gate restart. |
| B. Now | Restarts the M7 2-week gate again (`GuidedSetView`, and a new event if Q3 A). |

## Alternatives Considered

| Alternative | Why not (proposed) |
| :--- | :--- |
| Copy the reference app's write-back to the template | Conflicts with My Programs (Locked); see Q2. |
| A rule scripting language | No user need yet; three rule types cover the reference app's built-in rules. |
| Percent-of-1RM rules | Percentages aren't loads (JBN-decision 2026-12-02). |
| Store each suggestion | Effort design Q6: recompute from the diary instead. |

## Verification (when built)

*   Unit tests per rule type and the deload, from small diaries, including pain and Low readiness.
*   A fixture per rule in the golden-diary style, with the expected suggestion for each workout.
*   A UI test: set a rule, log a workout that meets it, start the next one, see the suggestion and its reason, tap "Use" to restore.
