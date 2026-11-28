# Stage 5: Initial Zoom Out report

*   **Target:** `docs/PR Progression/pr_progression_prd.md`, lines 1-291, converted from `PixelGrind_PR_Performance_Progression_PRD.pdf`.
*   **Reviewers:**
    *   `egm-zoom-out`, using `zoom-out-standard.md`. It also read `README.md`, `pixellift_rpg_concepts.md`, `epic1_import_and_offline_logging.md`, `glance_log_put_down.md`, `Storage/Events.swift`, `Storage/EventStore.swift`, and `Domain/{Units,WeekStats,XPPreview}.swift`.
    *   `egm-inventive-catalyst`.
*   **Background given:** `docs/designs/effort_aware_set_suggestions.md` and `docs/reviews/adaptive_training/consolidated_review_report.md`.

**Verdict (Zoom Out): not ready. Re-scope before revising.** It's clear what the PRD wants to build, but not why it's needed, and it was written without the codebase in view. It fails the same way the Adaptive Training PRD did:
*   It conflicts with PixelLift's decided "beat" design, which is already a record system.
*   It rebuilds what exists: the diary already is the "canonical history".
*   It re-specifies the recommendation engine that the approved effort-aware design already scoped.
*   It silently reverses recorded non-goals: prescribed loads, 1RM, game elements on the logging screen, and exercise identity.

---

## Part A: Zoom Out findings (4 Blocker, 8 Major, 4 Nit)

### Z1. Blocker. No problem statement, evidence, or "why now"

*   **Where:** section 1 (lines 20-24), section 2 (lines 26-42).
*   **Problem:**
    *   There are goals, but no observed pain. It doesn't say who misses PRs today, or what they do instead.
    *   It doesn't say why this is needed before the PixelLift layers, which already plan records.
    *   Epic 1 lists PR detection as a non-goal (`epic1_import_and_offline_logging.md:116, :1120`).
    *   The author's program prescribes no loads (`pixellift_rpg_concepts.md:241`).
*   **Why it matters:** the standard's first check fails without both the "what" and the "why", and without the why no scope can be justified.
*   **Direction:** state the current behavior, the need and the evidence (likely from the M5 real-use log), before anything else. This is the same as Adaptive review action A2.

### Z2. Blocker. It duplicates and contradicts the decided PixelLift "beat" design without mentioning it

*   **Where:** 4.1 (lines 57-68), 4.3 (lines 76-78), Mockup 1 (lines 82-99), section 12 P2 (line 254), section 15 (line 287), AC 12 (line 271).
*   **Problem:** `pixellift_rpg_concepts.md` already decides a record system:
    *   **OQ-BEAT (`:304`, `:106`):** three tiers: last time, 6-week best, best ever ("new record"). It compares the same set position by exact kg, within 0.5 kg. Timed sets compare by duration.
    *   **OQ-NEW-BEST (`:308`):** "nothing on the logging screen". Beats appear only in the XP receipt after Finish.
    *   **Non-goals (`:231`, `:234`, `:235`):** game elements on the NOW logging screen, unlocks beyond class silhouettes, and 1RM-based XP.
    *   **Epic 1 (`epic1_import_and_offline_logging.md:1193`):** "New records (the beat tiers) come later with the PixelLift game skin."

    The PRD instead defines four different categories keyed by exercise identity rather than set position, shows a notification mid-workout, and adds trophies and character unlocks.
*   **Why it matters:** the app would have two competing definitions of "a record", which is exactly the "separate competing calculations" the PRD warns against (line 180). The XP receipt and the PR notification would disagree about the same set.
*   **Direction:** decide one of:
    *   **(a)** the PR feature is the beat rule's "best ever" tier, shown outside the game skin, or
    *   **(b)** the PR feature replaces OQ-BEAT and OQ-NEW-BEST.

    Either way, add a Supersedes section that cites those lines with the new reason, and define one record function that both the XP scorer and the PR screens call.

