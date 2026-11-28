# Stage 7: Critic Review report

*   **Target:** `docs/PR Progression/pr_progression_prd.md`, FeatureRange lines 1-291.
*   **Reviewers:**
    *   `egm-design` and `egm-structural`, against `feature-spec-standard.md`
    *   `egm-style`
*   **Background given:** `docs/designs/effort_aware_set_suggestions.md` and the Adaptive Training consolidated report.

**Totals:** 6 Blocker, 27 Major, 26 Nit. Design and Structural independently found the same two Blockers: no Alternatives Considered section, and no Risks & Mitigations section. Duplicates are merged in `consolidated_review_report.md`.

## Part A: Design findings (4 Blocker, 7 Major, 4 Nit)

Reviewer: `egm-design`, against `feature-spec-standard.md`.

**Verdict: not ready.**
*   It fails two required rules: there's no Alternatives section and no Risks section.
*   Its core data model contradicts itself: PR events are immutable, yet must be recalculated after a correction.
*   It brings back recommendation behavior that the approved effort-aware design deliberately cut, without saying so.

### D1. Blocker. No Alternatives Considered section

*   **Where:** the whole document; nothing between section 1 (line 20) and section 15 (line 285).
*   **Problem:** there's only one design path, and the standard's Alternatives Rule says such a spec "fails this standard". The most important choices are never argued:
    *   stored PR events vs. PRs derived from the diary when read
    *   checking per set vs. per session
    *   four categories vs. fewer
    *   a new "canonical performance history" vs. the existing diary
*   **Direction:** add entries with concrete trade-offs:
    *   **(a)** stored, append-only PR events vs. a pure projection of the diary. The projection needs no new storage and recalculates for free; its cost is compute time.
    *   **(b)** all four categories in the first release, vs. weight PRs only.
    *   **(c)** a notification on every set, vs. a summary at the end of the session.
    *   **(d)** a new history store, vs. building on the existing diary.

### D2. Blocker. No Risks & Mitigations section

*   **Where:** the whole document.
*   **Problem:** risks appear only in passing (4.3 line 78, over-celebrating; section 15 line 287, rewards encouraging unsafe attempts), with no mitigations. Unaddressed:
    *   false PRs from unit conversion, a first session, or backfill
    *   PRs retracted after a correction or an Undo
    *   notification fatigue
    *   weight PRs nudging lifters toward max attempts
    *   the cost of recalculating history when an old set is corrected
    *   PR and effort data leaving the phone in the Epic 1b backup
    *   an older build reading the new data after a rollback
*   **Direction:** add a risk table with an impact and a mitigation for each. Treat the safety and false-PR risks as first-class.

### D3. Blocker. The PR event model contradicts itself, and there's no architecture

*   **Where:** section 3 (line 51, "immutable"), section 7 (line 139), section 9 (lines 180, 193), section 10 (lines 225-228), section 11 (line 240), section 13 criteria 5 and 9, section 14 (line 283).
*   **Problem:** PR events are permanent and immutable, yet corrections, voids and deletions must "recompute affected PR categories" without leaving "a stale current PR". The PRD never says what happens to the event itself. Open cases:
    *   **The source set is voided.** Does the event stay in the timeline (a false PR) or disappear (breaking "no achievement is lost")?
    *   **Cascades.** An earlier 400 lb set is corrected to 420, so the later 410 lb "weight PR" was never a PR.
    *   **Duplicates.** The duplicate guard (line 240) is keyed to the source event, but a correction creates a new `Performed` value (effort design, line 172), so a correction might add a duplicate PR.
    *   **Formula changes.** The e1RM formula, chosen later and "applied to all historical calculations" (line 281), rewrites the "immutable" history whenever it changes.
*   **Also undecided: where PR events live.**
    *   A new diary event type brings G9 (the previous build must read the diary), the A5 unknown-event rule, and changes to the backup and restore contract.
    *   A derived projection brings none of these.
    *   There's no component layout, data flow or ownership, all of which the standard requires.
*   **Why it matters:** this decides the storage schema, the backup format, rollback safety and every history-related acceptance criterion. It can't be left to engineering, as line 219 tries to do.
*   **Direction:**
    *   Define PR history as a pure, deterministic projection of valid diary events, recomputed after any correction.
    *   "No achievement is lost" then means it's never lost to a later PR, but it doesn't survive its own source data being invalidated. Say so explicitly, and update sections 7 and 10 and criteria 5 and 9.
    *   If stored events are kept instead, define the retraction states, the cascade rule, and the effect on backup and schema.

### D4. Blocker. It brings back recommendation scope that the approved design cut, with no Supersedes section

