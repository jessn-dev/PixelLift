# Stage 5: Initial Zoom Out report

Target: `docs/PixelLift_RPG_Design_Specification.pdf` (12 pages). Reviewers: `egm-zoom-out` and `egm-inventive-catalyst`, run in parallel on the full file. Goldfish context: `docs/designs/pixellift_rpg_concepts.md`, `docs/RPG-Gamified Social Workout App_ Product & Market Intelligence Blueprint.pdf`, `docs/designs/epic1b_aws_backup.md`.

**Coverage note (orchestrator):** both reviewers worked from a text extraction that cut off pages 9-11. The cut-offs came from the extraction script, which kept only the first 1,500 characters of each page; the PDF itself is complete. That extraction is kept as `spec_text_stage5.txt`, and the line numbers below refer to it. Lines 1-226 match the full extraction (`spec_text.txt`); later line numbers are shifted. Page images are in `pages/` for later stages. No finding below depends on the missing text, and the inventive catalyst also read the PDF directly.

## Reviewer 1: Zoom Out

## Zoom Out review: PixelLift_RPG_Design_Specification.pdf (Stage 5, Mode: REVIEW)

**Verdict: Fail.** This verdict covers only the text I could extract. Coverage gaps are listed under Coverage.

**Coverage**
- I could not render the PDF pages: `pdftoppm` is not installed. I reviewed the supplied text extraction, `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt`.
- The extraction stops mid-content in three places:
  - L227: the Suggested records table cuts off at "TrainingPlanOccurrence Scheduled workout, du".
  - L256: the balancing table ends at a lone "A".
  - L278: the acceptance criteria end at "does not delete fit".
- I did not review the rest of these sections. I also did not see the image-only content: the concept boards on p1 and p12, and the screen mockup on p8, whose text at L166-188 comes out jumbled.
- None of the findings below depend on the missing text. Finding 4 would be firmer with the full TrainingPlanOccurrence row.
- The blueprint PDF was read through its extraction, `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/notes/rpg_blueprint_extracted.md`.

---

### 1. Blocker: Context Insufficiency / Project Alignment. The spec silently reverses decided items in the existing brief
**Scope:** p1 L10-11; p2 L24-30; the whole document. Baseline: `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/pixellift_rpg_concepts.md`.

**Rationale:**
- The spec never mentions `pixellift_rpg_concepts.md`. It reverses many items that the brief tags [Decided]:
  - **XP loss over time:** G2 says XP is "never reduced because of time". The non-goals list "XP penalties, daily streaks". The Ideal Final Result says the app "never punishes a missed day". The spec's penalty table (L91-95) contradicts all three.
  - **Stored vs computed progress:** the brief says "calculated from the workout diary every time, never stored". The spec adds a stored `CharacterEvent` append-only ledger (L226) and a separately tracked lifetime XP (L85).
  - **Starting level:** OQ-START-LEVEL says a character starts at level 1. The spec starts at Level 0 (L34, L246).
  - **Classes:** the brief has nine classes based on how you train, with "choosing a class by hand" as a non-goal. The spec has Warrior/Ranger/Adventurer jobs that the user picks (L55-57).
  - **Rules changes:** OQ-RULES-CHANGE recalculates history when rules change. The spec says the opposite (L222).
- The spec also drops whole decided parts of the brief:
  - the habit layer: quota, comeback bonus, the three notification kinds;
  - stance;
  - the share card;
  - the success test (OQ-SUCCESS);
  - staging: R1, R2, R3 gated on the success test.
- L10-11 says "Confirmed by the user", but gives no date or decision ID.
- A new reader cannot tell which document wins.
- **Fix:** add a "Supersedes" section that lists each reversed brief item, in the style of the `epic1b_aws_backup.md` header. Otherwise, rewrite the spec as a change on top of the brief.

### 2. Blocker: Root Problem Focus. Permanent death works against the problem the feature exists to solve
**Scope:** p1 L7-9; p5 L88-113; p9 L213-214; p10 L239-241.

**Rationale:**
- The spec never states a problem or a success measure. The "Core vision" (L7-9) describes a mechanic, not a goal.
- The brief's stated problem is the author's 2024 motivation slide. It notes that XP alone fades in 4-6 weeks and that the habit layer carries a dip.
- Death and decline hit hardest the user who is lapsing, which is exactly the user the feature exists to bring back.
- The market blueprint in the project's own docs names this as the top churn risk:
  - "if RPG mechanics punish rest weeks or injuries, users churn permanently after a single missed week" (blueprint extract L28-32);
  - "Punitive Streak Mechanics" (L71-79);
  - "Losing HP, gear, or streaks during a sick week causes users to uninstall" (L191-195).
