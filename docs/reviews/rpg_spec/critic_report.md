# Stage 7: Critic Review report

Target: `docs/PixelLift_RPG_Design_Specification.pdf`, FeatureRange lines 1-302 of `spec_text.txt`. Reviewers: `egm-design` and `egm-structural` (both against `feature-spec-standard.md`) and `egm-style` (no standard), run in parallel. Goldfish context as in Stage 5.

## Reviewer 1: Design Critic

Design Critic review (Stage 7, design lens). Mode: REVIEW.
Target: /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf (12 pages). Line numbers below refer to /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt.
Standard: feature-spec-standard.md. Baseline: pixellift_rpg_concepts.md (called "brief" below), epic1b_aws_backup.md, and the blueprint extraction.
I read every required file, plus page image 8. The review is complete.

Verdict: FAIL. 4 Blockers, 9 Majors, 3 Nits.

---

1. Severity: Blocker
Affected scope: whole document (L1-302). Standard: Alternatives Rule; Problem Statement; Goals and Non-Goals; Risks and Mitigations.
Finding: The spec has no Alternatives section. It proposes one path only, so it fails the Alternatives Rule as written. It also has:
- no problem statement (L8-9 is a vision, not a problem);
- no explicit goals or non-goals (the "Design principles" at L17-23 are not scope);
- no Risks and Mitigations section (L273-282 lists open decisions, not risks).
Worse, it silently overturns decided baseline items. Each of these was already decided and rejected for a written reason:
- No XP penalties, and XP "never subtracted for time". Brief L99, L229, L302 vs spec L27, L91-95.
- No daily streaks and decay, because "they punish". Brief L244 vs spec vitality decay at L88-113.
- Progress calculated from the diary, never stored. Brief L19, L42, L243 vs spec L223-236.
- No choosing a class by hand. Brief L230 vs spec L56-57.
- Start at level 1. Brief L274, L305 vs spec Level 0 at L34, L241.
- Pause is capped at 3 weeks. Brief L303 vs spec L125, which allows unlimited extension.
The blueprint (rpg_blueprint_extracted.md L31, L71-79) warns that punishing rest weeks or injuries makes users leave for good. The spec does not answer that.
Recommendation:
- Add Problem Statement, Goals and Non-Goals, Alternatives, and Risks sections.
- Add a "Supersedes" table that lists each baseline decision being reversed, the new decision, and the reason.
- Evaluate at least these alternatives, each with a concrete trade-off:
  - (a) the brief's no-penalty habit layer with comeback bonus;
  - (b) reversible "fainted" or downed state instead of permanent death;
  - (c) vitality that decays but regenerates;
  - (d) death only after a long inactivity threshold (spec open decision 2, L276).
- Remove "confirmed by the user" provenance (L10-11, L117) unless it links to the decision record.

2. Severity: Blocker
Affected scope: L74, L83-85, L110, L213-222, L291, L293. Subsystem: progression engine and persistence.
Finding: The safeguards contradict each other.
- L74 says every award is "idempotent and reversible".
- L217-218 say undo and historical corrections cause "deterministic recalculation".
- L219 says "Death is irreversible."
- L222 says ruleset versioning must not "silently rewrite history".
These cannot all hold. Example: a backdated workout, or an undone void, would have kept vitality above 0. A recalculation then says the character never died, but domain rules forbid resurrection. A system with permanent stored state plus re-derivation from corrections has no defined result. Also:
- Restore and export path. Epic 1b restores the diary into an empty app (epic1b L263-274). "Log out" erases the diary. Restore from file exists. If character state lives outside the diary, a restore brings the character back to life. If it is re-derived, a restore may kill or revive it under a different ruleset. Either way, erasing and restoring an older export becomes a resurrection exploit. The spec does not say whether CharacterEvent is a DiaryEvent, an Epic 1 data-contract amendment, or a SwiftData model. Epic 1b G8 forbids a schema migration.
- Bug blast radius. A bad import, phantom scheduled sessions, a timezone bug or a rules bug can kill a character permanently. The spec has no support or debug escape hatch.
Recommendation:
- Pick one model and state it. Either (a) a derived model: `state = score(diary, rules_version)`, where death is a pure function of the diary and so is recomputable; or (b) a stored ledger, where death is a sealed snapshot that corrections cannot reach.
- Then define what corrections, rules changes, restore and export do in that model.
- Add a death-reversal path limited to bugs and data errors, separate from user "revival".

