# Review answers: PR & Performance Progression PRD

*   **Target:** `docs/PR Progression/pr_progression_prd.md`, converted from the PDF.
*   **Full detail:** [consolidated_review_report.md](consolidated_review_report.md). Action items are A1-A24.

## How to answer

Write a letter, **Accept** (take the recommended option), **Discuss**, or your own words after each **Answer:** line. You can also reply in chat. The fastest form is: "Q1: …. Accept all others."

**Q1 is the only one without a recommendation.** Q1-Q3 decide the scope; the rest only matter for what stays in.

---

## Scope

### Q1. What do you want from records, and when? (A2)

Today the app shows no records. The PixelLift game design already plans them: "beats" (last time, 6-week best, best ever), shown in the XP receipt after Finish, arriving with the game skin.

Which have you actually wanted? Pick any number:
*   **A.** To see my best ever for an exercise (for example "Bench: best 140 × 8, Nov 24").
*   **B.** To be told after a workout that I set a record.
*   **C.** To be told the moment I log the set.
*   **D.** A dashboard with totals ("24 PRs, 5 this week").
*   **E.** Records feeding the weight suggestions.
*   **F.** Nothing yet; this can wait for the PixelLift game skin.

What your answer does:
*   **A and B** fit the recommended v0.
*   **C** reverses the "nothing on the logging screen" decision.
*   **D** brings back the dashboard.
*   **E** becomes an input to consider at the effort-aware v1 gate.
*   **F** means no design now.

**Answer:** A, B (the JBN-decision, 2026-11-28)

### Q2. How do PRs relate to the PixelLift "beat" rule? (A3)

PixelLift already defines a record: "beats the best ever", per exercise and set position, within 0.5 kg, shown only after Finish. The PRD defines a second system: four categories, per exercise, with a notification as you log.

**Example:** you bench 140 × 8 on set 2, your best ever at that position.
*   Under **A**, the after-Finish receipt says "New record: Bench 140 × 8", and the Bench record list adds the entry. Nothing pops up during the set.
*   Under **B**, a card pops up right after Log saying "New weight record". The XP receipt must then agree with it, under the PRD's rules.

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. PRs are beat's "best ever" tier, shown outside the game skin** | One definition of "record", shared later by the XP scorer | No mid-workout celebration |
| B. PRs replace beat's rules (a Supersedes section) | The PRD's categories and notification | Two decided rules reversed; the XP receipt redesigned to match |

**Recommended:** A.

**Answer:** Accept (recommended option)

### Q3. The recommendation half (A1)

Sections 6 and 9 specify weight suggestions: recency weighting, readiness, prescribed loads, a "starting-load assessment". Your approved effort-aware design already owns suggestions, and settled them differently: last time only, one fixed step, readiness in v1.

| Option | What happens |
| :--- | :--- |
| **A. Cut it; one line points to the effort-aware design. The PR part is written as a new short design** | No conflicting suggestion specs; the converted PRD stays as source material |
| B. Keep it and reconcile with the effort-aware design | Two documents to keep in step; reopens the v1 data gate |

**Recommended:** A.

**Answer:** Accept (recommended option)

---

## The record feature (only if records stay in scope)

### Q4. Stored PR events vs. computed from the diary (A4)

**Example:** you log 410 lb on squat, a record. Next day you notice it was 400, and correct it.
*   Under **A**, the record list simply recomputes: 400 is checked against your past sets, and 410 is no longer shown.
*   Under **B**, a stored "410 PR" event must be retracted, a later set might become a record that was never stored, and existing history needs a backfill when the feature ships.

| Option | Storage | Cost |
| :--- | :--- | :--- |
| **A. Computed from the diary on every read (like the XP preview)** | None; no schema change, no backfill | A celebrated record can disappear after a correction (honest); compute time grows with history (measure first) |
| B. Stored, immutable PR events (as in the PRD) | New event types | Retraction rules, backfill, a migration, schema and backup changes |

**Recommended:** A.

**Answer:** Accept (recommended option)

### Q5. Which records? (A7)