- L270-271 ("Tune penalties so a single disruption is recoverable") admits the risk. It defers the risk to playtesting without a success test to measure against.
- **Fix:** state the problem and the success measure first. Then justify death against them. Otherwise, stage death as a later experiment behind the success test, as the brief does for R3.

### 3. Major: Reinventing the Wheel / Architectural Dead-End. A stored ledger duplicates what the event-sourced diary already guarantees
**Scope:** p9 L205-226. Also p4 L73-74 and L84-85.

**Rationale:**
- The app already has the pieces this section asks for:
  - an append-only diary with UUIDv7 event IDs;
  - correction and void events (`SetCorrected`, `SetVoided`, `ActivityVoided`), in `/Users/mrbubbles/Documents/GitHubProjects/Workout/ios/WorkoutApp/WorkoutApp/Storage/Events.swift:142-157`;
  - projections rebuilt from the diary;
  - an XP preview that is "calculated from the diary every time, never stored", in `/Users/mrbubbles/Documents/GitHubProjects/Workout/ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift:4-6`.
- A pure `score(diary, rules_version)` makes five of the seven safeguards (L216-222) true by construction: idempotency, undo reversal, deterministic recalculation, audit trail and no duplicates after sync.
- A stored ledger needs compensating entries and dedupe logic instead. The brief rejected exactly this (Alternatives: "corrections need compensating events, rebalancing becomes impossible, and it costs a migration").
- The spec also contradicts itself:
  - L218 says correcting a historical workout triggers deterministic recalculation.
  - L219 says death is irreversible.
  - If a correction would have kept vitality above 0, does the character come back to life? The spec does not say.
- **Fix:** derive everything. Store only user-intent facts that cannot be derived, the way `GameEnabled` and `PauseStarted` are handled. A `CharacterDied { at, rules_version }` diary event would pin death and resolve the conflict.
- "Offline events synchronize" (L220) is YAGNI. The app is single-writer, and backup is one-way. Multi-device sync is an Epic 1b non-goal (`/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/epic1b_aws_backup.md` L85).

### 4. Major: Hidden subsystem. "Missed workout" needs a dated schedule the app does not have
**Scope:** p5 L96-102; p9 L210-211 and L227; p11 L266.

**Rationale:**
- The app's rotation has no calendar, by design:
  - `Rotation.swift:3-4`: "The calendar weekday is never used".
  - Epic 1 A10 (`epic1_import_and_offline_logging.md` L1104-1108): `PlannedWeekdaysSet` is specified but built in R1, and "the rotation never reads it".
- The spec's miss logic assumes much more:
  - dated occurrences with due dates;
  - 24-hour grace windows and rescheduling;
  - consecutive-miss sequences;
  - a `TrainingPlanOccurrence` record.
- That is the largest new piece in the spec, and it appears as one truncated table row.
- The spec does not say how the existing `DaySkipped` event relates to a miss.
- **Simpler:** count weekly shortfall against `PlannedWeekdaysSet` and the brief's weekly quota (planned sessions per ISO week, minus completed ones). That removes:
  - rescheduling flows;
  - per-occurrence grace periods;
  - consecutive-miss state;
  - most of Open decision 5 (L266).

### 5. Major: Reinventing the Wheel. Recovery mode duplicates the decided Pause mode (OQ-PAUSE / A14)
**Scope:** p6 L116-134; p8 L194; p11 L267.

**Rationale:**
- The brief already decides a Pause mode, with `PauseStarted`/`PauseEnded` events:
  - reason injury/illness/travel;
  - at most 3 weeks, then it ends on its own;
  - no penalties while paused.
- That design already answers Open decision 6 ("recovery plan whose expected end date has passed").
- "Alternative workouts" are free sessions (A7) or activities of kind `recovery` (A6). Both already exist (`ActivityKind.recovery` in `Events.swift:9`). The brief already gives recovery activity +20 XP.
- The spec adds more on top, all of it YAGNI for a 1-5 person, no-backend app:
  - a "Recovery check-in" non-training event type (L70, L129);
  - "affected training areas or exercises" mapping (L120);
  - an "approved" alternative workflow (L68, L122, L132) that never says who approves.