3. Severity: Blocker
Affected scope: L88-113, L53, L285. Subsystem: vitality model.
Finding: Vitality only goes down. No rule restores it. "Stabilization path" (L108) is undefined. L285 wants "a single disruption [to be] recoverable", but no mechanism allows it. So death is the guaranteed end state for most users who are not perfect.
- Normal adherence: a 3-day user who completes 75% of sessions qualifies every week under L53. That user still misses about 0.75 sessions a week at -5 vitality each. They reach 0 in about 20 misses, roughly 27 weeks. A user on track for Master (L52) dies on the way there.
- Full abandonment: misses cost 5+5+7, then 7 each, so death comes at 15 misses. That is about 5 weeks at P=3 but about 2.5 weeks at P=6. The coach program's user dies twice as fast for the same absence. Flat 50 XP per workout (L66) also makes them level twice as fast. The brief rejected that exact unfairness (brief L103, L248).
- "Consecutive" reset rules are undefined (L91-95). Is the next miss after one completion "first" again?
Recommendation:
- Define vitality gain, for example per completed workout or per qualifying week, with a cap.
- Make penalties relative to P, or to the week rather than the session.
- Define when the consecutive streak resets.
- Add a simulation table, at minimum P = 3 and 6 at 100%, 75% and 50% adherence, showing time-to-death. It must show that a user who qualifies every week never dies.

