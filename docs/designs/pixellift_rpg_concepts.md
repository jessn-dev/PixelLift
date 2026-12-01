# PixelLift: Habit Layer, RPG Game Skin, Name and 8-bit Logo

* **Author:** Jesse Ngolab
* **Date:** 2026-11-18
* **Status:** Brainstorm, current model after Goldfish round 2 and author rounds 1-6
* **History:** every round, finding and the full Goldfish round 1 and 2 reports are kept in [docs/archive/pixellift_rpg_brief_history.md](../archive/pixellift_rpg_brief_history.md). This file states only the current model. Where it disagrees with the history, this file wins.

Each item below is tagged **[Decided]** (the author chose it) or **[Proposed]** (a reviewer or Claude suggested it; the author confirms it in `/egm-draft` or the R0 rules spec).

## Overview

**PixelLift** is the app name for the offline iPhone workout tracker from Epic 1 [Decided]. This brief adds two optional layers on top of it, for the author and 1-5 friends, at $0, with no backend and no LLM [Decided].

The goal is to stop a repeat of the author's 2024 slide: they stopped showing up to the gym, lost motivation and gained fat. They felt they weren't progressing and had sudden motivation dips they never get from games. They are also socially awkward, so a shareable card gives them a low-pressure reason to engage with people.

1. **Habit layer** [Decided]: a weekly quota based on the program's planned gym days, a comeback bonus after a gap, and local phone notifications (a daily nudge whose time is learned from your own logs, a gap alert, and a Sunday recap). It is offered after the first finished session and works with the game switched off.
2. **Game skin** [Decided], opt-in: XP and levels (mostly for showing up), a class from **how** you train, a stance label from **how often** your program asks you to train, and a share card sent through the iPhone share sheet.

Everything is **calculated from the workout diary every time, never stored** [Decided]: `progress = score(diary, rules_version)`.

The work also changes Epic 1 [Decided]. Epic 1 now imports the author's current 3-day `.xlsx` program as well as the coach `.ods` files, and the diary gains activities (cardio and recovery walks), free sessions and timed sets. These must be in Epic 1's event format before M2 (see "Epic 1 amendments").

Side tracks: the name (PixelLift, decided) and an 8-bit retro logo.

## Analysis

### Glossary

| Term | Meaning |
| :--- | :--- |
| **P** (planned gym days) | The number of non-rest days on the training sheet of the active program version. Coach V2-V6: 5. Current `.xlsx`: 3. Walks, cardio and optional days are not gym days. [Proposed] |
| **Week** | A local ISO week, Monday to Sunday. This is not Epic 1's rotation counter `SessionStarted.week`. [Proposed] |
| **Working set** | A logged set of kind prescribed or extra, status done, not voided, after corrections. Warm-ups don't count. |
| **Gym session** | A finished session on a program day with at least 3 working sets. At most one per local date. |
| **Free session** | A session not tied to a program day (`day_index: null`), for Saturday abs, home workouts and off-plan days. The rotation ignores it. [Proposed] |
| **Activity** | A logged block of cardio or recovery (walk, mobility) with a duration in minutes. [Decided: kinds and duration] |
| **Qualifying day** | A local date with a gym session, or with at least 10 activity minutes. Under 10 minutes is logged but doesn't count as showing up. [Decided] |
| **Gap** | Days since the last gym session. Activities don't end a gap. [Proposed] |

### What the reviewers agree on

* Progress is calculated, never stored: no XP events, no SwiftData model for progress, no migration. Changing a formula is a code change, and history is recalculated.
* Nothing about the game appears on the set-logging (NOW) screen.
* The scorer is a pure Rust function. Its input is the same `DiaryFile` JSON used for export and restore.
* Local notifications cost nothing and need no server. iOS gives the app no signal while it is closed, so every reminder is planned in advance from the diary.
* XP alone fades within about 4-6 weeks. The habit layer is what carries a dip.

### Risks still standing