- **Fix:** reuse Pause. Its safety wording (L132-134) is good and transfers as-is.

### 6. Major: YAGNI. Job tiers, visual milestones up to Level 30, attributes, Legacy and Recovery screens all ship in v1 with no staging
**Scope:** p3 L37-57; p7 L137-160; p8 L189-195.

**Rationale:**
- At the spec's own rate of 50 XP per planned workout:
  - Level 10 (3,250 XP, L82) takes about 65 workouts, or about 22 weeks at 3 a week.
  - Master needs L15, which is beyond the table ("increasing requirements").
  - The L20 and L30 evolutions (L148-149) are likely more than a year away.
- Art cost multiplies across jobs × tiers × equipment milestones × directions × 8 frames (L158-160).
- Attributes (L150-156) appear in the pipeline (L208 "update attributes") but have no rule and gate nothing. They also overlap with job/class.
- Recovery and Legacy become top-level destinations. The brief puts game content only on Home and after Finish.
- The brief already staged this sensibly: reachable classes first, the rest shown as "???", more only if the success test passes. Keep that slicing.

### 7. Major: Simplicity. Two penalty channels create follow-on complexity, against the spec's own principle
**Scope:** p4 L83-85; p5 L89-95 and L112-113; p11 L264.

**Rationale:**
- XP loss on top of vitality loss creates three new needs:
  - a split between "current" and "lifetime" XP (L84-85);
  - a de-level exception;
  - Open decision 4, the XP floor.
- L112-113 rejects a daily penalty to avoid "double-penalizing the same inactivity". XP loss plus vitality loss for the same miss is the same double penalty.
- With vitality as the only consequence channel, the dual counter, the floor question and the de-level rule all go away.
- The user picked both channels (L10, L27), so this needs an explicit trade-off note to the author, not a silent change.

### 8. Major: Pattern Consistency. The XP curve conflicts with XP already shipped on Home
**Scope:** p4 L63-82; p10 L246-249.

**Rationale:**
- `XPPreview.swift` is live:
  - +100 per gym session;
  - weekly quota +100/+150;
  - level cost `300 + 50 * (level - 1)`;
  - start at level 1.
- The spec proposes 50 XP per workout, a different threshold table and Level 0, without mentioning the shipped preview.
- Switching would visibly change users' current levels. The brief's OQ-RULES-CHANGE requires an honest-reason message when that happens.
- The spec should reference the preview and say whether it replaces it.

### 9. Nit: Altitude Drops. Implementation and balance detail in a design spec
**Scope:**
- p3 L36 and p7 L157-160: nearest-neighbor scaling, frame timing, layered sprites;
- p4, p5 and p10 tables: per-event XP and vitality numbers.

**Rationale:**
- Every number is labeled "proposal".
- The brief puts numbers in the R0b rules spec, tuned against golden diaries.
- Keep the mechanics and interfaces here. Move the numbers and sprite handling to the rules and art specs.

### 10. Nit: Pattern Consistency. Format
**Scope:** whole file.

**Rationale:**
- Every other design in the repo is Markdown in `docs/designs/` with [Decided]/[Proposed] tags.
- A PDF cannot be diffed, cannot be cited by line, and lost content when extracted (the truncations above).
- Port it to `docs/designs/` as Markdown, with tags matching the brief.

---

**What holds up:**
- Logging stays primary, and the set-logging path stays untouched (L18, L197-202).
- Penalties are tied to the planned schedule, not to logins (L90).
- Rest days and deloads are never failures (L21, L273).
- The injury safety wording is good (L117-118, L132-134).
- Death never deletes workout records (L23, L111).

These all match the brief and need no change.

## Reviewer 2: Inventive Catalyst

Inventive Catalyst Goldfish: Stage 5 REVIEW of `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf`

**Coverage.** I read the full review. I read all 12 PDF pages: page rendering failed because `pdftoppm` is missing, but the plain read returned all text and images. I also read the persona and all three context docs. No standards beyond the persona were supplied.

The text extraction `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt` is cut off in three places:
- Line 227: page 9, Suggested records. RecoveryPlan, JobProgress and CharacterLegacy are missing.
- Line 256: page 10, balancing table. Rows for Advanced, Master, death and injury are missing.
- Line 278: page 11, acceptance criteria. The last 2.5 bullets are missing.