*   **Where:** section 1 (line 22), section 2 (lines 33-34), 6.1 (lines 105-107), 6.2 (line 111), section 9 (lines 189-204), section 11 (line 242), section 12 (lines 251-252), section 13 criteria 7-8.
*   **Problem:** the approved `effort_aware_set_suggestions.md` owns suggestions in this app. Its non-goals (lines 61-66) exclude:
    *   weighting over 3-5 sessions, and comparability checks
    *   equipment increments as settings (it uses one fixed step of 5 lb or 2.5 kg)
    *   any "go lighter" rule
    *   anything beyond a single heavier weight on set 1, and its v1 is gated on 3 weeks and 50 sets with RPE

    This PRD asks for all of the following, citing neither the design nor its gate:
    *   recency-weighted recent sessions
    *   readiness
    *   missed-rep and reduced-load outcomes, which imply going lighter
    *   rep recommendations
    *   equipment increments
    *   a P0 starting-load recommendation
*   **Why it matters:** two documents would define suggestions differently, implementers would face conflicting requirements, and the data gate would be bypassed. The earlier review rated exactly this pattern as Blocker-level (Adaptive review A1, A7).
*   **Direction:**
    *   Take the adaptive engine out of this PRD, and scope it to PR detection, PR history and the dashboard.
    *   State that suggestions are owned by the effort-aware design.
    *   If PR data should feed suggestions, list it as a future input to that design's v1 gate. Otherwise, add a Supersedes table that cites each reversed non-goal with a new reason.

### D5. Major. No problem statement or evidence

*   **Where:** section 1 (lines 20-24), section 2 goals.
*   **Problem:** it asserts value ("foundational training infrastructure"), but never states the current behavior, the pain, who has it, or why now. There's no success metric.
*   **Why it matters:** four categories, a dashboard and a lifecycle model can't be scoped or cut without knowing which pain they solve. The earlier PRD failed for the same reason (A2).
*   **Direction:** add the current behavior (does the app recognize PRs at all today?), the observed need, and one measurable outcome computable from an exported diary.

### D6. Major. The starting-load path depends on data that doesn't exist

*   **Where:** 6.2 (line 111), Mockup 2 (line 135), section 10 (line 231), section 12 (line 251, P0), section 13 criterion 7, section 14 (line 279).
*   **Problem:**
    *   Its first source is "imported program prescription if it includes a load", but imported programs carry no weights, by a recorded non-goal (`epic1_import_and_offline_logging.md:951`; effort design line 77).
    *   The author's program prescribes neither weights nor RPE (effort design, line 40).
    *   The fallback, a "conservative starting-load assessment", is never defined: no protocol, inputs or output.
    *   "Baseline" (section 3 line 50; P0 line 248) is "a summary" with no fields, window or rule.
