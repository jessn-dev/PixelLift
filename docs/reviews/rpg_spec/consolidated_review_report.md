# Consolidated review: PixelLift RPG Design Specification

**Target:** `docs/PixelLift_RPG_Design_Specification.pdf` (12 pages, "Version 1.0 proposal")
**Mode:** EGM consolidated report: all stages, run without checkpoints
**Date:** 2026-12-02
**Goldfish context:** `docs/designs/pixellift_rpg_concepts.md` (called "the brief" below), `docs/RPG-Gamified Social Workout App_ Product & Market Intelligence Blueprint.pdf`, `docs/designs/epic1b_aws_backup.md`

## Stage reports

| Stage | Reviewers | Report | Verdict |
|---|---|---|---|
| 5 Initial Zoom Out | zoom-out, inventive-catalyst | [zoom_out_report.md](zoom_out_report.md) | Fail (2 Blocker, 13 Major) |
| 6 Comprehension | comprehension (document only) | [comprehension_report.md](comprehension_report.md) | Not self-contained (1 Blocker, 12 Major) |
| 7 Critic | design, structural, style | [critic_report.md](critic_report.md) | Fail (9 Blocker, 25 Major) |
| 8 Intermediate Zoom Out | zoom-out | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) | Fail (3 Blocker); proposes the smallest fix set |
| 9 Implementation Readiness | — | not run | N/A: the spec has no implementation plan section (DetailedRange = N/A) |

Line numbers (`L…`) refer to `spec_text.txt`, the full text taken from the PDF. Lines 229-235 hold a warning from the extraction tool, not document text. Stage 5 cited an earlier extraction that cut off pages 9-11. Its lines 1-226 match the full text, and its later numbers are shifted.

### Orchestrator spot-checks

The orchestrator checked the reviewers' claims about code and documents against the repo:

- `XPPreview.levelCost` is `300 + 50 * (level - 1)` (`ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift:35`). Confirmed.
- `PlannedWeekdaysSet` does not appear anywhere under `ios/`. Stage 8 is right, and Stage 5 ZO-4 and Design 4 were wrong to assume it exists.
- `PauseStarted` round-trip tests exist in `ProjectorTests.swift` and `DiaryFileTests.swift`. Confirmed.
- Brief L229 lists "XP penalties, daily streaks and shield items" as non-goals. Brief L274 says "Start at level 1". Confirmed.

---

## Summary

The spec describes a mechanic: vitality, permanent death, jobs and recovery. It does not state the problem the mechanic solves. Every stage reached the same root cause: **the spec silently reverses decided items in the brief and re-builds parts of it.** Two outcomes follow:

1. Two documents now conflict, and neither says which one governs.
2. The spec brings back problems the brief had already solved:
   - stored state versus correction,
   - per-session misses with no calendar,
   - injury immunity,
   - unequal treatment of 2-day and 6-day programs.

There are two ways to fix the spec. Stage 8 compared them:

- **Path A: fill in the PDF.** Add every section, definition, simulation table and safeguard the reviewers asked for. The spec roughly doubles in size, and it still competes with the brief.
- **Path B: write a short amendment to the brief** (recommended). Make four structural changes (items R2-R5 below). They close all Blockers and most Majors, delete six records, and close four of the six open decisions. Most definition gaps disappear instead of needing definitions.

This report recommends Path B. The action items are ordered so that Path B's items come first. Items marked *(moot under Path B)* go away if Path B is taken.

---

## 🔴 Blockers

### R1. Say which document governs: write the spec as an amendment to the brief
**Problem.** The spec never mentions `pixellift_rpg_concepts.md`. It reverses at least these [Decided] items without saying so:

| Brief item [Decided] | Spec says |
|---|---|
| No XP penalties; XP never drops for missed days (brief L229, L302) | Missed workouts cost XP (L27, L91-95) |
| Progress is computed from the diary, never stored (L19, L42, L243) | A stored `Character` record and a `CharacterEvent` ledger (L223-236) |
| Start at level 1 (L274, L305) | Start at Level 0 (L34, L256) |
| Class is calculated from training; choosing by hand is a non-goal (L116-138, L230) | Jobs the user picks (L55-57) |
| Pause is capped at 3 weeks (OQ-PAUSE, L303) | Recovery can be extended without limit (L125, L134) |
| OQ-RULES-CHANGE recalculates history when rules change | "Version the ruleset so balance changes do not silently rewrite history" (L222) |