| Option | Categories | Note |
| :--- | :--- | :--- |
| **A. Weight PR (heavier than ever) + rep PR (more reps at the same or higher weight)** | 2 | Uses beat's comparison, within 0.5 kg |
| B. Plus volume (load × reps for the session) | 3 | Noisy, and adding a set to the program fakes a "PR" |
| C. Plus estimated 1RM | 4 | Already rejected: unreliable at 12-15 reps |

**Recommended:** A.

**Answer:** Accept (recommended option)

### Q6. Where records show (A8)

| Option | What you see |
| :--- | :--- |
| **A. In the after-Finish summary, and a record list per exercise (reached from History)** | Nothing new on the logging screen |
| B. A, plus "Best: 140 × 8" next to "From last time" on the set card | Information while choosing the weight; touches the logging screen (check against the PixelLift rule) |
| C. A, plus a pop-up card the moment you log a record | Reverses "nothing on the logging screen"; needs Undo handling |
| D. A, plus a PR dashboard tab | A new screen with totals and filters |

**Recommended:** A. B is a reasonable small add if you'd use it mid-set.

**Answer:** Accept (recommended option)

### Q7. Your first time doing an exercise (A9)

**Example:** day one of a new program, you squat 135 × 8.

| Option | What happens |
| :--- | :--- |
| **A. The first session sets the reference; records start from the next one** | No flood of "PRs" in week one |
| B. The first session counts as records | Every exercise "PRs" on day one; inflated counts |

Warm-up, skipped, voided and blank-weight sets never count, under either option. That's the same filter the "From last time" weight already uses.

**Recommended:** A.

**Answer:** Accept (recommended option)

### Q8. When are two exercises the same? (A10)

| Option | Rule | Cost |
| :--- | :--- | :--- |
| **A. The same exercise name** (as "From last time" works today) | "Smith squat" and "Back squat" stay separate because the program names them differently | Renaming an exercise in a new program version starts a new record list |
| B. An exercise identity with variation and equipment data (as in the PRD) | Handles renames and mappings | A schema change, a mapping screen, a migration |

**Recommended:** A.

**Answer:** Accept (recommended option)

### Q9. Where the record rule is built (A12)

The PixelLift beat scorer is planned in the Rust core, later.

| Option | What happens |
| :--- | :--- |
| **A. A small Swift function after the M5 gate, replaced by the core beat scorer later; both share one test diary so they must agree** | Records sooner; a little throwaway code |
| B. Wait, and build it once in the Rust core with PixelLift R0b | No duplication; records arrive with the game skin |

**Recommended:** A if your Q1 answer includes A or B. B if it's F.

**Answer:** Accept (recommended: A, since the Q1 answer includes A and B). Note: the design's section 9 says it follows the game-skin sequencing; see gap 6 below.

### Q10. Checking for a typo before showing a record (A17)

**Example:** you type 1350 instead of 135.
*   Under **A**, the record list shows 1350 until you correct the set in History, which recomputes it.
*   Under **B**, the app asks "1,350 lb — is that right?" first.

| Option | What happens |
| :--- | :--- |
| **A. No check in v0; correcting the set fixes the record (listed as a risk)** | Nothing new on the logging screen |
| B. A confirmation prompt on big jumps | A threshold to tune, and a prompt while logging |

**Recommended:** A.

**Answer:** Accept (recommended option)

---

## Applied without asking (tell me if you object)

*   **Units:** compared in one unit within 0.5 kg, the same as beat.
*   **Undo:** an undone set simply drops out of the records.
*   **Dates:** shown the way History shows them today.
*   **Name:** the new document says PixelLift. The PDF stays as source material.
*   **Structure:** the new document follows the effort-aware design's structure (goals with checks, a decisions table, a short terms list), with Alternatives (3-4 rows), Risks (at most 4 rows), a parts table and 4 NFR lines.
*   **Timing:** everything ships after the M5 gate (about 2026-12-08).

---

## The author's design (2026-11-28)

[`docs/designs/personal_records_v0.md`](../../designs/personal_records_v0.md), converted from `PixelLift_Personal_Records_v0_Design.pdf`. The author asked to merge it and learn from real use.

## Check of the author's design against these answers (open points for the next revision)

