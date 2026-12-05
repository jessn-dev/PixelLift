# PixelLift R0b Rules Spec (rules v1)

* **Author:** Jesse Ngolab
* **Date:** 2026-12-02
* **Status:** Draft (Epic 2, E2.0.4), partly decided. **R0b-Q1 to Q8 are Decided** (JBN-decision, 2026-12-02), together with the golden-diary rules Q-G1 to Q-G10 ([pixellift_golden_diaries.md](pixellift_golden_diaries.md)). R0b-Q9 to Q11 are still **[Open]**. Every other number is **[Proposed]** unless it is marked as decided in the brief or the amendment.
* **Sources:** the brief [pixellift_rpg_concepts.md](pixellift_rpg_concepts.md), [Amendment 1](pixellift_rpg_amendment_1.md), the epic plan [epic2_pixellift_rpg.md](epic2_pixellift_rpg.md), the shipped `Domain/XPPreview.swift`, and the vitality sim `tools/rpg-vitality-sim/`.

This file states every rule and number that the scorer (`score_diary`) and the notification planner (`plan_notifications`) need for **rules v1**. The brief and the amendment say *what* the game does; this file says *how much* and *exactly when*. Where this file restates a brief or amendment rule, the source keeps its status, and this file only adds detail.

Statuses are the amendment's four. Nothing here moves to [Decided] without a JBN-decision.

| Tag | Meaning |
| :--- | :--- |
| **[Decided]** | Already chosen in the brief or the amendment (source given), or a JBN-decision on this file. |
| **[Proposed]** | Suggested here. Needs the author's confirmation. |
| **[Open]** | A question with options. Listed in "Decisions needed". |
| **[Blocked: gate]** | Allowed in the design; its implementation waits for a gate. All code for this spec is Blocked: G-M7. |

## Decisions needed

Each row links to a section with a worked example and options. Rows R0b-Q1 to Q8 are decided (JBN-decision, 2026-12-02); the other rows show Claude's recommendation.