The spec also drops parts of the brief without comment: the habit layer, stance, the share card, the success test and R1-R3 staging. "Confirmed by the user" and "from the conversation" (L6, L10, L89, L117, L299) cite a record that the reader cannot see.

**Action.**
1. Write a Markdown file in `docs/designs/`, tagged [Decided]/[Proposed] like the brief.
2. State that it amends `pixellift_rpg_concepts.md`.
3. Add a **Supersedes** table: brief item, new decision, reason.
4. Include only the mechanics that differ: vitality and death, journeys and Legacy, job versus class. Refer to the brief for everything else.
5. Write "JBN-decision, <date>" in place of "confirmed by the user".
6. Use "user" only for the person using the app.

### R2. Make vitality a pure function of weekly shortfall
**Problem.** Vitality only goes down. No rule restores it, and the "stabilization path" (L108) is never defined. Consequences:

- A user who completes 75% of a 3-day program qualifies every week, yet dies in about 27 weeks.
- A 6-day user dies twice as fast as a 3-day user for the same absence.
- Misses need a dated schedule, rescheduling and a 24-hour grace window (L96-102, L227). The app has no calendar; the rotation is deliberately calendar-free.
- A miss is an absence of activity, and iOS gives a closed app no signal. A user who returns after 3 weeks receives every penalty at once, possibly including death, on the session meant to be their comeback.
- Timezone, DST and device-clock rollback are not specified, and permanent death makes each of them catastrophic.

**Action (Stage 8).** Compute vitality from gym sessions against P over the last N settled, unpaused, local ISO weeks. For example: 100 × mean(min(1, sessions / ceil(P/2))). The exact numbers belong in the R0b rules spec.

The inputs already exist. `WeekStats.compute` counts sessions per ISO week and reads P, and `XPPreview` groups by ISO week.

This change deletes:
- the per-session penalty table,
- rescheduling,
- the 24-hour grace period,
- `TrainingPlanOccurrence`,
- consecutive-miss state,
- `WorkoutMissed` persistence.

It also makes these true by construction:
- one bad week heals as it leaves the window;
- a fully missed week costs the same on every program;
- the answer is the same whether computed live or three weeks later.

It closes open decisions 2 and 5.

**JBN-decision needed:** accept weekly settlement in place of per-workout misses with a 24-hour grace period, and set a one-line rule for the partial first week.

### R3. Keep the derived model; death becomes final when the next journey starts
**Problem.** The safeguards contradict each other:
- every award is "idempotent and reversible" (L74);
- corrections trigger recalculation (L218);
- death is irreversible (L219);
- versioned rules must not rewrite history (L222).

A backdated workout that would have kept the character alive has no defined result.

Other gaps:
- Restoring from file or an Epic 1b backup either revives the character or loses it. The spec does not say whether character state is part of the diary.
- "Offline events synchronize" (L220) assumes a sync service. There is none: backup is one-way, and multi-device sync is an Epic 1b non-goal.
- A bug in import, the clock or the rules could kill a character permanently, with no way back.

**Action (Stage 8).**
1. Keep `progress = score(diary, rules_version)` (brief L19).
2. Store one user-intent event, `JourneyStarted { at }`, shaped like A15 `GameEnabled`.
3. Derive death; never store it. Death becomes final only when the user starts a new journey. Until then, a correction that lifts vitality above 0 brings the character back. That is the escape hatch for bugs and data errors, at no extra cost.
4. Derive Legacy as the score of the diary slice between journey starts.
5. Delete the records table at L223-236: `Character`, `CharacterEvent`, `CharacterLegacy`, `JobProgress`, `TrainingPlanOccurrence`, `RecoveryPlan`.
6. Delete L220.
7. State plainly that permanence depends on the user's honesty. Restoring an older export defeats it.

