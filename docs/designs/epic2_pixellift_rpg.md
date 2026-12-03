# Epic 2: PixelLift RPG (Habit Layer, Game Skin and Vitality)

* **Author:** Jesse Ngolab
* **Date:** 2026-12-02
* **Status:** Started. Only E2.0 (documents and design aids) may run now. Every later milestone is Blocked until the gates below pass.
* **Designs this epic builds:**
    * [pixellift_rpg_concepts.md](pixellift_rpg_concepts.md) ("the brief"): habit layer, XP and levels, class, stance, share card, engine.
    * [pixellift_rpg_amendment_1.md](pixellift_rpg_amendment_1.md) ("the amendment"): vitality, journeys and Legacy, job tiers, injury, game off and on, Character tab.
* **Builds on:** [Epic 1](epic1_import_and_offline_logging.md) (diary and events) and [Epic 1b](epic1b_aws_backup.md) (backup and restore, which carry the new events unchanged).
* **Review record:** [docs/reviews/rpg_spec/](../reviews/rpg_spec/consolidated_review_report.md).

This file is the work plan. It does not repeat the designs. Where it seems to disagree with them, the designs win, and this file is corrected.

## Statuses

Every item has exactly one status. No item moves to another status without a JBN-decision.

| Tag | Meaning |
| :--- | :--- |
| **[Decided]** | The author chose it. |
| **[Proposed]** | Suggested; needs the author's confirmation, usually in R0b. |
| **[Open]** | Unanswered. |
| **[Blocked: gate]** | Allowed by the design, but its build waits for the named gate. |

## Gates

| Gate | What it blocks | Clears when |
| :--- | :--- | :--- |
| **G-M7** | Any change to protected code: `Storage/`, `core/`, `ffi/` and diary-writer files (Epic 1b glossary). This covers the new events and the Rust scorer. | The Epic 1b M7 check passes. The author checks on 2027-01-01. |
| **G-1b** | Any TestFlight build containing Epic 2 work (JBN-decision 2026-12-02: no TestFlight until Epic 1b is finished). The brief also orders the build: Epic 1, Epic 1b, then PixelLift (OQ-ORDER). | Epic 1b is finished: M7, the rollback drill and the tester list. |
| **G-R0b** | Shipping any rule whose numbers are [Proposed] or [Open], including the XP deduction (amendment Open question 1). | The author confirms the R0b rules spec. |
| **G-SUCCESS** | The permanent-death release. | The brief's OQ-SUCCESS test passes (amendment, Staging). |

## Milestones

### E2.0: Documents and design aids (now; no gate)

Nothing here touches app, `core/` or `ffi/` code.

| # | Work | Status |
| :--- | :--- | :--- |
| E2.0.1 | This epic plan. | Done 2026-12-02 |
| E2.0.2 | Event shapes written into the Epic 1 design as round 4 amendments: A15 revised (`GameEnabled` on every switch-on), A16 `GameDisabled`, A17 `JourneyStarted`. Documentation only (amendment, Engine changes). | Done 2026-12-02 |
| E2.0.3 | `tools/rpg-vitality-sim/`: a standalone Rust crate (outside the root workspace, so not protected code) that simulates the proposed vitality rule across P = 2-6, adherence levels and window lengths. Its first results are under "R0b findings". When the scorer lands in E2.1, the tool must call the scorer's vitality function instead of its own copy. | Done 2026-12-02 |
| E2.0.4 | Draft the R0b rules spec (`docs/designs/pixellift_r0b_rules.md`). It covers every number the brief and the amendment leave to R0b: quota, XP table, XP deduction, vitality formula, tier thresholds, class rules, notification rules, the success test. Every number stays [Proposed] until the author confirms it. | R0b-Q1 to Q8 Decided 2026-12-02 (JBN-decision). Open: R0b-Q9 (preview level), Q10 (success-test baseline), Q11 (confirm the numbers the golden diaries use), and the Beat, activity, class and notification numbers |
| E2.0.5 | Golden diary specifications: the scenarios from the amendment's Tests section, written as plain descriptions plus expected results. They become JSON fixtures in `fixtures/events/` in E2.1. | Done 2026-12-02 ([pixellift_golden_diaries.md](pixellift_golden_diaries.md)): G1 to G14 and Q-G1 to Q-G10 Decided (JBN-decision). The JSON fixtures wait for E2.1 (Blocked: G-M7) |

### E2.1: Events and scorer skeleton [Blocked: G-M7]