1. **Timeline.** The current 12-week program started 2026-11-16 and ends around 2027-02-08. Epic 1 M2-M5, then Epic 1b, then the habit layer will land after it ends. Mitigation: start a zero-code habit check now (OQ-PROXY), and keep the success test relative to whatever program is active.
2. **Epic 1 grows.** A second recognizer, free sessions, activities, timed sets and the unknown-event case all land before M2. Mitigation: freeze the data contract (R0a) first, and build the `.xlsx` path first inside M2 so real logging starts sooner.
3. **The class rarely changes on the current plan.** You'd be Squire for about 3 weeks, then Paladin (or Fighter if walks aren't logged) for the rest of the 12 weeks. Accepted: other classes appear as "???" silhouettes and unlock when earned.
4. **Notification fatigue and silence.** A bad week sends the most reminders, and a closed app gets no new ones scheduled. Mitigated by the back-off ladder, earned silence, pre-scheduling 3-4 weeks ahead, and one notification per date.
5. **Rules changes rewrite identity.** A rules v2 can lower a level or change a class after a card was shared. Decided: drops are allowed and the app states the real reason; cards carry "rules v1 · date" (OQ-RULES-CHANGE).
6. **Privacy.** The `.xlsx` holds body weight, body-fat estimates and the gym name. The diagnostics export must include only the selected sheets, and the committed fixture must be trimmed. The repository stays private.

### Ideal Final Result

The app knows, from the diary alone, what you planned, what you did and when you usually train. It reaches you at the right moment during a dip without a server and never punishes a missed day. The same diary always gives the same level, class and card.

### Current model: habit layer

**Weekly quota** [Decided: program-relative; Proposed: numbers]

* Tier 1: ceil(P / 2) gym sessions in the week. Tier 2: P gym sessions.
    * `.xlsx` (P = 3): tier 1 at 2 sessions, tier 2 at 3.
    * Coach (P = 5): tier 1 at 3, tier 2 at 5.
* Activities and Saturday never count toward the gym tiers [Decided: Saturday optional]. An optional "side quest" for activities is a later idea.
* Mid-week version switch: use the lower P of the two versions that week, so a switch never makes the week harder [Proposed].

**Comeback** [Proposed]: after a gap of 8 or more days, the next 3 gym sessions earn a comeback bonus. A new gap of 8 or more days restarts it.

**Notifications** [Decided: three kinds, local only, learned nudge time, back-off; Proposed: exact rules]

| Kind | When it fires | Cancelled by | Back-off and limits |
| :--- | :--- | :--- | :--- |
| Gap alert | after ceil(7 / P) + 1 days with no gym session (P = 3: 4 days; P = 5: 3 days), then at 7, 14 and 21 days | any gym session | Pre-scheduled at every save, so it still fires if the app stays closed |
| Sunday recap | Sunday 7 pm | rewritten at every save | The next 4 Sundays are pre-scheduled. Only the next one carries numbers ("Your week: 2 of 3 sessions, tier 1 reached"). Later ones are generic ("New week. Full Body A is next.") |
| Daily nudge | at a time learned from your logs (below), only on planned gym weekdays | a gym session or activity that date | Armed only after a missed planned gym day ("earned silence"), so an on-track week gets none. Stops after 2 unanswered nudges in a row. |

* At most one notification per local date. If two collide, the gap alert wins, then the nudge, then the recap.
* Quiet hours default to 22:00-07:00 and always win.
* Reschedule on app launch, on every saved event, on settings changes and on time-zone changes. Use stable notification IDs.
* At most about 10 notifications are pending.
* Wording is neutral or inviting, never "you failed". The comeback bonus is only mentioned once you qualify.
* The permission prompt appears after the first finished session. Consider iOS provisional authorization so a "Don't Allow" doesn't lock the app out.
* Each kind can be turned off on its own.