**Cost:** one data-contract amendment, which restarts the 2-week gate clock.

### R4. State the problem and success test; stage permanent death
**Problem.** No problem statement and no success measure. The market blueprint names punishing rest or injury as the top churn risk (blueprint extract L28-32, L71-79, L191-195). L270-271 admits the risk and leaves it to playtesting, with no pass/fail threshold to tune against. No Alternatives section and no Risks section. The spec fails the feature-spec standard's Alternatives Rule.

**Action.**
- Inherit the brief's problem (L14), its success test (OQ-SUCCESS, L300) and its habit-only fallback (L262).
- Add one hypothesis line: decline and death raise adherence more than the habit layer alone.
- Ship reversible vitality bands in R1. Turn on permanent death only after the success test passes, as the brief does for R3. This stages the user's decision; it does not reverse it.
- Alternatives: one sentence each for:
  1. the brief's no-penalty habit layer,
  2. a reversible "fainted" state,
  3. regenerating vitality (adopted by R2),
  4. an inactivity threshold (merged into R2).
- Risks: the brief's list, plus:
  - motivational harm from death,
  - the blast radius of a bug,
  - permanence that only the user's honesty enforces.

**JBN-decision needed:** whether permanent death is staged behind the success test.

---

## 🟡 Major

### R5. Replace recovery mode with the decided Pause
Recovery mode duplicates OQ-PAUSE / A14, which already round-trips `PauseStarted`. Unlimited self-declared extension (L125) makes recovery permanent immunity from death. Check-ins (10 XP) have no cap. "Approved" and "appropriate" are never defined: who approves, and how? Open decision 6 is left open.

**Action.**
- Use Pause. Paused weeks drop out of the R2 window.
- After the 3-week cap, the user starts another pause.
- Drop:
  - recovery check-ins,
  - the "approved alternative" flow (any session counts toward the week),
  - the affected-areas mapping,
  - `RecoveryPlan`,
  - the top-level Recovery screen (use a banner on Home).
- Keep the safety wording at L132-134 unchanged.

**JBN-decision needed:** whether Pause replaces recovery mode.

### R6. Pay the XP cost as XP not earned, not as subtraction
Two penalty channels create three follow-on rules:
- current XP versus lifetime XP (L84-85),
- a no-de-level exception,
- open decision 4 (the XP floor).

L112-113 rejects a daily penalty to avoid "double-penalizing", yet XP plus vitality for the same miss is a double penalty.

**Action.** Point out that a missed session already forfeits +100 session XP and the +100/+150 quota bonuses (`XPPreview.swift`). That forfeit meets "missed workouts cost XP" with no subtraction, no floor, no de-level rule and no second counter. Fallback, only if visible loss is required: an XP debt pool (Stage 5 F7).

**JBN-decision needed:** XP not earned, or visible subtraction.

### R7. Cut attributes; set tiers by level; reuse the shipped curve and the brief's classifier
Findings:
- Attributes have no rule and gate nothing (L150-156).
- The qualifying-week gates never bind: Level 5 and Level 15 arrive after 4 and 12 weeks anyway (Design 6).
- "Qualifying week" and "planned training objectives" are undefined (L53).
- The XP table stops at L10, yet Master needs L15 and evolutions need L20 and L30.
- Job derivation has no algorithm (L56), and how jobs relate to tiers is unclear.
- The spec's 50 XP per workout and Level 0 conflict with the XP already shipped on Home.

**Action.**
- Cut attributes.
- Set tiers by level only. This deletes "qualifying week" and `JobProgress`.
- Keep `XPPreview.levelCost` and level 1.
- Job family: use the brief's classifier (L116-138), or defer to R2. Choosing by hand is a brief non-goal.

**JBN-decision needed:** chosen job, or derived class.

### R8. Limit art scope for v1
The asset count multiplies: families × tiers × equipment levels × directions × 8 frames (L141-160). There is no inventory, owner or fallback. It is also unclear whether the 8 frames are an animation or 8 facing directions.