| # | Gap | Where | Accepted answer | Proposed one-line fix |
| :--- | :--- | :--- | :--- | :--- |
| 1 | **Comparability.** The design relies on a "stable exercise identity and existing variation/equipment distinctions". The app has neither: history is keyed by exercise name (`EventStore.lastTime`). | §4 rules, §8 risk 1, AC 9 | Q8 A: the same exercise name | "Comparable = same exercise name; a renamed exercise starts a new record list (known limit)." |
| 2 | **Per exercise vs. per set position.** The beat rule's best ever is per set position (`pixellift_rpg_concepts.md:304`); the design's records are per exercise. | §3, §4 | Q2 A: records are beat's best-ever tier | State which: for example "the record list is per exercise; the beat callout uses beat's per-position rule". |
| 3 | **Same-load tolerance.** "At the same load" has no tolerance, so a kg/lb conversion can create or miss a rep record (100 kg = 220.46 lb). | §4 rep record, AC 2 | Applied without asking: within 0.5 kg, as beat | "Same load = within 0.5 kg after conversion." |
| 4 | **First performance.** Not stated whether a first session sets records. | §4 | Q7 A: the first session sets the reference | "The first comparable session sets the reference and is not a record." |
| 5 | **Eligibility wording.** "Failed sets" don't exist in the diary (statuses are done and skipped); blank-weight and bodyweight sets aren't mentioned. | §4 rules, §8 risk 5 | Q7 note: same filter as `lastTime` | "Eligible = done, not voided, not a warm-up, with a weight and reps." |
| 6 | **When it ships.** §9 and the decision log say "ship after M5, with the later PixelLift game-skin work"; §6 and AC 4 rely on "the existing beats area", which isn't built yet (Finish returns to Home today). | §6, §9, AC 4, decision log | Q9 A: a small Swift function after the gate | Pick one: ship right after M5 with a minimal after-Finish summary (Q9 A), or ship with the game skin (Q9 B). |

## Version 0.2 (2026-11-28): the six gaps resolved

The author's revision, [`PixelLift_Personal_Records_v0_2_Revised.pdf`](../../PR%20Progression/PixelLift_Personal_Records_v0_2_Revised.pdf), is now the text of [`docs/designs/personal_records_v0.md`](../../designs/personal_records_v0.md).

| Gap | v0.2 decision |
| :--- | :--- |
| 1. Comparability | Exact same exercise name; a stated limitation |
| 2. Per exercise vs. per set position | Records are per exercise; beats stay per set position (§3) |
| 3. Same-load tolerance | Within 0.5 kg, inclusive, after normalizing to kg (rep records) |
| 4. First session | Reference only, not a record |
| 5. Eligibility | Done sets with a nonblank weight; skipped and blank-weight sets excluded; no "failed" status |
| 6. When it ships | A standalone record view right after M5; integration with the beats summary follows later |

### Remaining notes on v0.2 (for the next revision or for implementation)

1.  **Warm-ups and voided sets aren't excluded by the eligibility wording.** §4 and AC 7 say "only done sets with nonblank weight". Version 0.1 excluded warm-ups, and the existing `lastTime` filter excludes warm-ups and voided sets. Proposed: "Only done, non-voided, non-warm-up sets with a nonblank weight and reps are eligible."
2.  **The weight record has no unit tolerance.** The 0.5 kg tolerance applies only to rep records. A set logged as 220.5 lb converts to 100.02 kg, which "beats" a 100 kg best by 0.02 kg: a phantom weight record from rounding alone. Proposed: "A weight record must exceed the prior best by more than 0.5 kg after normalization", which matches the beat rule's tolerance.

### The two remaining notes resolved (JBN-decision, 2026-11-28)

1.  **Eligibility:** Done, nonblank weight, not a warm-up, not voided. Skipped sets are excluded.
2.  **Weight-record tolerance:** the new weight must be more than the previous best plus 0.5 kg, after normalizing to kg. Exactly 0.5 kg doesn't qualify. Both thresholds apply the same way in lb and kg.

Both are now in `docs/designs/personal_records_v0.md` (§4, §8, §10 items 3, 7 and 12, §11, and the final rule). No open review points remain.