Findings about those parts cite the page only. Other reviewers working from the .txt file are missing that content.

**Verdict.** I found real false compromises. In several places the spec accepts a trade-off as a tuning problem ("playtest it") when it is actually built into the design. Seven findings are Major and two are Nit.

---

**F1**
1. **Severity:** Major
2. **Affected Scope:** §4 Vitality, missed workouts and death (p5, L88-113), and §11 Playtesting goal (p11, L269-271).
3. **False Compromise:** Vitality only goes down. The spec has no way to regain it. The only hint is an undefined "stabilization path" (L108).
   - So every character dies eventually, however consistent the user is. Twenty isolated misses at -5 each reach 0.
   - A 6-day program at 95% adherence misses about 16 sessions a year, so the character dies in about 15 months.
   - L270 hopes playtesting will make "a single disruption recoverable". Tuning can't do that, because nothing in the model ever recovers.
4. **Proposed Resolution:** Use Dynamics / Self-Service, and make vitality a function of a rolling window. Either:
   - "100 minus penalties in the last N weeks, plus regen for each qualifying session, capped at 100", or
   - a pure function of adherence over the last N weeks.

   Then the rule "one disruption heals, sustained abandonment kills" is built into the model, not tuned. The Dying state's stabilization path becomes concrete: one completed planned session restores X vitality. This needs no new user decision, because death stays permanent at 0.
5. **Secondary Liabilities:**
   - The window length and regen rate become new tuning knobs.
   - Vitality can flip between bands, so the bands need hysteresis.
   - Old misses stop counting, which some users may see as "too forgiving".

**F2**
1. **Severity:** Major
2. **Affected Scope:**
   - §4 Scheduling rules (p5, L91-101)
   - §8 `WorkoutMissed` flow and the `TrainingPlanOccurrence` record (p9, L210-211)
   - §11 open decision 5 (L266) and the 2-6 day playtest (L269)
3. **False Compromise:** Penalties are counted per scheduled session, with a 24-hour grace period and in-app rescheduling. This trades accurate miss detection against admin work for the user: anyone who trains Tuesday instead of Monday must reschedule first or get penalised.
   - It also ties how fast a character dies to program frequency. With the L91-95 numbers, one week off costs a 6-day program -38 vitality and a 2-day program -10.
   - From full health, death takes about 2.5 weeks of absence on a 6-day program and about 7.5 weeks on a 2-day program.
   - The spec plans to tune this away in playtesting (L269), but the imbalance is built in.
   - It also needs a calendar of due dates. The existing rotation has no calendar; only the habit layer reads `PlannedWeekdaysSet` (concepts brief L175, L190).
4. **Proposed Resolution:** Use Segmentation by calendar week. A week's miss count = max(0, P − gym sessions in the ISO week), settled when the week ends. P is the planned gym days per week; the concepts brief already defines P and a weekly quota (L31, L63-69). Scale the penalty by the deficit fraction (deficit / P), so a week fully missed costs the same on every program.
   - This drops the need for rescheduling, `TrainingPlanOccurrence` and the 24-hour grace window.
   - It also settles open decision 5: use the brief's rule of the lower P in a week where the program changes.
5. **Secondary Liabilities:**
   - Penalties arrive at week end, not the day after, so feedback is slower.
   - A missed Monday can't be shown as a "miss" in the moment.
   - Partial first and last weeks need a rule.

**F3**
1. **Severity:** Major
2. **Affected Scope:**
   - §3 ledger note (p4, L73-74)
   - §8 Progression engine, Required safeguards and Suggested records (p9, L206-227 plus the records truncated on page 9)
3. **False Compromise:** The spec stores mutable state in a `Character` record (level, XP, vitality, job) and keeps an append-only `CharacterEvent` ledger. It also requires undo reversal, deterministic recalculation after corrections, and versioned rules. That is three sources of truth that must agree.
   - The 2026-11-18 brief rejected this exact design: "corrections need compensating events, rebalancing becomes impossible, and it costs a migration" (concepts brief L42, L243). Its model is `progress = score(diary, rules_version)` (L19).
   - The spec also sets two of its own rules against each other. L218 says correcting history triggers recalculation. L219 says death is irreversible. Say a user backfills a forgotten workout after the character died: recalculation says alive, the domain rule says dead. The spec doesn't settle this.
