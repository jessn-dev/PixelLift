# PixelLift: RPG Layer (XP, Levels, Class, Share Card), App Name and 8-bit Logo

* **Author:** Jesse Ngolab
* **Date:** 2026-11-18

## Overview

An **optional** game layer on top of the offline workout tracker from Epic 1. It is built for the author and a few friends. The goal is to stop the kind of slide the author went through in 2024, when they stopped showing up to the gym, lost motivation and gained fat.

Slice 1 contains:

* **XP and levels**, computed on the phone from the workout diary Epic 1 already records. XP comes mainly from showing up and finishing sessions, with smaller bonuses for beating your previous weight or reps on the same exercise. XP is never removed because you missed days.
* **A class** that shifts as your training changes over the months.
* **A share card**: a picture of your progress sent through the iPhone share sheet, for example to friends in iMessage.

There is no backend, no LLM and no cost. The RPG layer stays secondary to the tracker, while the app's look (an 8-bit retro logo) leans into the game.

Two side tracks run alongside it:

* choosing an English app name (words around fit, gains and reps; a fun and social feel)
* designing an 8-bit retro logo

Where this comes from:

* The author felt they weren't progressing and had sudden motivation dips, which they don't get from video games.
* What keeps them playing games: level-up moments, unlocking things, short daily goals, story, and playing with others.
* For them, "progressing" means heavier weights or more reps, showing up consistently, and how they look. Appearance belongs to a later diary epic.
* They are socially awkward and hope the app gives them a reason to engage with people.
* Story, unlocks, daily goals and multiplayer are wanted **later**, not in slice 1.

## Analysis

Seven reviewers looked at the idea independently. They had no access to the conversation and could not open URLs. Market claims in the author's blueprint (`docs/notes/rpg_blueprint_extracted.md`) are unverified. Only the M1 build spike exists as code, so every claim about events refers to the Epic 1 design document.

### Where all reviewers agree

* **Progress is calculated, never stored.** XP, level and class are worked out from the diary every time they're needed: `progress = score(diary, program versions, rules_version)`.
    * This adds **no new diary event types** for lifting, **no SwiftData model** and **no data migration**.
    * Epic 1b gets nothing new to upload, so this layer can ship before or after 1b.
    * Changing the formula is a code change, and all history is recalculated with the new rules.
    * This extends the RFC's own goal that the phone is the whole product.
* **Nothing about the game appears while you log a set.** The guided "NOW" screen stays exactly as Epic 1 designed it. Game feedback appears only after **Finish session** and on the Home screen.
* **The blueprint's 1RM × RPE XP formula is rejected.** Your coach's program has no weights and no RPE, an estimated 1RM is unreliable at 12-15 reps, and 1RM is a non-goal in Epic 1.
* **The blueprint's backend, LLM, wearables, PvP, raids and subscriptions don't fit** the author's constraints.
* **A class based on rep ranges would never change** for this author. Every coach version (V2-V6) is high-rep hypertrophy.
* **XP alone fades.** XP and levels without a consistency mechanic are expected to lose their pull within about 4-6 weeks.

### Main risks

**Blockers**

1. **Nothing reaches you during a dip.** XP, levels and the share card only show up *after* a session, inside the app. In a dip the app stays closed, and that is exactly what happened in 2024. XP that never drops also makes a lapse invisible: at level 15, two missed weeks change nothing on screen. Level-ups also get rarer as the curve rises, just as the novelty wears off.
    * **Fix:** at minimum, a weekly quota with tiers plus a comeback bonus (see the model below).
    * **Decide:** whether you need one way to reach you while the app is closed. Options: one local notification, a weekly card sent to one buddy, or a widget later. Notifications are a non-goal in Epic 1 and the RFC, so allowing one changes that.
    * **Define a success test** and the point at which you stop.
2. **Cardio can't be logged** (round 2: it is daily, not only Saturday; see Finding 1). The import skips the coach's cardio sheet, and every session in the diary has to belong to a program day. One of your six training days earns 0 XP, and the class never sees cardio. Options:
    * (a) leave cardio out of slice 1 and count lifting only
    * (b) add an `ActivityLogged` event
    * (c) add a "free session" kind that the rotation ignores
    * (d) import from Apple Health later

    Options (b) and (c) are cheap only **before** Epic 1 freezes its event format.
3. **The XP rules aren't defined yet.** Nobody can calculate a level from the current description. These need pinning down before drafting:
    * what counts as a session
    * what "finished" means
    * the "beat" rule
    * how an exercise is identified
    * how units are handled
    * the class rules
    * the level curve
    * when a level-up fires
4. **"XP is never removed" conflicts with corrections.** A 1,000 kg typo earns a "beat" bonus, and correcting it removes the bonus. A level you already shared on a card could disappear. A formula change also recalculates all history. Proposed wording: *"XP never goes down because of time or missed days. It can go down only when you correct or void a set, or when the rules change."* Every drop is shown in an "Explain my XP" list.

**Major**

* **A kg/lb rounding bug creates fake progress.** Epic 1 prefills 100 kg as 220.5 lb. Logging that unchanged stores 100.017 kg, which counts as a "beat".
    * Compare loads in exact kg.
    * Treat a difference under 0.5 kg as equal.
    * Never compare display values.
    * Add a test for the 220.5 lb case.
* **"Beat previous" doesn't fit your coach's program as is.** Reps fall within a pyramid by design (12, 10, 8, 6), drop sets are lighter by design, and bodyweight sets have no load. The fix:
    * Compare only the same exercise at the same set position, which is the existing "Last time" rule.
    * Use a clear rule for what counts as better.
    * Exclude warm-ups, drop sets, skipped sets and voided sets.
    * Give no bonus the first time an exercise appears.
    * Cap the bonus per session.
* **Exercise names change between versions.** Names are kept raw, typos included (`Wide Lat Pull Down` vs `Wide Lat pull Down`). Match on the lowercase name with spaces normalized, and accept that a renamed exercise starts a new baseline. No aliases.
* **The class could punish a break.** If a 42-day window empties during a 3-week dip, the class would fade. Instead, freeze it and label it "resting". Never downgrade it.
* **Time-based rules must not use the clock.** "This week" and "last 42 days" must come from event timestamps, not from today's date.
    * Use each session's own stored time and time zone.
    * Use ISO weeks with a fixed calendar.
    * Award bonuses on the session that triggers them.
