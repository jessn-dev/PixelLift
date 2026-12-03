# PixelLift RPG, Amendment 1: Vitality, Journeys and Job Tiers

* **Author:** Jesse Ngolab
* **Date:** 2026-12-02
* **Status:** Draft amendment to [pixellift_rpg_concepts.md](pixellift_rpg_concepts.md) ("the brief")
* **Sources:** `docs/PixelLift_RPG_Design_Specification.pdf` (v1.0 proposal), its EGM review in [docs/reviews/rpg_spec/](../reviews/rpg_spec/consolidated_review_report.md), and the author's answers to that review (`docs/reviews/rpg_spec/RPG_Spec_Review_Answered.docx`, 2026-12-02).

The brief stays the source of truth. This amendment changes only what its Supersedes table lists and adds the mechanics below. Where the two disagree on a listed item, this file wins. Every other part of the brief is unchanged.

Every item carries exactly one of four statuses. No item moves from one status to another without the author's explicit decision.

| Tag | Meaning |
| :--- | :--- |
| **[Decided]** | The author chose it (JBN-decisions D1-D7, R8 and R12 from the 2026-12-02 review). |
| **[Proposed]** | A reviewer or Claude suggested it. It needs the author's confirmation, usually in R0b (the rules spec). |
| **[Open]** | A question still unanswered. Listed under "Open questions". |
| **[Blocked: gate]** | Decided or allowed in the design, but its implementation waits for a release gate. Permission to write the design is not permission to ship the code. |

The PDF spec is not a source of record. It stays as a visual reference only.

## Problem and hypothesis

The problem is the brief's: stop a repeat of the author's 2024 lapse (brief, Overview).

The brief's habit layer answers it with reminders and rewards. It never punishes. This amendment adds a consequence for sustained absence: a character whose vitality declines and who can eventually die.

**Hypothesis** [Proposed]: a visible, recoverable decline raises adherence more than the habit layer alone.

**Test:** the brief's strict success test (OQ-SUCCESS), measured outside the RPG rules. Permanent death is released only if the test passes (see Staging).

## Supersedes

| # | Brief item | Replaced by | Reason | Tag |
| :--- | :--- | :--- | :--- | :--- |
| S1 | Ideal Final Result: the app "never punishes a missed day". Alternatives: daily streaks rejected because "nothing decays". | Vitality declines with weekly shortfall. A single bad week heals; sustained absence leads to Dying and, after the release gate, death. | The author wants absence to have a consequence (PDF spec, D2, D3). Weekly settlement, not daily, keeps it from being a streak. | Decided |
| S2 | G2: XP is "never reduced because of time". Non-goal: "XP penalties". OQ-RULES-CHANGE: "XP never drops for missed days". | A modest, explicit XP deduction for a week's shortfall, charged once per settled week. | D5: a missed workout should have both a vitality loss and an XP loss. | Decided (D5, JBN-decision 2026-12-02): a shortfall costs XP. Amount, floor and level rule Decided in R0b (Q5, Q6, JBN-decision 2026-12-02); see "XP deduction". Ships with the R1 scorer (Blocked: G-M7). |
| S3 | Non-goal: "Stored RPG data or XP events in the diary". | Still true for derived state. Two new user-intent events are added: `JourneyStarted` and `GameDisabled`. They follow the A14/A15 pattern. | A journey start and a game-off period are user intent, which the scorer cannot compute. | Decided (D3, D7); implementation Blocked: M7 gate (see "Engine changes") |
| S4 | OQ-START-LEVEL: switching the game off and on "does not reset" it. A15 records only `GameEnabled`. | Unchanged, plus: time with the game off is left out of vitality. | D7: an off period must not count against the character. | Decided |
| S5 | Alternatives: "A class or stance that changes with attendance" was rejected, because training less must never look like a demotion. | Class and job tier still never drop for attendance. Vitality is the one attendance signal that declines. | The author accepted decline (S1) but kept the job derived from training (D6). | Decided |
| S6 | Brief: game content appears only on Home and after Finish. | A top-level **Character** tab beside Home, History and Programs. Legacy lives inside Character. Nothing changes on the NOW logging screen. | R12. | Decided |

These items from the PDF spec are **not adopted**, and the brief's version stands:
* Level 0. Start stays at level 1, and "Jobless" is a label, not a level.
* The 50-XP-per-workout table. The brief's XP table and the shipped `XPPreview` stand.
* A stored `Character` / `CharacterEvent` ledger.
* Per-workout misses with a 24-hour grace period.
* Unlimited recovery mode.
* Manual job choice.
* Offline sync.

## Mechanics

### Vitality [Decided: weekly shortfall; Proposed: formula and numbers]

