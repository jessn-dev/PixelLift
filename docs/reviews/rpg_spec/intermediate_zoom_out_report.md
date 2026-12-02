# Stage 8: Intermediate Zoom Out report

Target: `docs/PixelLift_RPG_Design_Specification.pdf`, full file (unchanged since Stage 5). Reviewer: `egm-zoom-out`, with the Stage 5-7 reports and the Stage 5 Goldfish context.

## Zoom Out review, Stage 8 (Intermediate): PixelLift_RPG_Design_Specification.pdf (Mode: REVIEW)

**Verdict: Fail.** The document has not changed, so every earlier blocker still stands. The main result of this stage is that **the earlier fixes, taken together, are the larger risk**. Applied as written, they would roughly double the spec. They would also leave it competing with the brief. Four structural changes resolve all the blockers and make most of the Major findings from Stages 5-7 disappear.

**Coverage.** I read the following in full: the persona, the zoom-out standard, `spec_text.txt` lines 1-302 (229-235 are extraction noise), all three earlier reports, and `pixellift_rpg_concepts.md`. I checked the relevant parts of `epic1b_aws_backup.md`. I searched the code to confirm the reuse claims:
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/ios/WorkoutApp/WorkoutApp/Domain/WeekStats.swift`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/ios/WorkoutApp/WorkoutApp/Domain/XPPreview.swift`
- `/Users/mrbubbles/Documents/GitHubProjects/Workout/ios/WorkoutApp/WorkoutApp/Storage/Events.swift`
- the `PauseStarted` round-trip tests

I did not open the page images. No finding depends on layout.

---

### 1. Blocker: Context / Leverage Existing. Write the spec as an amendment to the brief, not by filling in this PDF
**Affected scope:** whole document. These are the Stage 6-7 asks that add new sections or definitions:
- Problem, Goals, Alternatives and Risks sections (Design 1; Structural B1, B2, B4, M1)
- a glossary (Structural M7)
- acceptance criteria with IDs (Structural M8)
- RFC 2119 keywords (Structural N5, Style 6)
- a simulation table and time-to-tier tables, plus the level curve to L30 (Design 3, 6)
- an engine location and latency budget (Design 10)
- an asset inventory (Design 8)
- definitions for approval, attributes, the schedule and job derivation (Comprehension 3, 5, 6, 8, 9)

**Simplicity rationale:**
- Most of these already exist in `pixellift_rpg_concepts.md`:
  - the problem (L14)
  - the success test (OQ-SUCCESS, L300)
  - the glossary (L27-38)
  - the engine, speed and cache rules (L159-167)
  - the risks (L48-55)
  - the staging (L277-287)
  - the habit-only fallback (L262)
- Rebuilding them inside the PDF duplicates the brief and keeps two documents in conflict.
- **Smallest fix:** a Markdown file in `docs/designs/` that says it amends the brief. It should contain:
  - a Supersedes table;
  - only the mechanics that differ: vitality and death, journeys and Legacy, and jobs vs class;
  - everything else by reference.
- This alone resolves Structural B3, Style 1, the format Nits and the provenance findings. Write "author decided, date" in place of "confirmed by the user".
- **Dead work to skip:**
  - The PDF layout fixes (Structural M3, M4, N2-N4; Style 8; Comprehension 19). The PDF stops being the source of record.
  - RFC 2119. It would add a second convention next to the repo's [Decided]/[Proposed] tags. Use the tags.
  - A new glossary. Reuse the brief's and add only "vitality", "journey" and "Legacy".

### 2. Blocker: Root Problem / Minimalist Data Flow. One change resolves the vitality, schedule and miss-detection blockers: make vitality a pure function of weekly shortfall
**Affected scope:**
- spec: §4 L88-113; §8 L208-211; the `TrainingPlanOccurrence` row (L227); Open decisions 2 and 5 (L276, L281)
- earlier findings: Comprehension 1, 3, 4, 14; Design 3, 4; Inventive F1, F2, F4

**Simplicity rationale:**
- The earlier fixes pile mechanism on top of the per-session miss model:
  - a regeneration rate plus band hysteresis (F1)
  - deficit-fraction scaling (F2)
  - a reschedule event, a WorkoutMissed persistence rule, and timezone, DST and clock-rollback rules (Design 4)
  - a cap on penalties that land together on return, or a "welcome back" freeze (Design 4)
  - a rule for when the consecutive-miss counter resets (Comprehension 14, Design 3)
  - a simulation table (Design 3)
- Every one of these exists only because misses are counted per scheduled occurrence.
- **Smallest fix:** vitality = f(gym sessions vs P over the last N settled, unpaused local ISO weeks). An example is 100 × the mean of min(1, sessions / ceil(P/2)). The numbers belong in R0b.
- The inputs already exist in shipped code:
  - `WeekStats.compute` counts gym sessions per local ISO week and reads P from `dayLabels.count` (`WeekStats.swift:39-43`).
  - `XPPreview.totalXP` already groups by ISO week and guards P = 0 (`XPPreview.swift:54-55`).
