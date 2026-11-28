# Stage 8: Intermediate Zoom Out report

*   **Target:** `docs/PR Progression/pr_progression_prd.md`, lines 1-291. It hasn't changed since Stage 5.
*   **Reviewer:** `egm-zoom-out`, using `zoom-out-standard.md`.
*   **What it read:** the Stage 5, 6 and 7 reports, plus the background files.
*   **Scope limit:** it ran no new code searches. The beat-rule citations come from Stage 5. The orchestrating agent re-checked them on 2026-11-28:
    *   `pixellift_rpg_concepts.md:304` (OQ-BEAT)
    *   `:308` (OQ-NEW-BEST)
    *   `:231`, `:234`, `:235`, `:241` (non-goals, and the 1RM rejection)
    *   `epic1_import_and_offline_logging.md:1193`

**Verdict: not ready. Re-scope and split before revising. Don't apply the Stage 6 and 7 fixes to this document.**
*   Most of those fixes add text, and most of that text specifies things a v0 shouldn't contain.
*   Cutting to the v0 below first removes well over half of the 105 raw findings.
*   The Adaptive Training review went the same way (A1). It ended in a new, small design, with the converted PRD kept as source material only.

**Counts:** 3 Blocker, 9 Major, 3 Nit.

---

## Recommended minimal v0

This assumes the author picks Stage 5 option Z2(a): the PR feature is the beat rule's "best ever" tier.

1.  **One pure function in `Domain/`, with no storage.**
    *   It computes each exercise's best-ever records from the diary on every read, like `XPPreview` and the effort-aware Q6 rule.
    *   There are no PR events, new event types, schema change or backfill. G9 holds trivially, and the backup contract is unchanged.
    *   Corrections, voids and Undo recompute automatically.
2.  **The record definition is beat's, not a new one.**
    *   Use beat's "best ever" tier and its comparison: a canonical unit, within 0.5 kg.
    *   Weight at or above the best, plus more reps, covers both "weight PR" and "rep-at-load PR".
    *   No volume, no e1RM.
3.  **Comparable means the same exercise name** (the `lastTime` key), stated as a known limit.
4.  **Eligibility in one sentence:** `status == done`, not voided, `setKind != warmup`, and load and reps aren't nil.
    *   The first logged performance of an exercise sets the reference, and isn't itself a record.
    *   Bodyweight and blank-load sets are excluded.
5.  **Where records appear:**
    *   Beats after Finish, per OQ-NEW-BEST.
    *   One record list per exercise (Mockup 3), reached from History or the exercise row.
    *   No mid-workout notification, no dashboard, no trophies.
6.  **Recommendations:** one line: "Suggestions: see `effort_aware_set_suggestions.md`; records are not an input." Delete section 6, the adaptive half of section 9, Mockups 2 and 5, the P0 item at line 251, the P1 item at line 252, and AC 7-8.
7.  **Ships after the M5 gate** (about 2026-12-08).

**Optional, for the author:** a "Best: 140 × 8" suffix on the existing "From last time" line (Stage 5 Z12 option b). It's information, not celebration, but it does touch the logging screen, so check it against OQ-NEW-BEST.

---

## Findings

### Z8-1. Blocker. Re-scope and split before any revision

*   **Where:** the whole document, concentrated in sections 6, 9, 10 and 12-14.
*   **Problem:** two features are bundled: PR recognition, and a recommendation engine.
    *   The recommendation half is already owned by the approved effort-aware design, which rejected most of its inputs: weighting, readiness, prescribed loads, increments.
    *   Applying the Alternatives (D1/S1), Risks (D2/S2), Architecture (S4), NFR (D11) and IDs and decision log (S7/S8) to this document would formalize scope that should be deleted.
*   **Why it matters:** every added fix makes the PRD longer, and makes it harder to see that half of it is decided elsewhere. Same failure as Adaptive A1.
*   **Direction:**
    *   Keep the converted PRD as source material only.
    *   Delete the recommendation half and leave a pointer to the effort-aware design; it needs no document of its own. Feeding records into suggestions becomes a candidate input at that design's v1 gate.
    *   Write the PR half as a new, short design in the repo format, sized to the v0 above. Or fold it into the PixelLift design as the beat "best ever" deliverable.

### Z8-2. Blocker. The problem statement comes first, because it decides whether a v0 before the game skin exists at all