### Z3. Blocker. It invents a parallel "performance history" and stored "PR events" beside the append-only diary

*   **Where:** section 3 (lines 48-52), section 7 (line 139), section 9 (lines 180-204), section 10 (lines 223-231), section 11 (line 240), section 12 P0 (lines 248-250), AC 5, 9 and 11.
*   **Problem:** everything the PRD asks of a new store already exists:

| PRD asks for | Already in the app |
| :--- | :--- |
| History and audit trail | The append-only diary. Corrections and voids are events: `SetCorrected` and `SetVoided` (`Storage/Events.swift:82-96`) |
| Recalculation | Projections are rebuilt by replay (`EventStore.rebuild`, `EventStore.swift:195`). `SetView` carries the current values after corrections, plus a `voided` flag |
| Idempotency (section 11, line 240; AC 11) | `SetProgress.shouldWrite`, and event IDs generated on the phone |

    *   Storing XP or derived game data in the diary was explicitly rejected (`pixellift_rpg_concepts.md:228`, `:243`): "corrections need compensating events, rebalancing becomes impossible, and it costs a migration".
    *   The approved effort-aware design set the precedent of no new storage: its suggestions are a pure function of the diary (Q6).
    *   The PRD also contradicts itself. Section 7 says a PR event is immutable and never changed; section 10 says to recompute PR categories after a correction. Correct the 410 lb set to 400, and the "permanent" PR event is now false.
*   **Why it matters:** a second store means a migration and new event types. That breaks G9 (the previous build must read the diary), and `Storage/` is frozen until the M5 gate. It also creates a conflict between recomputing and permanence that has no clean answer.
*   **Direction:**
    *   Make PR history a pure, deterministic projection over the diary, like `XPPreview` ("calculated from the diary every time, never stored").
    *   "No achievement is lost" then means "no valid logged set loses its record status". Corrections change history honestly, matching the decided OQ-RULES-CHANGE (`pixellift_rpg_concepts.md:302`).
    *   The author should decide this one trade-off explicitly.

### Z4. Blocker. It bundles a recommendation engine that an approved design already scoped, and reverses that design's decisions