| # | Question | Options | Recommendation | Section |
| :--- | :--- | :--- | :--- | :--- |
| R0b-Q1 | Vitality target per week | ceil(P/2), P/2 unrounded, P | **Decided: P/2 unrounded** | [Vitality](#vitality) |
| R0b-Q2 | Vitality window N | 4, 6, 8 weeks | **Decided: 6** | [Vitality](#vitality) |
| R0b-Q3 | A week that is only partly paused or game-off | Leave the whole week out, or scale the target | **Decided: leave it out** | [Counted weeks](#counted-weeks) |
| R0b-Q4 | Do free sessions count toward vitality and the quota? (the amendment's injury rule says alternative sessions count; the brief's gym session excludes free sessions) | Program days only; program days and free sessions | **Decided: both count** | [Gym session](#gym-session-for-rules-v1) |
| R0b-Q5 | XP deduction amount (amendment Open question 1) | Flat per short week; per missing session; from the weekly score; 10 XP per missed session (author's proposal) | **Decided: 10 XP per missed session, missed = max(0, P − gym sessions)** | [XP deduction](#xp-deduction) |
| R0b-Q6 | XP deduction floor and level loss (amendment Open question 1) | Never lowers the level; can lower the level; XP debt | **Decided: never lowers the level, never below 0 XP, no debt** | [XP deduction](#xp-deduction) |
| R0b-Q7 | Job tier thresholds (amendment Open question 5) | Three sets of levels | **Decided: Starter on leaving Squire, Advanced level 20, Master level 35** | [Job tiers](#job-tiers) |
| R0b-Q8 | Deload weeks (amendment Open question 3) | No rule; program marks them; user marks them | **Decided: no rule in v1** | [Deload weeks](#deload-weeks) |
| R0b-Q9 | The XP preview's level when the game skin ships | Start at level 1 (brief rule); count from the first logged session | **Start at level 1, and say so** | [From the preview to rules v1](#from-the-preview-to-rules-v1) |
| R0b-Q10 | Success-test baseline | From the diary; from the OQ-PROXY text tally | **From the diary, with the tally as a cross-check** | [Success test](#success-test) |
| R0b-Q11 | The numbers the decided golden diaries already use: show-up, Finish and Work XP, the quota, the level curve, comeback, the full-start padding and the state bands | Confirm as written; change some | **Confirm as written.** The golden diaries' expected values depend on them, so changing one re-works those diaries | [Golden diaries](#golden-diaries-this-spec-needs) |

## Shared definitions

These are the brief's glossary terms, made exact for the scorer.

### Week [Proposed in the brief; confirmed here]

* A local ISO week, Monday 00:00 to Sunday 24:00.
* An event's local time is its `created_at_utc` plus its own `tz_offset_minutes`. A session logged while travelling falls in the week of the place it was logged. **[Decided, Q-G8, JBN-decision 2026-12-02].**
* Week edges follow local calendar dates, never "start + 168 hours", so a DST week has 167 or 169 hours (golden diary G8b).
* The app's one definition is `WeekStats.weekInterval(containing:timeZone:)` in Swift. It used the phone's current zone; since 2026-12-04 (built ahead of the M7 gate on JBN's request, "finish up 3-8"; shipped in TestFlight build 16, 2026-12-05) the Home rings and week bars put each entry in the week and on the date of its own offset (`WeekStats.weekStart`, `EntryZones`). `weekInterval` stays as the query window. The Swift test `anEntryFallsInTheWeekOfThePlaceItWasLogged` covers the G8a case; G8a itself stays a Rust test of the scorer.
* A week is **settled** once it has ended in the phone's current time zone. Vitality and the XP deduction look only at settled weeks, so the current week can never lower either one.

### P for a week [Proposed]

* P is the number of non-rest days on the training sheet of the active program version (brief glossary).
* **Each week uses its own P**: the P of the version active during that week. If the version changes during the week, the lower P of the two applies (brief, quota section), so a switch never makes the week harder. Every session that week, including show-up XP, uses that lower P **[Decided through golden diary G7]**.
* A week with no active program, or with P = 0, is not counted for the quota, vitality or the deduction.
* Difference from the shipped preview: `XPPreview` uses today's P for every past week. Rules v1 corrects this.

### Gym session for rules v1

* **[Decided, brief]:** a finished session with at least 3 working sets (`SetProgress.isWorking`), at most one per local date.
* **[Decided, R0b-Q4, JBN-decision 2026-12-02]:** a free session (`day_index: null`) counts, like a program day (Option B). One definition applies to every rule (rings, quota, vitality, XP), so a real 3-set free workout counts on any day, Saturday included; the brief's "Saturday never counts" no longer holds (golden diary G13).
* **[Decided, Q-G1]:** only gym sessions earn per-session XP (show up, Finish, Work, Beat). A finished session with fewer than 3 working sets, or a second session on the same local date, earns none.

The options as they were presented:

The conflict: the brief's glossary says a gym session is on a program day. The amendment's injury rule (D4, Decided) says an alternative workout "logged as a free session or a program session ... counts toward the week's total like any session".

Example: P = 3. In week 12 the user hurts a shoulder, does one program day, then logs two leg-only workouts as free sessions.

| | Option A: program days only | Option B: program days and free sessions (recommended) |
| :--- | :--- | :--- |
| Week 12 count | 1 of 3 | 3 of 3 |
| Vitality (target 1.5) | Week score 0.67 | Week score 1.0 |
| Matches D4 | No: the alternative training is ignored | Yes |
| Home rings and XP preview | Unchanged | `WeekStats.isGymSession` drops the program-day condition, so the rings change too. Built 2026-12-04 ahead of G-M7 on JBN's request ("finish up 3-8"); shipped in TestFlight build 16 (2026-12-05), which restarts the M7 clock |
| Risk | Punishes the injured user the amendment means to protect | A Saturday abs session with 3 working sets now counts as a gym day. The brief says Saturday never counts toward the gym tiers. |

If Option B is chosen, the brief's "Saturday never counts" rule needs a ruling. Claude's suggestion: keep one definition for every rule (rings, quota, vitality, XP), and accept that a real 3-set free workout counts on any day.

### Counted weeks

A week is **counted** for vitality and the deduction only if all of these hold [Proposed]:

1. It is settled.
2. It is inside the current journey and on or after the journey's first full week. The partial first week after `GameEnabled` or `JourneyStarted` is never assessed [Decided, amendment].
3. P for the week is at least 1.
4. No day of the week is paused (A14) or game-off (A16 to A15) **[Decided, R0b-Q3, JBN-decision 2026-12-02: Option A]**.

Pause details **[Decided, JBN-decision 2026-12-02]**:
* A pause ends at 00:00 local on its `until_date`; that date is not paused (Q-G2).
* A pause longer than 21 days, which the app never writes, is treated as ending 21 days after its local start date. The diary is never rejected (Q-G9).

On item 4, a 3-week pause that starts on a Wednesday touches 4 ISO weeks.

| | Option A: leave the whole week out (recommended) | Option B: scale the target by the days not paused |
| :--- | :--- | :--- |
| Pause Wed week 1 to Tue week 4 | Weeks 1-4 are not counted | Week 1 target × 2/7, week 4 target × 1/7 (or the days left) |
| Simplicity | One yes/no test per week | Fractional targets, more boundary tests |
| Abuse | A one-day pause every week hides every week. Pause needs an explicit action and a reason, and the amendment already accepts honour-based limits. | Harder to abuse |
| Matches the amendment ("the excluded interval leaves no trace") | Yes | Yes |

The window then holds the last N counted weeks. Weeks not counted are skipped, not scored as 0 and not scored as full.

### Journey [Decided, amendment; detail Proposed]

* The first journey starts at the first `GameEnabled`. Each `JourneyStarted` starts a new one.
* **[Decided, Q-G6, JBN-decision 2026-12-02]:** after the permanent-death release, a character is Dead from the first counted week at 0. Training, waiting or switching programs never revives it. Only a diary correction that changes that history can, and only before the next `JourneyStarted`. A correction written after a new journey starts belongs to the new journey's slice, so it never changes Legacy (golden diary G9b).
* XP, level, class, tier and vitality are computed from the current journey's events only. Earlier journeys are Legacy.
* The habit layer (quota, comeback, notifications) ignores journeys and uses all history (brief, OQ-START-LEVEL).

## Weekly quota [Decided: program-relative, brief; numbers Proposed]

| Tier | Gym sessions in the week | XP |
| :--- | :--- | :--- |
| Tier 1 | at least ceil(P/2) | +100 |
| Tier 2 | at least P | +150 more (+250 in total) |

* Examples: P = 3: tier 1 at 2, tier 2 at 3. P = 5: tier 1 at 3, tier 2 at 5.
* The bonus is paid for any week inside the journey, including the current week once it is reached. It never depends on vitality.
* A paused or game-off week has no quota target, so it can't miss one (brief, OQ-PAUSE). A bonus reached in such a week is still paid **[Decided, Q-G3]**.
* Sessions logged while the game is off earn XP and quota like any other **[Decided, Q-G5]**. Those weeks still get no deduction.
* The tiers are cumulative, as in the shipped `XPPreview`.

## XP (rules v1) [Decided: attendance-first, brief; numbers Proposed]

This is the brief's table, unchanged, with the details the scorer needs.

| Source | XP | Detail |
| :--- | :--- | :--- |
| Show up | clamp(round(600 / P), 100, 200) per gym session | P is the week's P. P = 2: 200 (capped). P = 3: 200. P = 4: 150. P = 5: 120. P = 6: 100. |
| Finish | +50 | At least 66% of the session's prescribed working sets done. A free session has no prescription, so it never earns Finish. |
| Work | +2 per working set, at most +40 per session | |
| Beat | +10 / +15 / +25, at most +60 per session | Each exercise earns only its highest tier: beats last time, beats the 6-week best, beats the best ever. Same set position, exact kg with 0.5 kg tolerance, timed sets by duration (brief, OQ-BEAT). The first time an exercise is logged earns nothing. |
| Cardio activity | +1 per minute, from 10 minutes, at most +60 per local date | |
| Recovery activity | +20 per local date | |
| Weekly quota | +100 / +250 | See above |
| Comeback | +50 per gym session, for 3 sessions | See [Comeback](#comeback-proposed-brief) |

**Level curve** [Proposed, shipped in the preview]: going from level L to L+1 costs 300 + 50 × (L − 1) XP. Reaching level L takes 300 × (L − 1) + 25 × (L − 1) × (L − 2) XP in total.

| Level | Total XP | Weeks at a full P = 3 week (about 1,250 XP) | Weeks at 2 of 3 sessions (about 790 XP) |
| :--- | :--- | :--- | :--- |
| 5 | 1,500 | 1.2 | 1.9 |
| 10 | 4,500 | 3.6 | 5.7 |
| 15 | 8,750 | 7 | 11 |
| 20 | 14,250 | 11.4 | 18 |
| 30 | 29,000 | 23 | 37 |
| 35 | 38,250 | 31 | 48 |

How the weekly figures were worked out:
* **Full P = 3 week:** 3 × 200 show up, 3 × 50 finish, about 3 × 36 work, about 3 × 30 beat, 250 quota, 2 × 30 minutes of walking. That comes to about 1,250, matching the brief's "roughly 1,200".
* **2 of 3 sessions:** 2 × 200, 2 × 50, about 2 × 36, about 2 × 30, 100 quota, 60 walking. That comes to about 790.

These are estimates by hand, not a simulation: a second copy of the XP rules in a tool would break the "no second copy of an app rule" decision. The scorer's golden diaries give the exact figures in E2.1.

## XP deduction

**[Decided, D5, JBN-decision 2026-12-02]:** a shortfall costs XP as well as vitality. **[Decided, amendment]:** one penalty per weekly shortfall, never per day, never charged again later. **[Decided, R0b-Q5 and Q6, JBN-decision 2026-12-02]:**
* Each settled, counted week is charged 10 XP × max(0, P − gym sessions). A week with P or more gym sessions is charged nothing, and extra sessions never offset another week.
* The charge never takes XP below the start of the current level or below 0. Whatever doesn't fit is waived, and there is no debt.

This replaces the brief's "XP never drops for missed days" for rules v1. It ships with the R1 scorer (Blocked: G-M7). The shipped preview has no deduction.

The options as they were presented follow.

### Amount (R0b-Q5) [Decided: Option D, counted against P]

Example: a settled week with 1 gym session.

| | Option A: flat | Option B: per missing session | Option C: from the weekly score (recommended) |
| :--- | :--- | :--- | :--- |
| Rule | −50 if the week is below tier 1 | −0.25 × show-up XP for each session below ceil(P/2) | −round(100 × (1 − w)), where w is the week's vitality score min(1, sessions / target) |
| P = 3, 1 session | −50 | −50 | −33 with target 1.5 (−50 with target 2) |
| P = 3, 0 sessions | −50 | −100 | −100 |
| P = 5, 1 session | −50 | −60 | −60 with target 2.5 |
| P = 5, 0 sessions | −50 | −90 | −100 |
| Largest weekly cost compared with a full week's XP | 4% | 8% | 8% |
| Explains itself | "Below tier 1" | "2 sessions short" | Uses the same number as vitality: "Week of 12 Jan: 1 of 3 sessions. −33 XP." |
| Single-penalty test | Easy | Easy | Easy: one weekly score, read once at settlement |

Option C ties the two consequences the author asked for (D5) to one weekly number, so they can never disagree. Its example is close to the amendment's own wording ("1 of 3 sessions. −30 XP").

**Author's proposal (2026-12-02), Option D: 10 XP per missed session.** The author stated it is a proposal, not a decision. It leaves one question open: what a "missed session" is counted against.

Example: P = 4, and the user trains 2 times. With the recommended vitality target P/2, vitality scores the week as full (w = 1).

| | D-P: missed = P − sessions | D-T: missed = vitality target − sessions |
| :--- | :--- | :--- |
| P = 4, 2 sessions | −20, while vitality is full | 0 |
| P = 3, 1 session | −20 | −5 with target 1.5 (−10 with target 2) |
| P = 3, 0 sessions | −30 | −15 with target 1.5 (−20 with target 2) |
| P = 5, 1 session | −40 | −15 with target 2.5 |
| P = 5, 0 sessions | −50 | −25 with target 2.5 |
| Largest weekly cost compared with a full week's XP | 4% | 2% |
| Matches D2 ("completed sessions against the planned number") | Yes | No: it counts against half the plan |
| Explains itself | "Week of 12 Jan: 2 of 4 sessions. −20 XP." | Needs fractional sessions with an unrounded target ("0.5 sessions missed") |
| Agrees with vitality | Not always: a week can be Healthy and still cost XP | Yes |

Recommendation for Option D: count against P (D-P). It uses whole sessions and follows the D2 wording. The cost of a mixed signal is small: at most 50 XP, and "Explain my XP" names the planned sessions.

Under every option the amount still waits for the author's confirmation.

### Floor and level loss (R0b-Q6) [Decided: Option A]

Example: level 6 with 40 XP into the level, then a −100 week.

| | Option A: never lowers the level (recommended) | Option B: can lower the level | Option C: XP debt |
| :--- | :--- | :--- | :--- |
| Result | Level 6, 0 XP into the level. The other 60 XP is waived. | Level 5, with 440 of its 500 XP | Level 6, 40 XP, plus "−100 XP debt" that new XP pays first |
| Matches the brief's "level drops only for rules changes and corrections" | Yes | No | Yes |
| Shared cards stay true | Yes | A shared "Level 6" can become level 5 for missed time | Yes |
| Complexity | Weekly clamp, in time order | None | A second number to show and explain |

**Author's proposal (2026-12-02):** the balance never goes below 0 XP, a deduction never lowers the level, and there is no XP debt. This is Option A. At level 1, the 0 XP balance and the level floor are the same thing. The author stated it is a proposal until confirmed.

Under every option:
* No deduction for a week that isn't counted (see [Counted weeks](#counted-weeks)), so no deduction for paused, game-off, partial or programme-less weeks.
* The deduction is computed in time order within the journey. A correction to an earlier week recomputes everything after it. The result is still a pure function of the diary.
* "Explain my XP" lists each deduction with its week and reason.

## Vitality

**[Decided, amendment]:** weekly shortfall, rest days never count against the user, the partial first week isn't assessed, Dying stops at 1 before the permanent-death release. **[Proposed]:** everything below.

### Formula

* Week score: w = min(1, sessions / target), for each counted week.
* Vitality = round(100 × the mean of w over the last N counted weeks of the journey).
* **A new journey starts full** [Proposed, sim finding 4]. If fewer than N weeks have been counted, each missing week scores 1. Without this, one empty first week puts a new character at 0.
* Rounding is to the nearest whole number, halves away from zero.
* Before the permanent-death release, the shown value is at least 1 (Dying). After it, 0 is Dead (amendment).

### States [Proposed, amendment]

| State | Vitality |
| :--- | :--- |
| Healthy | 76-100 |
| Wounded | 51-75 |
| Critical | 26-50 |
| Dying | 1-25 |
| Dead | 0 (only after the permanent-death release) |

Each state is shown with words and an icon, never by colour alone.

### Target (R0b-Q1) [Decided: P/2, not rounded]

These figures come from `cargo run --manifest-path tools/rpg-vitality-sim/Cargo.toml -- 4 6`. Each cell is the lowest vitality over 52 weeks for a user who completes that share of the plan every week, with N = 6.

| P | Target | 75% of plan | 50% of plan | 25% of plan |
| :--- | :--- | :--- | :--- | :--- |
| 3 | ceil(P/2) = 2 | 100 Healthy | 75 Wounded | 33 Critical |
| 3 | P/2 = 1.5 | 100 Healthy | 83 Healthy | 44 Critical |
| 3 | P = 3 | 72 Wounded | 50 Critical | 22 Dying |
| 5 | ceil(P/2) = 3 | 100 Healthy | 83 Healthy | 39 Critical |
| 5 | P/2 = 2.5 | 100 Healthy | 90 Healthy | 47 Critical |
| 5 | P = 5 | 73 Wounded | 50 Critical | 23 Dying |
| 2, 4, 6 | ceil(P/2) or P/2 (equal for even P) | 100 Healthy | 100 Healthy | 50 Critical |

* **Target P** keeps a 75% user Wounded for good: a warning they can never clear. It is not recommended.
* **ceil(P/2)** treats odd and even programs unevenly. At 50%, P = 3 is Wounded while P = 4 is Healthy.
* **P/2, not rounded (recommended)** gives every program the same shape. One session on P = 3 earns 2/3 of a week instead of 1/2.
* Under every target, a user who stops completely reaches 0 after exactly N weeks, whatever P is.

Vitality measures sustained absence, not adherence. A user at 50% stays Healthy. Adherence is the quota's and the success test's job.

### Window N (R0b-Q2) [Decided: 6]

| N | Empty weeks to Dying | Empty weeks to Dead | One empty week, lowest | Weeks back to 100 after it |
| :--- | :--- | :--- | :--- | :--- |
| 4 | 3 | 4 | 75 Wounded | 4 |
| 6 (recommended) | 5 | 6 | 83 Healthy | 6 |
| 8 | 6 | 8 | 88 Healthy | 8 |

N = 6 leaves a week of margin past the third gap alert (21 days) and the 3-week Pause cap. An injured user who forgets to start a pause sees three gap alerts and Wounded, then Critical, before Dying. With N = 4, Dying arrives at about the same time as the 21-day alert. One empty week under N = 6 stays Healthy, so a single bad week is never shown as harm.

### Example (recommended rules: target P/2, N = 6, P = 3)

| Counted week | Sessions | w | Vitality after the week |
| :--- | :--- | :--- | :--- |
| 1-6 | 3 each | 1 | 100 Healthy |
| 7 | 0 | 0 | 83 Healthy |
| 8 | 0 | 0 | 67 Wounded |
| 9 | 1 | 0.67 | 61 Wounded |
| 10 | 2 | 1 | 61 Wounded |
| 13 | 2 | 1 | 78 Healthy |
| 15 | 2 | 1 | 100 Healthy (weeks 7-9 have left the window) |

## Comeback [Proposed, brief]

* A **gap** is the number of days since the last gym session. Activities don't end a gap (brief glossary).
* After a gap of 8 or more days, the next 3 gym sessions earn +50 XP each. A new gap of 8 or more days restarts the count.
* Game-off days are left out of a gap, like paused days **[Decided, Q-G4, JBN-decision 2026-12-02]**.
* Paused days are not part of a gap (brief, OQ-PAUSE).
* Comeback is XP only. It doesn't change vitality: vitality recovers through the window, so a comeback week already counts in full.

## Job tiers

**[Decided, amendment]:** Jobless → Starter → Advanced → Master, automatic, never chosen, never lowered for attendance. **[Proposed, amendment]:** thresholds are levels only; Jobless is the classifier's Squire period (fewer than 8 gym sessions).

### Thresholds (R0b-Q7) [Decided: Option B]

**[Decided, Q-G7]:** Starter, and the first class, appear at the weekly review that follows the 8th gym session, not at the session itself. The 2-review hysteresis doesn't apply to the first class.

Weeks are for a full P = 3 week / 2 of 3 sessions, from the level table above.

| Tier | Option A | Option B (recommended) | Option C |
| :--- | :--- | :--- | :--- |
| Starter | Level 10 (about 4 / 6 weeks) | On leaving Squire: 8 gym sessions (about 3 / 4 weeks) | Level 5 (about 1 / 2 weeks) |
| Advanced | Level 20 (about 11 / 18 weeks) | Level 20 (about 11 / 18 weeks) | Level 15 (about 7 / 11 weeks) |
| Master | Level 30 (about 23 / 37 weeks) | Level 35 (about 31 / 48 weeks) | Level 25 (about 17 / 27 weeks) |

* **Option B** joins Starter to the moment the class appears ("Starter Paladin"), so the two never disagree.
    * Advanced lands near the end of one 12-week program at full attendance.
    * Master takes about half a year at full attendance and about a year at two-thirds. That keeps it rare among 1-5 friends.
* If the deduction can never lower a level (R0b-Q6 Option A), a tier, once reached, is never lost to missed time.

## Class [Decided: from how you train, brief; rules and numbers Proposed]

R0b confirms the brief's classifier unchanged. The numbers to confirm:

| Item | Proposed value |
| :--- | :--- |
| Review time | Once per settled week, using the 42 days that end with that week |
| Hysteresis | A new class must come first at 2 weekly reviews in a row |
| Squire | Fewer than 8 gym sessions in the journey |
| Resting | Fewer than 4 qualifying days in the last 42 (display only; paused days are removed from the 42) |
| Ranger | Cardio minutes at least 50% of training minutes (lifting minutes = session start to finish, at most 120) |
| Paladin | Fighter's rule, plus a recovery activity in at least half of the weeks in the window |
| Cleric | Recovery activity days at least as many as gym days |
| Mage | At least 25% of gym sessions include a drop set |
| Rogue | At least 40% of working sets are in supersets or giant sets |
| Fighter | At least 60% of working sets are straight sets |
| Monk | At least 50% of working sets are bodyweight or timed |
| Druid | Nothing above matched, with at least 8 gym sessions in the window |

Data check, 2026-12-02. The diary already records:
* activities (`ActivityLogged`, A6), for Ranger, Paladin and Cleric;
* superset and technique data (`setGroupIndex`, `techniqueKind`, A8), for Mage and Rogue;
* timed sets (`durationSeconds`, A9), for Monk;
* session start and finish (`SessionStarted`, `SessionFinished`).

Monk's "marked bodyweight" needs a per-set marker. Monk stays "???" in slice 1, so this doesn't block R2.

## Notifications [Decided: three kinds, local, learned time, back-off, brief; numbers Proposed]

R0b confirms the brief's table unchanged, with these details:

* **Gap alert:** after ceil(7 / P) + 1 days with no gym session, then at 7, 14 and 21 days. P = 3: day 4; P = 5: day 3. Paused days don't count.
* **Sunday recap:** Sunday 19:00. Only the next one carries numbers.
* **Daily nudge:** at the learned time on planned gym weekdays, armed only after a missed planned day, stopped after 2 unanswered nudges in a row, none until 4 gym sessions are logged.
* **Learned time:** the median `SessionStarted` local time over the last 6 weeks per weekday. A weekday with fewer than 3 sessions uses the median over all days. The day starts at 04:00. With a usual start before 09:00 (±30 minutes of hysteresis), the nudge fires at 20:00 the evening before. Otherwise it fires 1 hour after the usual start.
* **Limits:** one notification per local date (gap alert, then nudge, then recap); quiet hours 22:00-07:00; at most about 10 pending; each kind can be switched off.
* **No vitality notifications in v1** [Proposed]. The gap alerts already fire during a slide. A "your character is dying" message would be the shame the brief's wording rule forbids. Vitality shows only in the app.
* **Planned weekdays** need A10 `PlannedWeekdaysSet`, which is not built yet (E2.1, Blocked: G-M7). Until then, the fallback is weekdays trained in at least half of the last 6 weeks.

## Deload weeks

**[Decided, R0b-Q8, JBN-decision 2026-12-02]:** no deload rule in v1 (Option A).

Amendment Open question 3 asks how a program marks a deload, so that the week is judged against its own plan.

| | Option A: no rule in v1 (recommended) | Option B: the program marks them | Option C: the user marks them |
| :--- | :--- | :--- | :--- |
| How | Nothing new | The importer reads "deload" on a week and uses that week's planned sessions | A "Deload week" switch, recorded as an event like Pause |
| Why it may be enough | A deload lowers load and volume, not the number of sessions. Vitality and the quota count sessions, so a normal deload week scores in full. Finish compares with the session's own prescription, so a lighter session still earns it. | | |
| Cost | None | Importer and recognizer work on protected code; no current file marks deloads | A new event and screen |
| When it fails | A program whose deload week has fewer sessions. The P/2 target then still forgives one missing session on P = 3. | | |

## Success test

**[Decided, brief, OQ-SUCCESS]:** strict. Gym sessions ≥ P in at least 6 of 8 ISO weeks, no gap over 9 days between gym sessions, and adherence at least the baseline. It is computed outside the XP rules and shown on a debug screen. Its result opens G-SUCCESS: the permanent-death release and R3. If it fails, the habit-only version is the fallback (brief, Alternatives).

Details [Proposed]:
* **Who:** the author's diary. Friends' results are reported but don't decide the gate.
* **Window:** the first 8 counted weeks after R1 is installed and the habit layer is turned on. Paused weeks are left out and the window extends (brief, OQ-PAUSE).
* **Gap:** days between gym sessions, not counting paused days.
* **Adherence:** the mean of min(1, sessions / P) over the window's weeks.
* **Baseline (R0b-Q10) [Open]:** the same measure over the 8 settled weeks before R1 is installed, computed from the diary. The diary has real logs since 2026-11 (Epic 1). The OQ-PROXY Sunday text tally is a cross-check. If the two disagree by more than 1 session in any week, the author picks which counts before the window starts.
* **Who computes it:** a separate function from `score_diary`, so tuning XP can never change the test.

## From the preview to rules v1

The shipped Home card shows an XP preview: +100 per gym session, quota +100/+250, all history counted, today's P for every week. When R1 replaces it [Blocked: G-M7, G-R0b]:

* Show-up XP becomes P-scaled, and Finish, Work, Beat, activities and comeback are added. Levels rise for the same diary.
* Each week uses its own P (see [P for a week](#p-for-a-week-proposed)).
* XP counts only from `GameEnabled` (brief, OQ-START-LEVEL). This is R0b-Q9 [Open]:

| | Option A: start at level 1, and say so (recommended) | Option B: count from the first logged session |
| :--- | :--- | :--- |
| Rule | The brief's rule. The preview's level is replaced by level 1 at opt-in, and Home says "The preview ends here. Your journey starts at level 1." | The first `GameEnabled` is written with the date of the first gym session in the diary |
| Matches the brief | Yes | No: OQ-START-LEVEL is Decided |
| Feels like | Losing a level the user saw for weeks | Keeping it |
| Note | The card always said "preview" | Vitality's first window would then include old weeks; the partial-first-week rule would apply to that old date |

## Order of evaluation [Proposed]

`score_diary(diary, rules_version = 1)` walks the current journey once, in time order:

1. Build the projections (sets after corrections and voids, sessions, activities, pauses, game-off spans, program versions and their P).
2. Group gym sessions and activities by local date and ISO week.
3. For each week in order: work out P, whether it is counted, the quota bonus, the week score w, and (once settled and counted) the deduction with the level floor.
4. For each session in order: show up, finish, work, beat, comeback.
5. For each local date: activity XP.
6. Level, tier, class (weekly review with hysteresis) and vitality (last N counted weeks).

The output adds, per the amendment's Engine changes: vitality and its state, the current journey, tier and job, the Legacy list, and each deduction with its reason. The same diary always gives the same result. One year of events stays under 300 ms on the phone (brief).

## Golden diaries this spec needs

E2.0.5 wrote these out with expected numbers in [pixellift_golden_diaries.md](pixellift_golden_diaries.md) (G1 to G14, Decided, JBN-decision 2026-12-02). They are the scorer's acceptance tests. "Backfilled session" tests use `SetCorrected` and `SetVoided`, because the diary has no past-dated session (Q-G10). Each one checks a rule in this file.

1. Steady P = 3 user and steady P = 6 user for 52 weeks: never below Healthy.
2. One empty week: lowest value and recovery week match the window table.
3. Six empty weeks: Dying, then Dead only after the release (floor 1 before).
4. Return after a long break: comeback XP on 3 sessions; vitality recovers through the window.
5. A pause starting mid-week: the touched weeks are left out (R0b-Q3).
6. Game off for 3 weeks: no trace in vitality or deductions.
7. A program switch from P = 5 to P = 3 mid-week: that week uses P = 3.
8. Travel across a time zone and a DST change at a week edge.
9. A backfilled session in a settled week: deduction and vitality recompute; before a new journey it restores a Dead character.
10. Single-penalty property: across random diaries, each counted week is charged at most once.
11. Rules v1 against the preview: the scorer with rules version 0 matches `XPPreview` exactly (E2.1 exit).

## Not in this spec

* Art, screens and wording beyond the reason lines. These are in the amendment and E2.3.
* The permanent-death release mechanics beyond the floor. These are in the amendment and E2.4.
* Injury suggestions (amendment Open question 2). Not needed for v1.