**Action.** v1 is the base sprite plus appearances for reachable jobs, with "???" silhouettes for the rest (brief L136). Defer the L20 and L30 evolutions. Say whether the 8 frames are an animation or directions. Defer the paper-doll compositor until there is more than one equipment layer.

### R9. Reuse the gap-alert ladder for death warnings
The "urgent warning" for Dying (L108) only reaches users who open the app. **Action.** When the game is on, reword the brief's 7/14/21-day gap alerts. On return, show the comeback offer before the vitality state.

### R10. Define opt-in, disable and re-enable
The spec never says whether the RPG can be turned off, or what vitality does while the game is off (Design 11).

**Action.** Inherit the brief's opt-in (L17, L253). Treat weeks with the game off as paused. This needs off and on timestamps; A15 gives only the start.

**JBN-decision needed:** vitality behavior while the game is off.

### R11. Keep one copy of each number; move balance numbers to R0b
The same numbers appear in Sections 3, 4, 5 and 10, and the copies already disagree. Section 10's "Repeated misses -15/-7" (L263) contradicts Section 4's second miss at -10/-5 (L93).

**Action.** Keep mechanics and interfaces in the design. Put every number once, in the R0b rules spec.

### R12. Navigation and screens
The mockup says "TODAY" but the table says "Home". The spec does not say whether Character, Recovery and Legacy are tabs or sit under More. Panels overlap on p8. The p1 concept board contains no RPG elements.

**Action.** Say where Character and Legacy live (Recovery goes away under R5). Label the images as wireframes. Use one name for Home.

### R13. Acceptance criteria
The criteria sit inside "Open decisions", have no IDs, and cover only Sections 4, 5 and 8. **Action.** Several criteria become true by construction under R2 and R3: "penalized at most once" and "deterministic undo". Replace those with golden-diary tests (brief G8). Add IDs. Do not add criteria for features cut under R7.

### R14. Terms and requirement strength
- One concept has many names. "Approved / qualifying / appropriate / suitable alternative" is one concept with five names. Dead is also "CHARACTER LOST" and "Deceased". "Journey" has three meanings.
- "Should", "must" and plain statements are mixed without a convention.
- Claims cannot be tested: "set logging stays fast", "a single disruption is recoverable".

**Action.**
- Reuse the brief's glossary, adding only vitality, journey and Legacy.
- Use one term per concept.
- Use the repo's [Decided]/[Proposed] tags, not RFC 2119.
- Give each quality claim a measurable form, or move it out of the acceptance criteria.

---

## 🟢 Nits

- **R15. Too much implementation detail.** Move sprite scaling and frame timing (L36, L157-160) to an art spec. *(Stage 5 ZO-9)*
- **R16. Engine.** Cite brief L159-167: Rust `core` `score_diary`, a 300 ms per year budget, and a cache that is never the source of truth. Add vitality and journey state to the scorer's output. No component diagram is needed. *(Design 10, Structural M2, Stage 8 #9)*
- **R17. Farming cap.** "Avoid unlimited farming" (L67) states no cap. Under R6 and R7 it is moot. Otherwise, cap extra-workout XP per week. *(Stage 5 F9, Style 11)*
- **R18. Metadata.** Add author, date and status to page 1. "Version 1.0 proposal" contradicts itself. *(Comprehension 18, Style 13, Structural M9)*
- **R19. Fluff and repeated caveats.** "Proposal / provisional" appears at least 12 times. Drop the marketing phrases ("Living RPG", "life force") and L252-253. *(Style 9, 10)*
- **R20. Notation.** L5, Level 5 and LV 0 are mixed. Vitality is given in percent and in absolute points; state that the maximum is 100. *(Style 5, 12; Comprehension 16; Design 15)*
- **R21. PDF layout.** Callout boxes cover content on p1, p3, p4, p5, p6, p9, p10 and p11; mockup panels overlap on p8; the appendix heading is orphaned. *(moot under Path B: the PDF stops being the source of record)* *(Structural M3, M4, N1-N4, N6; Style 8; Comprehension 19)*

