# PixelLift Golden Diaries (rules v1)

* **Author:** Jesse Ngolab
* **Date:** 2026-12-02
* **Status:** **Decided** (JBN-decision, 2026-12-02): parameter set R, the common setup, the expected values of G1 to G14, and Q-G1 to Q-G10, all as written. The scorer's code and the JSON fixtures are Blocked: G-M7.
* **Sources:** [R0b rules spec](pixellift_r0b_rules.md), [Amendment 1](pixellift_rpg_amendment_1.md) (Tests section), the Epic 1 design events (A6-A9, A14-A17), [epic2_pixellift_rpg.md](epic2_pixellift_rpg.md).

A golden diary is a short, fixed diary with hand-worked expected results. In E2.1 each one becomes a JSON fixture in `fixtures/events/golden/`, and `score_diary` must reproduce every expected value in this file.

Rules for this file:
* **Expected values are worked out by hand here.** No script computes them, because a script that did would be a second copy of the rules (JBN-decision, 2026-12-02). A Python script may write the JSON fixture files from these descriptions, because that is fixture generation.
* The golden diaries are the scorer's acceptance tests. A later rules change that alters an expected value needs a new JBN-decision, and the affected diaries are re-worked in the same change. "Depends on" notes name the rules each diary would be re-worked for.
* Questions that came up while working the numbers are listed under [Questions the diaries raised](#questions-the-diaries-raised). All ten are decided as recommended.

## Parameter set R

Every expected value uses these choices. The author accepted all of them (JBN-decision, 2026-12-02), and the R0b spec records them as decided.

| Question | Value | Status |
| :--- | :--- | :--- |
| R0b-Q1 vitality target | P/2, not rounded | Decided |
| R0b-Q2 window N | 6 counted weeks | Decided |
| R0b-Q3 partly paused or game-off week | The whole week is left out | Decided |
| R0b-Q4 free sessions | Count, like program days | Decided |
| R0b-Q5 deduction amount | 10 XP per missed session, missed = max(0, P − gym sessions). Sessions above P never make it negative and never offset another week | Decided |
| R0b-Q6 floor | Never lowers the level, never below 0 XP, no debt | Decided |
| R0b-Q7 tiers | Starter on leaving Squire, Advanced level 20, Master level 35 | Decided |
| R0b-Q8 deload | No rule | Decided |
| Permanent-death release | Off, unless a diary says "release on" | Decided (D3) |

## Common setup

Unless a diary says otherwise:

* **Time zone:** every event has `tz_offset_minutes = 0`.
* **Program V3:** one version, `dayLabels` = Day 1, Day 2, Day 3 (no rest rows), so P = 3. Each day has one slot: Back Squat, 3 working sets of 5 reps at 100 kg.
* **Before the journey:** `ProgramVersionSaved` and `VersionActivated { mode: now, start_day_index: 0 }` on Mon 2027-01-04 08:00.
* **Journey start:** `GameEnabled {}` on Wed 2027-01-06 12:00. ISO week 2027-W01 (Mon 4 Jan to Sun 10 Jan) is the partial first week. It is never assessed for vitality or deductions, but sessions after `GameEnabled` still earn XP and quota there. The first counted week is W02.
* **A standard session "S":**
    * `SessionStarted` at 18:00 local, for the next program day.
    * Three `SetLogged`, prescribed, done, 5 reps, 100 kg.
    * `SessionFinished` at 18:45.
* **"Full week":** S on Monday, Wednesday and Friday.
* **"Empty week":** no sessions.
* **"now":** the phone's current time when the scorer runs, given per diary. Weeks that have ended by "now" are settled.

### XP of a standard session

S always repeats the same sets, so it never beats last time, the 6-week best or the best ever. The first one earns nothing for Beat because it is the first log. Its XP is:

| P | Show up | Finish (3 of 3 sets done) | Work (3 sets × 2) | Total |
| :--- | :--- | :--- | :--- | :--- |
| 3 | 200 | 50 | 6 | **256** |
| 5 | 120 | 50 | 6 | **176** |
| 6 | 100 | 50 | 6 | **156** |

* A full P = 3 week is 3 × 256 + 250 quota = **1,018 XP**.
* The quota is paid when it is reached: +100 at the ceil(P/2)-th session, +150 more at the P-th.

### Level table used below

Reaching level L takes 300 × (L − 1) + 25 × (L − 1) × (L − 2) XP.

| Level | 2 | 6 | 7 | 12 | 13 | 14 | 20 | 35 | 41 | 42 | 45 | 46 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Total XP | 300 | 2,000 | 2,550 | 6,050 | 6,900 | 7,800 | 14,250 | 38,250 | 51,000 | 53,300 | 60,500 | 63,000 |

### Calendar (2027)

| ISO week | Monday | ISO week | Monday | ISO week | Monday |
| :--- | :--- | :--- | :--- | :--- | :--- |
| W02 | 11 Jan | W09 | 1 Mar | W16 | 19 Apr |
| W03 | 18 Jan | W10 | 8 Mar | W17 | 26 Apr |
| W04 | 25 Jan | W11 | 15 Mar | W18 | 3 May |
| W05 | 1 Feb | W12 | 22 Mar | W19 | 10 May |
| W06 | 8 Feb | W13 | 29 Mar | W20 | 17 May |
| W07 | 15 Feb | W14 | 5 Apr | W21 | 24 May |
| W08 | 22 Feb | W15 | 12 Apr | | |

Vitality values round 100 × (mean of w) to the nearest whole number, halves away from zero: 5/6 → 83, 4/6 → 67, 3/6 → 50, 2/6 → 33, 1/6 → 17.

## The diaries

| ID | Checks | Amendment test |
| :--- | :--- | :--- |
| [G1](#g1-steady-users) | Steady P = 3 and P = 6 users never fall below Healthy; level and tier timing | Steady users never die |
| [G2](#g2-one-empty-week) | One empty week heals; comeback after 10 days | One bad week heals |
| [G3](#g3-six-empty-weeks-and-the-xp-floor) | Six empty weeks reach Dying, held at 1; the XP floor | 6 empty weeks |
| [G4](#g4-return-after-a-long-break) | Comeback and recovery through the window | Return after a long break |
| [G5](#g5-pause-mid-week) | A mid-week pause leaves no trace; pause cap | Pause tests |
| [G6](#g6-game-off-and-on) | Game off for 3 weeks leaves no trace; no reset | Game-off/on tests |
| [G7](#g7-program-switch-mid-week) | P 5 → 3 mid-week uses the lower P | P changing mid-week |
| [G8](#g8-time-zones-and-dst) | Week edges across time zones and a DST change | ISO week edges, timezones, DST |
| [G9](#g9-corrections-death-and-legacy) | A correction restores a Dead character; after a new journey, Legacy is fixed; undo | Correction and undo tests |
| [G10](#g10-single-penalty-property) | No week is charged twice | Single-penalty property |
| [G11](#g11-rules-version-0-matches-the-preview) | Rules version 0 equals the shipped `XPPreview` | E2.1 exit |
| [G12](#g12-partial-first-week) | The partial first week is never assessed | Partial first week |
| [G13](#g13-free-sessions) | Free sessions count (R0b-Q4) | D4 alternative training |
| [G14](#g14-a-user-who-never-trains) | The 0 XP floor at level 1 | D5 floor |

### G1. Steady users

**G1a, P = 3:** a full week every week for 52 counted weeks, W02 2027 to W01 2028 (Mon 2028-01-03). now = Mon 2028-01-10 00:30.

| Check | Expected |
| :--- | :--- |
| Vitality, every settled week | 100 Healthy |
| Deductions | None |
| Quota | +250 every week |
| XP after 52 weeks | 52 × 1,018 = 52,936: level 41, 1,936 into the level |
| Starter (leaving Squire) | The 8th gym session is Wed 27 Jan (W04). Starter Fighter from the weekly review that settles W04, not at the 8th session (Q-G7) |
| Advanced (level 20, 14,250) | Fri 16 Apr (W15), at the third session: 13,234 after 13 weeks, then 13,490, 13,846 (with +100), 14,252 (with +150) |
| Master (level 35, 38,250) | Wed 29 Sep (W39), at the second session: 37,666 after 37 weeks, then 37,922, then 38,278 (with +100) |
| Class | Fighter (every working set is a straight set) |

**G1b, P = 6:** program V6 with Day 1 to Day 6, S on Monday to Saturday for 52 counted weeks. Same "now".

| Check | Expected |
| :--- | :--- |
| Vitality, every settled week | 100 Healthy |
| XP per week | 6 × 156 + 250 = 1,186 |
| XP after 52 weeks | 61,672: level 45, 1,172 into the level |

Depends on: the deduction rules only through "no deduction". The Advanced and Master dates sit within 2 XP and 28 XP of their thresholds on purpose, so any change to the XP table moves them.

### G2. One empty week

Full weeks W02-W07, an empty week W08, full weeks W09-W15. now = Mon 19 Apr 00:30.

| Week | Sessions | w | Vitality | Deduction | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| W02-W07 | 3 | 1 | 100 Healthy | 0 | XP after W07: 6,108 (level 12, 58 into the level) |
| W08 | 0 | 0 | 83 Healthy | −30 | XP 6,078 |
| W09 | 3 | 1 | 83 Healthy | 0 | Gap from Fri 19 Feb to Mon 1 Mar is 10 days, so comeback pays +50 on 1, 3 and 5 Mar. XP: 6,078 + 3 × 306 + 250 = 7,246 (level 13) |
| W10-W13 | 3 | 1 | 83 Healthy | 0 | |
| W14 | 3 | 1 | 100 Healthy | 0 | W08 has left the window |

For reference, other values of N (not chosen; N = 6 is decided):

| N | Lowest | Back to 100 |
| :--- | :--- | :--- |
| 4 | 75 Wounded (W08) | W12 |
| 6 | 83 Healthy (W08) | W14 |
| 8 | 88 Healthy (W08) | W16 |

### G3. Six empty weeks and the XP floor

Full weeks W02-W07, then empty weeks W08-W15. now = Mon 19 Apr 00:30.

| Week | Vitality (release off) | Vitality (release on) | Deduction charged | Deduction applied | XP after | Level |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| W07 | 100 Healthy | 100 Healthy | 0 | 0 | 6,108 | 12, 58 into the level |
| W08 | 83 Healthy | 83 Healthy | 30 | 30 | 6,078 | 12, 28 in |
| W09 | 67 Wounded | 67 Wounded | 30 | 28 (2 waived) | 6,050 | 12, 0 in |
| W10 | 50 Critical | 50 Critical | 30 | 0 (30 waived) | 6,050 | 12 |
| W11 | 33 Critical | 33 Critical | 30 | 0 | 6,050 | 12 |
| W12 | 17 Dying | 17 Dying | 30 | 0 | 6,050 | 12 |
| W13 | **1 Dying** (held at 1) | **0 Dead** | 30 | 0 | 6,050 | 12 |
| W14-W15 | 1 Dying | 0 Dead | 30 each | 0 | 6,050 | 12 |

* The deduction never takes XP below the start of the current level (6,050 for level 12).
* Once the floor is reached, further charges are waived. Nothing is owed later.
* "Explain my XP" lists each week's charge. How it shows the waived part is not specified yet [Open, screens in E2.2].

### G4. Return after a long break

G3's diary, then full weeks W16-W21. now = Mon 31 May 00:30. Release off.

| Week | Vitality | XP after | Notes |
| :--- | :--- | :--- | :--- |
| W15 | 1 Dying | 6,050 | |
| W16 | 17 Dying | 7,218 (level 13, 318 in) | Gap from Fri 19 Feb to Mon 19 Apr is 59 days. Comeback +50 on 19, 21, 23 Apr: 3 × 306 + 250 = 1,168 |
| W17 | 33 Critical | 8,236 (level 14, 436 in) | |
| W18 | 50 Critical | 9,254 | |
| W19 | 67 Wounded | 10,272 | |
| W20 | 83 Healthy | 11,290 | |
| W21 | 100 Healthy | 12,308 | |

**With the release on:** the character is Dead from W13 and stays Dead through W21. Training doesn't revive it; only a diary correction can (Q-G6). The XP rows are unchanged, because XP and death are separate.

### G5. Pause mid-week

**G5a.** Full weeks W02-W07. Then:
* W08: S on Mon 22 Feb, then `PauseStarted { reason: injury, until_date: "2027-03-16" }` on Wed 24 Feb 10:00 (20 days after).
* No sessions until W11: S on Wed 17 Mar and Fri 19 Mar.
* Full weeks W12-W14.

now = Mon 12 Apr 00:30.

| Week | Counted | Vitality | Deduction |
| :--- | :--- | :--- | :--- |
| W07 | Yes | 100 Healthy | 0 |
| W08 (paused from Wed) | No | Unchanged, 100 | None (would be −20) |
| W09, W10 (paused) | No | Unchanged, 100 | None (would be −30 each) |
| W11 (paused on Mon 15; until_date Tue 16 is not paused, Q-G2) | No | Unchanged, 100 | None (would be −10) |
| W12-W14 | Yes | 100 Healthy | 0 |

* The window after W12 holds W03-W07 and W12, all 1.
* **No comeback** on 17 Mar. The gap from 22 Feb is 23 days. Leaving out the 20 paused days (24 Feb to 15 Mar) leaves 3, below 8.
* The sessions on 22 Feb, 17 Mar and 19 Mar still earn their XP. W11's 2 sessions earn the +100 quota (Q-G3).

| XP | Expected |
| :--- | :--- |
| After W07 | 6,108 |
| After W08 | 6,364 (one session, below tier 1) |
| After W11 | 6,976: 2 × 256 + 100 (level 13, 76 in) |
| After W12 | 7,994 (level 14, 194 in) |

**G5b, two pauses back to back.**
* Full weeks W02-W07.
* `PauseStarted { until_date: "2027-03-15" }` on Mon 22 Feb 08:00 (21 days).
* A second `PauseStarted { until_date: "2027-04-05" }` on Mon 15 Mar 08:00 (21 days).
* No sessions until W15, then full weeks W15-W16.

now = Mon 26 Apr 00:30.

| Week | Counted | Vitality | Deduction |
| :--- | :--- | :--- | :--- |
| W08-W13 | No | 100 | None |
| W14 (Mon 5 Apr to Sun 11 Apr) | **Yes**: the second pause ends at 00:00 on 5 Apr (Q-G2), so no day of W14 is paused | 83 Healthy (0 sessions) | −30 |
| W15-W16 | Yes | 83 Healthy | 0 |

This is the cap test: after the second pause ends, a forgotten week counts.

**G5c, a pause longer than the cap.** As G5a, but `until_date: "2027-03-19"` (23 days). The app never writes this. If one is found, the scorer treats it as ending on 17 Mar (21 days after 24 Feb), and never rejects the diary (Q-G9). The counted weeks and vitality are the same as G5a; no comeback either (23 − 21 paused days = 2).

### G6. Game off and on

**G6a.**
* Full weeks W02-W07.
* W08: S on Mon 22 Feb and Wed 24 Feb, then `GameDisabled {}` on Thu 25 Feb 09:00.
* A second `GameDisabled {}` on Mon 1 Mar 09:00 while already off (ignored, A16).
* `GameEnabled {}` on Thu 18 Mar 09:00, then S on Fri 19 Mar.
* Full weeks W12-W14.

now = Mon 12 Apr 00:30.

| Week | Counted | Vitality | Deduction | XP after |
| :--- | :--- | :--- | :--- | :--- |
| W07 | Yes | 100 | 0 | 6,108 |
| W08 | No | 100 | None | 6,720 (2 × 256 + 100) |
| W09, W10 | No | 100 | None | 6,720 |
| W11 | No | 100 | None | 6,976 (level 13) |
| W12 | Yes | 100 | 0 | 7,994 (level 14, 194 in) |

* Turning the game back on keeps the journey, XP and level. Nothing resets.
* The duplicate `GameDisabled` changes nothing.
* **No comeback** on 19 Mar: game-off days are left out of the gap (Q-G4). The gap from 24 Feb is 23 days, and at least 20 of them are fully off.

**G6b, training while the game is off.** As G6a, plus S on Mon 1 Mar and Wed 3 Mar (while off). Vitality and deductions stay as in G6a. The two sessions earn XP (Q-G5), and W09's quota is paid (Q-G3).

| Week | XP after | Notes |
| :--- | :--- | :--- |
| W08 | 6,720 | |
| W09 | 7,332 (level 13, 432 in) | 2 × 256 + 100. No comeback: the off days leave gaps of 2 days or less |
| W10 | 7,332 | |
| W11 | 7,588 | Fri 19 Mar. No comeback: 16-day gap from 3 Mar, 14 of them fully off |
| W12 | 8,606 (level 14, 806 in) | |

### G7. Program switch mid-week

* Program V5 (Day 1 to Day 5, P = 5) is active from Mon 4 Jan, with S on Monday to Friday, W02-W07.
* W08:
    * S on Mon 22 Feb (V5 Day 1) and Tue 23 Feb (V5 Day 2).
    * On Wed 24 Feb 08:00, `ProgramVersionSaved` and `VersionActivated { mode: now }` for V3 (P = 3).
    * S on Wed 24 Feb (V3 Day 1) and Fri 26 Feb (V3 Day 2).
* W09: full week on V3.

now = Mon 8 Mar 00:30.

| Week | P used | Sessions | Show-up XP each | w | Quota | Deduction | XP after |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| W02-W07 | 5 | 5 | 120 | 1 | +250 | 0 | 6 × (5 × 176 + 250) = 6,780 (level 12, 730 in) |
| W08 | **3** (the lower of 5 and 3) | 4 | **200** for all four, including Monday and Tuesday | 1 | +250 (tier 1 at 2, tier 2 at 3) | 0 | 6,780 + 4 × 256 + 250 = 8,054 (level 14, 254 in) |
| W09 | 3 | 3 | 200 | 1 | +250 | 0 | 9,072 |

* A scorer that used each session's own version would pay 120 on Monday and Tuesday, 160 XP less in W08.
* A scorer that used P = 5 for W08 would charge −10 and pay only the +100 tier.

### G8. Time zones and DST

**G8a, travel.**
* Program V3. The user is at UTC+08:00 (`tz_offset_minutes = 480`) until 14 Mar, with full weeks at 18:00 local, W02-W09.
* W10:
    * Mon 8 Mar 06:30 +08:00 (Sun 7 Mar 22:30 UTC).
    * Wed 10 Mar 18:00 +08:00.
    * Sun 14 Mar 23:30 +08:00 (Sun 15:30 UTC).
* The user flies to the US West Coast (`tz_offset_minutes = −420`, after US DST began on Sun 14 Mar).
* W11:
    * Mon 15 Mar 06:00 −07:00.
    * Wed 17 Mar 07:00 −07:00 (14:00 UTC Wed).
    * A second session on Wed 17 Mar 18:00 −07:00 (01:00 UTC Thu 18 Mar).
    * Sun 21 Mar 18:00 −07:00 (01:00 UTC Mon 22 Mar).

| Check | Expected | A wrong rule would give |
| :--- | :--- | :--- |
| W10 gym sessions | 3: Mon 8, Wed 10 and Sun 14 Mar, by each event's own offset | Phone's current zone: Mon 8 Mar falls on Sun 7 Mar, so W09 gets 4 and W10 gets 2 |
| W11 gym sessions | 3: local dates 15, 17 and 21 Mar. The two sessions on 17 Mar count once | UTC dates: 15, 17, 18 and 22 Mar, so W11 gets 3 and W12 gets 1 |
| W10, W11 deduction | 0 | |
| Settled, now = Sun 21 Mar 23:30 −07:00 | W11 is **not** settled: no W11 vitality or deduction yet. W11's quota is already paid | |
| Settled, now = Mon 22 Mar 00:30 −07:00 | W11 is settled | |

**G8b, DST at a week edge.**
* A user in the US West Coast for the whole diary. `GameEnabled` on Wed 20 Oct 2027 12:00 −07:00. Program V3.
* W43 (Mon 25 Oct): full week at 18:00 −07:00.
* W44 (Mon 1 Nov): S on Mon 1 Nov and Wed 3 Nov at 18:00 −07:00, then Sun 7 Nov 23:30 −08:00. US DST ended at 02:00 that morning, so this is Mon 8 Nov 07:30 UTC.
* W45: full week at 18:00 −08:00.

| Check | Expected | A wrong rule would give |
| :--- | :--- | :--- |
| W44 gym sessions | 3. The local week has 169 hours | "Start + 168 hours" ends W44 at Sun 23:00 local, so W44 gets 2 (−10, tier 1 only) and W45 gets 4 |
| W44 quota and deduction | +250, 0 | |

Each event's own offset decides its local date and week (Q-G8). Swift's `WeekStats` used the phone's current zone; since 2026-12-04 (built ahead of the M7 gate on JBN's request; shipped in TestFlight build 16, 2026-12-05) it uses each entry's own offset, and the Swift test `anEntryFallsInTheWeekOfThePlaceItWasLogged` covers the G8a case. G8a itself stays a Rust test of the scorer. G8b agrees under both rules when the phone is in the same zone.

### G9. Corrections, death and Legacy

**G9a, a correction restores a Dead character (release on).**
* Full weeks W02-W07, then empty weeks W08 and W09.
* W10: one session on Wed 10 Mar, finished, with sets done, done, **skipped**. That is 2 working sets, so it is not a gym session.
* Empty weeks W11-W13.
* On Tue 6 Apr 09:00 (W14), a `SetCorrected` on the skipped set: done, 5 reps, 100 kg.

| Week | Before the correction | After the correction |
| :--- | :--- | :--- |
| W08 | 83 | 83 |
| W09 | 67 | 67 |
| W10 | 50 (w = 0) | 61 (w = 1 / 1.5 = 0.667) |
| W11 | 33 | 44 |
| W12 | 17 | 28 Critical |
| W13 | **0 Dead** | **11 Dying**: the character is restored |
| W10 deduction | −30 | −20, replacing the −30. The week still has one charge |

**G9b, after a new journey, Legacy is fixed.**
* As G9a, but `JourneyStarted` on Mon 5 Apr 10:00, before the correction on Tue 6 Apr.
* The correction is in journey 2's slice of the diary, so journey 1 never sees it.

| Check | Expected |
| :--- | :--- |
| Journey 1 (Legacy) | Dead, level 12, Fighter, Wed 6 Jan to Mon 5 Apr |
| Journey 2 | Level 1, 0 XP; W14 is its partial first week (not assessed); vitality 100 |
| Workout records | Unchanged: the corrected set shows as done in History |

**G9c, undo inside a session.**
* Full weeks W02-W07.
* W08: S on Monday and Wednesday. On Friday, three sets are logged, then the third gets `SetVoided { reason: undo }`, and the session is finished with 2 working sets.

| Check | Expected |
| :--- | :--- |
| W08 gym sessions | 2 |
| W08 | w = 1 (2 / 1.5), vitality 100, quota +100 only, deduction −10 |

Depends on the vitality target (R0b-Q1): with ceil(P/2) = 2 instead, G9a's W10 would have w = 0.5 and W13 would be 8.

### G10. Single-penalty property

A property test, not a fixed diary. It generates random diaries:
* P from 2 to 6;
* 0 to P + 1 sessions a week, some with fewer than 3 working sets;
* random pauses and game-off spans, some starting mid-week;
* random `SetCorrected` and `SetVoided` events, written after the week they change.

For every generated diary:
1. Each ISO week has at most one deduction entry.
2. A deduction appears only for a settled, counted week.
3. A week's charge is never more than 10 × P.
4. Adding a correction to a week replaces that week's entry; the number of entries doesn't grow.
5. Scoring the same diary twice gives identical output.

### G11. Rules version 0 matches the preview

`score_diary(diary, rules_version = 0)` must equal the shipped `XPPreview` on the same diary. A Swift test reads the same fixture and runs `XPPreview`.

The diary:
* S on Mon 4 Jan, before `GameEnabled`. The preview counts all history.
* Full weeks W02-W05.
* W06:
    * a free session on Monday with 3 working sets;
    * a program session on Wednesday with 2 working sets;
    * S on Friday.

| Check | Expected |
| :--- | :--- |
| Gym sessions (preview rule: finished, program day, at least 3 working sets) | 14: Mon 4 Jan, 12 in W02-W05, Fri in W06 |
| Quota | W02-W05: 4 × 250. W01 and W06 have 1 each, below tier 1 |
| Total XP | 14 × 100 + 1,000 = 2,400: level 6, 400 into the level |

The preview takes P from `dayLabels.count`, which equals P only for a program with no rest rows, as here.

### G12. Partial first week

* S on Mon 4 Jan 18:00, **before** `GameEnabled` (Wed 6 Jan 12:00).
* S on Wed 6 Jan 18:00 and Fri 8 Jan.
* W02 empty. Full weeks W03-W04.

now = Mon 1 Feb 00:30.

| Week | Counted | Vitality | Deduction | XP after |
| :--- | :--- | :--- | :--- | :--- |
| W01 | No (partial first week) | 100 | None | 612: 2 × 256 + 100 (tier 1 at 2 in-journey sessions). The 4 Jan session earns nothing |
| W02 | Yes, 0 sessions | 83 Healthy | −30 | 582 (level 2, 282 in) |
| W03 | Yes | 83 | 0 | 582 + 3 × 306 + 250 = 1,750 (comeback: gap from 8 Jan to 18 Jan is 10 days) |
| W04 | Yes | 83 | 0 | 2,768 (level 7, 218 in) |

### G13. Free sessions

* Full weeks W02-W07.
* W08: S on Monday, then **free sessions** (`day_index: null`) on Wednesday and Friday, each with 3 working sets of leg press.
* W09: a full week, plus a free session on Saturday with 3 working sets.

now = Mon 8 Mar 00:30.

| Check | Expected (R0b-Q4 Option B) |
| :--- | :--- |
| W08 gym sessions | 3 |
| W08 vitality | 100 |
| W08 deduction | 0 |
| W08 XP | 256 + 2 × 206 (show up 200, work 6, no Finish without a prescription) + 250 = 918 |
| W09 | 4 gym sessions, including the Saturday free session; no extra quota; deduction 0 |

The Saturday session counts: one gym-session definition applies to every rule, so the brief's "Saturday never counts" no longer holds (R0b-Q4).

### G14. A user who never trains

`GameEnabled` on Wed 6 Jan, then no sessions. now = Mon 1 Mar 00:30.

| Week | Vitality (release off) | Deduction charged | XP | Level |
| :--- | :--- | :--- | :--- | :--- |
| W02 | 83 | 30 | 0 | 1 |
| W03 | 67 | 30 | 0 | 1 |
| W04 | 50 | 30 | 0 | 1 |
| W05 | 33 | 30 | 0 | 1 |
| W06 | 17 | 30 | 0 | 1 |
| W07 | 1 Dying | 30 | 0 | 1 |
| W08 | 1 Dying | 30 | 0 | 1 |

XP never goes below 0, and nothing is owed later.

## Questions the diaries raised

Working the numbers by hand surfaced these. **All ten are decided as recommended** (JBN-decision, 2026-12-02).

| # | Question | Decision | Diaries |
| :--- | :--- | :--- | :--- |
| Q-G1 | Do Finish, Work and Beat XP apply to a finished session that isn't a gym session (fewer than 3 working sets, a second session on the same date, or a free session under Q4 Option A)? | No: only gym sessions earn per-session XP. It keeps "attendance first" and stops two sessions on one date earning twice | G8a, G9, G11, G13 |
| Q-G2 | Is a pause's `until_date` a paused day? | No: "reaching until_date ends it" (A14), so the pause ends at 00:00 local that day | G5a, G5b |
| Q-G3 | Is the weekly quota paid in a week that is partly paused or game-off? | Yes: the quota is only ever a bonus, so paying it can't punish anyone | G5a, G6a |
| Q-G4 | Do game-off days count in a comeback gap? | No: left out like paused days, so the off period leaves no trace | G6a |
| Q-G5 | Do sessions logged while the game is off earn XP? | Yes: XP is never reduced because of time, and turning the game on again resets nothing. Those weeks still get no deduction | G6b |
| Q-G6 | After the permanent-death release, can training revive a Dead character before a new journey, or only a correction? | Only a correction. Dead holds from the first counted week at 0 until a correction changes that history; new sessions don't revive. This matches the amendment's wording ("a diary correction that lifts vitality above 0 restores the character") | G4 |
| Q-G7 | Does the class's 2-review hysteresis apply when leaving Squire, and is Starter reached at the 8th session or at the next weekly review? | At the next weekly review, with no hysteresis for the first class: there is no earlier class to protect | G1a |
| Q-G8 | Which week does a travelled session belong to: the week by the event's own offset (R0b) or by the phone's current zone (`WeekStats` today)? | The event's own offset. `WeekStats` moved to it 2026-12-04, ahead of the M7 gate on JBN's request (not shipped yet) | G8a |
| Q-G9 | What does the scorer do with a pause longer than 21 days, which the app never writes? | Treat it as ending 21 days after its local start date. The diary is never rejected | G5c |
| Q-G10 | The amendment's tests mention a "backfilled session". The diary can't log a past-dated session; `SetCorrected` and `SetVoided` are the only changes to the past. | Use corrections for these tests, as G9 does, and add no new event (the author ruled out unnecessary events). The amendment test is reworded to match | G9 |

## Requirements from the review

The author added these on 2026-12-02 (JBN-decision). Each is already met by a decided rule, which the named diary tests. None adds a new mechanic.

| Requirement | Met by | Tested in |
| :--- | :--- | :--- |
| Injury protection: an injured user isn't punished for adjusting their training | D4: alternative sessions count like any session (R0b-Q4), and the 3-week capped Pause leaves no trace. No separate recovery mode: D4 rules out an unlimited one | G5, G13 |
| No XP farming: repeating or splitting sessions on one date earns no extra XP | At most one gym session per local date; only gym sessions earn per-session XP (Q-G1); the quota pays once per tier | G8a, G9c, G13 |
| Deterministic corrections: rescoring gives the same result, with no duplicate XP, deductions or vitality changes | Progress is a pure function of the diary; a correction replaces a week's deduction | G9, G10 |
| Permanent death is final: training, waiting or switching programs never reverses it | Only a diary correction restores a Dead character (Q-G6), and a new journey makes death final | G4, G9 |
| No manipulation through program switching | A week with a version change uses the lower P for every session that week | G7 |
| Gradual recovery: one workout never puts vitality back to 100 | Vitality is the mean over the last 6 counted weeks | G2, G4 |
| Workout history is kept, whatever happens to the character | Workout records are never deleted by death or a new journey (amendment, Decided) | G9b |

## Not covered here

* The notification planner (gap alerts, recap, nudges). Its goldens are a separate list, written with E2.2.
* Class rules beyond Fighter. One diary per class is added in E2.3, when the class numbers are confirmed.
* Performance: one year of events under 300 ms (brief) is a benchmark, not a golden diary.