*   **Why it matters:** the P0 path can't be built as written, and criterion 7 can't be tested.
*   **Direction:** if D4 is accepted, drop it. Otherwise:
    *   Use the existing behavior (last time's weight, or an empty field).
    *   Define "baseline" concretely, or delete it.
    *   Remove the prescription branch, or mark it as future work that needs a schema change.

### D7. Major. Exercise identity needs schema changes and a migration the PRD doesn't acknowledge

*   **Where:** section 3 (line 48), 4.2 (lines 72-74), section 10 (line 229), section 11 (lines 237, 241), section 14 (line 282).
*   **Problem:** it needs a stable identity that carries variation and equipment, independent of the display name, plus warm-up flags. The app keys history by exercise name, with no variation or equipment (effort design line 62), although working sets are defined by `setKind` (line 125). The PRD doesn't say:
    *   which existing field it relies on
    *   how existing name-keyed history maps to identities, or whether a rename makes a new exercise
    *   who supplies variation and equipment for imported programs
    *   whether the diary schema changes, and how that interacts with readability by the previous build
*   **Why it matters:** it's P0 foundation work (line 248), with schema, backup and rollback effects, and it isn't costed. Without it, 4.2 and criterion 10 can't be met.
*   **Direction:**
    *   In the first release, the identity is the exercise name plus unit conversion, stated as a known limit.
    *   Use `setKind` for excluding warm-ups.
    *   Defer variation and equipment identity to its own design, with a migration plan.

### D8. Major. The detection rules are underspecified and will produce false or noisy PRs

*   **Where:** 4.1 (lines 59-68), 4.2 (line 74), 6.2 (line 113), section 11 (lines 237-239), section 14 (lines 280-281).
*   **Problem:**
    *   **Rep PR:** "or under a clearly defined same-load comparison rule" is a placeholder.
    *   **Units:** exact equality fails after converting lb/kg: 100 kg is 220.46 lb, vs. a logged 220 lb. A 102.5 kg set would give a "+0.97 lb weight PR" over 225 lb. No canonical unit, rounding or tolerance is given.
    *   **Empty history:** every first set is a PR in all four categories. Line 113 hints that the first session isn't a PR, but never says so.
    *   **Backfill:** when the feature ships, is existing history backfilled? Whether to have a flood of retroactive PRs, or a "24 TOTAL PRs" built from backfill, is undecided.
    *   **Volume:** it's per session but checked "after a set is saved" (line 59), so a running total crosses the best mid-session, and every later set qualifies again. One notification or several? One event or several? The duplicate guard "based on the source performance event" (line 240) has no single source event for a session total.
    *   **Left open:** warm-ups for absolute load (line 237; the default at line 280 isn't a decision), the e1RM formula and rep range, and bodyweight, assisted and band rules (line 239).
*   **Direction:**
    *   Define the canonical stored unit and the comparison precision.
    *   The first comparable session sets the baseline and creates no PRs.
    *   Decide whether to backfill at launch, and how backfilled PRs are labelled.
    *   Evaluate volume once, at the end of the session or exercise.
    *   Pick the e1RM formula now (for example Epley, reps 1-10).
    *   Exclude bodyweight, assisted and band exercises from the load categories in the first release.

### D9. Major. Undo, the duplicate guard and the notification lifecycle aren't addressed

*   **Where:** 4.3 (line 78), Mockup 1 (lines 84-99), section 9 steps 1-4 (lines 198-201), section 13 criteria 11-12.
*   **Problem:** in this app, Log is followed by an Undo hold that voids the set (effort design line 174), and there's a 700 ms duplicate guard and a Retry replay (line 162). The PRD doesn't say:
    *   whether a PR is checked and shown during the Undo hold, or after it closes
    *   what happens to a shown notification, and a stored event, when the set is undone
    *   how a Retry replay avoids a second check
    *   where the notification sits relative to the Undo control and the NOW card
*   **Why it matters:** a PR shown, then silently voided, is a visible false achievement, and it breaks glance-and-log.
*   **Direction:**
    *   Check and show the PR on the committed set, and retract it if Undo voids the set. Under the D3 projection, no event survives.
    *   Place the notification so it doesn't cover Undo or Log.
    *   Cite the existing write path.

### D10. Major. Priorities and acceptance criteria disagree on what ships

*   **Where:** section 12 (lines 246-254), section 13 (lines 258-271).
*   **Problem:**
    *   P0 is only weight and rep detection. The notification, dashboard and adaptive suggestions are P1.
    *   Yet "the release is acceptable when all" 12 criteria pass, including volume and e1RM (3-4), the dashboard (6), adaptive suggestions (8) and the notification (12).
    *   Under P0 alone, PRs are detected but nothing shows them, unless the P0 "history" includes a UI, which isn't stated.
*   **Why it matters:** no one can tell what ships first, or when it's done.
*   **Direction:**
    *   Split the acceptance criteria by priority or phase.
    *   Make P0 include at least one place where PRs are visible.
    *   Give requirements IDs, and map the criteria to them.

### D11. Major. No non-functional requirements

*   **Where:** the whole document.
*   **Problem:** nothing covers:
    *   offline behavior
    *   delay added to the Log path. Recalculating after correcting an old set may scan an exercise's whole history, and whether it's incremental or a full rebuild is undecided.
    *   accessibility of the notification: VoiceOver, Dynamic Type, cues that don't rely on color
    *   privacy: no PR values in the system log, and PR data in backups
    *   rollback: a diary written by the new build must open in the previous build
*   **Why it matters:** the app is offline-first, built for glance-and-log, with a backup contract. The sibling design states all of these (effort design lines 271-282).
*   **Direction:** add an NFR section on the sibling's model, with an explicit budget: PR evaluation adds no noticeable delay to Log, measured with the existing reload signpost.

### D12. Nit. Product name

*   **Where:** lines 1, 14, 22, 87, 291.
*   **Direction:** rename to PixelLift (A25).

### D13. Nit. Reconstructed diagram labels

*   **Where:** section 9, lines 183-187.
*   **Problem:** the conversion completed the labels, including "[PR events]" in the layer that defines the architecture.
*   **Direction:** the author should confirm the labels before anyone designs from them.

### D14. Nit. Which timezone counts

*   **Where:** section 7 (line 141), section 8 (line 176).
*   **Problem:** it's unspecified whether the timezone at logging time or the device's current one counts. A late-night PR logged before travel can move to another date, breaking line 141's own rule.
*   **Direction:** store and show the local date at logging time.

### D15. Nit. Vague wording

*   **Where:** lines 42, 68, 78; criteria 6 and 8.
*   **Problem:**
    *   "Earn all rewards" (line 42) is ambiguous.
    *   "Consider a restrained visual hierarchy" (line 78) isn't a requirement.
    *   "Accurately" (criterion 6) and "concise rationale" (criterion 8) can't be tested.
    *   Line 68 bans a vague "new PR" message, but Mockup 1 headlines "NEW PERSONAL RECORD". That's acceptable only because a category line follows; say so.
*   **Direction:** add a MUST/SHOULD convention (A19).

## Part B: Structural findings (2 Blocker, 8 Major, 5 Nit)

Reviewer: `egm-structural`, against `feature-spec-standard.md`. It used the background files only to check cross-references.

**Verdict: fails the standard.** Two required sections are missing (Alternatives, Risks), and two more are absent or only conceptual (Problem Statement, Architecture).

### S1. Blocker. No Alternatives Considered section

*   **Where:** the whole document; there's no such heading.
*   **Problem:** the standard's Alternatives Rule fails a spec that offers one path without showing other designs considered and rejected for concrete reasons. The only rejected options are scattered, with no trade-off:
    *   "avoid separate competing calculations" (section 9, line 180)
    *   comparing against the previous calendar week (section 11, line 235; section 14, line 278)
    *   "separate services/modules" is allowed but never evaluated (section 9, line 219)
*   **Why it matters:** a hard failure under the standard. A reader can't tell why stored PR events beat PRs derived on demand from the log.
*   **Direction:** add an "Alternatives Considered" section (a table of option, trade-off and decision) with at least three rows, for example:
    *   stored append-only PR events vs. PRs recomputed from the workout log when read
    *   comparing against the best valid set vs. against last calendar week
    *   strict variation identity vs. merging variations with a user mapping
    *   candidate e1RM formulas
    *   one shared history vs. a separate PR store

### S2. Blocker. No Risks & Mitigations section

*   **Where:** the whole document.
*   **Problem:** the standard requires failure modes, security implications, scalability limits and mitigations, stated explicitly. Risk material is scattered, with no mitigations:
    *   duplicate saves (section 11, line 240)
    *   stale PRs after a delete (section 10, line 228)
    *   unsafe attempts (section 15, line 287)
    *   comparing unknown assistance as load (section 11, line 239)
*   **Also missing:**
    *   the cost of recalculating the whole history on every correction or void (scalability)
    *   whether PR and effort history in backups and exports is sensitive (security and privacy)
    *   false PRs from a unit or identity mistake
    *   a notification that fires, then gets withdrawn after a correction
*   **Why it matters:** a hard failure under the standard. The earlier PRD failed on the same gap (Adaptive review A6).
*   **Direction:** add a "Risks and Mitigations" table (risk, impact, mitigation). Move the scattered items into it, with cross-references left behind.

### S3. Major. No problem statement

*   **Where:** section 1, lines 20-24.
*   **Problem:** the executive summary describes the solution ("PixelGrind will provide...", "not simply a trophy counter"). It never states the user's problem: what goes wrong today, and for whom.
*   **Why it matters:** the standard lists the problem statement first, and without it the goals and priorities can't be checked against a need. The approved design (`effort_aware_set_suggestions.md`, "The Problem", line 32) faulted its own source PRD for the same gap (line 263).
*   **Direction:** add a "Problem Statement" section before Goals, framed as user problems with today's behavior.

### S4. Major. The architecture is only conceptual

*   **Where:** section 9, lines 178-219.
*   **Problem:** section 9 gives a five-box flow, then hands the design to engineering at line 219 ("Engineering may implement it through separate services/modules"). Missing:
    *   the data model for a PR event, and its fields
    *   whether current PRs are stored or derived ("projections", line 201)
    *   where the duplicate-proof keys come from
    *   how it maps onto the app's existing append-only diary and `EventStore.lastTime` (named in the approved design, line 124)
*   **Why it matters:** the standard requires a component layout, data flows and integration with the existing system, and a new engineer couldn't build from section 9.
*   **Direction:** add a "Proposed Architecture" section with a component table, the data entities, and the write and recalculation paths. Keep the concept diagram as one figure inside it.

### S5. Major. Requirements are split across six sections, and "UI mockups" misdescribes its section

*   **Where:** sections 4-11.
*   **Problem:**
    *   Section 4, "Functional requirements", holds only PR detection. The requirements for recommendations (6), history (7), the dashboard (8), lifecycle (10) and business rules (11) are separate top-level sections outside it.
    *   Section 5, "UI mockups" (line 80), contains only Mockup 1. Mockups 2-5 sit under sections 6, 7, 8 and 9.
    *   Mockup 1 illustrates 4.3, but sits in its own section.
    *   Mockup 2 illustrates 6.2 (no history), but comes after 6.3 (line 119), as an unnumbered sibling of numbered subsections.
*   **Why it matters:** the headings mislead. A reader who takes section 4 as the requirements misses most of them.
*   **Direction:**
    *   Make sections 6-8, 10 and 11 subsections of section 4, or rename section 4.
    *   Remove section 5.
    *   Put each mockup under the requirement it illustrates, with a consistent label.

### S6. Major. Priorities, acceptance criteria and goals contradict each other on scope

*   **Where:** lines 246-271.
*   **Problem:**
    *   P0 lists only "weight and rep PR detection" (line 249). Volume and e1RM detection are in no priority row, yet AC 3-4 (lines 262-263) require them.
    *   The notification and dashboard are P1 (line 253), yet AC 6 and 12 require them.
    *   "The release is acceptable when all of the following..." (line 258) never says which release: P0, or P0 plus P1?
    *   The section 12 heading says "Suggested", so it's unclear whether the table is binding.
*   **Why it matters:** with conflicting sources of scope, nobody can say what ships first.
*   **Direction:**
    *   Tie each acceptance criterion to a priority tier and a named release.
    *   Add the missing capability rows to section 12.
    *   Drop "Suggested" from the heading, or state that section 12 is binding.

### S7. Major. No requirement IDs or traceability, and the acceptance criteria miss stated requirements

*   **Where:** sections 4-13.
*   **Problem:** the requirements are prose with no IDs, so acceptance criteria can't cite them. These stated requirements have no acceptance criterion:
    *   unit conversion (4.2, line 74)
    *   locale and timezone dates (section 7, line 141)
    *   dashboard filters (section 8, line 161)
    *   a deleted workout (section 10, line 228)
    *   excluding warm-ups (section 11, line 237)
    *   bodyweight and assisted rules (section 11, line 239)
    *   a stable identity across renames (section 11, line 241)
    *   limits from equipment increments (section 11, line 242)
*   **Why it matters:** these can't be checked, and coverage can't be audited.
*   **Direction:** add IDs (for example PR-1, REC-1, LC-1). Have each acceptance criterion cite its IDs, and add criteria or explicit deferrals for the requirements not covered.

### S8. Major. The "open decisions" repeat the requirements and have no status

*   **Where:** section 14, lines 273-283.
*   **Problem:**
    *   Every row restates earlier text: line 277 restates 4.1, 278 restates 235, 279 restates 111, 280 restates 237, 282 restates 229, and 283 restates 226.
    *   There's no owner, status or decision column, so "open" vs. "decided" is unclear.
    *   Section 11 (line 237, "The product must define..." the warm-up policy) and 4.1 (line 66, "one consistent formula") depend on open items, but neither links to section 14.
*   **Why it matters:** two sources of truth will drift apart, and requirements with hidden TBDs look final.
*   **Direction:**
    *   Turn section 14 into a decision log: ID, question, recommendation, status, owner.
    *   In sections 4 and 11, replace the restated text with links to decision IDs.
    *   Delete rows that are already settled requirements.

### S9. Major. No links, and the overlap with an approved design isn't declared

*   **Where:** the whole document, which contains no links at all.
*   **Problem:**
    *   Section 9 integrates with an "adaptive workout engine", but doesn't link the Adaptive Training PRD.
    *   Section 6 (recency weighting, effort and readiness, starting loads) overlaps the approved `effort_aware_set_suggestions.md`, which rules out recency weighting and imported loads for v0. This PRD neither cites that design nor says whether it supersedes it or defers to it.
*   **Why it matters:** a new reader can't see that section 6 conflicts with an approved design. The link check fails.
*   **Direction:**
    *   Add "Related documents" and "Supersedes / defers to" sections near the top.
    *   Either cut section 6 to "uses the existing suggestion design", or record which decisions it reverses, and why.

### S10. Major. Glossary gaps, and mixed requirement strength

*   **Where:** section 3 (lines 44-53), and throughout.
*   **Problem:**
    *   Key terms are used but not defined in section 3:
        *   "valid performance"
        *   "comparable"
        *   "working set" and "warm-up set"
        *   "volume"
        *   "estimated 1RM"
        *   "projection" (line 201)
        *   "void"
        *   "effort/RPE"
        *   "readiness"
    *   The requirement verbs mix must, should, may, "consider", "avoid" and "needs", with no stated convention. For example, line 78 says "consider a restrained visual hierarchy", and line 59 makes automatic evaluation only a "should".
*   **Why it matters:** a reader can't tell which rules are binding. The earlier PRD got the same finding (Adaptive review A19).
*   **Direction:** add the missing terms to section 3. State a MUST/SHOULD/MAY convention, and restate each requirement with one strength.

### S11. Nit. No front matter

*   **Where:** lines 1-18.
*   **Problem:**
    *   The version is a bold line (line 12), and the status is a one-item bullet list (line 18).
    *   There's no owner, date, reviewers or change history.
    *   The title, body and footer still say "PixelGrind".
*   **Direction:** add a metadata block, and rename the product (Adaptive review A25).

### S12. Nit. "Expected loop" is a bold line pretending to be a heading

*   **Where:** line 196.
*   **Problem:** it sits between the section 9 diagram and the Mockup 5 heading, outside the heading structure.
*   **Direction:** make it a real heading.

### S13. Nit. The section 9 code block holds a caption and conversion markers

*   **Where:** lines 182-194.
*   **Problem:**
    *   Line 193 ("Corrections and voids trigger recalculation...") is a requirement sitting inside a text block.
    *   The "[completed]" markers sit inside the diagram text, where they read as content.
*   **Direction:**
    *   Move the sentence out, as prose or a caption.
    *   Move the markers into the conversion comment, or redraw the diagram in Mermaid.

### S14. Nit. The product principle appears twice

*   **Where:** lines 16 and 289.
*   **Problem:** the principle is repeated, and the section 15 heading joins two unrelated topics ("Product principle and future opportunities").
*   **Direction:** keep the principle once, and rename section 15 "Future opportunities".

### S15. Nit. The mockup captions are inconsistent

*   **Where:** Mockups 1-5, and lines 18, 61, 135 and 157.
*   **Problem:**
    *   Mockup 1 uses a "Behavior:" prefix (line 99). Mockups 2-4 use plain paragraphs after the mockup. Mockup 5 uses "The flow is conceptual".
    *   The "illustrative" disclaimer is repeated at lines 18, 135 and 157, and in the table header at line 61.
*   **Direction:** use one caption pattern (figure number, purpose, behavior), and keep only the disclaimer at line 18.

## Part C: Style findings (0 Blocker, 12 Major, 17 Nit)

Reviewer: `egm-style`, against its persona's audit checks; no style standard was supplied. It used the background files only to check terms.

### Y1. Major. Requirement strength is mixed, with no stated convention

*   **Where:** the whole document, for example lines 59, 72, 74, 78, 105, 139, 161, 180, 237 and 242.
*   **Problem:** "must", "should", "must only", "at minimum ... should", "consider" and "may" are mixed, and none is defined. Some P0 foundations use only "should": line 180's "should share a canonical exercise-performance history" covers the P0 row at line 248.
*   **Rewrite:**
    *   Add under the status: "MUST = release blocker; SHOULD = expected, deviation needs a recorded reason; MAY = optional."
    *   Re-grade every requirement. For example, line 180 becomes: "PR detection and adaptive progression MUST read from one canonical exercise-performance history."

### Y2. Major. Glossary terms are defined, then replaced by synonyms

*   **Where:** section 3 (lines 44-53) vs the body.
*   **Problem:**

| Defined term | Synonyms used in the body |
| :--- | :--- |
| Current PR (line 52) | "current best" (lines 139, 225), "current record" (lines 141, 161, 250), "current-best projections" (line 226), "current PR projections" (line 201) |
| Suggested target (line 53) | "recommendation", "suggestion", "starting suggestion" (line 113), "starting target" (Mockup 2, line 126), "suggested weight and reps", "updated, explainable target" (line 216) |
| (never defined) | "Recommendation engine" (line 105), "adaptive engine" (line 189), "adaptive logic" (line 202), "PR engine" (line 187) |

    "Effort/RPE" (line 105) and "effort/readiness context" (lines 34, 202) blur two inputs, which the approved design keeps separate: RPE (6-10, `Performed.rpe`) and readiness (Low/Normal/High, v1).
*   **Rewrite:**
    *   Use one term per concept: "Current PR" everywhere, and drop "projection".
    *   Use "Suggested target" everywhere. Keep "starting target" only if it's added to section 3.
    *   Name one component, "adaptive engine", and add it to section 3.
    *   Replace "effort/RPE" and "effort/readiness" with "RPE" and "readiness", and define both.

### Y3. Major. "Valid" is undefined, yet it gates every comparison

*   **Where:** lines 59, 63, 225-228, 235, 260, 278, 283.
*   **Problem:** "valid" never states what it excludes: voided, corrected-away, warm-up, failed, partial, or unknown-assistance sets. Lines 237-239 cover some of these, but never connect them to the word.
*   **Rewrite:** add to section 3: "Valid performance: a completed, saved working set that is not voided or superseded by a correction and is not excluded by §11 (warm-up, failed, partial, unknown assistance)."

### Y4. Major. "Meaningful" is used as a threshold, with no definition

*   **Where:** lines 16, 22, 72, 161, 287, 289.
*   **Problem:**
    *   "Meaningful improvements" (line 22) and "every meaningful improvement is recognized" (lines 16, 289) imply a filter that 4.1 never defines; 4.1 detects any improvement.
    *   "Meaningfully comparable" (line 72) conflicts with the exact identity rule in section 3 (line 48).
    *   "Where meaningful" (line 161) leaves the dashboard spec open.
*   **Rewrite:**
    *   Line 22: "detect improvements in the four PR categories in §4.1".
    *   Line 72: "Compare records only when exercise identity (§3) matches."
    *   Line 161: "improvement relative to the previous PR event in the same category; omit it for a first PR."

### Y5. Major. The headline principle overclaims

*   **Where:** lines 16 and 289.
*   **Problem:**
    *   "No achievement is lost" contradicts line 228 (deleting a workout removes its PRs) and line 227 (a voided set leaves the calculations).
    *   "Every workout contributes" contradicts line 237 (warm-up data is excluded).
*   **Rewrite:** "Every valid set is kept in the training history. Every PR in the four §4.1 categories is recorded as an event. Corrections and voids recalculate current records but keep the audit trail."

### Y6. Major. Rules defer their own definitions

*   **Where:** the 4.1 table (lines 64-66), lines 74, 238, 239.
*   **Problem:**
    *   Line 64, "(or under a clearly defined same-load comparison rule)", calls for a definition without supplying one.
    *   Line 65 says "previous comparable volume", where the other rows say "prior best". "Previous" (last session) and "best" (all time) give different results.
    *   Line 66, "one consistent formula", names no formula, and the decision sits in section 14 (line 281) with no cross-reference.
*   **Rewrite:**
    *   Line 64: "Repetitions exceed the prior best at the same normalized load." If a tolerance is needed, state it, for example "same load = within X lb after unit conversion".
    *   Line 65: "exceeds the prior best exercise-session volume".
    *   Line 66: "...using the formula and rep range chosen in §14 (Estimated 1RM formula)."

### Y7. Major. The notification hierarchy rule is subjective, and contradicts itself

*   **Where:** 4.3, line 78.
*   **Problem:** "excessive", "small" and "consider" can't be tested. Also, a volume change that qualifies is a Volume PR by definition, so calling it a "fluctuation" conflicts with 4.1.
*   **Rewrite:** "Weight and rep PRs use the primary notification style. Volume and estimated-1RM PRs use the secondary style. If one set earns several PRs, show one notification that lists all categories."

### Y8. Major. The no-history starting-load process has five names

*   **Where:** lines 111, 135, 231, 266, 279.
*   **Problem:** the same process is called "conservative starting-load assessment", "user-validated assessment", "user-confirmed starting-load process", "validate a starting load" and "conservative starting assessment". "Conservative" and "assessment" are both undefined: is it a procedure, a form, or a test set?
*   **Rewrite:** define one term in section 3, for example "Starting-load check: the user enters or confirms a load before the first working set; the app pre-fills [rule]". Use it at all five places, and drop "conservative" unless it's quantified.

### Y9. Major. The warm-up rule states a default and an open question in one sentence

*   **Where:** section 11, line 237.
*   **Problem:** one 50-word sentence gives a "should" default, says "the product must define", gives a "recommended default", then says the policy "should be explicit". Section 14 (line 280) repeats the open decision, and the current rule can't be extracted.
*   **Rewrite:** "Warm-up sets are excluded from rep, volume, estimated-1RM and progression calculations. Whether a warm-up set can set a Weight PR is open (§14, Warm-up sets)." Drop "unless the user explicitly configures otherwise" unless a setting is in scope, and if it is, name the setting.

### Y10. Major. The limit on recommendations is subjective, and followed by filler

*   **Where:** section 11, line 242.
*   **Problem:** "sensible load increments" can't be tested, and "The user remains in control" restates 6.3 (line 117) and adds no rule.
*   **Rewrite:** "A suggested load increase must not exceed [X lb / Y%] per session and must round to the exercise's available equipment increment." Drop the filler sentence.

### Y11. Major. Acceptance criteria use terms that can't be checked

*   **Where:** section 13, lines 262, 265, 267, 271.
*   **Problem and rewrite:**

| Line | Problem | Rewrite |
| :--- | :--- | :--- |
| 265 | "accurately" has no reference to compare against | "Dashboard totals and current records equal the values recomputed from valid performance events, per the §8 definitions." |
| 267 | "concise rationale" has no length or content rule | "...with a source label (§6.3) and a one-line rationale naming the sessions used." |
| 271 | "navigation detour" is vague | "The PR notification does not take focus from the set-entry controls and requires no tap to continue logging." |
| 262 | circular | "Exercise-session volume above the prior best (§4.1) creates a Volume PR." |

### Y12. Major. The conversion note overclaims fidelity

*   **Where:** the header comment (lines 3-9) and the section 9 diagram (line 187).
*   **Problem:**
    *   Line 4 says "The text is the PDF's, unchanged", but lines 7-10 say tables were rebuilt and diagram labels completed.
    *   The labels are said to be "completed from Mockup 5", but "rec[ognize]" (line 187) isn't in Mockup 5. Its PR ENGINE line reads "Detect and preserve achievements" (line 213), and the truncated word could just as well be "record".
*   **Rewrite:**
    *   Line 4: "Prose is the PDF's text; tables were rebuilt and three truncated diagram labels were completed (see below)."
    *   Line 187: "Detect · preserve · rec[…] [truncated in source]", or cite where "recognize" came from.

### Y13. Nit. Product name

*   **Where:** lines 1, 22, 59, every mockup header (line 87 and others), line 291.
*   **Problem:** the body says "PixelGrind", and the mockup strings would ship the old name.
*   **Rewrite:** rename, or add a status line: "PixelGrind = PixelLift throughout."

### Y14. Nit. Section 1 filler

*   **Where:** line 24.
*   **Problem:** "not simply a trophy counter ... foundational training infrastructure" is filler, a straw man, and a buzzword.
*   **Rewrite:** "PR records are shared by workout logging, progression recommendations, analytics and rewards. PR detection and recommendations must read the same performance data."

### Y15. Nit. Marketing Title Case

*   **Where:** line 22.
*   **Problem:** "Integrated Personal Records (PR) and Performance Progression System".
*   **Rewrite:** "a personal-records (PR) and progression system".

### Y16. Nit. An ambiguous non-goal

*   **Where:** line 42.
*   **Problem:** "earn all rewards" reads as either "every reward" or "rewards in general".
*   **Rewrite:** state the intended scope.

### Y17. Nit. A repeated sentence

*   **Where:** line 59.
*   **Problem:** "should happen automatically and should not require the user to open a separate screen" repeats the heading.
*   **Rewrite:** drop it, or keep only "No user action is needed to trigger PR evaluation."

### Y18. Nit. The "new PR" rule vs. Mockup 1's headline

*   **Where:** line 68 vs line 88.
*   **Problem:** "NEW PERSONAL RECORD" passes the rule only because line 91 names the category.
*   **Rewrite:** "Every PR message names its category (e.g. 'New weight record')."

### Y19. Nit. Misplaced "only" and a vague condition

*   **Where:** line 72.
*   **Problem:** "only" is misplaced, and "machine models where relevant" is vague.
*   **Rewrite:** "Records must be compared only when exercise identity matches. Exercise identity includes machine model for machine exercises."

### Y20. Nit. Mockup 1 labels

*   **Where:** lines 92, 94, 96.
*   **Problem:** "Previous record" labels both the value and the date, and "Keep training — no interruption required" is UI filler.
*   **Rewrite:** line 94: "Set on Nov 17, 2026". Drop line 96.

### Y21. Nit. Mockup 1 caption

*   **Where:** lines 84 and 99.
*   **Problem:** "celebratory but compact" is subjective, and the example at line 99 repeats line 63.
*   **Rewrite:** "Appears after the qualifying set is saved; occupies [N] lines; confirms the PR was saved." Drop the example.

### Y22. Nit. "Successful" and "weighted more heavily"

*   **Where:** 6.1, lines 105, 107.
*   **Problem:** "successful" is undefined, and "weighted more heavily" is unquantified.
*   **Rewrite:** "successful = all prescribed reps completed at the prescribed load". State the weighting, or "weighting TBD (§14)".

### Y23. Nit. "Proven working weight" and an unclear referent

*   **Where:** 6.2, lines 111 and 113.
*   **Problem:** "proven working weight" is undefined, and the referent of "The recommendation" (line 113) is unclear.
*   **Rewrite:** line 113: "Label the first-session target as 'Starting target', not as a PR or a baseline."

### Y24. Nit. Filler

*   **Where:** 6.3, line 117.
*   **Problem:** "A suggestion is not a command" adds nothing; the next clause carries the rule.
*   **Rewrite:** drop it.

### Y25. Nit. "lb" vs. "lbs"

*   **Where:** the prose vs the mockups.
*   **Rewrite:** use "lb", the standard form.

### Y26. Nit. Mockup 3

*   **Where:** lines 147 and 157.
*   **Problem:** "SQUAT" vs "BARBELL SQUAT" elsewhere matters in a document about exercise identity. The caption says "chronological", but the list is newest first.
*   **Rewrite:** "BARBELL SQUAT · PR HISTORY", and "reverse-chronological".

### Y27. Nit. Dashboard filters and the week definition

*   **Where:** section 8, lines 161, 173, 176.
*   **Problem:**
    *   Mockup 4 filters by date, which the text doesn't require.
    *   "At minimum ... should" mixes strengths.
    *   "Consistent with the rest of the app" doesn't define the week.
*   **Rewrite:** line 176: "'New this week' counts PR events from [Monday 00:00] in the user's timezone."

### Y28. Nit. Filler, a reference to an unnamed source, and vague wording

*   **Where:** section 9 (line 180), section 10 (lines 227, 230).
*   **Problem:**
    *   "Competing" in "separate competing calculations" is filler.
    *   "According to the app's audit model" points to an unnamed source; cite it.
    *   "Without changing the underlying measurement meaning" is vague.
*   **Rewrite:** line 230: "Store the entered value and unit; convert only for comparison and display."

### Y29. Nit. Assorted

*   **The section 12 reasons are unprovable or filler:** "Core user-facing value", "Builds on reliable history", "Makes achievements visible and useful", "Adds motivation". Rewrite each as a dependency, for example "Requires P0 history".
*   **Section 15 (line 287):** "consistent training" isn't a PR category. Either add it as a future category or drop it. "Make a user feel unsuccessful" can't be measured; rewrite as "rewards must not require a load increase".
*   **"Version 1.0" next to "Proposed"** suggests the document is final. Use "Draft 1.0".
*   **Slashes:** "load/repetition/set", "category/value", "services/modules", "trophies/character unlocks". Use "and" or "or", as meant.

**Notes:**
*   No Blocker: the issues hurt testability and terminology, but none makes the document unreadable.
*   Y1 and Y2 repeat finding A19 from the Adaptive Training review (a MUST/SHOULD/MAY convention, and one glossary term per concept).
