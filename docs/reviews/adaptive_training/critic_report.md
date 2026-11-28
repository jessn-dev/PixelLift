# Stage 7: Critic Review report

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md`, FeatureRange lines 1-380.
*   **Reviewers:**
    *   `egm-design` and `egm-structural`, against `feature-spec-standard.md`
    *   `egm-style`
*   **Background given:** the 6 figures in `docs/Adaptive Training/`.

**Totals:** 5 Blocker, 24 Major, 26 Nit. Design and Structural independently found the same two Blockers: no Alternatives Considered section, and no Risks & Mitigations section. Duplicates are merged in `consolidated_review_report.md`.

## Part A: Design findings (3 Blocker, 9 Major, 5 Nit)

Reviewer: `egm-design`, against `feature-spec-standard.md`. It read all 6 figures.

**Verdict: does not pass.**

### D1. Blocker. No "Alternatives Considered" section

*   **Where:** the whole document; the standard's "Alternatives Rule".
*   **Problem:** the spec offers one path for every major choice and never shows a rejected option. The choices left untested:
    *   a separate Spreadsheet mode vs. improving Guided mode
    *   RPE autoregulation vs. %1RM or e1RM-based loading, plain double progression, or RIR only
    *   a recency-weighted 3-5 session window vs. an exponentially weighted average or an e1RM trend
    *   suggest-then-confirm vs. a pre-session suggestion only, with no reassessment between sets
*   **Why it matters:** the standard says a spec fails outright if it proposes a single path without concrete, documented reasons for rejecting the others.
*   **Direction:** add an Alternatives section. Give each rejected design a concrete trade-off (complexity, data it needs, testability, user trust), not generic wording.

### D2. Blocker. No consolidated Risks & Mitigations section

*   **Where:** the whole document; the standard's "Risks & Limits".
*   **Problem:** the safety notes are scattered (7.3 pain, 7.4 false precision). The spec never covers:
    *   an engine defect that suggests an unsafe load
    *   privacy of health-related data (readiness, pain reports, input snapshots) in export and backup files
    *   storage growth from an input snapshot for every recommendation
    *   a compute-time budget for recommendations on the Log path
    *   migration risk when the algorithm version changes
*   **Why it matters:** the standard requires failure modes, security implications, scalability limits and mitigations to be stated explicitly.
*   **Direction:** add a risk table with columns risk / likelihood / impact / mitigation / owner. Include:
    *   a hard safety ceiling, for example "in v1 a suggestion never exceeds the prescribed load or rep ceiling"
    *   a statement on how sensitive the export data is

### D3. Blocker. No proposed architecture

*   **Where:** 9 (lines 233, 368), 9.3 (line 260), 5 (line 109).
*   **Problem:** the spec says the implementation "should fit the existing PixelGrind architecture and migration strategy". It cites "existing PixelGrind sequence rules", "Guided mode" and "the existing event/history model", but never describes or links any of them. It doesn't say:
    *   where the engine runs: on the device in the shared core, in the UI layer, or on a server
    *   how logging a set triggers it
    *   how recommendations relate to the existing log of set events
    *   how drafts are stored compared with logged events
*   **Why it matters:** the standard requires a component layout, data flows and integration with the existing system, and a new engineer can't judge the integration risk without them. Line 306 in 11.1 implies the engine runs offline, and therefore on the device, but the spec never says so.
*   **Direction:** add a components and data-flow section covering:
    *   where the engine runs, and its interface
    *   the event that triggers each of the three recommendation moments
    *   how the stored objects map to the existing event model
    *   links to the Guided mode and sequence-rule specs

### D4. Major. The engine's behavior is undefined, yet it ships at P1 in M3

*   **Where:** 6.4 (line 186), 8 (line 215), 14.1 (line 350), 16 (line 364), 15 (line 358).
*   **Problem:** the formula, the adjustment bounds, the step sizes and the meaning of "safe constraints" (12, line 318) are all deferred. 14.1 says "start with deterministic, conservative rules" but never states one.
*   **Why it matters:** AT-07, AT-10 and the M3 and M4 exit criteria can't be built or tested, and the definition of done (line 378) can't be checked.
*   **Direction:** specify a minimal v1 rule set, for example "RPE 1 or more above target: reduce the next set by one equipment increment, or by one rep within the range; never increase load in v1". Leave only the tuning of coefficients open.

### D5. Major. History and initial suggestions are sequenced in contradiction

*   **Where:** 10 (AT-07 P1 vs AT-12 P2), 15 (M3 vs M5), 7.1 (line 194), 4.1 (line 97).
*   **Problem:**
    *   7.1 says the previous workout has "strong influence", but history use (AT-12) doesn't arrive until M5.
    *   4.1 forbids a mathematical mapping from readiness to RPE.
    *   So the M3 initial suggestion has almost no inputs it's allowed to use.
*   **Why it matters:** M3 either ships something that does nothing, or quietly uses history before it's validated.
*   **Direction:** move at least the previous-workout input into M3, or define exactly which inputs the M3 suggestion uses.

### D6. Major. Traceability is ranked below the features that need it

*   **Where:** 10 (AT-14 P2), 6.3 (line 180), 9.2 (line 251).
*   **Problem:** 6.3 requires a version and an input snapshot on every output, yet recording them is P2, while generating suggestions (AT-07) is P1.
*   **Why it matters:** recommendations made before AT-14 lands can never be explained afterwards. That breaks 9.2 and the definition of done (line 374).
*   **Direction:** raise AT-14 to P1 and put it in M3.

### D7. Major. Unsupported assumptions about imported data

*   **Where:** 6.2 (lines 162-163), 7.1 (line 197), 7.2 (line 203), 8 (line 229), 16 (line 365).
*   **Problem:**
    *   The engine assumes each imported program carries rep ranges, target RPE, an exercise category ("heavy compound"), "program permits" flags, variation identity and working/warm-up flags.
    *   It also assumes the user has equipment increments set up.
    *   The source of none of these is identified.
*   **Why it matters:** if imports lack these fields, the guardrails quietly stop working.
*   **Direction:**
    *   List each required field with its source: the import format, user settings, or an exercise library.
    *   Define a fallback for each missing field.
    *   Define where equipment increments are configured (per equipment type, dumbbells vs. plates).

### D8. Major. Gaps in the data model

*   **Where:** the section 9 table (lines 235-242), 9.1 (line 246), 4 (line 90).
*   **Problem:**
    *   The "session-level working plan" created on accept is the central object, but it isn't in the model.
    *   "Manually locked values" have no field.
    *   WorkoutSet has no link to its prescription or recommendation, which AT-13 needs.
    *   SetRecommendation has no lifecycle, and nothing replaces an older recommendation, even though one set can get several (initial, dynamic, manual).
    *   How RecommendationFeedback relates to SetRecommendation's status is undefined.
*   **Why it matters:** planned vs. suggested vs. actual can't be rebuilt reliably, and undo and correction can't know what to invalidate.
*   **Direction:**
    *   Add a WorkingPlan entity with a lock state.
    *   Link WorkoutSet to its prescription and to the recommendation that was accepted.
    *   Define the recommendation states: proposed, accepted, edited, rejected, superseded, stale.

### D9. Major. "Eligible future sets" and invalidation are undefined

*   **Where:** 4 (line 90), 6.1 (line 157), 11 (line 291), 12 (line 320), 15 (line 359).
*   **Problem:** eligibility drives AT-10, AT-11, a user story and an M4 exit criterion, but it's never defined. Open questions:
    *   Same exercise only? Does it exclude sets with drafts, user-edited sets, locked sets?
    *   On undo or correction of a set that produced an accepted change further down, does the accepted plan revert, or get flagged as stale?
    *   What happens if a reassessment fires while the user is typing a draft for the next set?
*   **Why it matters:** these are race and staleness failures. Without a definition, behavior depends on the implementation and can't be tested.
*   **Direction:**
    *   Define eligibility as a rule.
    *   Specify that recommendations derived from an undone or corrected set become stale.
    *   Specify that a recommendation never overwrites a draft in progress.

### D10. Major. The fallback rules contradict each other

*   **Where:** 7.1 (line 198) vs 12 (line 322); 7.4 (line 211) and 12 (line 312) vs 6.1 (line 156).
*   **Problem:**
    *   7.1 says insufficient or contradictory evidence keeps the original. Section 12 says to use a "conservative fallback", which is undefined and may mean a reduced load.
    *   With no history, the spec says "do not fabricate a suggestion", but the initial adjustment uses readiness and RPE. It's unclear whether low readiness with no history produces a suggestion.
*   **Why it matters:** implementers will diverge on a branch that matters for safety.
*   **Direction:** pick one rule, and define "conservative fallback" precisely, for example "the original prescription, labelled as the baseline".

### D11. Major. Pain reporting has no way in and no scope

*   **Where:** 7.3 (line 207), 12 (line 321).
*   **Problem:**
    *   There's no UI, field, requirement or acceptance criterion for how a user reports pain.
    *   It's undefined whether the suppression lasts for the rest of the session, for the next sessions, or until cleared.
    *   Pain data is missing from the data model and from the export privacy considerations.
*   **Why it matters:** it's the one explicit safety behavior, and it can't be built or tested.
*   **Direction:** add a requirement (P1, alongside AT-10), a data field, a duration and a clear rule, and an acceptance criterion.

### D12. Major. How duplicates are prevented and restores work is unspecified

*   **Where:** 9.2 (line 252), 5.3 (line 137), 9.2 (line 255).
*   **Problem:**
    *   "Duplicate-submit protection" reads as debouncing a button.
    *   Nothing states a stable event ID generated on the phone, or how duplicates are removed when a backup is restored or merged.
    *   Syncing across devices isn't stated as in or out of scope.
    *   The input snapshot kept for each recommendation has no size limit or retention rule.
*   **Why it matters:** duplicates and conflicts actually arise in offline use combined with export and restore, and unbounded snapshots inflate backups.
*   **Direction:**
    *   Require a duplicate-proof key for every set event.
    *   State whether syncing across devices is in scope.
    *   Limit what a snapshot holds: references and the computed values, not copied history.

### D13. Nit. Reject vs. keep original

*   **Where:** 1.1 (line 46), 6.3 (line 179), the recommendation mockup.
*   **Problem:** four actions are listed, but the mockup shows three, and the difference between reject and keep original is undefined.
*   **Direction:** define both, or merge them.

### D14. Nit. An acceptance criterion contradicts the layout

*   **Where:** 11 (line 285) vs 5.3 (line 140).
*   **Problem:** "No exercise data is hidden from the overview" conflicts with a compact overview, and with dropping columns on narrow screens.
*   **Direction:** reword it to "no exercise is hidden".

### D15. Nit. Rules for entering RPE and RIR

*   **Where:** 3 (line 72), 12 (line 315), AT-09.
*   **Problem:** the scale is "typically 1-10". Half steps, the valid range, and which value wins when RPE and RIR are both entered and disagree are all undefined.
*   **Direction:** define them.

### D16. Nit. Units vs. comparability

*   **Where:** 8 (line 229).
*   **Problem:** listing "units" as a comparability check means a user who switches between lb and kg loses their history.
*   **Direction:** convert units before comparing.

### D17. Nit. Naming

*   **Where:** lines 1, 3-4, and throughout.
*   **Problem:** the header note says the product is now PixelLift, but the body uses PixelGrind.
*   **Direction:** unify before approval.

**Additional observation (not graded):**
*   The metrics (14) have no numeric targets and no safety metric, for example the rate of pain reports after accepted suggestions.
*   The definition of done's "faster or meaningfully more convenient" (line 377) can't be measured as written.

## Part B: Structural findings (2 Blocker, 6 Major, 6 Nit)

Reviewer: `egm-structural`, against `feature-spec-standard.md`. It read all 6 figures. **The spreadsheet overview figure's inferred placement under 5.1 matches its content.**

**Verdict: does not pass the standard.**

### S1. Blocker. No "Alternatives Considered" section

*   **Where:** the whole document; nothing between sections 1 and 17.
*   **Problem:** no section evaluates rejected designs. Two choices are presented as settled, with no rejected options or reasons:
    *   the "Core decisions" table (lines 23-31) says "Agreed direction"
    *   the history strategy (line 215) says "The selected history strategy"
*   **Why it matters:** the standard's Alternatives Rule says a spec "fails this standard if it proposes a single path" without documented rejections. This is a hard fail, not a quality gap.
*   **Direction:** add a top-level "Alternatives Considered" section, probably after section 9 or before section 16. Cover at least:
    *   layout: overview plus expand, vs. a full grid, vs. Guided only
    *   timing: pre-workout only, vs. per set, vs. manual only
    *   history model: last session only, vs. a 3-5 session window, vs. an e1RM or trend model
    *   control model: auto-apply vs. confirm

    Give each a concrete technical or scope trade-off. Don't attribute rejections to people.

### S2. Blocker. No "Risks & Mitigations" section

*   **Where:** the whole document.
*   **Problem:** risk content is scattered across 7.3 (pain, line 205), 7.4 (uncertainty, line 209), 12 (edge cases, line 308) and 16 (open decisions, line 362). None is framed as a risk with a mitigation, and two kinds of risk are missing entirely:
    *   **Security and privacy:** the feature stores self-reported pain, readiness and effort, plus input snapshots that export and restore carry (line 255).
    *   **Scalability limits:** history-window queries, snapshot storage growing with every set, and migration cost (line 368).
*   **Why it matters:** the standard requires failure modes, security implications, scalability limits, and how each will be mitigated. Edge cases describe behavior; they don't assign ownership of a risk or its mitigation.
*   **Direction:** add a "Risks & Mitigations" table with columns Risk / Impact / Mitigation / Owner or milestone. Cross-reference 7.3, 7.4 and 12 instead of repeating them. Add explicit rows for:
    *   health-related data in export files
    *   the risk of injury from a wrong recommendation (liability)
    *   snapshot storage growth
    *   migrating existing event history

### S3. Major. The heading levels skip a level

*   **Where:** line 23, "### Core decisions".
*   **Problem:** the H1 (line 1) goes straight to an H3 (line 23), with no H2 parent. That H3 also sits outside the numbering, before "## 1. Executive summary" (line 33).
*   **Why it matters:** outline and table-of-contents tools treat it as a child of nothing, and it's the only unnumbered section.
*   **Direction:** promote it to "## Core decisions", or move it into section 1.

### S4. Major. No explicit problem statement

*   **Where:** sections 1 and 2, lines 33-66.
*   **Problem:** the executive summary opens with the solution ("Adaptive Training helps a user..."). The current pain, and what fails today with Guided mode or static imported programs, appear only implicitly, in the "User need" column of section 2.
*   **Why it matters:** the standard requires a problem statement. A fresh reader can't judge whether the goals in 1.1 address a stated problem.
*   **Direction:** add a "Problem statement" section stating the current behavior, the observed pain, who is affected, and why now.

### S5. Major. No proposed architecture; section 9 covers data only

*   **Where:** lines 231-260.
*   **Problem:**
    *   Section 9 lists conceptual objects, but there's no component layout and no data flow.
    *   It doesn't say where the recommendation engine runs, or how it reads history and produces a SetRecommendation.
    *   Integration with the existing app is deferred: line 233 says only that it "should fit the existing PixelGrind architecture".
*   **Why it matters:** the standard requires a proposed architecture. Section 16 (line 368) admits that integration with the event/history model is unresolved, so the riskiest area is the undocumented one.
*   **Direction:** add an architecture subsection covering:
    *   the components: UI modes, draft store, recommendation engine, history/event store, export/restore
    *   the data flow for each of the three recommendation moments in 6.1
    *   which existing modules each component touches

### S6. Major. No traceability for requirements

*   **Where:** sections 10, 11, 11.1, 15, 17 (lines 262-378).
*   **Problem:** the IDs AT-01 to AT-14 are never referenced again:
    *   The user stories (11) and regression tests (11.1) have no IDs and no mapping to AT IDs.
    *   The milestones (15) list scope in prose.
    *   The definition of done (line 372) says "All P0 ... requirements pass regression tests", but no test maps to a P0 ID.
*   **Concrete gaps:**
    *   AT-13 (planned vs suggested vs actual in History) belongs to no milestone.
    *   AT-14 (algorithm version and input snapshot) belongs to no milestone. It's P2, yet 6.3 (line 180) makes "Version" a required output and 9.2 (line 251) requires snapshot storage, which implies M3.
*   **Why it matters:** reviewers can't check coverage or what each milestone includes, and priority and phase disagree.
*   **Direction:**
    *   Add a requirement-ID column to the tables in 11 and 11.1.
    *   Add an "AT IDs" column to the milestone table in 15.
    *   Reconcile AT-14's priority with 6.3 and 9.2.

### S7. Major. Inconsistent action names, and key terms missing from the terminology table

*   **Where:** lines 30, 46, 64, 88, 90, 179, 242, 246, 290, 316; the section 3 table (lines 68-79).
*   **The user actions:**
    *   Lines 30, 64 and 88 list three: accept, edit, keep original.
    *   Lines 46, 90, 179, 273 and 290 list four: accept, edit, reject, keep original.
    *   The decision-tree figure shows only accept, edit and keep original.
    *   The difference between "reject" and "keep original" is never defined, yet RecommendationFeedback (line 242) stores them separately.
*   **Undefined terms used as requirements:**
    *   "working plan" (lines 88, 246)
    *   "eligible future sets" (lines 90, 157, 291, 359)
    *   "Guided mode" (line 109)
    *   "comparable session" (line 165; defined only in prose at line 229)
    *   "suggested prescription" (line 246), which overlaps "Recommendation"
    *   one concept under three names: "manually locked values" (line 90), "manual overrides" (line 303) and "user-edited" (line 316)
*   **Why it matters:** requirements that depend on "eligible", and on reject vs. keep original, can't be tested, and readers can't tell the three override terms apart.
*   **Direction:** add these terms to section 3, use one set of actions everywhere, and pick one term for values the user has set.

### S8. Major. The decision logic exists only as an image

*   **Where:** section 6.4, lines 182-186.
*   **Problem:** the section's only normative content is the PNG, which text-only readers, diff tools and search can't see. The figure also has structural flaws:
    *   The "review" branch (accept, edit, keep) and the "optional" recalculation branch are dead ends, with no path back into the flow.
    *   The bottom tier has a third, unlabelled branch ("User decides; never silently overwrite") next to "no" and "yes".
    *   "Reject" and the pain stop rule from 7.3 are missing.
*   **Why it matters:** the flow contradicts 6.1 and 7.3, and it can't be reviewed as text.
*   **Direction:**
    *   Add a text or Mermaid version of the flow under the image.
    *   Close the dead-end branches and label every edge.
    *   Add the reject and pain-stop paths.

### S9. Nit. RIR capture is inconsistent

*   **Where:** AT-09 (line 274) vs the 5.2 table (lines 125-132), WorkoutSet (line 240), M2 (line 357).
*   **Problem:** AT-09 says "Capture actual set RPE and optional RIR", but there's no RIR column, field or milestone, and section 3 (line 73) frames RIR as explanation only. This borders on Major: a requirement with nothing in the design behind it.
*   **Direction:** drop RIR capture from AT-09, or add it to 5.2, section 9 and M2.

### S10. Nit. The product name doesn't match

*   **Where:** the title (line 1), the footer (line 380), the body throughout, and the figure file names.
*   **Problem:** the conversion comment (line 4) says the product is now PixelLift, but the text says "PixelGrind" everywhere.
*   **Direction:** add a visible note under the title, or rename in the body.

### S11. Nit. The title block isn't structured

*   **Where:** lines 12-21.
*   **Problem:** the subtitle is a bold line rather than a heading, and the metadata is a loose bullet list between the title and the first section.
*   **Direction:** use a consistent front-matter block or a metadata table.

### S12. Nit. Goals and non-goals are buried

*   **Where:** lines 41 and 50, as H3s under "Executive summary".
*   **Problem:** the standard treats them as required sections in their own right.
*   **Direction:** promote them to top-level sections.

### S13. Nit. Section order

*   **Where:** sections 9 and 10.
*   **Problem:** the functional requirements (10) come after the data model (9), so design comes before requirements.
*   **Direction:** move section 10 before 6 or 9, so the order runs requirements, then behavior, then data.

### S14. Nit. The status names aren't reconciled

*   **Where:** 5.1 (line 115), 5.2 (line 131), WorkoutSet "state" (line 240), the overview figure.
*   **Problem:**
    *   The overview figure uses exercise-level labels: Complete, In progress, Not started.
    *   5.2 uses set-level labels: Pending, logged, corrected, voided.
    *   WorkoutSet "state" lists no values, and "voided" appears nowhere else.
    *   The overview figure shows "4 / 20 sets" but only 4 exercises (12 sets), which conflicts with AT-01 and the story on line 285 ("no exercise data is hidden").
*   **Direction:** list the status values in one place, and caption the figure as a truncated or scrolled view.

**Formatting checks passed:**
*   lists use one bullet style
*   tables are consistent
*   no unclosed code blocks
*   sections 1-17 are numbered in order
*   the version (1.0) matches on lines 17 and 380
*   no external links

## Part C: Style findings (0 Blocker, 9 Major, 15 Nit)

Reviewer: `egm-style`, against its persona's audit checks; no style standard was supplied. It read four figures: the recommendation, daily effort, decision tree and spreadsheet overview mockups.

### Y1. Major. Requirement strength is inconsistent

*   **Where:** lines 79, 97, 105, 109, 229, 233, 250-256, 260, 288, AT-06 (line 271).
*   **Problem:** requirements are worded as "should", "must", "never", plain commands, "Consider allowing" and "can be", and none of these has a stated meaning. Skipping readiness shows the conflict:
    *   "should be brief and skippable" (line 97)
    *   "Consider allowing the user to skip readiness" (line 105)
    *   "skippable" as a P1 requirement (line 271)
    *   "setup can be skipped" as an acceptance criterion (line 288)

    A reader can't tell which of these is binding.
*   **Rewrite:**
    *   Add a conventions line after line 21: "MUST/MUST NOT = required for release; SHOULD = default unless a documented reason exists; MAY = optional."
    *   Convert every requirement sentence to one of these. For line 105: "Readiness selection MUST be skippable; skipping MUST NOT block workout start."

### Y2. Major. Release gates use criteria nobody can measure

*   **Where:** definition of done (lines 375, 377, 378), exit criteria (lines 357, 360), metrics (lines 342-343).
*   **Problem:** these are pass/fail gates, but they use words with no measure:
    *   "work reliably" (line 375)
    *   "faster or meaningfully more convenient for its intended users" (line 377), where "intended users" is never defined
    *   "reviewed for conservative safety boundaries" (line 378)
    *   "understandable, and reliably persisted" (line 357)
    *   "handling validated" (line 360)
    *   "Manual override rate" is defined as "Track why users edit/reject suggestions" (line 343): an activity, not a rate.
    *   Line 342 doesn't say which direction counts as success.
*   **Rewrite, for example:**
    *   Line 377: "In moderated gym-context tests, median set-logging time in Spreadsheet mode is less than or equal to Guided mode, or at least N of M participants prefer Spreadsheet mode."
    *   Line 375: "Offline logging and resume pass every regression test in 11.1 that involves offline use or force-quit."
    *   Line 343: "Share of suggestions edited or rejected, with the reason captured when the user gives one."
    *   Where the numbers aren't known yet, say so and list each one in section 16.

### Y3. Major. The set of recommendation actions changes between sections

*   **Where:** lines 30, 46, 64, 88, 90, 179, 273, 290, 304, 358; the recommendation mockup; the decision tree.
*   **Problem:**
    *   The actions appear as three ("accept, edit, or keep the original": lines 30, 64 and 88, the mockup buttons, the decision-tree node) and as four ("accept, edit, reject, or keep original": lines 46, 90, 179 and 273).
    *   "Reject" and "keep original" are never told apart. Line 304 suggests reject means "keep the current user-selected plan"; if so, the two differ only after an earlier edit.
    *   The spelling varies: "keep-original" vs. "keep original".
*   **Rewrite:**
    *   Add both terms to the section 3 table:
        *   "Keep original: discard the suggestion and use the imported prescription."
        *   "Reject: discard the suggestion and keep the current working plan."
    *   Then use the same four actions everywhere, or merge the two into one action everywhere, including the mockup.

### Y4. Major. One concept has several names

*   **Where:** the whole document.
*   **Problem:** the section 3 glossary defines six terms, but the body uses unlisted synonyms for them and for related concepts:

| Concept | Names used |
| :--- | :--- |
| Recommendation | "recommendation", "suggestion", "proposal" (line 39), "suggested prescription" (line 246), "working suggestion" (line 115) |
| Working plan | "working plan" (lines 88, 246): a separate concept, missing from the glossary |
| Effort target | "intended RPE", "target RPE", "intended effort", "effort target" (line 35), "target effort" (line 176), "intended effort target" (line 166) |
| Load | "load" and "weight" (line 45 "weight and repetitions"; line 128 the "Weight" column; line 89 "actual load") |
| Mode | "Spreadsheet mode", "spreadsheet experience", "view" (lines 333, 356) |
| Completion | "logged set" vs. "completed set" |
| The actor | "PixelGrind proposes" (line 37), "the engine" (line 186), "System behavior" (line 83) |
| Reassessment after a set | "dynamic reassessment" (line 157), "set-to-set" (line 201), "subsequent-set suggestion" (line 89), "after-set suggestions" (line 359) |

*   **Rewrite:** add each concept to the section 3 table with one chosen term, and replace the synonyms throughout. Suggested terms:
    *   Recommendation (UI label: "Suggested")
    *   Working plan
    *   Target RPE
    *   Load (UI column label: "Weight")
    *   Spreadsheet mode
    *   Logged set
    *   Recommendation engine
    *   Dynamic reassessment

### Y5. Major. The descriptions of the history window disagree

*   **Where:** lines 29, 165, 194, 215, 224-225, 277, 360.
*   **Problem:** the window appears as:
    *   "previous workout plus last 3-5 sessions" (line 29)
    *   "recent 3-5 comparable sessions" (line 165)
    *   "Last 2-3 workouts" (line 224)
    *   "Older sessions within 3-5 window" (line 225)

    It's unclear whether the previous workout counts inside the 3-5, and whether "workout" and "session" mean the same thing. Line 224 creates a second window that's never introduced.
*   **Rewrite:**
    *   Define the window once, in section 8: "History window: the previous comparable session (S-1) plus the next 2-4 earlier comparable sessions, for 3-5 sessions in total; the exact count is open (section 16)."
    *   Refer to "the history window" everywhere else, and use "session" only.

### Y6. Major. The product name conflicts with the stated current name

*   **Where:** line 1, lines 14-380, and every figure; the conversion note at line 4.
*   **Problem:**
    *   The note says "the product is now named PixelLift", but the title, the body (about 15 uses), the closing line (380) and every figure say PixelGrind.
    *   A new reader can't tell which is right.
    *   References such as "existing PixelGrind architecture" (line 233) and "PixelGrind sequence rules" (line 260) may point to things that have since been renamed.
*   **Rewrite:** before adopting the document, replace PixelGrind with PixelLift in the text and figures. Or add a visible line under the title, not only an HTML comment: "PixelGrind is the former name of PixelLift; text is unchanged from the source PDF."

### Y7. Major. The rule in 7.2 can be read two ways

*   **Where:** line 203.
*   **Problem:**
    *   In "a lower-than-target RPE may justify maintaining the plan or a cautious adjustment only when the program permits it", the scope of "only when the program permits it" is unclear. Maintaining the plan isn't an adjustment and needs no permission.
    *   "Can trigger", "may justify", "cautious" and "normal fatigue" aren't defined.
*   **Rewrite:** "If actual RPE exceeds target RPE, the engine MAY suggest a lower load or fewer reps for the next eligible set. If actual RPE is below target RPE, the engine keeps the working plan by default and MAY suggest an increase only within the programmed rep range and load bounds. A rise in RPE across later sets that stays within [threshold, open in section 16] MUST NOT trigger a suggestion."

### Y8. Major. An acceptance criterion contradicts the compact overview

*   **Where:** line 285.
*   **Problem:**
    *   "No exercise data is hidden from the overview" can't be tested, and it conflicts with section 5, where the overview is compact and set-level data appears only when expanded.
    *   The overview mockup shows "4 / 20 sets" but only 12 sets across four rows, which suggests some rows are already off screen.
*   **Rewrite:** "Every exercise in the session appears as one overview row showing sets logged / total, the current suggestion, and status; the overview scrolls if rows exceed the screen."

### Y9. Major. The role of RIR is inconsistent

*   **Where:** lines 35, 73, 79, 176, AT-09 (line 274).
*   **Problem:**
    *   RIR is called an "optional ... explanation" (line 35) and an "explanatory companion" (line 73).
    *   AT-09 says "Capture actual set RPE and optional RIR", which makes RIR an input.
    *   The 5.2 table (line 130) and the data model (lines 240-241) have no RIR field.
*   **Rewrite:** pick one.
    *   **RIR is display-only:** AT-09 becomes "Capture actual set RPE; show the approximate RIR equivalent as help text."
    *   **RIR is captured:** add it to the RPE column (line 130) and to WorkoutSet and SetDraft (lines 240-241).

### Y10. Nit. A marketing tagline in an engineering spec

*   **Where:** line 14, "Product thesis: Your program gives you a direction. Your daily performance determines how you get there."
*   **Problem:** it's a tagline, and it repeats the summary.
*   **Rewrite:** drop it, or replace it with "Adaptive Training adjusts daily load and reps within the imported program, using effort and performance data, with user approval."

### Y11. Nit. Buzzwords and quality words

| Line | Current | Rewrite |
| :--- | :--- | :--- |
| 360 | "M5 — History intelligence" | "M5 — Recency-weighted history" |
| 19 | "safe persistence" | "draft and log persistence" |
| 47 | "trustworthy historical record" | "a historical record that later recommendations never overwrite" |
| 66 | "robust resume and undo" | "resume and undo" |
| 66 | "when hands are busy" (informal) | "when the user is mid-set" |

### Y12. Nit. Vague qualifiers in requirements that don't gate a release

Each needs a value, a reference, or removal:

| Line | Phrase | Suggested fix |
| :--- | :--- | :--- |
| 44 | "efficient" | |
| 118 | "Provide clear progress and current workout context" | "Show sets logged / total sets and the workout name." |
| 141, 329 | "practical touch target", "large, stable touch targets" | Give a size (for example the platform's minimum hit target), stated once |
| 142 | "clear way" | |
| 250 | "clear and predictable save model" | State the model, for example "save on every field change" |
| 251 | "sufficiently" | State what's stored: input snapshot, output, algorithm version |
| 260 | "when safe and feasible" | |
| 176 | "where appropriate" | |
| 157 | "when useful" | |
| 255 | "where applicable" | |
| 131 | "where supported" | |
| 330 | "minimal taps" | |
| 326 | "clear hierarchy" | |
| 319 | "clearly disclose" | |
| 194, 197 | "strong influence", "conservative steps" | Point to section 16 as open values |

### Y13. Nit. Repeated rules

*   **Where:** lines 141 and 329 repeat the touch-target rule. Lines 327-328 say the same thing twice ("text labels as well as color" / "Do not rely on color alone").
*   **Rewrite:** merge each pair into one bullet in section 13.

### Y14. Nit. The RPE/RIR guide repeats its caveat

*   **Where:** line 79.
*   **Problem:**
    *   The approximation is stated three times: in the heading, with ≈, and in "This relationship is approximate".
    *   "PixelGrind should not imply that every user can estimate RIR precisely" gives the reader no decision.
*   **Rewrite:** "RIR equivalents depend on exercise, experience, and reporting accuracy. Label RIR values as estimates in the UI; never require RIR input." Drop the separate "This relationship is approximate" sentence.

### Y15. Nit. A hedge word

*   **Where:** line 73, "not as a perfectly interchangeable measurement".
*   **Rewrite:** "not as an equivalent measurement".

### Y16. Nit. The figure disclaimer is repeated, and "e1RM" is undefined

*   **Where:** lines 148, 186 and 219 repeat the disclaimer from line 21 that the figures are illustrative.
*   **Rewrite:**
    *   Keep line 21.
    *   Line 148 only needs "The 135 lb to 125 lb change is an example, not a rule."
    *   Drop "deliberately" from line 186.
    *   Line 219 uses "e1RM" without defining it: define it as "estimated one-rep max", or drop it.

### Y17. Nit. "Agreed" has no source

*   **Where:** line 21 ("translates the agreed product decisions") and line 25 ("Agreed direction").
*   **Problem:** there's no source for the agreement.
*   **Rewrite:** "translates the product decisions recorded on [date, meeting or doc link]", or drop "agreed".

### Y18. Nit. A non-goal that says nothing

*   **Where:** line 56, "Automatically increasing training volume or load solely because the user feels strong".
*   **Problem:** line 199 already bans automatic changes, so "automatically" makes this line say nothing new.
*   **Rewrite:** "Suggesting a load or volume increase based on readiness alone."

### Y19. Nit. A heading uses a loaded word

*   **Where:** line 190, "Suggested decision policy".
*   **Problem:** "suggested" is one of the doc's own terms, and the bullets beneath it say "never" and "required".
*   **Rewrite:** "Decision policy".

### Y20. Nit. The content of the pain message is undefined

*   **Where:** line 207.
*   **Problem:** "as appropriate" and "when needed" leave the message content undefined.
*   **Rewrite:** "Show a fixed caution message (copy owned by [role]) that recommends stopping the exercise and consulting a qualified professional if pain persists."
*   **Outside the style remit:** nothing in the spec says how pain is reported.

### Y21. Nit. An undefined safety phrase in the edge-case table

*   **Where:** line 318, "Round only to a valid increment and explain; never exceed safe constraints".
*   **Problem:** "safe constraints" is undefined, and the scenario name "Equipment increment unavailable" is ambiguous.
*   **Rewrite:** "Suggested load not achievable with configured increments | Round down to the nearest valid increment and state the rounding."

### Y22. Nit. Judgment words in the metrics

*   **Where:** lines 343 and 346.
*   **Problem:** "high rate may signal poor logic or poor explanation" (line 343) is a judgment. "While phone-down behavior is simulated" (line 346) doesn't state the test condition.
*   **Rewrite:** line 343: "a high rate may indicate a recommendation-rule or rationale-copy problem; review the captured reasons." For line 346, state the test condition.

### Y23. Nit. Slashes used as "and" or "or" hide the meaning

*   **Where:** "confidence/limitations" (line 87), "algorithm/version" (line 180), "focus/resume" (line 298), "edit/reject" (line 343).
*   **Rewrite:** use "and" or "or" wherever a slash is ambiguous; for line 180, "algorithm identifier and version".

### Y24. Nit. Undefined references and labels

*   **Where:** "existing PixelGrind architecture and migration strategy" (line 233), "existing PixelGrind sequence rules" (line 260), "voided" (line 131), P0/P1/P2 (lines 264-279).
*   **Rewrite:**
    *   Link the architecture and sequence-rule documents.
    *   Define "voided" in section 3.
    *   Add a one-line priority key above the section 10 table.

**Figures that don't match the text** (from the background figures; for the content reviewers):
*   The daily effort mockup has no skip control (lines 97, 105, AT-06).
*   The recommendation mockup has no Reject button.
*   The spreadsheet overview mockup doesn't mark values as original, suggested or user-edited (line 117).
*   The decision tree has three branches under a yes/no node, and the third ("User decides; never silently overwrite") has no label.