**Learned nudge time** [Decided: from the user's own data; Proposed: rules]

* **Usual start:** the `SessionStarted` time of gym sessions, in local wall-clock time, as the median over the last 6 weeks per weekday. A weekday with fewer than 3 sessions falls back to the median over all days. The day starts at 04:00, so a 00:30 session counts as the previous evening.
* **Usual start before 9:00** (with ±30 minutes of hysteresis so it doesn't flip week to week): the nudge fires the evening before at 20:00 ("Tomorrow: Full Body B").
* **Usual start at 9:00 or later:** the nudge fires 1 hour after the usual start.
* **First sessions:** no daily nudge until 4 gym sessions are logged.
* **Planned gym weekdays** come from `planned_weekdays` on the program version. They are prefilled from day labels like "Monday · Full Body A" and confirmed on the review screen with 7 toggles. If missing, they come from weekdays trained in at least half of the last 6 weeks [Proposed].

### Current model: game skin

**XP** [Decided: attendance-first, never subtracted for time; Proposed: numbers, tuned in R0b against golden diaries]

| Source | XP |
| :--- | :--- |
| Show up (gym session) | clamp(round(600 / P), 100, 200): P = 3 gives 200, P = 5 gives 120 |
| Finish (at least 66% of prescribed working sets, so roadmap weeks with 2 of 3 sets still count) | +50 |
| Work | +2 per working set, capped at +40 |
| Beat (highest tier per exercise: last time +10, 6-week best +15, best ever +25; same set position, exact kg with 0.5 kg tolerance; timed sets by duration) | capped at +60 per session |
| Cardio activity | +1 per minute, from 10 minutes, capped at +60 per day |
| Recovery activity | +20 per day |
| Quota tier 1 / tier 2 | +100 / +150 |
| Comeback | +50 per session, for 3 sessions |

* Going from level L to L+1 costs 300 + 50 × (L − 1) XP.
* A full `.xlsx` week (3 gym sessions, 2 walks) earns roughly 1,200 XP, about one level a week early on.
* Level-up celebrations happen only after a live Finish, never on rebuild, restore or a rules change.

**Class** [Decided: from how you train; nine classes; Bard hidden; reachable classes built, the rest shown as "???"; Proposed: rules and order]

The class is reviewed weekly from the last 42 days of logs. The first rule that matches wins: a fixed priority list is easy to explain and test. A new class must come first at 2 weekly reviews in a row before it changes.

| Order | Class | Rule | Slice 1 |
| :--- | :--- | :--- | :--- |
| 1 | Squire | fewer than 8 gym sessions ever | built |
| 2 | (Resting) | fewer than 4 qualifying days in the last 42 days: keep the current class and show "resting" (display only, uses today's date) | built |
| 3 | Ranger | cardio minutes are at least 50% of all training minutes (lifting minutes = session start to finish, capped at 120) | "???" |
| 4 | Paladin | Fighter's rule, plus a recovery activity in at least half of the weeks in the window | built |
| 5 | Cleric | recovery activity days are at least as many as gym days | "???" |
| 6 | Mage | at least 25% of gym sessions include a drop set | built |
| 7 | Rogue | at least 40% of working sets are in supersets or giant sets | built |
| 8 | Fighter | at least 60% of working sets are straight sets (one exercise per block, no drop set) | built |
| 9 | Monk | at least 50% of working sets are marked bodyweight or have a time target (a blank weight never counts) | "???" |
| 10 | Druid | nothing above matched, with at least 8 gym sessions in the window | "???" |
| — | Bard | needs data about other people | hidden until multiplayer |
| 11 | (keep) | otherwise keep the current class | — |

* **Expected path:** coach V2-V3 Fighter, V4 Rogue, V5 Mage, V6 Rogue; current `.xlsx` Paladin (Fighter if walks aren't logged).
* **"???" classes** have their rules written in R0 but stay disabled in slice 1. They need sprites and golden diaries before they can be earned.
* **Class card:** shows each metric against its threshold ("Paladin: 82% straight sets, needs 60%; recovery in 5 of 6 weeks, needs 3").
* **Fighter** is a straight-set rule, not a rep-range rule, which keeps round 1's rejection of rep-range classes.

**Stance** [Decided: a fixed label from the program's day count]

| Program P | Stance |
| :--- | :--- |
| 5 or more | Frenzy |
| 4 | Steady |
| 3 or fewer | Fortress |

The stance needs no calculation and never changes because of attendance, so it can never feel like a demotion. A message appears only when you activate a program version with a different P ("New program: Fortress stance"). Your current `.xlsx` is Fortress.

**Where it appears**

* After **Finish session**: an XP receipt and any level-up.
* On **Home**: level, XP bar, class, stance and "this week 2/3".
* "Explain my XP" and "Explain my class" lists.
* Nothing on the NOW logging screen.

**Share card:** a PNG rendered with `ImageRenderer` and shared with `ShareLink`. It explains itself ("Level 8 Paladin · 31 workouts") and hides weights and exercise names by default. It carries "rules v1 · date", and can end with a challenge line ("Your move: 3 this week?").

### Current model: engine and observability [Proposed]

* **Language:** Rust, in `core`, with two new FFI calls:
    * `score_diary(diary_json, rules_version)` uses event times only.
    * `plan_notifications(diary_json, now_local, tz_offset, settings)` returns the full list of notifications to schedule. Swift only schedules what it returns.
* **Tests:** golden event fixtures in `fixtures/events/`, shared by Rust and Swift tests, plus a property test that never more than the cap fire in any rolling 7 days.
* **Speed:** under 300 ms for one year of events (about 32,000) on the phone, cached in memory only.
* **Cache:** a disposable `UserDefaults` cache is allowed for the last-celebrated level, the last-seen rules version and the baseline start date. It is never the source of truth.
* **Debugging:** a debug screen lists pending notifications with the reason for each (kind, learned time, ladder step), plus the authorization status. Logging uses `os.Logger` categories `rpg` and `notify`. `rules_version` and `core_version` go in the export and the card metadata.

### Epic 1 amendments

These go into `docs/designs/epic1_import_and_offline_logging.md` as "Review round 2 amendments" before M2.

**Written into the Epic 1 design on 2026-11-22.** That section is now the source of truth for A1-A15. Differences from the table below:
* A10, A14 and A15 are specified there but built in PixelLift R1. This is safe because A5 lets older builds keep and skip unknown events.
* A10 became a `PlannedWeekdaysSet` event instead of a field on the program version, so weekdays can be changed later.
* A6 leaves out `local_date` and `source`. The date comes from the event time, and `source` waits until something can create planned activities.
* LiftVault `.xlsx` files are told apart from the personal layout structurally: the personal header has a day column (`Session`, `Day` or `Workout`), and LiftVault uses day heading rows instead. Non-matching `.xlsx` files get a new `UnsupportedLayout` error.

| # | Change | Status |
| :--- | :--- | :--- |
| A1 | `.xlsx` on by default, read by a separate `HeaderTableRecognizer`. It treats the day column as the day (a new day on each value change, with fill-down), knows header synonyms ("Session", "Rep target"), ignores and reports once the "Actual" and "Starting guidance" columns, and joins the Sets and Rep target cells into canonical text ("3sets 8-12reps") so the existing grammar runs. It scores `Training_#1` above `Workout Log`, and is gated at 100% on its own fixture. | Decided (option A) |
| A2 | Both the `.xlsx` and the coach `.ods` must pass before Epic 1 leaves M2. The `.xlsx` path is built first. | Decided |
| A3 | The fixture is named `fixtures/personal_xlsx/` (not "group C", which is the RFC's Power Muscle Burn). It is trimmed to `Training_#1` and `Split_Training`, and the trimming is noted in `fixtures/README.md`. | Proposed |
| A4 | About 15 places in Epic 1 and the RFC say `.xlsx` is refused (non-goals, CUJ 6, reader, picker, error table, Info.plist, bridge tests, M2 gate). Update them, and decide what LiftVault `.xlsx` files do now that the reader accepts `.xlsx`. | Proposed |
| A5 | An unknown-event case: `DiaryEvent.unknown(type, schemaVersion, payload)` is kept in the store and export, skipped by projections and the scorer, and accepted on restore. | Proposed (all reviewers) |
| A6 | `ActivityLogged { activity_id, session_id, kind: cardio / recovery / other, duration_minutes 1-600, local_date, source: manual / planned, note? }`, plus `ActivityCorrected`, `ActivityVoided` and an `ActivityView` projection. Hours typed in are converted to minutes, rounding half up. | Decided: kinds and duration; Proposed: shape |
| A7 | Free sessions: `SessionStarted.day_index: null`, ignored by the rotation. A quick-log activity writes a free session around it, so every activity belongs to a session. | Proposed |
| A8 | `set_group_index` (and the technique kind) on `SetLogged`, so the scorer knows which logged set was a superset member or drop set. | Proposed |
| A9 | Timed sets: `duration_seconds` on performed sets, grammar for "N sec / secs / s / seconds", a seconds field on the NOW card when the target is seconds, and a "timed" toggle in Add exercise. This removes "time" from Epic 1's non-goals. | Decided: planks as sets × time; Proposed: shape |
| A10 | `planned_weekdays` metadata on a program version, confirmed with 7 toggles on the review screen. It is read only by the habit layer, never by the rotation, which stays calendar-free. `Split_Training` is not parsed at gate quality; it is shown as a read-only note. | Proposed |
| A11 | The diagnostics export includes only the selected sheets, or names every included sheet in the consent dialog. | Proposed |
| A12 | Overrides of Epic 1 and RFC non-goals for this feature's scope: notifications, PR detection ("beat"), session summaries (XP receipt), `.xlsx`, time notation. | Decided |
| A13 | Epic 1 amendment #6 moves `concepts_brief.md` to `docs/archive/`. This brief was renamed from `concepts_brief.md` to `docs/designs/pixellift_rpg_concepts.md` on 2026-11-22 so that step can't archive it. | Done |
| A14 | `PauseStarted { reason: injury / illness / travel / other, until_date }` and `PauseEnded` events (see OQ-PAUSE). | Proposed |
| A15 | `GameEnabled { at }` event, written the first time the game skin is switched on (see OQ-START-LEVEL). | Proposed |

### App name and logo

* **Name: PixelLift** [Decided 2026-11-23]. It combines the 8-bit "pixel" with lifting, and at 9 characters it fits under a home-screen icon.
    * The first choice, PixelGrind (decided 2026-11-18), turned out to be taken on the App Store when the app record was created on 2026-11-23. PixelLift was available as an App Store name that day (checked by the author in App Store Connect).
    * The 2026-11-18 web search for PixelGrind is kept in [the brief history](../archive/pixellift_rpg_brief_history.md).
    * The USPTO trademark search, domain and social handles are **not checked yet**.
    * The bundle ID stays `io.github.jessn-dev.WorkoutApp`. Only the display name changes.
* **Logo** [Decided: 8-bit retro; Proposed: details]:
    * **Motif:** a chunky pixel dumbbell whose bar is a segmented gold XP gauge, optionally with heart-container plates or a checkpoint flag. No human figures. It should look different from Habitica.
    * **Palette** (PICO-8 style, 6 colours at most): navy `#1D2B53`, gold `#FFEC27`, red `#FF004D`, off-white `#FFF1E8`, green `#00E436`, optional purple `#7E2553`.
    * **Format:** drawn on a 16×16 or 32×32 grid and scaled to 1024×1024 with nearest-neighbour only. An opaque PNG with no text and no gradients, with dark and tinted variants. Check how iOS 26's layered icons treat it.
    * **Reuse:** 16×16 item sprites per class (sword, staff, bow…), rendered with `.interpolation(.none)`, and a free OFL pixel font such as "Press Start 2P" (verify the license).
    * **Time box:** about one evening.

## Goals vs. Non-Goals

* **In-Scope Goals:**
    * **G1:** Habit layer: program-relative weekly quota, comeback bonus, gap alert, Sunday recap and learned daily nudge. All local, independent of the game toggle, offered after the first finished session.
    * **G2:** Game skin, opt-in: XP and levels from the diary, never stored, never reduced because of time.
    * **G3:** Class from how you train: Squire, Fighter, Paladin, Mage and Rogue can be earned in slice 1; Ranger, Cleric, Monk and Druid are shown as "???"; Bard is hidden.
    * **G4:** Stance as a fixed label from the program's planned gym days.
    * **G5:** Share card through the share sheet, self-explaining, with weights and exercise names hidden by default.
    * **G6:** Epic 1 amendments A1-A15 written into the Epic 1 design before M2: `.xlsx` import, activities, free sessions, timed sets, the unknown-event case, `set_group_index`, planned weekdays, pause and game-enabled events.
    * **G7:** Cardio and recovery logged as activities (duration in minutes or hours); abs logged as sets, planks as sets × seconds.
    * **G8:** Versioned rules (`RulesV1`) with golden test diaries: recalculating from scratch equals step by step, and export then restore gives the same result.
    * **G9:** A success measure agreed before building, calculated outside the XP rules and shown on a debug screen.
    * **G10:** Debug visibility: pending notifications with reasons, "Explain my XP", "Explain my class".
    * **G11:** Display name PixelLift and an 8-bit icon, off the critical path.
* **Out-of-Scope Non-Goals:**
    * Backend, accounts, sync, server push notifications, leaderboards, PvP, raids, guilds and live feeds.
    * LLM, wearables, Apple Health and Apple Watch (for now).
    * Stored RPG data or XP events in the diary or SwiftData. A disposable `UserDefaults` cache is allowed.
    * XP penalties, daily streaks and shield items.
    * Choosing a class by hand; Bard before multiplayer.
    * 1RM or RPE-based XP; calorie logging.
    * HYROX-style scored workouts (for time, AMRAP, EMOM). They need a score model and the L2 PDF import.
    * Parsing nutrition, mindset text or the free-text training window.
    * Game elements on the NOW logging screen; rest-timer mini-games, skill trees, loot and crafting.
    * Story, unlocks beyond class silhouettes, daily goals and multiplayer (later).
    * Body measurements and importing past workout logs (a later diary epic).
    * Payments, a cosmetics store and an App Store release; buying a domain for now.

## Alternatives Weighed

* **Blueprint 1RM × RPE XP formula.** Rejected: the coach program has no weights or RPE, estimated 1RM is unreliable at 12-15 reps, and 1RM is an Epic 1 non-goal.
* **Blueprint backend, LLM parser, Flutter or React Native, wearable anti-cheat, PvP, raids, subscriptions.** Rejected: they conflict with offline, $0, no LLM, Rust and Swift, and a 1-5 person audience.
* **Storing XP as diary events, or a stored SwiftData progress summary.** Rejected: corrections need compensating events, rebalancing becomes impossible, and it costs a migration.
* **Daily streaks and a "Rest Shield".** Rejected: they punish, and a shield isn't needed when nothing decays.
* **A class from rep ranges.** Rejected: it would never change for this author. Fighter uses straight sets instead.
* **Classes from the program document** (the author's Gemini framework: split, mindset text, nutrition, rest periods). Rejected: every coach version says 6x a week and 1 minute rest, so the class would never change; mindset and nutrition text can't be calculated; rest isn't logged. Kept: the idea that style and frequency are separate.
* **A class or stance that changes with attendance.** Rejected by the author: training less must never look like a demotion. Stance became a fixed program label, and adherence is handled by the quota and notifications.
* **An XP multiplier for frequency.** Rejected: more sessions already earn more XP, and a multiplier would leave 3-day friends far behind.
* **Building all nine classes at once.** Rejected by the author after review: on the current plan only Squire and Paladin would appear during the success window. Reachable classes come first, the rest as silhouettes.
* **Logging cardio calories, incline and speed.** Rejected by the author: duration only. Treadmill calories are unreliable.
* **Abs as a duration activity.** Rejected by the author: abs are sets, and planks are sets × seconds.
* **A fixed 6 pm nudge, or reading the training window from the program file.** Rejected: users train at different times (the author trains at 6 AM), and the window wording differs in every file. The time is learned from the diary.
* **Notifications as part of the game toggle.** Rejected by the author: the main defence against a dip has to work with the game off.
* **Epic 1 option B (keep `.ods` only) and option C (hand-convert the `.xlsx` to the coach layout).** Rejected by the author: the baseline has to measure the program actually being trained, and a hand conversion helps no friend.
* **Parsing `Split_Training` into rotation days.** Rejected [Proposed]: walks would become the next suggested day, and a skipped walk would block the next gym day.
* **HYROX workouts in slice 1.** Rejected: they need a score model and PDF import (L2).
* **Names StatForge, IronVanguard and ArchFit.** Rejected:
    * StatForge collides with StatForge Soccer and Baseball and the "StatusForge" RPG app.
    * IronVanguard collides with Com2uS's "Ares: The Iron Vanguard".
    * ArchFit reads as a foot-arch app.
    * Round 1 names (Rep Party, Save Point, Bitbell and others) were not chosen.
* **Habit-only version** (no game skin). Kept as the fallback if the success test fails.

## Key Decisions & Staging for Next Steps

**Decided by the author**

* Secondary, optional layers for the author and friends; $0, no backend, no LLM; monetization only with traction.
* Name PixelLift; 8-bit retro logo.
* Habit layer separate from the game skin. Notifications are local, three kinds, with the nudge time learned from the user's logs and the back-off accepted.
* Game skin: XP and levels, a class from how you train (nine classes, reachable ones first, Bard hidden), stance as a fixed program label, share card.
* Cardio and recovery as activities, duration in minutes or hours; abs as sets; Saturday optional, and under 10 minutes doesn't count.
* Epic 1 imports the `.xlsx` too. Both formats gate M2, `.xlsx` first.
* Built after Epic 1 and Epic 1b. Start at level 1; earned-silence nudges; friends install the app; no game on the logging screen; LiftVault waits for L1.
* Success test: strict. Zero-code habit check starts now. Level drops are allowed with an honest reason. Pause mode for injury, illness and travel. Beat has three tiers.

**Staging** [Proposed]

1. **Now:** a zero-code habit check while building (OQ-PROXY).
2. **R0a, data contract, before Epic 1 M2:** amendments A1-A15 written into the Epic 1 design (done 2026-11-22). The golden JSON fixtures are written during M3.
3. **Epic 1 M2-M5** with the amendments, `.xlsx` first inside M2.
4. **R0b, rules spec, during Epic 1 M5:** quota, XP numbers, class rules, notification rules, success test, golden diaries.
5. **Epic 1b** (AWS backup), including the new event types.
6. **R1:** habit layer plus XP and levels, the receipt and the Home card. This tests the hypothesis.
7. **R2:** class (reachable set), "Explain my class", share card, learned nudge, stance label.
8. **R3, only if the success test passes:** remaining classes, unlocks, story.
9. **WS-D, brand, in parallel:** trademark and domain check for PixelLift, icon, display name.

**Changes after the brainstorm (2026-11-22)**

* **XP preview pulled into Epic 1** (JBN-decision, option b): attendance-only XP and level shown on Home as "preview" (+100 per gym session, weekly quota +100 / +150, level cost 300 + 50 × (L−1)). It is computed in Swift from the diary. R0b and the Rust scorer replace it, and the numbers may change.
* **Activity goal 60 min a week by default**, adjustable.
* **Idea logged, not decided: an "overtraining" signal.** The author suggests that training well past the plan could be flagged. Cautions:
    * Activity minutes alone can't show overtraining. Walking 120 min isn't overtraining; it depends on lifting load, intensity, sleep and recovery, which the app doesn't measure.
    * A warning would be a health claim the app can't back up.
    * If built, it should be a neutral "well above your plan this week" note, never a medical warning. Decide in the habit-layer design.

**Questions resolved during brainstorming** (all ten former open questions are now decided; items marked [Proposed] inside them are confirmed in `/egm-draft` or R0)

* **OQ-SUCCESS [Decided: strict]:** gym sessions ≥ P in at least 6 of 8 ISO weeks, no gap over 9 days between gym sessions, and adherence at least the baseline. Calculated outside the XP rules.
* **OQ-PROXY [Decided: yes]:** start now, while building: recurring iPhone Reminders the evening before each planned gym day, plus a Sunday text tally to one friend ("3/3 this week"). Its weekly counts are the baseline for OQ-SUCCESS.
* **OQ-RULES-CHANGE [Decided: drops allowed, with an honest reason]:** a rules change or a correction may lower XP and level. The app states the real cause ("Rules updated: cardio XP lowered. Level 12 → 11." / "You deleted a 300-minute walk. −240 XP."). XP never drops for missed days (G2). Shared cards are pictures and can't be updated; they carry "rules v1 · date".
* **OQ-PAUSE [Decided: a Pause mode exists; Proposed: in slice 1 with these rules]:** for injury, illness or travel. You choose a reason and an end date (at most 3 weeks; it ends on its own). While paused: no quota, no gap alerts or nudges, the class doesn't go "resting", and nothing is lost. On return: a "welcome back" message instead of a gap alert; the comeback bonus doesn't apply to a paused gap. Paused weeks are left out of the 8-week success window, which extends to compensate. Needs `PauseStarted` and `PauseEnded` events in the R0a data contract (amendment A14), because a pause is user intent, not something the engine can calculate.
* **OQ-BEAT [Decided: three tiers]:** each exercise earns only its highest tier: beats last time +10, beats the best in the last 6 weeks +15, beats the best ever +25 ("new record"). Capped at +60 per session. Same set position, exact kg with a 0.5 kg tolerance, timed sets by duration.
* **OQ-START-LEVEL [Decided: always start at level 1]:** XP, level and class count only events after the game skin is first switched on. That date is the source of truth, so it can't live in the disposable cache: a `GameEnabled { at }` event in the diary (amendment A15) [Proposed]. Switching the game off and on later does not reset it [Proposed]. The habit layer still uses all history.
* **OQ-NUDGE-ARMING [Decided: earned silence]:** the daily nudge only arms after a missed planned gym day. An on-track week gets no nudges.
* **OQ-FRIENDS [Decided: friends install the app too]:** each friend has their own phone-only diary; there is no server, so nothing is shared except cards. Distributing to friends needs TestFlight, which needs the paid Apple Developer Program the author already plans to join.
* **OQ-NEW-BEST [Decided: nothing on the logging screen]:** beats and new records appear only in the XP receipt after Finish.
* **OQ-ORDER [Decided: after Epic 1b]:** build order is Epic 1, then Epic 1b (AWS backup), then the PixelLift layers. Consequence: the habit layer arrives even later, so the zero-code habit check (OQ-PROXY) carries the gap. The Epic 1 data-contract amendments (A1-A15) still land before Epic 1 M2, and Epic 1b must upload the new event types.
* **OQ-LIFTVAULT [Decided: not supported yet]:** LiftVault `.xlsx` files still get the "not supported yet" message until L1. The `HeaderTableRecognizer` accepts only files it scores as the personal table layout.