* **Events:** add A10 `PlannedWeekdaysSet`, A14 `PauseStarted`/`PauseEnded`, A15 `GameEnabled`, A16 `GameDisabled` and A17 `JourneyStarted` to the diary. Each round-trips through export, restore and backup. No SwiftData schema migration (Epic 1b G8).
* **Scorer:** `score_diary(diary_json, rules_version)` in Rust `core`, exposed through `ffi`. It starts with XP and levels only and must produce the same numbers as the shipped Swift `XPPreview`, proven by a test.
* **Golden diaries:** the E2.0.5 scenarios become JSON fixtures in `fixtures/events/`, shared by Rust and Swift tests.
* **Exit:** all events round-trip; the scorer matches `XPPreview` on every fixture; one year of events scores in under 300 ms on the phone.

### E2.2: R1, habit layer, XP and vitality [Blocked: G-M7, G-R0b]

* The brief's habit layer: weekly quota, comeback bonus, the three notification kinds, Sunday recap and learned nudge (`plan_notifications` in `core`).
* XP and levels from the scorer, replacing `XPPreview`, with the receipt after Finish and the Home card.
* Vitality states with the Dying floor at 1 (no permanent death yet).
* Pause (A14) and game off and on (A15, A16).
* The weekly XP deduction joins R1 only if R0b has answered amendment Open question 1. Otherwise it stays out.
* **Exit:**
    * every golden diary passes;
    * the pause and off/on intervals leave no trace in vitality;
    * correction and undo tests pass;
    * partial-week and timezone boundary tests pass;
    * the single-penalty property test passes;
    * nothing changes on the NOW logging screen.

### E2.3: R2, class, tiers and the Character tab [Blocked: G-M7, G-R0b]

* The class from the brief's classifier (reachable classes built, the rest as "???").
* Job tiers Jobless → Starter → Advanced → Master, upgrading automatically.
* The Character tab with the Legacy section (amendment R12), the share card, the stance label and "Explain my class".
* Art: base sprite in 8 facing directions plus reachable job appearances; no Level 20 or 30 evolutions (amendment R8).

### E2.4: Permanent-death release [Blocked: G-SUCCESS]

* Vitality may reach 0. Death is derived and becomes final only at the next `JourneyStarted`.
* Legacy shows closed journeys.
* The brief's R3 items (remaining classes, unlocks) follow the same gate.

## R0b findings so far

From `cargo run --manifest-path tools/rpg-vitality-sim/Cargo.toml -- 4 6 8`. The formula is the amendment's: vitality = 100 × the mean of min(1, sessions / target) over the last N counted weeks. Everything below is input for amendment Open question 4. None of it is decided.

1. **Death takes exactly N empty weeks, on every program.** From full health, a user who stops completely reaches 0 after N weeks and Dying one or two weeks earlier. P does not change this, which fixes the PDF's 2-day versus 6-day unfairness.

   | Window N | Weeks to Dying | Weeks to Dead | One empty week: lowest |
   | :--- | :--- | :--- | :--- |
   | 4 | 3 | 4 | 75 (Wounded) |
   | 6 | 5 | 6 | 83 (Healthy) |
   | 8 | 6 | 8 | 88 (Healthy) |

2. **The target matters more than N.** With target = P, a user who completes 75% of the plan stays Wounded for good (60-75), which is a warning they can never clear. With target = ceil(P/2), anyone at 75% or more stays Healthy. A user at 25% never dies; they settle around Critical (38-50).
3. **Odd P is uneven under ceil(P/2).** At 50% adherence, P = 3 settles at 75 (Wounded) and P = 5 at 83, while even P stays at 100. The sim now also runs an unrounded P/2 target: at 50%, P = 3 settles at 83 and P = 5 at 90, both Healthy. The R0b spec recommends it (R0b-Q1).
4. **A new journey must start with a full window.** Without that, one empty first week puts a new character at 0. The sim pads missing weeks as full. R0b should state this rule.
5. **N against Pause and the gap alerts.** Pause is capped at 3 weeks. With N = 4, an injured user who does not start a pause dies in 4 weeks, which is close to the brief's 21-day gap alert. N = 6 gives a week of margin past the third gap alert.

## Open questions

These are the amendment's open questions, in the order this epic needs them.

1. **Vitality target and window** (amendment Open question 4). Needed for E2.0.4. The findings above narrow it to target ceil(P/2) or an unrounded P/2, and N = 4-8.
2. **XP deduction** amount, floor and level loss (amendment Open question 1). Needed before E2.2 can include the deduction.
3. **Tier thresholds** (amendment Open question 5). Needed for E2.3.
4. **Deload weeks** (amendment Open question 3). Needed for E2.2.
5. **Injury alternatives in future** (amendment Open question 2). Not needed for any milestone here.

## Not in this epic

* Multiplayer, Bard, sync and server push (brief non-goals).
* App-suggested injury alternatives (amendment, JBN-decision D4).
* Attributes. Their removal is [Proposed] in the amendment, and nothing in this epic builds them.
* Level 20 and Level 30 evolutions (amendment R8).