*   **Where:** section 1 (lines 20-24), section 2 (lines 26-42). Earlier findings Z1, D5, S3.
*   **Problem:** every stage flagged the missing problem statement, and at this altitude it matters more than any missing section.
    *   Records are already planned in PixelLift: "New records (the beat tiers) come later with the PixelLift game skin" (Epic 1, line 1193).
    *   Without evidence of a present need (for example M5 real-use notes), the right v0 may be "nothing new; wait for the game skin".
*   **Why it matters:** the standard's first check fails, and no cut or keep decision can be justified without it.
*   **Direction:**
    *   State the current behavior: the app shows no records today.
    *   State the observed need, the evidence, and one measure computable from an exported diary.
    *   Say why this can't wait for PixelLift R0b.
    *   Settle this first, then Z8-3.

### Z8-3. Blocker. The beat-vs-PR decision (Stage 5 Z2) gates every other choice

*   **Where:** 4.1, 4.3, Mockup 1, section 12 P2, section 15, AC 12.
*   **Problem:**
    *   The Stage 6 and 7 fixes assume the PRD's own record model is kept: Y7's notification styles, C3's per-set vs. per-session timing, D8's "pick Epley", C8's frontier.
    *   Stage 5 showed that model competes with the decided beat rules (OQ-BEAT, OQ-NEW-BEST). The later stages never engaged with that, because they read without that context.
*   **Why it matters:**
    *   If the author picks (a), "PR = beat's best-ever tier", most detection-rule findings close by citation.
    *   If the author picks (b), "replace beat", a Supersedes section is required, and an in-workout notification must be reconciled with the XP receipt.
*   **Direction:**
    *   Get the author's answer to Z2 before revising. Recommended: (a).
    *   **Open point:** beat compares by set position, but Mockup 3 is per exercise. Decide in one sentence how the per-exercise list comes from beat's key, for example the heaviest best-ever across positions. Don't create a second key.

### Z8-4. Major. Keep these proposals, but size them to v0

*   **Where:** Stage 7 D1/S1, D2/S2, S4, D11, S9; Stage 5 Z7, Z8, C1, C4; Stage 6 P3, P9.
*   **Problem:** these are required, by the standard or for correctness, but they're written for the full PRD.
*   **Direction:** write each at the sibling design's size:
    *   **Alternatives, 3-4 rows:**
        *   stored PR events vs. a projection; the projection wins (C1, D3)
        *   beat's best-ever only vs. four categories
        *   a record list vs. a dashboard
        *   a "Best" suffix on the "From last time" line vs. no change to the logging screen
    *   **Risks, at most 4 rows:**
        *   a false record from a unit mistake or a typo. Mitigation: canonical unit plus tolerance; Correct in History recomputes.
        *   a record disappearing after a correction. Accepted; the principle is restated, per Z3.
        *   records nudging lifters toward max attempts. Mitigation: no celebration mid-workout, and no rewards.
        *   recompute cost over a long history. Mitigation: measure with the reload signpost; add no cache until measured.

        Backup, rollback and schema rows are "none": nothing new is stored.
    *   **Architecture:** a parts table like the effort-aware "Overview of the parts":
        *   one pure file in `Domain/`, with its inputs (diary projections, unit)
        *   one list view
        *   the after-Finish summary
        *   diary schema: no change
    *   **NFR:** four lines copied from the sibling: offline, the reload signpost, VoiceOver and Dynamic Type on the list, no weights in the system log.
    *   **Rules:**
        *   the eligibility sentence (P3, Y3)
        *   the first-performance rule (C4, P9)
        *   a canonical unit within 0.5 kg (Z8, D8 units)
    *   **Builds on / Supersedes:** a header line plus a table (S9). Under (a), it's probably empty or one row.

### Z8-5. Major. The typo-check card over-builds v0

*   **Where:** Stage 5 C2, against 4.3 and Mockup 1.
*   **Problem:** it adds a jump threshold that needs tuning, a new card state, and an interruption on the logging screen, where beat and OQ-NEW-BEST put nothing.
*   **Why it matters:** under the projection a typo heals itself: Correct in History fixes the set, and the record recomputes. The card defends against a failure mode of stored events, which v0 doesn't have.
*   **Direction:** drop it, and record it as one Risks row. Revisit only if exported diaries show records caused by typos in real use.

### Z8-6. Major. The rep-max frontier and "pick the e1RM formula now" drift from the decided rule

*   **Where:** Stage 5 C8, Stage 7 D8 ("pick Epley, reps 1-10"), P20, Y6 (line 66).
*   **Problem:**
    *   The frontier is a new record model, with new vocabulary ("best 8-rep load") and more rows to display: a third definition of "record", competing with beat's.
    *   Choosing an e1RM formula reopens a rejected item (`pixellift_rpg_concepts.md:241`, "unreliable at 12-15 reps"; an Epic 1 non-goal).