4. **Proposed Resolution:**
   - **Inversion:** derive XP, level, job, attributes and vitality from the diary every time, with a pure scorer. Store only facts the scorer can't calculate, as diary events: `CharacterDied {character_id, at, rules_version}`, recovery start and end, and `GameEnabled`. The last two match the brief's planned A14 pause events and A15 `GameEnabled` event.
   - **Beforehand Cushioning:** a settlement window. A week's results become final only after grace time plus a correction window, for example 7 days. The death event is written only when the settled projection reaches 0. Corrections inside the window change the outcome. After it, the death event stands and the scorer treats it as input.
5. **Secondary Liabilities:**
   - Death shows up late by up to the length of the window.
   - The scorer must accept stored terminal facts as input, which partly gives up "nothing stored".
   - A rules change can't undo a past death. That needs an explicit policy, such as "deaths recorded under rules v1 stand".

**F4**
1. **Severity:** Major
2. **Affected Scope:**
   - §8 `WorkoutMissed` and `VitalityReachesZero` flows (p9, L210-214)
   - §4 Dying state: "urgent warning" (p5, L108)
   - §7 "Explain penalties" (p8, L200)
3. **False Compromise:** The spec treats a miss as a durable event the engine receives. A miss is an absence, though, and iOS gives a closed app no signal (concepts brief L45). In practice misses are found only when the app next opens.
   - A user who comes back after 3 weeks gets every penalty and the death at once, on the very session that was meant to be the comeback.
   - The "urgent warning" in the Dying state only reaches users who open the app, and those users are not the ones at risk.
4. **Proposed Resolution:**
   - **Preliminary Action:** the death date can be calculated from the schedule as of the last save. On every save, pre-schedule local "Dying" warnings for the projected Wounded, Critical and Dying dates, reusing the brief's `plan_notifications` design (concepts brief L77, L163).
   - **Inversion:** calculate misses lazily as (schedule × diary × now) instead of emitting events.
   - On a return after a gap, show the comeback offer before the reckoning.
5. **Secondary Liabilities:**
   - Notifications fill up the limit of about 10 pending, and must be ranked against the habit layer's alerts.
   - A projected warning goes stale if the user changes the program while the app is closed; it is redone on the next save.
   - Warnings about death may feel coercive and need neutral wording.

**F5**
1. **Severity:** Major
2. **Affected Scope:** §5 Injury and alternative training (p6, L119-134), and §11 open decision 6 (p11, L267).
3. **False Compromise:** Recovery mode suspends all penalties for covered sessions, and extending it is always allowed (L125, L134). Safety and fairness are set against each other:
   - Bound recovery, and injured users feel pushed to train.
   - Leave it open-ended, and it becomes permanent immunity from death that anyone can claim.

   The spec leaves this to open decision 6 (expired plans) without seeing that both sides fail. Coverage also seems to apply only from the report onward (L212). An injured user who stays away from the app before reporting still takes penalties. The existing Pause design caps a pause at 3 weeks with automatic end (brief L303).