4. Severity: Blocker
Affected scope: L90, L96-102, L208-211, L227, L281. Subsystem: schedule model and the WorkoutMissed source.
Finding: Every penalty depends on a calendar schedule ("scheduled day", "due time", "grace deadline", rescheduling, TrainingPlanOccurrence). That schedule does not exist.
- The Epic 1 rotation is deliberately calendar-free (brief L190). Only `PlannedWeekdaysSet` exists. Rotation programs advance on completion. If Day B is done on Day A's weekday, nothing defines what was "missed".
- Rescheduling (L99) needs a new event type and UI. The spec specifies neither.
- Program change or deletion is left open (L281). So is the end of a fixed-length program (the author's runs 12 weeks, brief L50).
- iOS gives a closed app no signal (brief L45). WorkoutMissed must therefore be computed from the clock at the next launch. A user away 3 weeks opens the app and gets the whole batch of penalties at once, possibly death. That punishes the comeback, the moment the brief's comeback bonus (L71) exists to reward. The "Dying: urgent warning" (L108) needs notifications, and the spec does not integrate the brief's notification design.
- The spec does not specify timezone and travel, DST, or a manually rolled-back device clock against a 24-hour grace period (L98). Permanent death makes these edge cases catastrophic.
Recommendation:
- Specify the schedule source: planned weekdays vs rotation, and the date math against local date and timezone.
- Specify the reschedule event, and program switch, delete and end behavior.
- Specify whether WorkoutMissed is persisted, and when it is evaluated.
- Specify how a batch of penalties lands on return. Consider capping penalties per absence, or a "welcome back" freeze.
- Make this a prerequisite before any death rule ships.

5. Severity: Major
Affected scope: L120-134, L125, L282. Subsystem: recovery mode and abuse.
Finding: Injury is self-declared and can be extended without limit (L125, L134). The expired-plan case is unresolved (L282). So recovery mode is unlimited immunity to death, and death becomes either meaningless or a burden. The recovery check-in (10 XP, L70, L129) has no frequency cap. "Additional qualifying workout… avoid unlimited farming" (L67) and "meaningful training milestone" (L72) give no numbers. The blueprint names self-report cheating as the top risk (blueprint L28).
Recommendation:
- Set caps: check-ins per day and per week, and additional workouts per week.
- Set a maximum recovery duration with an explicit re-confirm. The brief uses 3 weeks.
- Define milestone eligibility, or cut milestones from v1.

6. Severity: Major
Affected scope: L76-85, L29, L44-52, L141-149, L280. Subsystem: progression math.
Finding: The level curve is undefined above L10 ("increasing requirements", L82). Master (L15) and the evolutions at L20 and L30 depend on it. Extending the visible +50 step gives L15 = 6,750 XP. At P=3 (150 + 30 XP a week) that takes about 37 weeks. At P=5 it takes about 24 weeks. So the "12 qualifying weeks" gate (L52) never binds. The L5 gate also beats "4 weeks" (about 6 weeks at P=3). The week gates are decorative. Also:
- "Qualifying week = 75% of planned training objectives" (L53) leaves "objectives", rounding (75% of 3 sessions is 2.25), and the week boundary (ISO week or rotation week) undefined.
- Deductions do not de-level (L84), so level is no longer a function of XP. That needs a stored high-water level, which breaks the derived model again (see finding 2).
- The XP floor (L280) is unresolved, so the progress bar's behavior below the level threshold is undefined.
Recommendation: Publish the full curve to L30. Define "qualifying week" exactly. Show time-to-tier per P. Decide floor and de-level rules before the data model.

7. Severity: Major
Affected scope: L55-57, L275. Subsystem: job assignment.
Finding: "Job availability should be derived from the user's program and history" gives no algorithm. The brief already has a deterministic classifier with priority, thresholds and hysteresis (brief L116-138). The spec drops it for three illustrative families. It also allows a manual choice, which the brief lists as a non-goal (brief L230).
Recommendation: Specify the derivation rule, or adopt the brief's classifier. State how jobs map to tiers, and whether a job can change after Starter.

8. Severity: Major
Affected scope: L136-160, L295, L300. Subsystem: art pipeline.
Finding: There is one supplied 48x48, 8-frame base sprite. The spec requires:
- job appearances for at least 3 families x 3 tiers;
- equipment evolutions at L5, L10, L20 and L30;
- "sprite variants for each direction" (L160).
Acceptance criterion L295 requires all of it to be "consistent with supplied sprite art". The asset count grows multiplicatively, and the spec gives no production plan, owner or fallback. The brief handles this by showing "???" silhouettes until sprites exist (brief L136).
Recommendation: Add an asset inventory and count, the minimum for v1, and a placeholder strategy. Remove "each direction" if the sprite only faces one way.

9. Severity: Major
Affected scope: L220. Subsystem: sync.
Finding: "Offline events synchronize without duplicate rewards or penalties" assumes sync exists. It does not. The app is offline-first, Epic 1b is one-way backup, restore works only into an empty app, and two devices after a restore are a known gap (epic1b L536-541). Penalties computed per device from local clocks would differ between devices.
Recommendation: State that RPG state is single-device. Define what happens on restore onto a new phone, including whether missed-day penalties are recomputed.

10. Severity: Major
Affected scope: L205-207. Subsystem: engine placement and performance.
Finding: "Domain-level engine" gives no language, no location, no FFI surface and no performance budget. The baseline puts a pure Rust `score_diary` in `core` with a 300 ms per year budget (brief L161-165). Deterministic full-history recalculation under versioned rules (L218, L222) needs a budget and a cache policy.
Recommendation: Name the location (Rust `core` or Swift), the API and a latency target. State the cache vs source-of-truth rule.

11. Severity: Major
Affected scope: whole document. Subsystem: opt-in and decoupling.
Finding: The brief makes the game skin opt-in and keeps the habit layer working with the game off (brief L17, L253). The spec never says whether the RPG can be switched off. It does not say whether vitality decays while the game is disabled, or whether re-enabling resumes or resets. Home shows vitality by default (L190).
Recommendation: Define opt-in, disable and re-enable semantics, and the start-date anchor (the brief's `GameEnabled` event, A15).

12. Severity: Major
Affected scope: L273-295. Subsystem: success measurement.
Finding: There is no success metric, and no way to tell whether permanent death helps retention or hurts it. The brief's strict success test (brief L300) is not referenced. The playtesting list (L284) is scenarios, not pass/fail thresholds.
Recommendation: Add measurable success and kill criteria for the death mechanic, computed outside the RPG rules, with a fallback such as the brief's habit-only version.

13. Severity: Nit
Affected scope: L6, L299 (pages 1 and 12).
Finding: "Concept board from the conversation" refers to a conversation the reader does not have. The images are marked non-final but are used as UX spec (page 8).
Recommendation: Drop the conversation reference. Label the screens as wireframes.

14. Severity: Nit
Affected scope: L68-69, L127-128.
Finding: "Appropriate" and "user-approved" are not testable conditions for awarding 30 or 50 XP. It is unclear who approves what.
Recommendation: Define approval as a concrete user action, for example linking an alternative session to an affected planned session.

15. Severity: Nit
Affected scope: L46-47, L103-109.
Finding: Vitality states are given as percentages, but vitality is an absolute 100-point value. It is unclear whether a maximum above 100 is ever possible.
Recommendation: State that maximum vitality is fixed at 100, or define growth.


## Reviewer 2: Structural

Structural Goldfish: Stage 7 review (REVIEW mode). Target is `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf`, lines 1-302 of `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt`.

Review is complete. I read the persona, the standard (`/Users/mrbubbles/.claude/plugins/cache/egm/egm/0.1.1/resources/document_standards/feature-spec-standard.md`), the full text extraction, all 12 page images, the RPG concepts brief, and the relevant parts of `epic1b_aws_backup.md`. I did not need the blueprint extraction for structural findings.

**Verdict: FAIL against the Feature Specification Standard.** Three of the five required areas are missing outright: Alternatives Considered, Risks & Mitigations and Problem Statement. Goals/Non-Goals and Architecture are only partial. The document also never links to or reconciles with the existing RPG brief it contradicts. On top of that, there are 7 rendering defects where callout boxes cover document content.

**Structure as rendered**
- Title block (p1): "PIXELLIFT / Living RPG Progression System", subtitle, cover image. Then an unnumbered "Core vision" callout plus a "Confirmed by the user" paragraph (l.3-11).
- Numbered sections, each with subheadings:
  - 1 Vision and design principles (Design principles; Decision status)
  - 2 Character creation and jobs (Job tier progression)
  - 3 XP and leveling (Illustrative cumulative XP thresholds)
  - 4 Vitality, missed workouts and death (Scheduling rules; Vitality states)
  - 5 Injury and alternative training (Recovery mode rules; Safety and fairness)
  - 6 Automatic evolution and attributes (Training attributes; Sprite implementation)
  - 7 UX integration (Interaction rules)
  - 8 Progression engine (Required safeguards; Suggested records)
  - 9 Example journey
  - 10 Initial balancing configuration
  - 11 Open decisions and playtesting (Playtesting scenarios; Acceptance criteria)
- "Appendix · Visual references", unnumbered.

---

### Blockers

**B1. Severity:** Blocker
**Affected scope:** Whole document (l.1-302). No section exists.
**Discrepancy:** There is no Alternatives Considered section. The standard's Alternatives Rule says a spec that "proposes a single path without proving that other viable designs were considered and rejected" fails.
- Only fragments exist:
  - l.117: "selected alternative training rather than simply freezing the RPG"
  - l.112: "Do not add a daily vitality penalty … in v1"
  - l.278: an evolution-cadence recommendation
- None of these gives a documented technical or scope trade-off.
- The gap is worse given the baseline. The existing brief (`/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/pixellift_rpg_concepts.md` l.239-262, l.228-229) explicitly rejected several options this spec now proposes, with stated reasons:
  - "Storing XP as diary events" (brief l.243). The spec proposes a CharacterEvent append-only ledger (spec l.226).
  - "XP penalties, daily streaks" (brief l.229, l.244). The spec proposes XP and vitality penalties (spec l.91-95).
  - "A class or stance that changes with attendance … training less must never look like a demotion" (brief l.247). The spec proposes vitality decline and death.
- The spec re-adopts each of these without engaging the recorded rejection rationale.

**B2. Severity:** Blocker
**Affected scope:** Whole document. No section exists.
**Discrepancy:** There is no Risks & Mitigations section. The standard requires the spec to "explicitly call out its own constraints … failure modes, security implications, scalability limits, and how they will be mitigated."
- Risk-adjacent material is scattered and never framed as risk plus mitigation:
  - Safety callout (l.131-134)
  - Safeguards list (l.215-222)
  - Playtesting note (l.284-286)
- Unaddressed risks include:
  - Motivational harm from permanent death
  - Clock and timezone manipulation of grace periods
  - Offline sync conflicts (l.220)
  - Interaction with account deletion and backup restore
  - Ledger growth and recalculation cost (l.218)
  - Ruleset versioning versus recalculation (l.218 vs l.222)
- The baseline brief has a "Risks still standing" section (brief l.48-55), so this spec is structurally below the existing document.

**B3. Severity:** Blocker
**Affected scope:** Title block and Section 1 (l.3-30). The whole document has zero references.
**Discrepancy:** The spec does not say how it relates to the existing RPG brief, which covers the same feature, the same app name and overlapping mechanics.
- Examples of direct conflict:
  - Jobs vs classes
  - Level 0 start (l.34, l.256) vs brief "always start at level 1" (brief l.305)
  - Stored ledger vs "calculated … never stored" (brief l.19)
  - "Offline events synchronize" (l.220) vs the backup design's non-goal "multi-device sync … two-way sync" (`epic1b_aws_backup.md` l.85)
- There is no "Supersedes / Amends / Relationship to existing designs" section and no link anywhere.
- A fresh reader cannot tell which document is authoritative. This blocks the Core Principle test: confirming that "all major risks and alternatives have been addressed."

**B4. Severity:** Blocker
**Affected scope:** l.3-16 (title, Core vision, Section 1 intro).
**Discrepancy:** There is no Problem Statement. "Core vision" (l.7-9) and the Section 1 intro (l.15-16) describe the solution, not the business or user problem.
- Nothing states:
  - What user problem permanent death, vitality and penalties solve
  - What evidence motivates them
  - What success looks like
- The baseline brief states the problem (brief l.14) and a success test (brief l.300). This spec has neither, so the design trade-offs cannot be judged against a goal.

---

### Major

**M1. Severity:** Major
**Affected scope:** Whole document. Non-goals are scattered at l.112, l.118, l.132-133 and l.197.
**Discrepancy:** There is no Goals & Non-Goals section.
- Goals are implicit in "Design principles" (l.17-23).
- Non-goals appear as inline prohibitions inside other sections ("must not diagnose", "Do not add a daily vitality penalty … in v1").
- There is no out-of-scope list: multiplayer, social, monetization, notifications, backend, platform. The baseline brief has explicit G1-G11 and non-goal lists (brief l.211-237).

**M2. Severity:** Major
**Affected scope:** Section 8 (l.205-236).
**Discrepancy:** The Proposed Architecture section is incomplete against the standard's "Component layout, data flows, and ecosystem integration."
- There is no component diagram and no layer placement (Rust core vs Swift vs SwiftData).
- Event names (WorkoutCompleted, WorkoutMissed, InjuryReported, VitalityReachesZero, l.208-214) are not mapped to the app's existing diary event vocabulary.
- "Suggested records" (l.223-236) does not say where the records persist.
- There is no integration with:
  - Backup/restore
  - Account deletion: Legacy and "never deletes workout records" (l.23, l.293) vs `DELETE /v1/account` in `epic1b_aws_backup.md` l.228-235
  - Import ("PixelLift can inspect the imported program", l.35)
- The event-flow callout (l.208-214) has no subheading, unlike every other block in the section.

**M3. Severity:** Major
**Affected scope:** Lines and pages listed below. Rendering defects visible in the page images.
**Discrepancy:** Callout boxes are drawn over adjacent content, so information is hidden in the delivered PDF. The text extraction still contains the hidden text, but readers of the PDF do not see it intact.
- p1, l.6: the cover image caption is overprinted by the "Core vision" box and is illegible.
- p3, l.52: the Master row of the tier table is clipped by the qualifying-week callout.
- p4, l.72: the "Meaningful training milestone" row is clipped by the "All rewards are provisional" callout.
- p5, l.109: the "0% Dead" row is clipped by the "Permanent death" callout.
- p6, l.131: the "Safety and fairness" heading is cut through. It renders as "Safetv".
- p9, l.206-207: the second line of the Section 8 intro ("should not directly mutate XP, vitality or character state") is cut through by the event-flow callout.
- p11, l.287: the "Acceptance criteria" heading is cut through. It renders as "Acceptance criteria" with its descenders clipped.

This is a systematic template fault: the callout's top margin is negative or missing. It needs a layout fix before the PDF is used as a reference.

**M4. Severity:** Major
**Affected scope:** p8, l.166-188 (screen concept mockup).
**Discrepancy:** The four mockup panels overlap. Each panel's right edge is hidden under the next one. Content is clipped:
- The attribute bars on CHARACTER
- The list items on RECOVERY
- The "Today's workout" label (l.181), which does not render; only "Full Body A" shows

Naming also does not match: the first panel is titled "TODAY" (l.166), but the destination table calls it "Home" (l.190). The table lists Character, Recovery and Legacy as destinations but never says where they sit in navigation. The concept board (p1/p12) shows a Home/History/Programs/More tab bar.

**M5. Severity:** Major
**Affected scope:** l.6, l.10, l.89-90, l.117, l.268-270, l.299.
**Discrepancy:** Decision provenance cites an unlinked conversation and an ambiguous "user":
- "concept board from the conversation" (l.6, l.299)
- "Confirmed by the user" (l.10)
- "as selected by the user" (l.89-90)
- "The user selected alternative training" (l.117)
- "User confirmed" (l.268-270)

The standard forbids attributing a rejection or decision to a person without linking the issue, discussion or PR. Separately, "user" means the decision-maker in these lines but the app end-user everywhere else (l.120-125, l.132), which is a term collision. A decision log reference is needed, plus a distinct term such as "product owner".

**M6. Severity:** Major
**Affected scope:** Section 1 "Decision status" (l.24-30), Section 10 (l.254-270), Section 11 (l.273-282).
**Discrepancy:** There are three separate decision registers with different granularity and no cross-references. Parameter tables are duplicated across sections, and the duplicates already disagree.
- Section 10 "Repeated misses: -15 XP, -7 vitality" (l.263) collapses the Section 4 table, where the second consecutive miss is -10/-5 (l.93). This makes the configuration table wrong for miss #2.
- The Section 5 recovery table (l.126-130) restates rows from the Section 3 XP table (l.68-70).
- The Section 10 job rows (l.265-267) restate the Section 2 table (l.49-52).

Each parameter needs one canonical location, with the other sections referencing it.

**M7. Severity:** Major
**Affected scope:** No section exists. Terms are used at l.53, l.68-72, l.121, l.155, l.208.
**Discrepancy:** There is no glossary or definitions section. Load-bearing terms are undefined or defined only in passing:
- "qualifying week" / "planned training objectives" (l.53, inside a callout)
- "approved" alternative: approved by whom? (l.68, l.121)
- "reduced training session" (l.69)
- "meaningful training milestone" (l.72, "define … carefully")
- "qualifying training volume" (l.155)
- "valid training events" (l.61)

The baseline brief has a glossary table (brief l.27-38).

**M8. Severity:** Major
**Affected scope:** Section 11 "Acceptance criteria" (l.287-295).
**Discrepancy:** The acceptance criteria have three structural problems.
- They are filed under "Open decisions and playtesting", which mixes settled requirements into an unresolved-items section.
- They have no IDs, so they cannot be traced to sections.
- They cover only Sections 4, 5 and 8 plus evolution. There are no criteria for:
  - Job eligibility (Section 2)
  - XP award rules and anti-stacking (Section 3, l.73)
  - Attributes (Section 6)
  - UX interaction rules (Section 7)

Acceptance criteria should be their own top-level section, with IDs mapped to the requirement sections.

**M9. Severity:** Major
**Affected scope:** The document as an artifact, plus l.301.
**Discrepancy:** The document format and metadata depart from the repo convention.
- Every other design under `docs/designs/` is Markdown with an Author/Date/Status/History header (for example brief l.3-6).
- This is an untracked PDF. Its only version or status marker is a footer line on the last page: "Version 1.0 proposal" (l.301).
- There is no author, date, status, revision history or table of contents for 12 pages.
- Line-cited review requires an ad hoc extraction, which already injected tool noise (l.229-235).

A Markdown source of record is needed, or the PDF needs a front-matter block.

---

### Nits

**N1. Severity:** Nit
**Affected scope:** Sections 3, 4, 5, 6, 7 (l.63-72, l.91-95, l.126-130, l.141-149, l.189-195).
**Discrepancy:** Heading use is inconsistent.
- Several sections open with an untitled table directly after the section heading, while sibling tables carry subheadings.
- The Section 5 recovery-reward table sits under the "Recovery mode rules" subheading, although it is a reward table, not a rules list.

**N2. Severity:** Nit
**Affected scope:** Section 3 XP threshold table (l.76-82).
**Discrepancy:** The two-column-pair layout breaks reading order. Rows read 0-4 on the left and 5-9 on the right, then "10" returns to the left column, with "Beyond 10 / Increasing requirements" as a non-data row.
- The table also stops at Level 10, yet the spec depends on Levels 15, 20 and 30 (l.52, l.148-149, l.267).
- The "Proposed XP" header wraps onto two lines (l.63-64; p4).

**N3. Severity:** Nit
**Affected scope:** p10, l.239-270.
**Discrepancy:** Sections 9 and 10 have no intro paragraphs. The Section 10 heading sits directly against the bottom edge of the Section 9 callout with no spacing.

**N4. Severity:** Nit
**Affected scope:** Appendix (l.296-300; p11-12).
**Discrepancy:** The appendix has several layout problems.
- The heading is orphaned at the bottom of p11, with all its content on p12.
- It is unnumbered while every other top-level section is numbered.
- It duplicates the p1 cover image and the p3 sprite sheet without adding anything.
- No figure is numbered, and no section cross-references a figure.

**N5. Severity:** Nit
**Affected scope:** l.131-134, l.53-54, l.73-74, l.110-111.
**Discrepancy:** Normative rules sit inside decorative callouts: safety, permanent death, the qualifying-week definition, reward idempotency. Elsewhere, rules are bullet lists under subheadings.
- Normative keywords are mixed. "should" is used for apparent requirements (l.206, l.56, l.155), next to "must" and "never".
- A single convention is needed, for example RFC 2119 keywords.

**N6. Severity:** Nit
**Affected scope:** p1 cover image (l.6), repeated on p12 (l.299).
**Discrepancy:** The cover concept board shows standard workout screens: Today, Progress, Programs, History, RPE, Import, Settings. It contains no RPG elements, so the lead visual does not illustrate the feature being specified.

---

**Summary for the Elephant:** 4 Blockers (missing Alternatives, Risks, Problem Statement, and reconciliation with the existing brief), 9 Major and 6 Nit. The blockers are structural omissions against the standard. The most important is B1 combined with B3: the spec re-proposes mechanics the existing brief explicitly rejected, without addressing why they were rejected. M3/M4 are layout defects in the PDF template that hide content.


## Reviewer 3: Style

Style Goldfish: Stage 7 critic review of the PixelLift RPG Design Specification (style lens)

Target: /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf
Scope: lines 1-302 of /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt. Lines 229-235 are extraction noise and were not reviewed.
No style standard was assigned, so this audit uses the persona's audit vectors only.
Files read: the persona, the full text extraction, page images 1, 3, 8, 9 and 10, and the baseline brief /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/pixellift_rpg_concepts.md.
I did not read the blueprint or epic1b_aws_backup.md. Nothing in this style pass depended on them.

Verdict: needs revision. 1 Blocker, 7 Major, 5 Nit.

---

1. Severity: Blocker
Affected scope: p1 L10; p2 L25-30 ("User-confirmed decision" column); p5 L89-90; p6 L117; p10 L268-270; captions L6 and L299.
Style rationale: The document says "Confirmed by the user", "as selected by the user" and "The user selected..." but gives no date, decision record or document reference. It also cites "the conversation" as a source (L6, L299). A new reader cannot check any of these. They are the document's highest-weight claims, and they also contradict items marked [Decided] in the existing brief (pixellift_rpg_concepts.md):
- The brief lists "XP penalties, daily streaks and shield items" as non-goals (L229) and says "XP never drops for missed days" (L302). The spec says missed workouts cut XP.
- The brief says "Start at level 1" (L274, L305). The spec starts at Level 0.
- The brief uses a calculated "class". The spec uses an earned "job".
- The brief handles injury with Pause mode (OQ-PAUSE). The spec uses recovery mode.
The spec never says that it replaces or overrides the brief. A reader holding both documents cannot tell which one governs.
Action: CALIBRATE. Give each "confirmed" item a dated source. Add a short "Supersedes" section that lists each [Decided] item from the brief this spec reverses. Replace "from the conversation" with a named artifact or remove it. Whether the reversals themselves are right is for other lenses. The style defect is that unverified authority claims sit beside a contradicting baseline.

2. Severity: Major
Affected scope: whole document. Examples: L10, L18, L56, L89, L117, L121, L125, L132.
Style rationale: "The user" means two different people.
- At L10, L89 and L117 it means the product owner who made design decisions.
- At L18, L56, L121 and L125 it means the person using the app.
L89-90 ("Missed planned workouts reduce both XP and vitality, as selected by the user") can be read as an end-user setting. Use two terms, for example "product owner" for decisions and "user" for the app user. This also removes the chat-transcript tone of L117 ("rather than simply freezing the RPG").

3. Severity: Major
Affected scope: L68, L69, L72, L102, L121-123, L127-130, L132, L247, L285, L15.
Style rationale: Vague qualifiers carry rule weight but are never defined.
- "approved", "user-approved", "appropriate", "qualifying", "suitable" and "validly" each decide whether XP is awarded or a penalty applies. Nothing says who approves, or by what test something is appropriate.
- The same idea has five names: "approved alternative workout" (L68), "qualifying alternative" (L102), "user-approved alternatives" (L121), "appropriate alternative workout" (L127) and "suitable alternative" (L247). A reader will assume these are different rules.
- "Necessary rest" (L123, L130) implies the app judges medical necessity, which conflicts with L118.
- "Meaningful training milestone ... Define eligible milestones carefully" (L72) is an instruction to a future writer, not a rule.
- "Meaningful consequences" (L285) is not measurable.
Fix: pick one term per concept, define it once (for example in a glossary), and remove "appropriate", "suitable" and "carefully".

4. Severity: Major
Affected scope: L47, L53, L84, L166 vs L190, L177 vs L195, L176, L188, L195, L292.
Style rationale: Terms drift for the same thing, and some key terms are never defined.
- The home screen is "TODAY" in the screen concept (L166) and "Home" in the destination table (L190).
- The end state is "Dead" (L109), "CHARACTER LOST" (L177) and "Deceased" (L195).
- Injury handling is "recovery mode" (L119), "recovery plan" (L124) and "Injury mode" (L292).
- Vitality bands are "character condition" (L47) and "Vitality states" (L103).
- "Journey" means at least three things: the user's training history (L16), one character's lifetime (L9, L117), and a new character (L188 "NEW JOURNEY").
Undefined terms that rules depend on:
- "Planned training objectives" (L53) carries the 75% qualifying-week threshold, but its unit is not stated (sessions, sets or minutes?).
- "Current progression" (L84) is not defined against XP or "lifetime earned XP".

5. Severity: Major
Affected scope: L91-95 vs L262-263; L66-70 vs L126-129 vs L256-269; L89 vs L104-109.
Style rationale: The same numbers appear in three places, and the copies already disagree.
- In Section 4, the second consecutive miss costs -10 XP / -5 vitality (L93).
- In Section 10 there is only "First missed workout -10/-5" and "Repeated misses -15/-7" (L262-263). That implies the second miss costs -15/-7.
- Vitality "starts at 100" and penalties are absolute points (-5, -7), but the state bands are percentages (L105-109). That works only if the maximum vitality is fixed at 100, and the document never says so.
Fix: keep one canonical balancing table and have other sections refer to it. Use one unit for vitality.

6. Severity: Major
Affected scope: L18-23, L56, L73-74, L138-139, L155, L164, L206-207, L215-223.
Style rationale: Requirement strength is mixed and unmarked. Within a few lines the document uses "must", "should", "can", "never", plain statements ("happen automatically") and imperatives ("Avoid", "Do not"). Some examples:
- "An event ledger should make every award idempotent" (L73-74) sits under a later heading "Required safeguards" (L215).
- The records list is headed "Suggested records" (L223).
- Job availability "should be derived" (L56).
A reader cannot tell a binding rule from guidance. Fix: adopt RFC 2119 keywords (MUST / SHOULD / MAY) or one consistent convention, and state it once near the top.

7. Severity: Major
Affected scope: L18, L197, L202, L285, L295.
Style rationale: Several quality claims cannot be tested.
- "RPG feedback must not slow set entry" (L18) and "Set logging stays fast" (L197) give no metric, such as the number of added taps or a latency budget.
- "Tune penalties so a single disruption is recoverable" (L285) does not define "recoverable" (for example, vitality returns to Healthy within N weeks).
- The acceptance criterion "consistent with supplied sprite art" (L295) has no pass/fail test.
Fix: CALIBRATE each one into a measurable criterion or move it out of the acceptance criteria.

8. Severity: Major
Affected scope: page images p1, p3, p9 and p10.
Style rationale: Callout boxes overlap body content in the rendered PDF.
- p1: the figure caption "Reimagined PixelLift UI concept board..." (L6) is clipped under the "Core vision" box.
- p3: the qualifying-week box covers the bottom of the "Master" table row (L52).
- p9: the second line of the intro ("should not directly mutate XP, vitality or character state", L206-207) is cut off by the event-flow box.
- p10: the "This example is illustrative" box overlaps the last row of the journey table (L250-251).
The p9 sentence is a rule, so partly hiding it costs meaning, not just looks.

9. Severity: Nit (DROP / RELOCATE)
Affected scope: L11, L54, L73, L75, L84, L91, L96, L103, L55, L252, L6, L299, Status column L256-269.
Style rationale: The "proposal / provisional / illustrative / requires playtesting" caveat appears at least 12 times, plus two nearly identical figure disclaimers (L6, L299). None of them points the reader to a decision.
Action: RELOCATE the status to one statement near the top plus the Section 10 Status column. DROP the inline copies at L54, L73 ("All rewards are provisional"), L84 ("in this proposal"), and the "(proposal)" header suffixes at L91, L96 and L103.

10. Severity: Nit
Affected scope: L4, L8, L15-16, L52, L89, L117, L123, L149, L252-253.
Style rationale: Marketing and narrative fluff.
- "Living RPG", "meaningful layer", "persistent companion whose development reflects the user's real training journey", "life force" and "Long-term commitment and mastery" add mood, not information.
- "maintain connection to the journey" (L123) is vague.
- "Elite visual evolution" (L149) does not say what changes.
- L252-253 ("It shows why ... are essential") states a conclusion that the example does not prove. DROP that sentence.
- "simply" (L117) is filler.

11. Severity: Nit
Affected scope: L67, L82, L148-149, L244, L210.
Style rationale: Imprecise phrasing.
- "Avoid unlimited farming" (L67) is gaming jargon. It implies a cap that the table never gives.
- "Beyond 10: Increasing requirements" (L82) has no rule. Yet L148-149 tie evolutions to Levels 20 and 30.
- "One XP and vitality penalty" (L244) reads as either one combined penalty or one of each.
- "verify grace period" (L210) should say "verify the grace period has elapsed".

12. Severity: Nit
Affected scope: L43-45 vs L51-52; L29.
Style rationale: Mixed notation. The diagram uses "L5" and "L15", the table uses "Level 5" and "Level 15", and the screen concept uses "LV 0" (L176). Use one form.

13. Severity: Nit
Affected scope: L1-5, L301.
Style rationale: There is no author, date or status block at the front. "Version 1.0 proposal" appears only on the last line (L301), and "1.0" suggests a final release, which conflicts with "proposal". Put version, date, status and the superseded documents on page 1.