- **This removes:**
  - the per-session penalty table, rescheduling, the 24-hour grace period and `TrainingPlanOccurrence`;
  - consecutive-miss state;
  - the need to persist or emit a WorkoutMissed event;
  - the penalties-on-return problem. A pure function gives the same answer whether it runs live or three weeks later.
- **It also settles:**
  - Fairness across P: a fully missed week costs the same on every program.
  - Recovery: one bad week heals as it leaves the window.
  - Simulation: time to death is N empty weeks for every P.
  - Hysteresis: the value changes at most once a week, so no hysteresis is needed.
  - Open decision 2: vitality and an inactivity threshold become the same thing.
  - Open decision 5: the brief's lower-P rule (L69) covers program changes, and P = 0 means a neutral week.
- **Correction to earlier reports:**
  - Stage 5 ZO-4 and Design 4 assume `PlannedWeekdaysSet` exists.
  - It does not exist in `ios/`; the search finds nothing. It is only specified for R1 (brief L173-175).
  - The weekly model does not need it.
- **Owner decisions left:**
  - Accept weekly settlement in place of a per-workout "miss" with a 24-hour grace period.
  - Set a one-line rule for the partial first week.

### 3. Blocker: Architectural Dead-End. Death vs correction. Pin death when the next journey starts, not with a stack of safeguards
**Affected scope:**
- spec: §8 L215-236; L74, L110
- earlier findings: Design 2, 9; Comprehension 10; Inventive F3, F6

**Simplicity rationale:**
- The proposed resolution stacks five mechanisms:
  - a `CharacterDied` event
  - a 7-day settlement window (F3)
  - a death-reversal path for bugs only (Design 2)
  - an injury backdating policy (F5)
  - a policy on how rules changes treat past deaths
- **Smallest fix:** keep the brief's derived model (`progress = score(diary, rules_version)`, L19). Store one user-intent event: a journey start, using the A15 `GameEnabled` shape, for example `JourneyStarted { at }`.
  - Death is derived, never stored.
  - Death becomes final only when the user starts a new journey. That event closes the old character.
  - Before that point, a correction that lifts vitality above 0 brings the character back. That is the bug and data-error escape hatch, at no extra cost.
  - This replaces the settlement window, the reversal path and the backdating policy.
- **Records that go away:**
  - Legacy = score(diary slice between journey starts).
  - That deletes `Character`, `CharacterEvent`, `CharacterLegacy`, `JobProgress`, `TrainingPlanOccurrence` and `RecoveryPlan`: the whole L223-236 table.
  - L85 "lifetime XP tracked separately" can be derived.
- **What follows:**
  - Backup and restore carry the journey event unchanged (epic1b L10, L188: unknown types are stored as sent).
  - Delete L220 "Offline events synchronize". There is nothing to replace it with.
  - State plainly that permanence is honour-based. Restoring an older export or logging fake workouts defeats it, and no self-report app can prevent that. F6 already says so.
- **Cost:** one data-contract amendment, which per F6 restarts the gate clock.
- **Residual:** a one-line policy on whether a rules change may change a closed Legacy character. OQ-RULES-CHANGE already allows it with an honest reason.

### 4. Major: YAGNI. The XP debt pool (F7) is over-engineered. Offer the owner the cost that already exists
**Affected scope:** L83-85, L91-95, Open decision 4 (L280); Inventive F7; Stage 5 ZO-7.

**Simplicity rationale:**
- F7 adds a debt counter on Home and a cap to tune, and it still contradicts brief G2.
- ZO-7 drops XP penalties entirely, which reverses an owner decision.
- **Cheaper middle:** under the shipped preview, a missed session already gives up +100 session XP, plus the +100/+150 quota bonuses (`XPPreview.swift:15-17, 58-59`).
- Put this to the owner: "missed workouts cost XP" is met by XP the user does not earn.
- That needs no subtraction, no XP floor (Open decision 4), no de-level exception and no second counter. It resolves Comprehension 7 and Design 6's floor and de-level points.
- Keep the debt pool only as a fallback if the owner insists on visible subtraction.

### 5. Major: Reinventing the Wheel. Recovery: use Pause and drop the add-ons earlier reviewers asked to specify
**Affected scope:**
- spec: §5 L116-134; Recovery destination L194; Open decision 6 (L282)
- earlier findings: Comprehension 5, 13; Design 5, 14; Inventive F5

**Simplicity rationale:**
- Pause is already decided (OQ-PAUSE, A14). `PauseStarted` already round-trips as an unknown event (`DiaryFileTests.swift:39`, `ProjectorTests.swift:41`).
- Under Finding 2, paused weeks fall out of the vitality window, as the brief already does for the success window. That gives F5's "can't die while recovering" with no new vitality-floor rule.
- After the 3-week cap, the user starts another pause. That meets Design 5's "max duration with re-confirm".
- A pause started during a week covers that week, so F5's backdating is not needed.
- **Drop these instead of defining them:**
  - Recovery check-ins. Dropping them removes Design 5's check-in caps.
  - The "approved alternative" flow, including Comprehension 5 and Design 14's UI for linking a session to the planned session it replaces. Any session already counts toward the weekly total.
  - The "affected areas" mapping (Comprehension 13).
  - The `RecoveryPlan` record.
  - The top-level Recovery screen. A Pause banner on Home is enough.