4. **Proposed Resolution:** Use Inversion: make misuse worth nothing instead of policing whether the injury is real.
   - Recovery sets a vitality floor of 1 (the character can't die) instead of suspending penalties. Covered sessions earn nothing, check-ins earn only 10 XP, and the sprite shows "resting".
   - An endless recovery then just means a character that stops growing, with nothing gained. Expiry needs no enforcement and can be extended freely.
   - Allow backdating the injury start within F3's settlement window.
5. **Secondary Liabilities:**
   - The death stakes can be avoided by self-report. In a self-reported app this limit can't be removed.
   - Combining a floor with ongoing XP penalties needs a rule. Recommendation: suspend XP penalties too.
   - Backdating adds a correction path to the scorer.

**F6**
1. **Severity:** Major
2. **Affected Scope:**
   - §4 "no resurrection, restore-save" (p5, L110)
   - §8 "Offline events synchronize" (p9, L220) and the Suggested records (page 9)
   - Epic 1b backup and restore
3. **False Compromise:** The new records (`Character`, `CharacterEvent`, `CharacterLegacy` and the rest) live outside the diary's `EventRecord` stream.
   - Epic 1b backs up only `EventRecord` rows. Restore rebuilds projections through `EventStore.restore(from:)` (epic1b L9-10, L203, L265).
   - So a restored phone either loses the character and the Legacy screen, or needs a second backup path.
   - "Synchronize" assumes sync. There is none: backup is one-way, and two devices backing up one diary are stopped by design (epic1b L85, L537-538).

   Also, the "no restore-save" rule (L110) runs into a hard limit. A client-only app can't make anything irreversible against a user who restores an older export, and Epic 1 Restore from file does exactly that. The persona treats such limits as fixed bounds, not contradictions to solve. The spec should state this limit openly instead of promising enforcement.
4. **Proposed Resolution:** Use Intermediary, with the diary event stream as the only carrier. Write the few stored RPG facts (from F3) as diary events. The backup Lambda already stores unknown event types unchanged (epic1b L188-189). Restore and backup then carry the character with no extra code, and two-device protection already covers it. Say plainly that restoring an older diary also restores the older character state, and that data safety wins over permanent death.
5. **Secondary Liabilities:**
   - The event contract must be amended in protected code, which restarts the 2-week gate clock (epic1b L68).
   - Game facts end up in the training diary.
   - "Permanent" death becomes a matter of honour, not enforcement.

**F7**
1. **Severity:** Major
2. **Affected Scope:** §3 XP and leveling (p4, L83-85), §4 XP penalties (L91-95), and §11 open decision 4 (L265).
3. **False Compromise:** XP is both the progress currency and the penalty sink. The user decision makes XP penalties sting, while the spec also promises that progress never visibly goes back. To meet both, the spec adds:
   - two counters (current XP and lifetime XP),
   - a no-de-level exception,
   - and an open question on whether XP can go below zero.

   Each one patches a side effect of the last.
4. **Proposed Resolution:** Use Extraction, and turn the XP penalty into an XP debt. Each miss adds to a debt pool, and the next earned XP pays the debt before it counts toward level progress. The user decision ("missed workouts cost XP") is kept.
   - Shown XP never drops, so there is no floor question, no de-level case and no need for a second counter.
   - The debt is shown as its own small number and capped at, for example, one level's worth.
5. **Secondary Liabilities:**
   - The penalty becomes a delayed slowdown instead of a visible loss, so the author must confirm it still counts as "XP loss".
   - The debt cap is another tuning knob.
   - It adds one more number to Home.

**F8**
1. **Severity:** Nit
2. **Affected Scope:** §6 Sprite implementation and milestone table (p7, L141-160).
3. **False Compromise:** Rich visual evolution is traded against art cost. The milestone table needs job families × 4 tiers plus 5 equipment steps, and each variant has 8 frames. The spec offers "layered or separate variants per direction" and asks for manual checks of every frame.
4. **Proposed Resolution:**
   - **Segmentation:** a layered paper-doll. One sheet per item, plus anchor and z-order data for each of the 8 frames, so the back-facing frames 4-5 hide items correctly.
   - **Cheap Dispensables:** palette ramps per tier instead of new art.
   - A snapshot test of every frame replaces manual checking.
5. **Secondary Liabilities:**
   - Anchor data must be written by hand once per base sprite.
   - Palette swaps look less distinct than new art.
   - The compositor runs on the render path.

**F9**
1. **Severity:** Nit
2. **Affected Scope:** §3 "Additional qualifying workout: 35, avoid unlimited farming" (p4, L67).
3. **False Compromise:** A lower reward per extra workout is still unlimited, so rewarding extra effort and preventing farming are only half reconciled.
4. **Proposed Resolution:** Use Dynamics: a weekly cap on extra-workout XP (for example, at most P extras), plus the brief's rule of one gym session per local date (concepts brief L34).
5. **Secondary Liabilities:** Very-high-volume users stop earning above the cap. The cap has to be explained in "Explain my XP".

---

**Cross-cutting note.** Several findings resolve back to the existing 2026-11-18 brief: F2 to its weekly quota, F3 to computing progress instead of storing it, F4 to pre-scheduled notifications, and F5 to its Pause design. The spec doesn't say whether it replaces that brief, and the two now conflict. For example, the brief says "XP penalties" are a non-goal (L229) and "XP never drops for missed days" (L302), while the spec makes XP penalties a user-confirmed decision. Settle which document governs before the next stage.

Files used:
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/pixellift_rpg_concepts.md`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/epic1b_aws_backup.md`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/RPG-Gamified Social Workout App_ Product & Market Intelligence Blueprint.pdf`