---

## JBN-decisions this review needs

| # | Decision | Recommended | Item |
|---|---|---|---|
| 1 | Which document governs: amendment to the brief, or a standalone spec | Amendment | R1 |
| 2 | Weekly settlement in place of per-workout misses with a 24-hour grace period | Weekly | R2 |
| 3 | Permanent death staged behind the success test | Stage it | R4 |
| 4 | Pause (3-week cap) replaces recovery mode | Yes | R5 |
| 5 | XP cost as XP not earned, or visible subtraction | XP not earned | R6 |
| 6 | Chosen job, or derived class | Derived class (brief) | R7 |
| 7 | Vitality while the game is off | Treat as paused | R10 |

## What holds up (no change needed)

- Logging stays the main task; the set-logging path is untouched (L18, L197-202).
- Penalties follow the planned schedule, not logins (L90).
- Rest days and deloads are never failures (L21, L288).
- The injury safety wording (L117-118, L132-134).
- Death never deletes workout records (L23, L111, L293).

---

## Traceability matrix

Reviewer IDs:
- Z5 = Stage 5 zoom-out; IC = Stage 5 inventive catalyst (F#); C = Stage 6 comprehension
- D = Stage 7 design; S = Stage 7 structural (B/M/N); ST = Stage 7 style
- Z8 = Stage 8 zoom-out

| Item | Pri | Raw findings |
|---|---|---|
| R1 Amend the brief | 🔴 | Z5-1, Z5-10, IC cross-cutting note, C-2, D-1 (supersedes), D-13, S-B3, S-M5, S-M9, ST-1, ST-2, Z8-1 |
| R2 Weekly vitality | 🔴 | Z5-4, IC-F1, IC-F2, IC-F4 (lazy misses), C-1, C-3, C-4, C-14, D-3, D-4, Z8-2 |
| R3 Derived model, journey event | 🔴 | Z5-3, IC-F3, IC-F6, C-10, D-2, D-9, Z8-3 |
| R4 Problem, success test, staging | 🔴 | Z5-2, D-1 (alternatives, problem, risks), D-12, S-B1, S-B2, S-B4, S-M1, Z8-7 |
| R5 Pause, not recovery mode | 🟡 | Z5-5, IC-F5, C-5, C-13, D-5, D-14, ST-3, Z8-5 |
| R6 XP not earned | 🟡 | Z5-7, IC-F7, C-7, D-6 (floor, de-level), Z8-4 |
| R7 Tiers by level; cut attributes | 🟡 | Z5-6, Z5-8, C-6, C-8, C-9, C-15, D-6, D-7, S-M7, S-N2, Z8-6, Z8-11 |
| R8 Art scope | 🟡 | Z5-6 (art), IC-F8, C-11, D-8 |
| R9 Gap-alert warnings | 🟡 | IC-F4 (warnings), D-4 (notifications), Z8-8 |
| R10 Opt-in and disable | 🟡 | D-11, Z8 owner decision 6 |
| R11 One copy of each number | 🟡 | S-M6, ST-5, Z5-9 (numbers) |
| R12 Navigation and screens | 🟡 | C-12, S-M4, ST-4 (TODAY vs Home) |
| R13 Acceptance criteria | 🟡 | S-M8, ST-7, Z8-10 |
| R14 Terms and requirement strength | 🟡 | C-6 (terms), C-17, ST-3, ST-4, ST-6, ST-7, S-M7, S-N5 |
| R15 Implementation detail | 🟢 | Z5-9 |
| R16 Engine | 🟢 | D-10, S-M2, Z8-9 |
| R17 Farming cap | 🟢 | IC-F9, ST-11 |
| R18 Metadata | 🟢 | C-18, ST-13, S-M9 |
| R19 Fluff and caveats | 🟢 | ST-9, ST-10 |
| R20 Notation and units | 🟢 | C-16, D-15, ST-5 (units), ST-12 |
| R21 PDF layout | 🟢 | C-19, S-M3, S-M4, S-N1, S-N3, S-N4, S-N6, ST-8 |