* **Older app builds can't read unknown events.** If cardio, story or unlocks later add event types, older builds and restore would fail. Before Epic 1's first TestFlight build, add an "unknown event" case that is kept and skipped, the same way `Block::Unknown` works for programs.
* **The game must never block logging a set.** Calculate progress *after* a successful save, in the background, and isolate any failure from logging. Any cache is throwaway and lives outside the diary.
* **Level-up cards could fire again.** This can happen on rebuild, restore, first enable or a formula change. Celebrate only right after a live **Finish session**. A jump of several levels shows one card. First enable shows "You start at level N (from N past workouts)".
* **The "showed up" rule can be gamed.** Epic 1 counts a session as done even when sets are skipped, so Start then Finish with no work would earn full XP. For XP, a session counts only if it's finished, has at least N completed working sets, and is the only one that day. Among friends, cheating can't be verified, so the design makes it pointless rather than trying to detect it.
* **A broadcast level-up post may not fit a socially awkward user.** It's rare, it invites no reply, and a friend without the app can't read "Level 8 Berserker". Make the card explain itself ("Level 8 · 31 workouts finished"), and hide weights and exercise names by default. Consider a weekly recap card to one fixed buddy as the main ritual. The reviewers disagree on this one.
* **Friends may not be able to use the app.** Without a program builder, only your coach's template imports reliably. Decide whether friends just receive cards or also use the app. If they use it, they wait for L1 or need a free-session path.
* **This reverses some non-goals.** Epic 1 and the RFC exclude PR detection, session summaries and notifications. The RPG design has to say it overrides those for its own scope only.
* **There's no baseline.** The diary starts with Epic 1, so there's no 2024 data in the app. Proposal: run Epic 1 for 4-8 weeks *without* the RPG first, so there's something to measure against.
* **Missing fields.** Epic 1's `SetView` needs a logged-at time, status and `version_id` added before M3, or the scorer reads events through a small adapter instead.
* **App name and permanent IDs.** The bundle ID can never change, and an App Store Connect app record is probably needed for TestFlight at M5 (verify). Keep the neutral bundle ID (`io.github.jessn-dev.WorkoutApp`) and a placeholder name for now. The final name is not on the critical path.

### Contradictions and how they're resolved

| Contradiction | Resolution | Trade-off |
| :--- | :--- | :--- |
| Reward consistency vs never punish missed days | A weekly quota with tiers instead of a daily streak; missing a tier only means no bonus. A comeback bonus after a gap. A short "dip day" session (3 working sets) still counts. | A gap could be farmed, so a test checks that more training never earns less XP. |
| Reward progress vs a program with no weights and reps that fall by design | Compare only against yourself at the same set position, and exclude drop sets. | A renamed exercise starts a new baseline. |
| Rebalancing XP vs a diary that never changes | No XP is stored; progress is tagged with a rules version and recalculated, with golden test diaries. | Totals visibly change, so show a one-time notice. |
| Rebuildable summaries vs time-based rules | Base time rules on gaps between events, not the clock, and award on the triggering session. | What's shown lags until the next event. |
| Class changes over months vs feels stable, with no exercise database | Take the class from the **technique mix** (straight sets, supersets and giant sets, drop sets), which does change between coach versions. A new class must lead at 2 weekly reviews in a row, and the class freezes while you're inactive. | It follows the coach's choices more than your effort. |
| Social vs no backend | Your own messaging apps carry the message. Stage 1 is a share-card PNG. Later: "party card" files, QR friend codes, AirDrop. | Manual and often out of date. |
| Prevent cheating vs no server checks | Make cheating pointless: XP weighted toward attendance, per-session caps, no leaderboard. | Self-reported data stays unverifiable. |

### Ideal Final Result

* The diary already holds every fact the game needs, and the RPG layer is a throwaway view over it.
* No new writes for lifting, and no server.
* The only thing that leaves the phone is a picture you choose to share.
* Turning the layer off, rebalancing it or deleting it never touches your workout history.
* The same diary always gives the same level, class and card.

### Proposed model (rules version 1, starting numbers to tune on real data)

**Definitions**

* **Working set:** a logged set of kind prescribed or extra, done, not voided, using values after corrections. Warm-ups don't count.
* **Qualifying session:** finished, with at least 3 working sets, and at most one per local date (the date it started).
* **Beat:** a working set beats the earlier set for the same exercise at the same set position when either:
    * the load is higher (exact kg, in 0.5 kg steps) and reps are at least min(earlier reps, bottom of the target range), or
    * the load is the same or higher and reps are higher.

    Bodyweight sets compare reps only. Drop sets, assisted machines and an exercise's first appearance never earn a beat.

**XP per qualifying lifting session**

| Source | XP |
| :--- | :--- |
| Show up | +100 |
| Finish 80% or more of the prescribed sets | +50 |
| Work | +2 per working set, capped at +40 (disputed) |
| Beat | +15 per exercise with at least one beat, capped at +60 |
| **Session maximum** | **250** |

**Weekly quota** (local ISO week, Monday to Sunday), awarded on the session that reaches it:

* 3 training days: +60
* 5 training days: +60 more
* 6 training days: +30 more (only if cardio is in)

**Comeback:** after 8 or more days without a session, the next 3 qualifying sessions earn +50 each. That's much less than a normal week, so skipping never pays.

**Nothing is ever subtracted because of time.**

**Your typical week** (V5-like, about 22 working sets a day):

| Day | Calculation | XP |
| :--- | :--- | :--- |
| Mon | 220 | 220 |
| Tue | 205 | 205 |
| Wed | 220, plus the 3-day quota (+60) | 280 |
| Thu | 235 | 235 |
| Fri | 220, plus the 5-day quota (+60) | 280 |
| Sat (40 min cardio, if included) | 60, plus the 6-day quota (+30) | 90 |
| **Week** | | **about 1,220 without cardio, 1,310 with** |

* **Dip week** (one full day and one short day): about 351 XP. No quota bonus, and nothing lost.

**Level curve:** going from level L to L+1 costs 300 + 50 × (L − 1) XP.

| Level | When you reach it | How often levels come |
| :--- | :--- | :--- |
| L2 | 2nd workout | |
| L4 | end of week 1 | |
| L10 | about week 4 | |
| L20 | about week 12 | about 1 per week |
| L30 | about week 24 | about 1 per 1.5 weeks |
| L40 | about week 41 | about 1 per 2 weeks |

You keep getting a level-up at least every 1-2 weeks of normal training through the first year. A friend on a 3-day program reaches L10 in about 7 weeks.

**Class** (reviewed at the first qualifying session of each week, based on the last 42 days):

| Class | Earned by | Meaning |
| :--- | :--- | :--- |
| Knight | the share of sets in single-exercise blocks with no drop sets | steady straight sets |
| Duelist | the share of sets in supersets and giant sets | paired and stacked exercises |
| Berserker | the share of sessions that include a drop set | intensity |
| Ranger | the share of sessions that are cardio (only if cardio is in) | mixed training |

* **First class:** Squire, until you have 8 qualifying sessions.
* **Changing class:** a challenger must lead by at least 10 points at 2 reviews in a row. In between, the screen shows "shifting toward Duelist (1/2)".
* **Breaks:** with fewer than 4 sessions in the window, the class freezes and shows "resting".
* **Optional title prefix** for consistency: "Steady", "Steadfast", "Unbreakable". Never a negative title.
* **Your expected path:** Knight (V2-V3) → Duelist (V4) → Berserker or Duelist (V5) → Duelist (V6). The class flips about 2-4 weeks into each new coach version.

**Where it appears**

* After **Finish session**: an XP receipt and any level-up moment.
* On **Home**: level, XP bar, class, and "this week 3/5".
* An **"Explain my XP"** list.
* Nothing on the NOW logging screen.

### App name candidates

Every candidate below is **availability unverified**. The App Store, trademark (USPTO and EUIPO), domain and social-handle checks are still to do.

**Criteria**

* English, 1-2 words, about 12 characters or fewer so the home-screen label isn't cut off.
* Easy to type after hearing it once.
* No digits, "z" plurals or hyphens.
* A fitness cue plus a game or social cue.
* Clearly different from Hevy, Strong, Habitica, Liftoff and Fitbit. Avoid "fit" + "bit" puns.