- Keep the safety wording at L132-134.

### 6. Major: YAGNI. Cut jobs, attributes and art scope rather than specifying them
**Affected scope:**
- spec: §2 L37-57; §6 L137-160; XP table L76-82
- earlier findings: Comprehension 6, 8, 9, 11, 15; Design 6, 7, 8; Inventive F8

**Simplicity rationale:** the earlier fixes ask for an attribute formula, a job derivation algorithm, the curve to L30 with time-to-tier per P, an asset inventory, and a paper-doll compositor with per-frame anchors plus snapshot tests. Most of that can be cut or reused:
- **Attributes:** cut them. They gate nothing.
- **Tiers:** set them by level only. Design 6 already showed the qualifying-week gates never apply.
  - This removes the "qualifying week" definition (Comprehension 6; Structural M7; Design 6's rounding question) and `JobProgress`.
  - Starter can come at the first gym session.
- **Job family:** use the brief's classifier, whose rules are already written (L116-138), or defer to R2. A manual choice is a brief non-goal; the owner must decide.
- **Curve:** keep `XPPreview.levelCost`, which already defines every level (`XPPreview.swift:35`). That resolves Comprehension 15 and Design 6 "publish to L30" by reference. Keeping it also avoids changing levels users already see on Home (Stage 5 ZO-8).
- **Art:** v1 is the base sprite plus appearances for reachable jobs, with "???" silhouettes for the rest (brief L136). Defer the L20 and L30 evolutions.
- **F8's compositor:** premature until there is more than one equipment layer.

### 7. Major: Root Problem. Inherit the success test and stage death; don't write a new success framework
**Affected scope:** L7-11, L273-286; Stage 5 ZO-2; Design 1, 12; Structural B4.

**Simplicity rationale:**
- Design 12 asks for new success and kill criteria. The brief's strict test (L300) and habit-only fallback (L262) already are those.
- **Smallest fix:**
  - Add one hypothesis line: decline and death raise adherence more than the habit layer alone.
  - Ship vitality bands in R1. Decline under Finding 2 is reversible.
  - Turn on permanent death only after the success test passes, like the brief's R3. This stages the owner's decision; it does not reverse it.
- **Alternatives section:** one sentence for each of Design 1's four options. Options (c) regenerating vitality and (d) an inactivity threshold are what Finding 2 adopts, so they merge.
- **Risks section:** the brief's list plus three death-specific risks: motivational harm, the blast radius of a bug, and honour-based permanence.

### 8. Major: Leverage Existing. Death warnings: reuse the gap-alert ladder, not new projected notifications
**Affected scope:** L108 ("Urgent warning"); Inventive F4; the notification part of Design 4.

**Simplicity rationale:**
- F4 pre-schedules separate Wounded, Critical and Dying notifications. Under Finding 2, the dates of those bands are week-aligned and close to the brief's gap alerts at 7, 14 and 21 days (L77).
- Reword the gap alerts when the game is on, and keep the brief's rule of one notification per date and the limit of about 10 pending.
- Show the comeback offer before the vitality state on return. That is one UI rule.

### 9. Nit: Altitude. Don't re-specify the engine
**Affected scope:** §8 L205-207; Design 10; Structural M2.

**Simplicity rationale:**
- Cite brief L159-167: Rust `core`, `score_diary`, 300 ms per year, cache never the source of truth.
- Add vitality and journey state to the scorer's output.
- A component diagram adds nothing for one pure function.

### 10. Nit: Acceptance criteria
**Affected scope:** L287-295; Structural M8.

**Simplicity rationale:**
- Several criteria hold by construction under Findings 2 and 3: "penalized at most once" and "deterministic undo". Replace them with golden-diary tests (brief G8).
- Don't add criteria for features Finding 6 cuts.

### 11. Nit: Level 0 vs level 1
**Affected scope:** L34, L241, L256.

**Simplicity rationale:**
- Keep level 1 (`XPPreview.swift:38`; OQ-START-LEVEL). "Jobless" is a label, not a level.
- This avoids a visible level change on Home.

---

**Earlier fixes to keep as-is:**
- the Supersedes table
- deleting L220
- moving every number to R0b, which leaves one canonical source (Structural M6, Style 5)
- the safety wording
- naming the decision-maker

**Net effect of Findings 1-7:**
- Six records are deleted.
- Four of the six open decisions close: OD2, OD4, OD5 and OD6.
- Most of Stage 6's definition gaps disappear rather than needing definitions.

**Owner decisions left:**
1. Weekly settlement in place of per-workout misses with a 24-hour grace period.
2. XP cost as XP not earned vs visible subtraction.
3. A chosen job vs a derived class.
4. Permanent death staged behind the success test.
5. Pause, with its 3-week cap, replaces recovery mode.
6. What happens to vitality while the game is switched off. The simplest answer treats game-off weeks as paused. That needs off and on timestamps, which A15 alone does not give.