*   **Why it matters:** both add design surface and test fixtures, for value nobody has shown.
*   **Direction:**
    *   Adopt beat's comparison and tolerance, which also settles P6 (the same-load rule).
    *   Cut e1RM and volume from v0. Cutting volume removes C3, P4 and P5 entirely.
    *   The frontier can return as an Alternatives row: considered, and rejected for v0 because it competes with beat.

### Z8-7. Major. Per-category notification styles, the Undo lifecycle and notification accessibility exist only because of the mid-workout notification

*   **Where:**
    *   Stage 7: Y7 (per-category styles), D9 (the Undo hold and retraction), Y18, Y20 and Y21 (Mockup 1 wording), D11 (accessibility)
    *   Stage 5: C9 (the Undo hold)
    *   4.3, Mockup 1, AC 12
*   **Problem:** each fix polishes a component that contradicts OQ-NEW-BEST ("nothing on the logging screen"). That component also creates its own failure modes: celebrating during the Undo hold, three notifications for one set, and retraction design.
*   **Why it matters:** about eight findings disappear with one cut. Keeping the notification reverses a decided design, and would need a Supersedes reason.
*   **Direction:** v0 shows records only after Finish and in the record list. If in-workout feedback is wanted later, write it as a separate superseding change, with evidence. Only then do D9's commit and Undo rules apply.

### Z8-8. Major. Defining the starting-load check, baseline, readiness, "successful" and "sensible increments" is work that would be written, then deleted

*   **Where:**
    *   Stage 7: Y8, D6, Y10, Y22, Y23
    *   Stage 6: P8, P10, P12, P13
    *   The PRD: 6.1-6.3, section 10 (line 231), section 11 (line 242), AC 7-8
*   **Problem:** these specify parts of the recommendation half, which the effort-aware design already settles:
    *   the starting point is last time's weight, or blank
    *   one fixed step
    *   readiness is gated to v1
    *   nothing is weighted

    The import branch also needs prescribed loads, which are a recorded non-goal (`epic1...:951`).
*   **Why it matters:** defining them legitimizes a second suggestion spec, and reopens the data gate (the Adaptive A1/A7 pattern).
*   **Direction:** cut them all along with section 6 (Z8-1). Don't write a "starting-load check" term.

### Z8-9. Major. The exercise-identity schema is speculative

*   **Where:** section 3 (line 48), 4.2 (line 72), section 10 (line 229), section 11 (line 241), AC 10, section 14 (line 282). Earlier findings: the deferred half of D7, C6 (stable IDs, a mapping UI), P7, S7 (the rename criterion).
*   **Problem:**
    *   It calls for variation, equipment and machine-model data, explicit mapping, and stable IDs that survive renames.
    *   The app keys history by name, exercise aliases are an Epic 1 non-goal ("names stay exactly as the coach wrote them"), and the effort-aware design defers comparability checks (line 62).
*   **Why it matters:** it's the PRD's largest component (a schema, a mapping UI, a migration under G9), and the core value doesn't need it.
*   **Direction:**
    *   Comparable means the same name. That keeps C6's point that the name carries the variation, without the IDs.
    *   Delete line 241 (renames), the mapping at line 229, and AC 10, and note the known limit.
    *   Open an identity design only after a real collision.

### Z8-10. Major. For process, use the repo's existing pattern, not new machinery

*   **Where:** Stage 7: S7 (requirement IDs PR-1, REC-1, LC-1, and full traceability), D10, S8 (a decision log with owner and status), Y1 and S10 (MUST/SHOULD/MAY), S10 (nine new glossary terms), S11 (a metadata block).
*   **Problem:**
    *   These are sized for the 15-section PRD.
    *   After the cut, most glossary terms no longer appear: baseline, readiness, volume, e1RM, projection, effort/RPE.
    *   Most "open decisions" become citations.
*   **Why it matters:** the apparatus would outweigh the v0 content, and the sibling design already has a pattern that works:
    *   goals G1-Gn, each with a "Check:" line
    *   a "Decisions this plan is built on" table that cites `review_answers.md`
    *   "Open Questions: None" (or the one or two that remain)
    *   a short Terms list
    *   a front-matter bullet header
*   **Direction:** copy the sibling's structure. No separate ID scheme, no owner and status log, and no MUST/SHOULD convention. Define only "record", "eligible set" and "comparable".