| Name | Why |
| :--- | :--- |
| **Rep Party** | Reps plus an RPG "party"; leads with the social side |
| **Gainsmith** | Forging gains like a blacksmith; distinctive |
| **Repventure** | Reps plus adventure; playful |
| **Rep Rally** | Reps plus a friendly social rally |
| **Pixel Pump** | The 8-bit look plus the gym "pump" |
| **Save Point** | You can always resume; fits the comeback theme |
| **Bitbell** | 8-bit plus barbell; tiny and logo-friendly |
| **LiftLevel** | Plain promise; alliterative |
| **Gains Guild** | Social, but may over-promise multiplayer |
| **Iron Pixel** | Weights plus pixel art |
| **Pixel Gains** | The most literal 8-bit plus gains pairing |
| **RepQuest** | Clearest meaning, but likely crowded |

### 8-bit logo direction

* **Motif:** a chunky pixel dumbbell whose plates are pixel heart containers, with a short gold XP bar underneath.
    * Alternatives: a level-up arrow rising out of a dumbbell, or a dumbbell crossed with a pixel sword. A save-point crystal or flag would pair with "Save Point".
    * Avoid human figures, which turn to mush at small sizes.
    * Make it look different from Habitica, which already owns "retro 8-bit RPG".
* **Palette:** 6 colors at most, in PICO-8 style: navy `#1D2B53` (background), gold `#FFEC27`, red `#FF004D`, off-white `#FFF1E8`, green `#00E436`, and optionally purple `#7E2553`.
* **Grid:** draw on a small pixel grid (16×16 for legibility, or 32×32 for more detail; disputed) and scale up to 1024×1024 with nearest-neighbour only. Keep the motif in the centre to clear the rounded-corner mask.
* **iOS rules** (verify):
    * An opaque 1024×1024 PNG, with no text, no smoothing and no gradients.
    * Provide dark and tinted variants, and test it in grayscale.
    * Consider hand-made smaller sizes, since non-whole scaling blurs pixel edges.
    * Check how iOS 26's layered "glass" icons treat pixel art.
* **Reuse across the app:** 16×16 class sprites on the share card, and a free (OFL-licensed) pixel font such as "Press Start 2P" (verify the license).
* **Time box:** about one evening. The brand is off the critical path.

### Round 2 (2026-11-18): author decisions and new findings

**Author decisions**

* **Reaching you while the app is closed:** phone notifications.
* **Cardio:** part of slice 1.
* **Class:** in slice 1.
* The author also brought a class framework made with Gemini (Paladin vs Berserker, from training split, mindset text, nutrition and a "translation matrix"). It is assessed below.

**Finding 1: cardio is daily, not only Saturday.** The brief said "Saturday cardio" and that was wrong. Every coach version, V2 to V6, has the same `Split_Training` sheet:

| Day | Coach's instruction |
| :--- | :--- |
| Monday to Friday | Training and Cardio (Treadmill, 12 incline, speed 3-4), target 300 kcal |
| Saturday | Cardio only (same treadmill settings), target 500 kcal |
| Sunday | Active rest |
| Note | "Abs and Cardio (NEVER MISS THIS) WED and SATURDAY" |

So cardio is part of all six training days, and the target is **calories**, not time or distance. Abs (Wednesday and Saturday) are also not in the training sheets. Consequences:

* The cardio event has to attach to a lifting session (Monday to Friday) **and** stand alone (Saturday).
* Its fields (decided): the kind (cardio or abs) and the duration, typed in minutes or hours and stored as minutes. No calories, incline or speed.
* The Epic 1 import has to read the `Split_Training` sheet into the week plan, or the Saturday session has no program day to belong to. This changes the Epic 1 design (parser, program model, rotation, events) **before** M2 starts. It is the cheapest moment to do it; after Epic 1's event format freezes it costs a migration.
* **HYROX is a different kind of training.** The two HYROX PDFs are conditioning workouts scored as "for time", AMRAP, EMOM, rounds and running splits, with time caps. That needs a "score" model (time, rounds, reps), not sets. The PDFs are also an L2 (PDF import) source. Slice 1 cardio covers simple steady cardio only (treadmill, bike, run, walk). HYROX-style workouts stay out until L2.

**Finding 2: phone notifications can be fully local.** iOS can schedule a notification on the phone for a future time, with no server and no push service. The app schedules the next reminder each time it is opened or a session is saved, and cancels it when you train. Example: you finish Monday's session, the app schedules "3 days without training" for Thursday evening; you train Wednesday, so it moves to Saturday evening. This works during a dip because the reminder was set before the app went quiet. It stays $0 and offline, and doesn't need Epic 1b. Risks:

* iOS asks permission once. If you tap "Don't Allow", the app can't ask again; you would have to go to Settings. Ask at a meaningful moment (after the first finished session), not at first launch.
* Too many reminders get muted or turned off. Needs a hard cap (for example 2 per week) and a quiet-hours window.
* A guilt-trip message makes a dip worse. Wording has to be neutral or inviting ("Save point ready: Back Day is next"), never "you failed".
* Without a server, the app cannot react to what happens while it is closed. It only knows what was true at the last open, so every reminder is a guess scheduled in advance.

**Finding 3: the Gemini class framework, checked against your files.**

What it gets right: it reads classes from real training variables, and its "intensity technique" axis (straight sets vs supersets and drop sets) is the same signal as the technique-mix proposal above.

What doesn't hold up:

1. **It classifies the program, not you.** It assigns a class per program document. All five of your coach versions say "6x a week", "Rest: one minute" and daily cardio. By its own matrix you would be Berserker on day one and forever, the same failure as the rejected rep-range class. The class would only change if you switched coach programs.
2. **Rest periods give no signal.** "Rest: one minute" is identical in V2 to V6, and Epic 1 doesn't log rest.
3. **Mindset text and nutrition can't be calculated.** "100% or nothing!" and "SKIP THE BREAD" are free text on the `Reminders` and `food_reminder_sheet` sheets. Reading tone from text needs keyword guessing or an LLM, and nutrition logging is out of scope. Use them as flavor, not as inputs.
4. **Exercise type (compound vs calisthenics) needs an exercise list.** Your coach writes "Peck Deck Flys" and "Tricep (straight bar)". Telling compounds from isolation needs a name-to-category table, which is a non-goal today. A small keyword table (squat, deadlift, press, row) is possible but will mislabel some names.
5. **The "12-Week Custom Plan" (Paladin) is not in `workout_samples/`.** Its 3-day full-body split, 2,400-2,600 kcal range and "2-3 week trend" note can't be checked.

What can be kept: two of its axes work if they're measured from **what you actually log** over the last 42 days, not from what the program says:

| Axis | Measured from the diary | Changes when |
| :--- | :--- | :--- |
| Rhythm | training days per week you actually logged | you train more or less |
| Style | share of logged sets in straight sets vs supersets, giant sets and drop sets, plus the share of cardio | the coach changes version, or you skip parts |

A rhythm axis based on real attendance would make a slide visible: training 3 days instead of 6 for a few weeks would move your class. That helps with the 2024 problem, but it's also a label change caused by training less, which can feel like a demotion. This needs a decision (see open question 8).