*   **Where:** section 1 (line 22), section 2 (lines 32-34), section 6 (lines 101-135), Mockup 2 (lines 119-135), section 9 (lines 189-204), section 11 (line 242), section 12 P0 (line 251) and P1 (line 252), AC 7-8, section 14 (line 279).
*   **Problem:** sections 6 and 9 re-specify progression with these inputs:
    *   recency-weighted history over several sessions
    *   readiness
    *   prescribed loads from imported programs
    *   a "conservative starting-load assessment"
    *   equipment increments

    The approved `effort_aware_set_suggestions.md` already decided against most of these:
    *   weighted 3-5 session history and comparability checks are non-goals (line 62), and so are equipment increments as settings (line 63)
    *   imported programs carry no weights (its Supersedes table, line 77)
    *   prescribed loads are an Epic 1 non-goal (`epic1_import_and_offline_logging.md:104, :951`)

    Yet "Initial recommendations when no baseline exists" is P0. The existing `Suggestion` (last time's weight, or blank) already covers a first session, and the "starting-load assessment" is a new, undefined flow.
*   **Why it matters:** it's the engine the Adaptive review cut (A3, A10, A12, A13), back under a new title. It roughly doubles the scope and reopens settled decisions.
*   **Direction:**
    *   Cut section 6, the adaptive half of section 9, Mockup 2, the P0 item at line 251, the P1 item at line 252, and AC 7-8.
    *   Add one line: "Suggestions: see `effort_aware_set_suggestions.md`; PR data is not an input to it."
    *   Keep this PRD to PR recognition only.

### Z5. Major. The exercise-identity system is speculative

*   **Where:** section 3 (line 48), 4.2 (lines 70-74), section 10 (line 229), section 11 (line 241), AC 10, section 14 (line 282).
*   **Problem:**
    *   The PRD needs a normalized identity covering variation, equipment, one-sided vs. two-sided versions, machine model and grip, plus explicit mapping when a variation changes, and an identity that survives a rename.
    *   The app keys history by exercise name (`EventStore.lastTime`, line 269).
    *   Exercise databases and aliases are an Epic 1 non-goal (`epic1_import_and_offline_logging.md:109`: "Exercise names stay exactly as the coach wrote them").
    *   The effort-aware design defers comparability checks (line 62).
*   **Why it matters:** this is the biggest component in the PRD, and the core value doesn't need it. It would need a new schema, a mapping UI and a migration of existing history.
*   **Direction:**
    *   v0 compares by exercise name, the same key `lastTime` uses. Coach programs already name variants differently ("Smith squat" vs. "Barbell squat").
    *   Record "same name = comparable" as the rule, along with its known limit.
    *   Defer identity until a real collision is seen.

### Z6. Major. Four PR categories, and e1RM was already rejected

*   **Where:** the 4.1 table (lines 61-66), section 2 (line 30), AC 3-4, section 14 (lines 277, 281).
*   **Problem:**
    *   `pixellift_rpg_concepts.md:241` rejects estimated 1RM as "unreliable at 12-15 reps", and 1RM is an Epic 1 non-goal.
    *   Volume PRs are admitted to be noisy (line 78).
    *   Section 12 makes only weight and rep PRs P0 (line 249), yet AC 3 and 4 require volume and e1RM for release.
*   **Why it matters:** each category needs its own eligibility rules (a formula, a rep range, which sets count toward volume). That's more work, for value nobody has shown.
*   **Direction:**
    *   v0 ships weight PRs and rep-at-load PRs only.
    *   Drop e1RM; bringing it back is a reversal that needs its own justification.
    *   Defer volume.
    *   Align AC 1-4 with section 12.

### Z7. Major. The edge-case rules restate or ignore existing set state

*   **Where:** section 11 (lines 237-239), section 14 (line 280).
*   **Problem:**
    *   The diary already has `SetKind { prescribed, warmup, extra }` and `SetStatus { done, skipped }` (`Events.swift:6, :8`), a `voided` flag on `SetView`, and a nil `load` for a blank weight. `lastTime` already excludes warm-ups and voided sets.
    *   The PRD reopens the warm-up policy, and adds an "all-time load record policy" with no decision (line 237).
    *   It asks for a new way to represent partial reps (line 238).
    *   It wants separate rules for bodyweight, assisted and band exercises (line 239).
*   **Why it matters:** each open policy blocks the design, and none comes from an observed need.
*   **Direction:**
    *   One eligibility sentence built on the existing fields: "Eligible = `status == done`, not voided, `setKind != warmup`, non-nil load and reps."
    *   Any set without a load (bodyweight, assisted) is excluded from load PRs in v0.
    *   Close the decision at section 14 line 280, and drop the partial-reps item.

### Z8. Major. The unit handling restates `Units.swift` and misses the tolerance problem

*   **Where:** 4.2 (line 74), section 10 (line 230).
*   **Problem:**
    *   `Domain/Units.swift:3` already says "Stored values never change; only the display is converted", and `Weight.converted(to:)` rounds to the nearest 0.5.
    *   Beat compares within 0.5 kg (`pixellift_rpg_concepts.md:304`), but the PRD defines no tolerance.
    *   So a lifter who switches between lb and kg can get phantom weight PRs from rounding alone. For example, 100 kg is about 220.46 lb, which displays as 220.5.
*   **Why it matters:** false PRs undermine trust in the whole feature.
*   **Direction:** cite `Weight.converted`, compare in one canonical unit, and adopt the beat rule's 0.5 kg tolerance, so the two features agree.

### Z9. Major. The dashboard is speculative

*   **Where:** section 8 (lines 159-176), Mockup 4, section 12 P1 (line 253), AC 6.
*   **Problem:**
    *   It's a new destination with total counts, "new this week", filters by exercise, category and date, and separate tabs for current and all achievements.
    *   None of it rests on a stated need.
    *   "Local calendar week" (line 176) should reuse `WeekStats.weekInterval` (`Domain/WeekStats.swift:7, :20`, the local ISO week), but the PRD doesn't cite it.
*   **Why it matters:** a full new tab, for an audience of 1-5 people, whose counts and filters still need definitions (as line 176 itself admits).
*   **Direction:** v0 shows a per-exercise record list (Mockup 3), reached from History or the exercise row. Cut the dashboard, or defer it until the list is proven useful.

### Z10. Major. The pipeline couples unrelated parts and adds extra steps

*   **Where:** the section 9 diagram (lines 182-194), the loop (lines 198-204), Mockup 5 (lines 206-219).
*   **Problem:** the diagram chains WORKOUT LOG → HISTORY → PR ENGINE → ADAPTIVE ENGINE → NEXT SESSION, as if PR detection fed the suggestion. But none of the adaptive inputs (line 202) uses PR events.
*   **Why it matters:** the minimal data flow is two independent readers of the diary. A linear chain makes the suggestion engine depend on the record definitions for no reason.
*   **Direction:** replace the chain with "the diary → (record function) and (suggestion function), independently". Delete Mockup 5, which duplicates the diagram.

### Z11. Major. Where it lives, and when it ships, are undecided

*   **Where:** the whole document, especially section 9 (line 219, "Engineering may implement it through separate services/modules").
*   **Problem:**
    *   The PixelLift scorer is planned in Rust `core` (`score_diary`, `pixellift_rpg_concepts.md:161-165`), while `XPPreview` and the effort-aware rule live in Swift `Domain/`.
    *   The PRD also ignores the M5 freeze: `core/`, `ffi/`, `Storage/` and the writer files are frozen until about 2026-12-08 (`README.md:17`).
*   **Why it matters:** the "record" rule could get built twice, in two languages, and work started now would restart the gate clock.
*   **Direction:** put the record rule in one place, shared with the beat scorer: Swift `Domain/` now, moving to `core` when PixelLift R0b lands. State that everything ships after the M5 gate.

### Z12. Major. No Alternatives section; the simplest options aren't weighed

*   **Where:** the whole document.
*   **Problem:** simpler options exist, and none is considered:
    *   **(a)** Ship only beat's "best ever" tier, in the summary after Finish (already decided).
    *   **(b)** Add "Best: 140 × 8" to the existing "From last time" line: one pure lookup, and no new screen.
    *   **(c)** A per-exercise record list only.
*   **Why it matters:** the reader can't see why a four-category system with a dashboard is needed instead of (a) or (b).
*   **Direction:** add three alternatives with trade-offs. Recommended v0: (a) plus (c), as a pure function, with no new events, no dashboard and no recommendations.

### Z13. Nit. The old product name

*   **Where:** lines 1, 14, 22, 59, 87, 121, 146, 166, 209, 291.
*   **Problem:** "PixelGrind" appears throughout, including inside the mockups.
*   **Direction:** rename to PixelLift if the document is rewritten (as in Adaptive review A25).

### Z14. Nit. The terms don't match the codebase

*   **Where:** section 3 (lines 46-53).
*   **Problem:** "Performance event", "Baseline" and "Current PR" are defined as new concepts, but the codebase already has `SetLogged`, `SetView`, "Last time", and the status names done, skipped and voided.
*   **Direction:** reuse the existing terms, and define only what's new (PR category, record).

### Z15. Nit. The "open decisions" are mostly settled, and repeat earlier sections

*   **Where:** section 14 (lines 273-283).
*   **Problem:** every row already has a recommended default, and most repeat sections 4, 6 and 11.
*   **Direction:** record them as decisions, or keep only the ones genuinely open, which after this review are Z2 and Z3.

### Z16. Nit. "Future opportunities" expand the scope

*   **Where:** section 12 P2 (line 254), section 15 (line 287).
*   **Problem:** trophies and character unlocks appear in the priority table, which conflicts with the PixelLift non-goal "unlocks beyond class silhouettes" (`pixellift_rpg_concepts.md:235`).
*   **Direction:** remove them from the priority table, and leave at most one "later" pointer to the PixelLift design.

---

## Part B: Inventive Catalyst findings (7 Major, 3 Nit; advisory mode, so no Blockers)

Reviewer: `egm-inventive-catalyst`. It read the target plus the background files. The reviewer found real false compromises. F1 would rate as a Blocker in a non-advisory pass.

### C1. Major (would be a Blocker). PR events are stored as immutable, yet corrections must change them

*   **Where:** section 3 (line 51, "An immutable record"), section 7 (line 139), section 10 (lines 225-228), section 2 (line 35), section 9 step 4 (line 201), section 11 (line 240), section 14 (lines 281, 283), the principle (lines 16, 289), section 6.2 (line 113).
*   **False compromise:** PR events become a second immutable store that must be kept in step with the diary. That fails in four ways:
    *   **Voiding:** if a 410 lb set is voided, its PR event must go, or it's a "stale current PR" (line 228). Removing it breaks immutability (line 139).
    *   **Uncovered PRs:** voiding an earlier best can make a later set a PR that was never recorded, which an append-only PR log can't express.
    *   **Formula changes:** changing the e1RM formula (line 281) leaves stored events that no longer match.
    *   **Backfill:** the diary has existed since Epic 1, and its earlier sets have no PR events. That means either a backfill migration, or losing those achievements, which breaks line 16.
    *   Idempotency (line 240) and baseline storage (line 113) are problems only because PRs and baselines are stored at all.
*   **Proposed transform** (Inversion plus Cheap Dispensables):
    *   Don't store PR events or baselines. The PR timeline, the current records and the baseline become recomputable projections over the diary's valid sets.
    *   Immutability and audit then live where they already are: the append-only diary and its correction and void events. This is the same rule the approved design uses for suggestions (`effort_aware_set_suggestions.md` line 66, Q6).
    *   Backfill, duplicate PR events, formula consistency and stale records disappear by construction.
    *   Restate line 16 as "no valid achievement is lost; corrected data changes the record".
    *   Add a cached projection per exercise only if measurement shows recomputing is slow.
*   **Secondary liabilities:**
    *   A PR the user already saw celebrated can disappear after a correction, which may need a "record changed after correction" note.
    *   Recompute cost grows with each exercise's history.
    *   A formula change rewrites past e1RM PRs, so it needs a test fixture.
    *   There's no standalone audit table; the diary is the audit trail.

### C2. Major. The PR notification celebrates a typo instead of checking for one

*   **Where:** 4.1 (line 63), 4.3 (line 78), Mockup 1 (line 95), section 11 (line 235).
*   **Example:** you mean 135 and type 1350. The app celebrates a weight PR and makes 1350 the current best.
    *   Every real weight PR is hidden until someone corrects the set.
    *   Any recommendation that reads "best" values gets bad input.
    *   The document's only defense is a correction later.
*   **Proposed transform** (Blessing in Disguise): use the PR moment as a data-quality check.
    *   When a value jumps past the prior best by more than a plausible margin (more than N fixed steps, or more than X%), show a neutral "1,350 lb — is that right? Fix" card instead of the celebration.
    *   It counts as a PR once confirmed or left unchanged.
*   **Secondary liabilities:**
    *   Real large jumps (beginners, a new variation) occasionally get a prompt.
    *   The threshold needs tuning, which replaying exported diaries can do.
    *   One more card state.

### C3. Major. PR evaluation runs per set, but volume is a per-session category

*   **Where:** 4.1 (line 59, "After a set is saved…") vs line 65 ("Exercise-session volume"), 4.3 (line 78), line 68.
*   **False compromise:** "every meaningful improvement is recognized" and "avoid excessive celebration" conflict, and the document leaves it to "consider a restrained visual hierarchy". The structure itself creates the noise:
    *   Once session volume passes the prior best, every later set also exceeds it. A per-set check fires again each time, or needs a suppression rule that isn't stated.
    *   One heavy set can be a weight, rep and e1RM PR at once: three notifications.
    *   Volume PRs also appear when a program simply prescribes more sets, so a program change produces fake achievements. That contradicts the claim at line 235 that rotations are supported.
*   **Proposed transform** (Segmentation by when each category is decided):
    *   Set-level categories (weight, rep, e1RM) are checked at Log, merged into one card per set that shows the main category and lists the others.
    *   Session-level volume is decided once, when the exercise's sets are done or the session ends, and shown in a summary, not mid-set.
    *   Compare volume only across sessions with the same prescribed set count, or keep volume off the in-workout card.
*   **Secondary liabilities:**
    *   Volume recognition is delayed.
    *   "Exercise finished" needs a definition, including what happens to sets skipped or voided after that point.
    *   Layout rules for a card with a main category plus extras.

### C4. Major. With no history, every first set is a PR

*   **Where:** 4.1 (lines 63-66, "exceeds the prior best"), 6.2 (line 113), Mockup 4 (line 168).
*   **Problem:** "prior best" is undefined when there's no prior.
    *   If a first performance counts, the first week floods the lifter with PRs, and "Total PRs" (line 176) is inflated.
    *   If it doesn't count, the document never says so. Line 113 treats the first session as a baseline rather than evidence, but only for recommendations.
*   **Proposed transform** (Preliminary Action):
    *   The first comparable session of an exercise sets the reference, and PR detection starts from the next one.
    *   The same applies to any exercise that is new because of a split or remap (C6).
*   **Secondary liabilities:**
    *   Nothing is celebrated on day one, so explain it in the empty state.
    *   One more parameter.

### C5. Major. The pipeline puts the PR engine in front of the adaptive engine, and the real shared contract is missing

*   **Where:** section 9 (lines 180-194, 196-204, 219), section 11 (line 237), section 14 (line 280).
*   **False compromise:**
    *   The diagram puts PR detection between history and recommendations. That implies recommendations wait on PRs, and that PR evaluation sits on the save path (line 59). Recommendations need history, not PRs.
    *   "Competing calculations" (line 180) come from different filters, not different stores, and sharing a store doesn't prevent them.
    *   Line 237 itself creates two filters: warm-ups may count toward the all-time load record but not toward progression. That's the divergence section 9 forbids.
*   **Proposed transform** (Extraction plus Inversion):
    *   The PR projection and the suggestion rule are sibling read-only consumers of the diary. They run after the commit, never on the write path.
    *   Extract one shared eligibility rule: valid, not voided, working set, comparable identity, normalized unit. Both consumers call it.
    *   One warm-up policy is part of that rule, instead of a separate policy per category.
*   **Secondary liabilities:**
    *   Changing the shared rule affects PRs and suggestions together, so it needs fixture tests for both.
    *   Two consumers to measure for reload cost.

### C6. Major. Comparability needs per-set variation data the app doesn't record

*   **Where:** section 3 (line 48), 4.2 (line 72), section 10 (line 229), section 11 (line 241), section 14 (line 282).
*   **False compromise:**
    *   Correct comparison is assumed to need grip, stance, machine model and equipment on every logged set.
    *   The app keys history by exercise name and records no variation or equipment (`effort_aware_set_suggestions.md` line 62).
    *   Recording those at Log would slow glance-and-log.
    *   Line 241 also assumes a stable identity separate from the display name, which the app doesn't have.
*   **Proposed transform** (Inversion: every exercise is distinct by default):
    *   The name carries the variation: "Smith squat" and "Back squat" are different because the program names them differently.
    *   Never compare across exercises unless the lifter maps them explicitly (line 229 already allows this).
    *   No new data at Log. Give each exercise a stable ID before display renames (line 241) can be supported.
*   **Secondary liabilities:**
    *   History splits when a program renames an exercise, and each new name restarts the baseline (C4).
    *   A mapping or merge UI becomes a later need.
    *   Stable IDs are a change next to the diary, so they fall under G9.

### C7. Major. The recommendation half ties PRs to scope already cut or decided elsewhere

*   **Where:** section 1 (line 24), section 2 (lines 33-34), 6.1-6.3 (lines 101-135), section 12 (lines 248-252, P0 "Initial recommendations when no baseline exists"), section 13 criteria 7-8 (lines 266-267).
*   **False compromise:** PR recognition and recommendations are treated as one system, so PRs can't ship until the recommendation questions are settled. The approved effort-aware design already settles them differently:
    *   It uses last time only; recency weighting and comparability checks are non-goals (lines 62-63).
    *   Programs carry no weights (its Supersedes table, line 77), which contradicts 6.2's first source, "imported program prescription if it includes a load".
    *   The earlier review cut readiness and weighting (A10, A12).
*   **Proposed transform** (Segmentation):
    *   This document covers the PR projection only: detection, timeline, dashboard.
    *   Recommendations point to the approved design.
    *   The only coupling left is C5's shared eligibility rule.
    *   "Initial recommendations" leaves P0.
*   **Secondary liabilities:**
    *   Two documents must keep the eligibility and identity definitions in step.
    *   "Best ever" (PRs) and "last time" (suggestions) will sometimes tell different stories on one screen, so the labels must name the source.

### C8. Nit. Separate weight, rep and e1RM categories rely on exact "same load" matches and a formula that can never change

*   **Where:** 4.1 (lines 63-66), section 13 (lines 260-263), section 14 (line 281).
*   **Problem:**
    *   A rep PR "at the same load" needs an exact equality test. After unit conversion (100 kg is 220.46 lb) and plate rounding, exact equality is fragile.
    *   The e1RM category locks in one formula forever.
*   **Proposed transform** (Segmentation into a rep-max frontier):
    *   For each rep count r, keep the best load (the r-RM).
    *   A set is a PR if it beats the frontier at its rep count, compared "at or above", not by equality.
    *   A weight PR is the frontier's top load. A rep PR is more reps at a load at least as heavy.
    *   e1RM becomes an optional view computed from the frontier, so changing its formula changes no stored fact (this pairs with C1).
*   **Secondary liabilities:**
    *   "Best 8-rep load" is less familiar than "rep PR", so the wording needs care.
    *   More rows to display.

### C9. Nit. The PR notification fires while the set can still be undone

*   **Where:** 4.3 (line 78), Mockup 1 (lines 95-96), section 11 (line 236).
*   **Problem:** the Undo hold voids the just-logged set (`effort_aware_set_suggestions.md` lines 161, 174). A card at save time can say "Achievement saved" for a set undone seconds later.
*   **Proposed transform** (Beforehand Cushioning):
    *   Show the card at save time, and have Undo dismiss it.
    *   Or word the card as provisional until the hold ends.
    *   With C1, the timeline corrects itself.
*   **Secondary liabilities:** one more state change. Delaying the card until the hold ends would make the feedback feel late.

### C10. Nit. The display timezone can contradict the date the lift happened

*   **Where:** section 7 (line 141), section 8 (line 176).
*   **Problem:** line 141 asks for dates in the current timezone, and also forbids showing a PR on a different date than the logged set. After travel, a set logged at 23:00 shows as the next day, so both can't hold.
*   **Proposed transform** (Preliminary Action): show the local date recorded when the set was logged. Use the current zone only for "this week" windows.
*   **Secondary liabilities:**
    *   It may need a field the diary doesn't have, which brings in the G9 additive-field rules.
    *   "This week" and the timeline may disagree at week boundaries for travelers.

**Noticed outside its remit:**
*   Section 12 makes only weight and rep PRs P0, but acceptance criteria 3 and 4 (lines 262-263) require volume and e1RM PRs.
*   The name is still PixelGrind.