### Z8-11. Major. The Architecture and Risks proposals mustn't design the stored-event model "just in case"

*   **Where:**
    *   D3's fallback: "If stored events are kept instead, define the retraction states, the cascade rule…"
    *   S4: the data model for a PR event, duplicate-proof keys, and the write and recalculation paths
    *   D2's risk rows on rollback, backup, and recompute cascades
*   **Problem:** each of these is a cost of storing PR events. Specifying them in parallel keeps a dead-end option alive, and doubles the architecture section.
*   **Why it matters:** under the projection none of them exists:
    *   no write path
    *   no duplicate-proof key (AC 11 holds by construction)
    *   no cascade and no backfill
    *   no schema or backup change
*   **Direction:**
    *   Decide on the projection in the Alternatives table.
    *   Restate the principle (lines 16, 289): "no valid logged set loses its record; corrected data changes the record" (Z3, C1, Y5).
    *   Write the architecture for the projection only.

### Z8-12. Major. The record rule risks being built twice: Swift now, Rust later

*   **Where:** section 9 (line 219); Stage 5 Z11.
*   **Problem:** the beat scorer is planned in Rust `core` (`score_diary`). A Swift `Domain/` record function shipped first becomes throwaway code, or a second definition that drifts. That's the "competing calculations" the PRD itself forbids (line 180).
*   **Why it matters:** "best ever" would exist in two languages, and the XP receipt and the record list could disagree.
*   **Direction:** state one of:
    *   v0 waits, and is built once in `core` with R0b, or
    *   v0 is a deliberately tiny Swift function, with a plan for it to be replaced by core's beat scorer. Both share one fixture diary as their agreement test.

    Either way it ships after the M5 gate, because `core/` and `Storage/` are frozen.

### Z8-13. Nit. Storing a local log date (C10, D14) adds a diary field for an edge case

*   **Where:** section 7 (line 141), section 8 (line 176).
*   **Problem:** storing and showing the local date at logging time may need a new diary field, which brings in the G9 additive-field rules, for a travel edge case.
*   **Direction:** show dates the way History does today, and record the travel edge as a known limit. If "this week" is ever needed, reuse `WeekStats.weekInterval`.

### Z8-14. Nit. The shared eligibility rule (C5) should reuse the existing filter, not become a new module

*   **Where:** Stage 5 C5; section 11 (line 237).
*   **Problem:** "extract one shared eligibility rule that both consumers call" risks a speculative shared abstraction. Today the suggestion side uses `lastTime`, which already excludes warm-ups and voided sets.
*   **Direction:** state that the record function applies the same filter `lastTime` applies, and cite it. Extract a shared rule only when a second caller actually needs it.

### Z8-15. Nit. The dashboard stays cut, so its fixes are moot

*   **Where:** section 8, Mockup 4, AC 6. Earlier findings: P16, Y27, D15 ("accurately"), S7 (the filters criterion).
*   **Problem:** these fixes define totals, filters and week boundaries for a screen v0 doesn't have.
*   **Direction:** keep the Stage 5 Z9 cut. Replace AC 6 with "the record list equals the projection recomputed from the exported diary" (one fixture test).

---

## Summary: what to keep, shrink or drop

**Needed, at the sibling design's size:**
*   the problem statement
*   the beat decision (Z2)
*   Alternatives (3-4 rows) and Risks (at most 4 rows)
*   an architecture parts table, with no schema change
*   NFR (4 lines)
*   the eligibility sentence and the first-performance rule
*   beat's unit tolerance
*   Builds on and Supersedes
*   the rename to PixelLift
*   explicit sequencing after the M5 gate

**Over-build, or drifting from the root problem:**
*   the typo-check card (C2)
*   the rep-max frontier (C8)
*   choosing an e1RM formula (D8)
*   per-category notification styles (Y7)
*   the Undo and notification lifecycle (C9/D9), which goes away with the notification
*   definitions for the starting-load check, baseline, readiness and increments (Y8, P8, P10, P12, Y10)
*   the identity schema and stable IDs (the deferred half of D7, C6, P7)
*   the PR-event data model and its retraction states (S4, D3's fallback)
*   the requirement-ID scheme (S7), and the owner and status decision log (S8)
*   the MUST/SHOULD convention (Y1), and the expanded glossary (S10)
*   a local-date diary field (C10)
*   the dashboard definitions (Y27, P16)

**Split:** recommendations go to the effort-aware design, as a pointer only. PR recognition becomes a new short design, or part of the PixelLift beat deliverable.