**Finding 4: class vs stance (author's answer to the rhythm question, with a second Gemini framework).**

The author's answer: the class comes from **how** you train (style). How **often** you train only sets a separate **stance**: about 6 days a week is "Frenzy", about 3 days is "Fortress". A stance change is shown as a shift, never as a demotion, and total XP is untouched. The second framework also proposed a "discovery engine" with three inputs: volume and frequency, intensity and rest, and modality mix.

Accepted: separating class (how) from stance (how often). Problems found in the rest of it:

1. **A slide would be described as a strategy.** The proposed pop-up says "your recent logs show a deliberate reduction in combat frequency". The app can't know it was deliberate. If your program still says 6 days and you log 3 for three weeks, that's the 2024 pattern, and a story calling it a "Bastion stance" hides it. Rule: **a stance-change message appears only when the active program's days per week changed** (for example, you imported a 3-day program). If the program didn't change, the stance label updates quietly, and the weekly quota, comeback bonus and notifications deal with the gap.
2. **The messages may only claim what the diary shows.** "A steep increase in baseline compound strength" needs exercise categories and strength trends the app doesn't calculate. Every line of game text has to map to a number the engine computes.
3. **Some inputs aren't logged.**
    * Rest time isn't logged. It can be estimated from the gaps between set timestamps, but supersets and giant sets distort it, and the coach always prescribes 1 minute anyway.
    * Session length can be calculated from the first and last set of a session (Epic 1 events have timestamps).
    * Reps are logged.
    * Modality (barbell vs sandbag, vest or running splits) needs exercise names or equipment tags. That contradicts the framework's own rule of "not looking at exercise names". HYROX is out of slice 1, so for now Ranger can only come from the share of steady cardio.
4. **By this matrix the author would always be Berserker.** Paladin needs low reps (5-8) and 2-3 minute rests. All coach versions are 12-20 reps with 1 minute rest. The class would never change, which fails the "changes over months" goal. The fix is to keep the names but use the input that does change between versions, the technique mix (see the proposal below).
5. **No XP multiplier for frequency.** More sessions already earn more XP (per-session XP plus weekly quota tiers). A multiplier would count frequency twice and leave a 3-day friend far behind.

**Proposed class and stance for slice 1** (replaces the Knight / Duelist / Berserker / Ranger table above if accepted):

| | Name | Rule (last 42 days of logged data) | Author's expected result |
| :--- | :--- | :--- | :--- |
| Class | Paladin | at least 60% of working sets are straight sets (one exercise per block, no drop set) | V2, V3 |
| Class | Berserker | at least 40% of working sets are in supersets, giant sets or drop sets | V4, V5, probably V6 |
| Class | Ranger | cardio is at least half of logged training minutes | Only if cardio comes to dominate; not the author's normal week |
| Class | Squire | fewer than 8 qualifying sessions so far | the first 2 weeks |
| Stance | Frenzy / Steady / Fortress | 5-6 / 4 / 1-3 logged training days per week, averaged over the last 4 weeks | Frenzy while on track |

* The same rules as before still apply: a new class must lead at 2 weekly reviews in a row, and with fewer than 4 sessions in the window the class freezes and shows "resting".
* Stance never changes XP or class. It is a label plus the program-change message from point 1.
* A tie or a mixed month (for example 55% straight sets) keeps the current class.
* The 60%, 40% and 50% thresholds are starting numbers, to check against the V2 to V6 expected files during R0.

**Finding 5: the author's current program is a 3-day `.xlsx`, not a coach `.ods`.**

`workout_samples/Jesse_12_Week_Muscle_Building_Program.xlsx` is the program the author trains on now (started 2026-11-16). It says "Updated from supplied 24-week template to your 3-day morning program" and reuses the coach file's sheet names (`Reminders`, `Nutrition`, `Training_#1`, `Split_Training`, `food_reminder_sheet`) plus three new ones (`12-Week Roadmap`, `Workout Log`, `Body Progress`). It also holds personal data (gym name, body weight, body-fat estimates), so the repository must stay private.

What it contains:

| Sheet | Content |
| :--- | :--- |
| `Training_#1` | A table, one row per exercise: Session, Exercise, Sets, Rep target, Starting guidance, Actual weight, Actual reps. Three gym days: Monday Full Body A (8 exercises), Wednesday Full Body B (8), Friday Full Body C (9). |
| `Split_Training` | Mon / Wed / Fri gym (60-80 min); Tue and Thu recovery walk (10-30 min, home); Sat optional light home workout (20-30 min); Sun rest. Training window about 6:00-7:15 AM. |
| `12-Week Roadmap` | Weeks 1-2 use 2 sets if needed; build to the listed sets by weeks 3-4; then progressive overload; week 12 assessment. |
| `Workout Log` | Week 1 baseline (2026-11-16, Monday A), weights in lb, with RIR. |
| `Body Progress` | Morning weight and smart-scale estimates. |

Consequences:

1. **Epic 1 as designed cannot import the program the author uses.** Epic 1 accepts only `.ods` and refuses `.xlsx`. Without this file the author would log old coach programs during the 4-8 week baseline, so the baseline and the success test would measure the wrong thing. This is an Epic 1 scope question, not only an RPG one (see open question 17).
    * What makes it cheaper than it sounds: `calamine` already reads `.xlsx`; the reader already has `.xlsx` support behind the `xlsx-report` feature; the generic recognizer's header-row segmentation is already planned for L1; and `Target::Seconds` already covers "60 sec" (Plank). This file's layout (a header row with Exercise, Sets and Rep target) is simpler than the coach's free-text layout.
    * New work: a header-row table recognizer that is good enough to gate on, a group "C" fixture with an expected JSON, `Split_Training` with optional days and recovery walks, rep targets with an en dash ("5–8"), single numbers ("12"), "60 sec", and notes such as "Each side".
2. **Weekly targets must follow the program, not fixed numbers.** The proposed quota tiers (3/5/6 days) and the success test ("at least 4 lifting sessions a week") assumed the 6-day coach plan. On a 3-day plan, 4 lifting sessions a week is impossible. Quota and success test must compare against the program's planned gym days (here 3), with walks and the optional Saturday counted separately.
3. **XP needs retuning.** The level curve was sized for about 1,220 XP in a 6-day week. A 3-day week with two walks earns roughly half, so level-ups would come about every 2-4 weeks instead of every 1-2. The curve or the per-session values need to be recalculated for program-relative weeks.
4. **Class: the current program is Paladin.** Straight sets only, 5-15 reps, 2-3 minute rests on compounds. Under the Finding 4 rules the author would move from Berserker (coach V4-V5) to Paladin, which matches the Gemini framework's reading of this file. It would stay Paladin for the full 12 weeks, because the plan has no supersets or drop sets.
5. **Stance depends on what counts as a training day.** 3 gym days alone is Fortress; 3 gym days plus 2 walks plus Saturday is Frenzy. Proposed: stance counts gym sessions relative to the program's planned gym days, and walks and Abs count toward XP but not toward stance.
6. **The 6 pm nudge doesn't fit a 6 AM trainer.** The author's current window is about 6:00-7:15 AM. A 6 pm "you haven't logged today" is too late to act on for a morning session. Alternatives: an evening-before reminder ("Tomorrow 6 AM: Full Body B"), or a morning nudge at about 7:30 AM. The time stays a setting either way.
7. **The "beat" bonus becomes meaningful.** This plan has starting weights and an explicit progression rule ("when all sets reach top of rep range, add smallest available load"), unlike the coach plan. The exact-kg comparison and the lb rounding bug matter here, since this file is in lb.
8. **The Workout Log and Body Progress sheets could seed history,** but importing past logs and body measurements is out of scope for slice 1 (body tracking belongs to a later diary epic).

**Round 3 (2026-11-18): author answers**

* **Notification back-off:** accepted (daily nudge stops after 2 unanswered days; gap alert at 3 and 7 days; Sunday recap continues; about 4 reminders in a bad week).
* **Abs:** logged as exercises, not as a duration. A plank is sets × time (for example 2 × 60 sec); other ab exercises are sets × reps. Consequence: Abs uses the existing set logging (Epic 1's extra or off-program sets, and `Target::Seconds` for planks), not the activity event. The activity event is for cardio only.
* **Saturday minimum:** a cardio-only session under 10 minutes is logged but does **not** count as "showed up". 10 minutes or more counts. (Interpretation to confirm.)
* **Class names:** use the classic RPG archetypes (Fighter, Mage, Rogue, Cleric) and hybrids (Ranger, Paladin, Druid, Bard, Monk) instead of the Finding 4 names.

**Finding 6: mapping classic archetypes to logged data.** Every class needs a rule the engine can calculate from the diary, or it can never be earned. The pasted list describes game roles (HP, magic, healing, music), not training, so each one needs a training meaning. Proposed, using only data slice 1 records (technique, reps, load, timed sets, cardio minutes, activity kind):

| Class | Training meaning | Rule (last 42 days, starting thresholds) | Computable in slice 1? |
| :--- | :--- | :--- | :--- |
| Fighter | heavy, low-rep strength | at least 50% of loaded working sets have 8 reps or fewer | yes |
| Rogue | fast, paired work | at least 40% of working sets in supersets or giant sets | yes |
| Mage | intensity techniques | at least 25% of sessions include a drop set | yes, but the name is a weak fit |
| Monk | bodyweight and timed work | at least 50% of working sets have no load or a time target (planks, home workouts) | yes |
| Ranger | lifting plus cardio | lifting and cardio each at least 30% of training minutes | yes |
| Cleric | recovery-focused | recovery activities (walks, mobility) at least 40% of activity days | only if the activity event has a "recovery" kind as well as "cardio" |
| Paladin | Fighter + Cleric hybrid: lifting with planned recovery | mostly straight sets, and recovery activities on at least 1 day a week | only with the "recovery" kind |
| Druid | shape-shifter: no single style dominates | no class rule above its threshold, with at least 8 sessions | yes |
| Bard | support: buffs allies | needs data about other people (shared sessions, encouragement) | **no**, needs multiplayer |
| Squire (start) | not enough data yet | fewer than 8 qualifying sessions | yes |

* **When several rules match,** the strongest match wins (the largest margin over its threshold), with the same protection as before: a new class must lead at 2 weekly reviews in a row, and the class freezes as "resting" with fewer than 4 sessions in the window. Hybrids (Paladin, Ranger) are checked first, because they are the more specific match.
* **Expected path for the author:** coach V2-V3 (straight sets, 15-8 reps, daily treadmill) → Ranger; V4 (supersets) → Rogue; V5 (drop sets and supersets) → Mage or Rogue; V6 (giant sets) → Rogue; current 12-week plan (straight sets, 5-15 reps, recovery walks) → Paladin. The class changes as the training changes, which was the goal.
* **Risks:**
    * Ten classes means ten rules, ten sets of thresholds to tune, and ten 16×16 sprites to draw. Each extra class is more testing (a golden test diary for each) and more art.
    * Bard can't be earned in slice 1. Showing a class nobody can reach is confusing; hide it until multiplayer.
    * Cleric and Paladin need the activity event to tell "recovery" from "cardio". The current 12-week plan labels Tuesday and Thursday "Recovery walk", so the import can set this kind automatically; manual entries need a choice.
    * "Mage" for drop sets is a stretch. An alternative is to fold drop sets into Rogue and drop Mage, or keep "Berserker" from the earlier proposal for this one rule.
* **Stance (Frenzy / Steady / Fortress)** is unchanged: gym sessions relative to the program's planned gym days, never affecting XP or class.

**Round 4 (2026-11-18): author answers**

* **Classes:** the Finding 6 mapping is accepted as proposed. Slice 1 ships Squire, Fighter, Rogue, Mage (drop sets), Monk, Ranger, Cleric, Paladin and Druid. Bard stays hidden until multiplayer. The activity event gets two kinds, "cardio" and "recovery".
* **Epic 1 scope:** option A. Epic 1 also imports the current 3-day `.xlsx` program. This needs an amendment to `docs/designs/epic1_import_and_offline_logging.md` before M2: `.xlsx` on by default in the reader, a header-row table recognizer that gates, a group "C" fixture with an expected JSON, optional days and recovery walks in the split, and the cardio activity event.
* **Nudge timing:** learned from each user's own logs, not a fixed time.

**Finding 7: learning the nudge time from the diary.** Every logged set has a timestamp, so the engine can work out when each user usually trains. Proposed rules:

* **Usual start time:** the time of the first logged set in each session, in local wall-clock time, taking the median over the last 6 weeks for each weekday. If a weekday has fewer than 3 sessions, use the median across all days.
* **When the nudge fires:**
    * Usual start before 9 AM: the nudge fires the evening before at 8 pm ("Tomorrow: Full Body B"). A nudge an hour after a 6 AM start would arrive when the user is already at work. This version can't be cancelled by logging, because it fires before the session, so it only fires when the next day is a planned gym day.
    * Usual start at 9 AM or later: the nudge fires 1 hour after the usual start, only if nothing is logged that day ("Full Body B is still on for today").
* **Cold start:** no daily nudge until 4 sessions are logged. Until then, only the gap alert and the Sunday recap run. Reading the program's free-text training window ("~6:00-7:15 AM") is not used, because the wording differs in every file.
* **Changing schedules:** the 6-week median follows a schedule change after about 2-3 weeks. Quiet hours always win.
* **Risks:** the first set can be logged late (for example after warming up for 20 minutes), so the learned time runs a little late, which is harmless for a nudge. Travel across time zones uses local time, so it adapts.

**Round 5 (2026-11-18): Saturday and name shortlist**

* **Saturday:** confirmed. A cardio-only session under 10 minutes is logged but doesn't count as "showed up". Saturday is optional: it never counts against the weekly quota or the success test.
* **Name shortlist (author's own candidates):** StatForge, ArchFit, IronVanguard, PixelGrind. Web search on 2026-11-18 (App Store and general web only; trademark offices, domains and social handles **not** checked yet):

| Name | What exists | Assessment |
| :--- | :--- | :--- |
| StatForge | "StatForge Soccer" and "StatForge Baseball" on the App Store (sports stats apps from one developer), an open-source statistics tool, and "StatusForge", a life-tracking RPG app | Taken in a neighbouring category, and a near-identical name in the same "life RPG" space. High conflict. |
| ArchFit | No app with this exact name. Fitness results are foot-arch apps (ArchFix, Arch: Flat Feet Trainer, Arch Fitters) and a gym-booking app (ARCH Training) | Probably free, but in fitness "Arch" reads as foot arch, not "archetype". Medium risk of confusion. |
| IronVanguard | "Ares: The Iron Vanguard", a mobile action RPG from Com2uS, a large publisher, on iOS and Android in 2026 | Collides with a large publisher's game. "Iron Vanguard" with a space is 13 characters and may be cut off on the home screen. High conflict. |
| PixelGrind | No app with this exact name. Closest is "Pixel Grinder 3D", an unrelated iPad game | Probably free. Double meaning: the gym "grind" and RPG "grinding" for XP, plus the 8-bit "pixel". 10 characters. Risk: "grind" can suggest tedium. Lowest conflict of the four. |

*(2026-11-23: PixelGrind was taken on the App Store when the app record was created; the app is now named PixelLift.)*

### Goldfish review round 2 (2026-11-18): rounds 2-4 reviewed

Seven reviewers (design, codebase details, zoom-out, comprehension, implementation readiness, structure, inventive) read this brief, the Epic 1 design, the RFC and the M1 code. They could not open the `.xlsx` or `.ods` files. Verdict from all seven: the direction holds (calculated never stored, a pure Rust scorer, local notifications, $0), but the brief is **not ready for `/egm-draft`**. Totals: 6 blockers, 14 majors, about 20 nits.

**Blockers**

* **B1. No calendar model.** Quota, stance, the evening-before nudge and the success test all need "planned gym days", but Epic 1's rotation never uses the weekday and `Day` has no weekday field. Turning walks into rotation days would make "Recovery walk" the next suggestion and let a skipped walk block the next gym day. Parsing `Split_Training` free text also contradicts Finding 7's own reason for not parsing the training window. Proposed: keep the rotation calendar-free; P (planned gym days per week) = the number of non-rest training-sheet days in the active version (5 for V2-V6, 3 for the `.xlsx`); optional `planned_weekdays` metadata confirmed on the review screen with 7 toggles, or learned from the diary; the RPG layer uses ISO weeks; drop the `Split_Training` parse from the Epic 1 gate.
* **B2. Activities and Saturday sessions have no place in the event model.** Abs are now sets, and sets need a program day, so Saturday abs and the optional home workout can't be logged. The activity event has only "kind + minutes": no IDs, session link, date rule, correct or void, or projection. A new event type is now certain, so the unknown-event case (Q3) must be "yes". Proposed: `ActivityLogged { activity_id, session_id?, kind: cardio | recovery | Other, duration_minutes 1..600, local_date, source, note? }` with `ActivityCorrected` and `ActivityVoided`; a **free session** (`day_index: null`) that the rotation ignores, for Saturday, home workouts and off-plan days; all before real logging starts.
* **B3. Class rules aren't deterministic.** "Largest margin wins" contradicts "hybrids first"; margins mix units (share of sets, sessions, minutes, days); "mostly straight sets", "activity days", "lifting minutes", "no load" and "loaded" are undefined; Druid contradicts "a mixed month keeps the class". The schema can't tell which logged set was a drop set or superset member (no `set_group_index`). With hybrids first and daily treadmill at about a third of minutes, coach V4-V6 come out Ranger, not Rogue or Mage, so the expected path is wrong. Cleric's 40% equals the author's exact week, so one missed walk flips it. Proposed: one algorithm (a fixed priority list, or score = metric ÷ threshold); a fixed order (Squire, then Resting, then rules, then Druid, else keep); add `set_group_index` to `SetLogged`; golden diaries per class.
* **B4. Program-relative quota, XP and success test have no formula.** Tier 1 = ceil(P/2) gym sessions, tier 2 = P; activities never count toward gym tiers; XP per session normalized so a full planned week earns about the same for any P; activity XP rows; success test computed outside the XP rules (gym sessions ≥ P in 6 of 8 ISO weeks, no gap over 9 days, at least baseline). The 3-day gap alert fires every Friday-to-Monday on a Mon/Wed/Fri plan; proposed first alert at ceil(7/P) + 1 days. The 80% finish bonus fails in roadmap weeks 1-2 (2 of 3 sets).
* **B5. Option A's cost was overstated as cheap.** Finding 5 said the reader "already has `.xlsx` support" and `Target::Seconds` "already covers 60 sec". **Neither exists**: only the M1 spike is code, `xlsx-report` is only planned, and seconds grammar is an Epic 1 non-goal. The planned generic recognizer can't read this layout (day name repeated in a Session column, Sets and Rep target in separate cells, unknown header words, Actual columns, `Workout Log` may outscore `Training_#1`). About 15 places in Epic 1 and the RFC still say `.xlsx` is refused. Turning `.xlsx` on also sends LiftVault files through the recognizer, partly absorbing L1. Timeline: the program ends around 2027-02-08; M2-M5 plus a baseline very likely lands after that. Proposed: a separate `HeaderTableRecognizer` (day column with fill-down, header synonyms, Actual columns ignored, the two cells joined into "3sets 8-12reps" so the existing grammar runs), gated at 100% on its own fixture; rename the fixture (RFC "group C" is already Power Muscle Burn); bridge now with the debug fixture loader.
* **B6. No single current model.** Three unmarked class systems, three Ranger definitions, three activity-kind lists, three names for the freeze point, and the Epic 1 design contains none of the decisions. Epic 1 amendment #6 would archive this live brief. Proposed: a "Current model" section and glossary, superseded markers, a decision log, R0 split into R0a (data contract, before M2) and R0b (scoring rules, M5), a "Review round 2 amendments" section in the Epic 1 design, and renaming this file before Epic 1 #6 runs.

**Majors (one line each)**

* **M1. Notifications:** the cap is 2 vs "about 4" (a rolling window gives 5); the evening-before nudge can't be cancelled, so a good week gets more reminders than a bad one; with a 7-day scheduling horizon nothing fires after day 7 if the app stays closed, the 2024 failure. Proposed: one spec table; a pure Rust `plan_notifications`; pre-schedule the next 3-4 Sunday recaps and gap alerts at 14 and 21 days; daily nudges only arm after a missed planned day; quiet hours 22:00-07:00; one notification per date.
* **M2. Notifications sit behind the RPG toggle, which is off by default,** so the main defence against a dip may never be on. Proposed: split into a habit layer (quota, comeback, notifications, recap) offered after the first session, and an opt-in game skin (XP, level, class, card).
* **M3. Stance contradicts itself** (absolute 5-6/4/1-3 vs relative), and the relative version makes a 3-day lifter read "Frenzy" and never fires the program-change message. Options: cut it, make it a label of the program's day count, or an absolute weekly average.
* **M4. Nine classes aren't worth building in slice 1:** the author will be Squire for about 3 weeks and then Paladin for the rest of the 12-week plan, so 7 rules and sprites go unused during the success window. Proposed: write all 9 rules, ship the reachable ones, show the rest as "???" silhouettes that unlock.
* **M5. Planks need new Epic 1 work:** a seconds input, `duration_seconds`, a seconds grammar and a duration-based beat rule. G1's "no changes to how sets are logged" is false.
* **M6. "Time rules never use the clock"** means "resting" never shows during a dip and appears exactly on the comeback session. Proposed: `score(diary)` uses event time only; display labels and `plan_notifications(now)` may use the clock.
* **M7.** Activity XP, "showed up" and the qualifying rule for non-lifting days are undefined. Proposed: a session qualifies with 3 or more working sets or 10 or more activity minutes; walks don't reset gym gap alerts.
* **M8.** No quota rule for a mid-week version switch. Proposed: use the lower P of the two.
* **M9.** A rules change can lower a level or change a class retroactively, contradicting a shared card.
* **M10.** Engine language (Q13): choose Rust, scorer input = the `DiaryFile` export JSON, two new FFI calls (`score_diary`, `plan_notifications`).
* **M11.** The baseline runs after the current program ends, and its dates aren't stored. Proposed: measure adherence from day 1, or start a zero-code proxy now (a recurring Reminder plus a Sunday text tally to one buddy).
* **M12. Privacy:** the diagnostics export includes "the full grid", which for the `.xlsx` means body weight, body fat and the gym name. Proposed: export only selected sheets; commit a trimmed fixture.
* **M13.** Goals, Non-Goals, Overview, Key Decisions and Alternatives are stale (G5 still says "possibly rhythm"; nothing from rounds 2-4 in Alternatives; the Fighter rule is a rep-range rule, which round 1 rejected).
* **M14.** No way to see why the app decided something: add a debug screen for pending notifications with reasons, "Explain my class", and `os.Logger` categories.

**Reviewer disagreements to settle:** D1 milestone order for `.xlsx` (zoom-out: `.xlsx` first so a real session happens sooner; design and readiness: keep `.ods` as the gate, `.xlsx` as a separate M2b); D2 activity always inside a session vs standalone with optional session; D3 whether walks reset gap alerts (suggested: they cancel that day's nudge only); D4 stance cut vs program label vs average; D5 nine classes vs the reachable subset; D6 priority list vs normalized score; D7 ship the daily nudge now or after R1 data; D8 whether a blank weight counts as bodyweight for Monk (suggested: no); D9 XP normalization formula; D10 effect of a rules change on XP.

**Suggested resolution order:** (1) restructure this brief; (2) R0a data contract written into Epic 1 before M2; (3) re-confirm option A with the real cost and pick the milestone order; (4) start the zero-code habit proxy now; (5) R0b scoring rules; (6) R1 habit layer, XP and levels; (7) classes, share card, learned nudge and stance only if R1 passes.

**Round 6 (2026-11-18): author answers after Goldfish round 2**

* **App name: PixelLift.** Trademark (USPTO), domain and social handles are still unchecked. The bundle ID stays neutral (`io.github.jessn-dev.WorkoutApp`); only the display name changes.
* **Option A re-confirmed with the real cost:** Epic 1 imports both the coach `.ods` files and the current `.xlsx`, through a separate `HeaderTableRecognizer` with its own fixture. Milestone order: "do both" (exact order to confirm).
* **Habit layer split (M2 accepted):** quota, comeback bonus, notifications and the Sunday recap form a habit layer, offered after the first finished session and independent of the game toggle. XP, level, class and the share card form the opt-in game skin.
* Class count (M4) and stance (M3): answered "yes", to confirm which option.

## Goals vs. Non-Goals

* **In-Scope Goals (slice 1):**
    * **G1:** XP, level and class calculated on the phone from existing diary events and program versions. No new lifting event types, no stored RPG data, no changes to how sets are logged.
    * **G2:** versioned rules with golden test diaries. Tests check that recalculating from scratch equals step-by-step, and that export then restore gives the same result.
    * **G3:** XP that comes mostly from attendance, with explicit rules: what counts as a session, once per day, a finish bonus, a capped beat bonus, and exact-kg comparison with a 0.5 kg tolerance.
    * **G4:** a consistency mechanic that never punishes: weekly quota tiers plus a comeback bonus. No daily streak.
    * **G5:** a class in slice 1, from what you actually log over 42 days (technique mix and cardio share, possibly training rhythm), with protection against flip-flopping and a "resting" freeze.
    * **G12:** steady cardio in slice 1, attached to a lifting session or on its own, which needs a cardio event and the `Split_Training` sheet in Epic 1 before its event format freezes.
    * **G13:** local phone notifications, scheduled on the phone with no server, capped per week, with quiet hours and neutral wording.
    * **G6:** an XP receipt and level-up after Finish, a Home card, an "Explain my XP" list, and no game elements on the logging screen.
    * **G7:** a share card PNG through the share sheet that explains itself, with weights and exercise names hidden by default.
    * **G8:** an opt-in toggle in Settings, off by default, plus a first-time intro showing your starting level.
    * **G9:** level-up celebrations only after a live Finish. Never on rebuild, restore or a rules change.
    * **G10:** a success measure agreed before building, calculated from the diary on a debug screen.
    * **G11 (separate track):** keep the neutral bundle ID, choose a display name, and draw an 8-bit icon.
* **Out-of-Scope Non-Goals:**
    * New diary events for XP or awards, and any stored RPG data. The cardio event is the only exception (decided in round 2).
    * HYROX-style scored workouts (for time, AMRAP, EMOM). They need a score model and the L2 PDF import.
    * Backend, accounts, sync, leaderboards, PvP, raids, guilds or live feeds.
    * LLM, wearables, heart-rate variability, Apple Health (for now) and Apple Watch.
    * XP penalties, daily streaks and shield items.
    * Choosing a class by hand.
    * 1RM or RPE-based XP.
    * Exercise database, aliases and muscle tagging.
    * Rest-timer mini-games, skill trees, loot and crafting.
    * Story, unlocks (except perhaps cosmetic sprites), daily goals and multiplayer. All later.
    * Push notifications from a server. Only local notifications are in.
    * Game elements during set logging, in-session PR alerts and progression suggestions.
    * Appearance tracking, which belongs to a later diary epic.
    * Payments, cosmetics stores and an App Store release. Buying a domain is out for now.

## Alternatives Weighed

* **Blueprint 1RM × RPE normalized XP formula.** Rejected by all reviewers: the coach program has no weights or RPE, estimated 1RM is unreliable at 12-15 reps, and 1RM is an Epic 1 non-goal.
* **Blueprint backend (Supabase), LLM parser (Gemini), Flutter or React Native, wearable anti-cheat, PvP, raids and guilds, subscriptions, a 300-500 tester alpha.** Rejected: they conflict with the author's constraints (offline, $0, no LLM, Rust and Swift, a few friends, no payments yet), and multiplayer has no audience at 1-5 users.
* **Rest-timer encounters (the blueprint's mini-games during rest).** Rejected for slice 1: Epic 1 has no rest timer, and game elements stay off the logging screen.
* **Storing XP as diary events (`XpAwarded`).** Rejected: corrections would need compensating events, rebalancing becomes impossible, and Epic 1b would upload derived data.
* **A stored SwiftData summary for progress.** Rejected: it costs a data migration, sits in the set-logging save path, and has to be rebuilt on every rebalance.
* **A class from rep ranges.** Rejected: it would never change for this author.
* **The blueprint's 20-working-set daily cap.** Rejected: a normal superset or giant-set day can exceed it.
* **Daily streaks and the blueprint's "Rest Shield".** Rejected: they're punishing, and a shield isn't needed when nothing decays.
* **A habit-only version** (weekly quota and comeback message, no RPG). Kept as the fallback if the success test fails.
* **A zero-code 4-week trial** (Habitica, or a weekly iMessage tally to one friend) before building anything. Suggested by one reviewer; not yet decided.
* **Names rejected by the criteria:** 8-Bit Gains (digits), XP Lift and XP Gains (hard to say aloud), LevelUp Lifts (generic).

## Key Decisions & Staging for Next Steps

**Decided by the author**

* The RPG layer is secondary and optional. The audience is the author plus friends, with monetization only if the app gets traction.
* Slice 1 is a class, XP and levels, plus a simple share card.
* Round 2: local phone notifications are in, cardio is in slice 1, and the class is in slice 1.
* Round 2: the class comes from how you train; how often you train sets a separate stance that never changes XP or class and is never shown as a demotion.
* The class changes as training changes over months.
* The logo is 8-bit retro, and the name is English, around fit, gains and reps, with a fun and social feel.
* It's built after Epic 1. Its order relative to Epic 1b is open, and it doesn't depend on 1b.
* No backend, no LLM, $0.

**Proposed staging** (separate tracks, so the brand work never blocks the engine)

* **R0, rules spec:** a rules document plus golden test diaries. It can be written during Epic 1 M5.
* **Baseline:** 4-8 weeks of Epic 1 with the RPG off.
* **R1, engine:** a pure scoring function plus tests.
* **R2, screens:** the receipt, the Home card, "Explain my XP" and the toggle.
* **R3, share card.**
* **WS-D, brand:** name checks, the icon and the display name, done in parallel and off the release gate.

**Open questions before `/egm-draft`**

1. **Success test:** which measure, baseline and duration? Proposed: at least 4 lifting sessions a week in 6 of 8 weeks, no gap longer than 9 days, and at least the baseline. If it isn't met, no story or unlocks get built.
2. **Cardio (decided: in slice 1; you log duration only, in minutes or hours; Abs on Wednesday and Saturday are logged too).**
    * Consequence: one activity event covers both, with the kind (cardio or abs) and the duration in minutes. The hours input is converted to minutes on entry.
    * The coach's target (300 or 500 kcal) is shown as text only. The app can't check whether you met it, because calories aren't logged.
    * The coach file names no Abs exercises ("Abs and Cardio ... WED and SATURDAY" is the only line), so Abs is logged by duration like cardio unless the author wants sets and reps.
    * Still open: the minimum duration that counts as "showed up" on a cardio-only Saturday (proposed: 10 minutes), and whether Abs is duration-only.
3. **Unknown events:** add the "unknown event" case to Epic 1 now, before its first TestFlight build?
4. **Notifications (decided: local phone notifications, three kinds chosen by the author).**

    | Kind | When it fires | Cancelled or changed when |
    | :--- | :--- | :--- |
    | Daily nudge | 6 pm on a program training day (Monday to Saturday), only if nothing is logged that day | you log anything that day |
    | Gap alert | after 3 days in a row with nothing logged | you log anything |
    | Weekly recap | Sunday evening: sessions done vs planned, XP earned, quota tier reached | rewritten every time you save a session |

    * **How it works without a server:** every change to the diary happens inside the app, so each save reschedules all pending reminders with fresh text. The Sunday recap scheduled after Saturday's session is therefore accurate even if the app stays closed until Sunday. iOS allows at most 64 pending local notifications per app, so only the next 7 days are scheduled.
    * **Problem: a bad week sends the most reminders.** With no back-off, a week with no training would send 6 daily nudges, a gap alert and a recap: 8 in one week, during a dip, when guilt hurts most and turning notifications off is most likely. Proposed back-off: the daily nudge stops after 2 unanswered days in a row; then the gap alert fires once at 3 days, once at 7 days, and after that only the Sunday recap continues. This caps a bad week at about 4 reminders. Any logged session resets the ladder.
    * **Problem: 6 pm doesn't fit everyone.** The author's coach plan puts training around midday (pre-workout meal 12:30, post-workout meal 5 pm), so 6 pm works for the author. A friend who trains at 7 pm would get a false nudge every day. The time is a setting, with 6 pm as the default.
    * **Wording:** neutral or inviting, never "you failed". Examples: "Chest Day is ready when you are." / "3 days since your last session. Back Day is next." / "Your week: 4 of 6 sessions, +920 XP, tier 1 reached." The comeback bonus is only mentioned once you qualify for it (after 8 days).
    * **Settings:** each kind can be turned off on its own; quiet hours apply. The permission prompt appears after the first finished session, not at first launch.
    * Still open: whether the back-off ladder and the cap of about 4 per bad week are acceptable, and the Sunday recap time (proposed 7 pm).
5. **Level drops:** is it acceptable for your level to drop after a correction, or after a rules change? Or must rules changes never lower anyone's XP?
6. **"Beat" compared against:** last time, best ever, or best in the last 6 weeks, at the same set position?
7. **What counts as "showed up":** at least 1 working set, at least 3, or at least half the prescribed sets?
8. **Class (decided: in slice 1; class = how you train, stance = how often).** Still open: accept the Paladin / Berserker / Ranger / Squire rules and the Frenzy / Steady / Fortress stance from Finding 4, and the rule that a stance-change message only appears when the program changed?
9. **Weekly quota:** fixed tiers (3/5/6), based on your program's day count, or a number you set?
10. **Starting level:** on first enable, calculate it from all past history, or start at level 1?
11. **Friends:** card recipients only, or app users too? Would a buddy agree to a weekly card ritual?
12. **Share card default:** level, class and workout count only, with weights and exercise names opt-in?
13. **Engine language:** Rust (serves the learning goal, adds an 11th Swift-to-Rust call) or Swift (faster)?
14. **"New best" tag on the logging screen:** a small tag after saving a set, or nothing at all?
15. **Order:** before or after Epic 1b, L1 and L2?
16. **Brand:** does buying a domain break the $0 rule? Placeholder name at M5? Who draws the sprites?

17. **Epic 1 scope (decided: option A).** Original question: should Epic 1 also import the current 3-day `.xlsx` program (header-row table recognizer, `.xlsx` reader on by default, a new fixture), so the author can log real training during the baseline?
18. **Nudge timing (decided: learned from the user's logs, see Finding 7).** Original question: an evening-before reminder, a morning nudge, or 6 pm?

19. **Class list (decided: Finding 6 mapping, all except Bard, Mage kept, cardio and recovery kinds).** Original question: accept the mapping? Ship all except Bard in slice 1, or a smaller first set? Keep Mage for drop sets, merge it into Rogue, or use Berserker? Add a "recovery" kind to the activity event for Cleric and Paladin?

**Where the reviewers disagree**

* **Class in slice 1:** cut it or keep a cosmetic title (zoom-out), provisional with 2-3 classes (structural), or 4 technique-mix classes (most others).
* **Share card:** a weekly recap to one buddy (zoom-out, partly comprehension) or a level-up broadcast (design, readiness). Inventive argues a one-way post suits a socially awkward user.
* **Beat baseline:** last time (most), best ever (design), or best in the last 6 weeks (inventive).
* **Cardio:** fix now with an event (design, inventive, codebase) or defer (readiness, zoom-out, structural).
* **Formula versioning:** just announce changes (zoom-out), versioned rules plus fixtures (most), plus a check that a new version never lowers anyone's XP (design, inventive).
* **Volume XP (+2 per set):** in (design, inventive) or out, because it dilutes "mainly for showing up" (readiness, comprehension, zoom-out).
* **Closed-app channel:** required (zoom-out), an open question (most), or stays out of scope (readiness).
* **Pre-build validation:** a zero-code trial (zoom-out only) or a baseline period on Epic 1 (others).
* **Engine:** Rust (most) or Swift (zoom-out). Input: summarized data (most) or a small adapter over events (structural).
* **Icon grid:** 16×16 (inventive) or 32×32 / 64×64 (others).

**Round 6 follow-up (2026-11-18):** milestone order (a) both formats gate M2, `.xlsx` first; classes (b) reachable ones plus "???" silhouettes; stance (b) fixed label from the program day count. The current model now lives in `docs/designs/pixellift_rpg_concepts.md` (renamed from `concepts_brief.md` on 2026-11-22).