* **Input:** gym sessions against P, per local ISO week (the brief's glossary terms).
* **Which weeks count:** only weeks that are settled (the week has ended), unpaused, and inside a game-on period.
* **What counts:** a session moved from Monday to Tuesday counts if it lands in the same week. Rest days never count against the user [Decided].
* **Partial first week** [Decided]: not assessed. The window starts with the first complete ISO week after the game is switched on.
* **Formula** [Proposed]: vitality = 100 × the mean of min(1, sessions / target) over the last N counted weeks.
    * Target and N [Decided in R0b, JBN-decision 2026-12-02]: target P/2, not rounded (R0b-Q1); N = 6 counted weeks (R0b-Q2).
    * Consequence: one empty week costs the same on every program, heals as it leaves the window, and needs no calendar, rescheduling or grace timer.
* **Deload weeks** [Decided in R0b-Q8, JBN-decision 2026-12-02]: no deload rule in v1. Vitality counts sessions, not load, so a normal deload week scores in full. This replaces the earlier proposal that a program marks deload weeks (Open question 3, now answered).
* **States** [Proposed]: Healthy 76-100, Wounded 51-75, Critical 26-50, Dying 1-25, Dead 0. Each state is shown with words and an icon, never by colour or animation alone.
* **Before the permanent-death release:** vitality stops at 1 (Dying) and recovers as the user trains [Decided: D3].

### XP deduction [Decided]

**Decided (D5, JBN-decision 2026-12-02):** a week's shortfall costs XP as well as vitality. The amount, the floor and the level rule were decided in R0b (Q5, Q6, JBN-decision 2026-12-02). R0b holds the numbers; this table only records the status.

| Rule | Status |
| :--- | :--- |
| A shortfall costs XP as well as vitality | Decided (D5) |
| One penalty per weekly shortfall: never per missed day, never charged again in a later week | Decided |
| The deduction amount | Decided: 10 XP per missed session, counted against P (R0b-Q5) |
| The minimum XP floor | Decided: never below 0 XP (R0b-Q6) |
| Whether a deduction can lower the character's level (the brief allows level drops only for rules changes and corrections) | Decided: never (R0b-Q6) |
| XP debt | Decided: not used (R0b-Q6) |

* **Release rule** [Decided]: the deduction ships with the R1 scorer. R0b has confirmed the amount, the floor and the level-loss behaviour; the code is Blocked: G-M7.
* It shows in "Explain my XP" with its real reason, per OQ-RULES-CHANGE wording ("Week of 12 Jan: 1 of 3 sessions. −30 XP.") [Proposed].
* XP debt is the fallback only if visible subtraction proves unworkable [Proposed].
* The shipped `XPPreview` on Home has no deductions. It changes only when R0b replaces it.

### Death, journeys and Legacy [Decided]

* Everything stays derived: `progress = score(diary, rules_version)`.
* A **journey** is the span of diary events from one `JourneyStarted { at }` to the next. The first journey starts at `GameEnabled`.
* **Death** is derived: vitality reaches 0 after the permanent-death release.
    * It becomes final only when the user starts a new journey.
    * Until then, a diary correction that lifts vitality above 0 restores the character. This covers bugs and data errors as well as real mistakes.
* **Legacy** is the score of each closed journey's diary slice. It shows the past character's level, class and dates. It is never stored separately.
* Workout records, PRs and history are never deleted by death [Decided].
* **Honesty:** permanence depends on the user's honesty. Restoring an older export, or logging fake workouts, defeats it. No phone-only app can prevent that, and this amendment does not try to.

### Injury [Decided: Pause with a 3-week cap, plus user-managed alternative training]

* **User-managed alternatives:**
    * The user decides which alternative exercises they can safely do.
    * The user logs their own alternative workout, as a free session or a program session.
    * An alternative session counts toward the week's total like any session.
* **No recommendations for now** [Decided]: PixelLift does not suggest alternative exercises. It has no exercise-to-body-area mapping, and a suggestion could read as medical advice.
* **Never** encourage training through pain. The app does not diagnose and does not prescribe rehabilitation.
* **If the user cannot train at all:** they start the brief's Pause (OQ-PAUSE, A14). It is capped at 3 weeks; after that, another pause must be started explicitly. Paused weeks are left out of vitality.
* **Dropped from the PDF spec:**
    * unlimited recovery mode;
    * recovery check-ins;
    * an approval flow with no owner;
    * a separate Recovery screen. A Pause banner on Home is enough.

### Jobs and tiers [Decided: derived, never chosen; Proposed: thresholds]

* **Tiers:** Jobless → Starter → Advanced → Master. A tier upgrades automatically when its threshold is met.
* **Job family:** the brief's classifier, with its priority list and hysteresis, decides the family from logged training. The user never picks it.
* **Thresholds** [Decided in R0b-Q7, JBN-decision 2026-12-02]: Starter on leaving Squire, Advanced at level 20, Master at level 35. The PDF's "qualifying weeks" gate is dropped.
* **Jobless** [Decided with R0b-Q7]: the classifier's Squire period, before 8 gym sessions. Starter appears at the weekly review after the 8th gym session (Q-G7).
* **Attributes** (Strength, Endurance, Mobility from the PDF) [Proposed: cut]. This is a separate proposal, not part of D6, and the author has not decided it. The reason: the PDF gives the three stats no rules, and they gate nothing. The class card already explains how the user trains.

### Game off and on [Decided]

* `GameDisabled { at }` is written when the user turns the RPG off. `GameEnabled { at }` is written again when they turn it back on.
* Time between the two is left out of vitality and cannot cause decline or death.
* Turning the game back on resumes the same journey, with no reset.

### Screens [Decided: R12]

* **Character tab:** sprite, level, job and tier, vitality state, and a Legacy section listing past journeys.
* **Home:** a one-line summary only.
* **NOW logging screen:** unchanged, with no RPG steps.
* **Animations:** level-ups and tier promotions get a short celebration after a live Finish only (brief rule). Set logging gets no full-screen animation.

### Art scope for v1 [Decided: R8]

* The supplied 48×48 sprite's 8 frames are **8 facing directions** (N, NE, E, SE, S, SW, W, NW), not animation frames.
* v1 is the base sprite plus appearances for reachable jobs. Locked appearances show as "???" silhouettes (brief).
* No Level 20 or Level 30 evolutions in v1.
* Any animation gets its own small frame budget in an art spec, not multiplied across every job and equipment combination.

## Engine changes [Proposed]

* `score_diary` (brief, engine section) also returns:
    * vitality and its state;
    * the current journey;
    * tier and job;
    * the Legacy list;
    * the weekly XP deductions with their reasons.
* The scorer stays a pure function, held to the same 300 ms per year budget.
* New events, like A14/A15:
    * `JourneyStarted { at }`
    * `GameDisabled { at }`, paired with the existing `GameEnabled { at }` for the re-enable transition

  Older builds keep and skip them as unknown events (A5). The backup Lambda stores them unchanged.
* **Documentation** [Decided]: the event shapes are written into the Epic 1 design as round 4 amendments A15 (revised), A16 and A17 (2026-12-02). The build plan is [epic2_pixellift_rpg.md](epic2_pixellift_rpg.md).
* **Implementation** [Blocked: M7 gate]: the Swift and Rust code touches protected code. It waits until the Epic 1b M7 check passes on 2027-01-01. Permission to update the design is not permission to ship the code.

## Tests [Decided: required before release; Proposed: cases]

These tests must exist before any of this ships.

* Golden diaries covering:
    * a steady 3-day user and a steady 6-day user, who must never die;
    * one bad week, which must heal;
    * 6 empty weeks;
    * return after a long break.
* Pause tests and game-off/on tests: the excluded interval leaves no trace in vitality.
* Correction and undo tests: a correction (`SetCorrected` or `SetVoided`) before a new journey restores the character; after a new journey, Legacy is fixed. The diary has no past-dated session, so corrections stand in for backfill (Q-G10, JBN-decision 2026-12-02).
* The cases are written out with expected values in [pixellift_golden_diaries.md](pixellift_golden_diaries.md) (G1 to G14, Decided).
* Boundary tests: the partial first week, ISO week edges across timezones and DST, P changing mid-week (the brief's lower-P rule).
* A single-penalty property test: no shortfall is charged twice.

## Staging [Proposed]

The brief's staging stands, with these additions:

1. **R0b** (rules spec): vitality formula, target and N; the XP deduction size, floor and de-level rule; tier thresholds; golden diaries.
2. **R1:** habit layer, XP and levels (brief). It adds vitality states with the Dying floor at 1. The weekly XP deduction joins R1 (R0b answered Open question 1 on 2026-12-02). No permanent death. The new events' code waits for the M7 gate (2027-01-01).
3. **R2:** class, tiers and the Character tab with Legacy (brief R2, extended).
4. **Permanent-death release:** only after the OQ-SUCCESS test passes. In the meantime, Dying stays recoverable.

## Risks

* **Motivational harm.** Decline and death could cause the churn the market blueprint warns about. Mitigations: a recoverable Dying state until the success test passes; weekly settlement; Pause; game-off exclusion.
* **Bug blast radius.** An import, clock or rules bug could drive vitality to 0. Mitigation: death is derived and becomes final only at the next journey start, so fixing the bug or the diary restores the character.
* **Honour-based permanence.** Restore and fake logs defeat it. This is accepted and stated.
* **XP deduction versus the shipped preview.** Users see XP that never dropped start dropping. Mitigation: introduce deductions together with R0b's scorer, with an honest reason line.

## Open questions

1. ~~**XP deduction:** the size, the floor, and whether it can lower the level.~~ Answered in R0b-Q5 and Q6 (JBN-decision, 2026-12-02).
2. **Injury alternatives (future):** should PixelLift suggest alternative workouts later? If yes, what reliable exercise and injury data would it need? Today it has no exercise-to-body-area mapping, and any suggestion must not read as medical advice.
3. ~~**Deload weeks:** how a program marks a deload week.~~ Answered in R0b-Q8: no rule in v1 (JBN-decision, 2026-12-02).
4. ~~**Vitality formula:** the target per week and the window length N.~~ Answered in R0b-Q1 and Q2: P/2 not rounded, N = 6 (JBN-decision, 2026-12-02).
5. ~~**Tier thresholds:** which levels unlock Starter, Advanced and Master.~~ Answered in R0b-Q7 (JBN-decision, 2026-12-02).
