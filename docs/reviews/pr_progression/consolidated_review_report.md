# PR & Performance Progression PRD: consolidated review report

*   **Target:** `docs/PR Progression/pr_progression_prd.md` (291 lines), converted from `PixelGrind_PR_Performance_Progression_PRD.pdf` on 2026-11-27.
*   **Mode:** consolidated, run without stopping. The document wasn't edited between stages.
*   **Background given to reviewers** (all stages except 6):
    *   `docs/designs/effort_aware_set_suggestions.md`
    *   `docs/reviews/adaptive_training/consolidated_review_report.md`
*   **Stages run:**

| Stage | Reviewers | Report |
| :--- | :--- | :--- |
| 5. Initial Zoom Out | Zoom Out, Inventive Catalyst | [zoom_out_report.md](zoom_out_report.md) (Z1-Z16, C1-C10) |
| 6. Comprehension | Comprehension | [comprehension_report.md](comprehension_report.md) (P1-P20) |
| 7. Critic | Design, Structural, Style | [critic_report.md](critic_report.md) (D1-D15, S1-S15, Y1-Y29) |
| 8. Intermediate Zoom Out | Zoom Out | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) (Z8-1 to Z8-15) |
| 9. Implementation Readiness | Not run | The document has no implementation-plan section |

*   **Decisions for you:** [review_answers.md](review_answers.md).

## Overall verdict

**Not ready. Re-scope and split before revising.** It's the same pattern as the Adaptive Training PRD:

1.  **Records are already decided.** PixelLift's "beat" rule is a record system already: last time, 6-week best, best ever, same set position, within 0.5 kg (`pixellift_rpg_concepts.md:304`). Beats appear only in the XP receipt after Finish: "nothing on the logging screen" (`:308`). The PRD defines a second, different record system with a mid-workout notification, without mentioning the first.
2.  **The diary already is the history.** "Canonical performance history", stored immutable PR events, audit, recalculation and duplicate protection all exist in the append-only diary and its projections. The PRD's own model also contradicts itself: PR events are immutable, yet corrections must recompute them.
3.  **The recommendation half is already designed.** Sections 6 and 9 re-specify suggestions that the approved effort-aware design scoped differently: weighting, readiness, prescribed loads, increments. The P0 "starting-load assessment" is undefined, and depends on loads that imported programs don't carry.
4.  **It reverses recorded non-goals without saying so:** e1RM (`:241`), game elements on the logging screen (`:234`), unlocks (`:235`), and exercise aliases (Epic 1).
5.  **There's no problem statement**, and Epic 1 already says records "come later with the PixelLift game skin" (`epic1...:1193`).

**Recommended v0** (Stage 8):
*   Records are beat's "best ever" tier, computed by one pure function over the diary, with no storage.
*   Weight and rep-at-load only; same exercise name means comparable; the first performance sets the reference.
*   Shown after Finish and in a per-exercise record list. No notification, no dashboard, no recommendations.
*   Ships after the M5 gate.

## Counts

| Stage | Blocker | Major | Nit |
| :--- | :--- | :--- | :--- |
| 5. Zoom Out | 4 | 8 | 4 |
| 5. Inventive Catalyst | 0 (advisory mode) | 7 | 3 |
| 6. Comprehension | 0 | 12 | 8 |
| 7. Design | 4 | 7 | 4 |
| 7. Structural | 2 | 8 | 5 |
| 7. Style | 0 | 12 | 17 |
| 8. Intermediate Zoom Out | 3 | 9 | 3 |
| **Raw total** | **13** | **63** | **44** |

After merging duplicates there are **24 action items**: 6 Blocker, 12 Major and 6 Nit.

---

## 🔴 Blockers

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A1 | **Split.** Delete the recommendation half (section 6, the adaptive half of section 9, Mockups 2 and 5, P0 line 251, P1 line 252, AC 7-8) and leave one line: "Suggestions: see `effort_aware_set_suggestions.md`; records are not an input." Write the PR half new and short, in the repo format, or fold it into the PixelLift design. The converted PRD stays as source material. | Z4, D4, C7, Z8-1, Z8-8, P2, P10, P12, P13, D6, Y8, Y10, Y22, Y23, P8, P17 | Q2, Q3 |
| A2 | **Problem statement.** The current behavior (no records shown today), the need, the evidence, one measure computable from an exported diary, and why this can't wait for the PixelLift game skin. | Z1, D5, S3, P1, Z8-2 | Q1 |
| A3 | **Relationship to beat.** Either PR = beat's "best ever" tier (one record function shared with the XP scorer), or PR replaces OQ-BEAT and OQ-NEW-BEST, with a Supersedes section. Decide how a per-exercise list comes from beat's same-set-position key. | Z2, Z8-3, Z16, S9 | Q2 |
| A4 | **No stored PR events.** PR history is a pure projection of valid diary events, recomputed on read. No new events, schema, backfill or duplicate key. Restate the principle: "no valid logged set loses its record; corrected data changes the record". | Z3, C1, D3, Z8-11, Y5, D8 (backfill) | Q4 |
| A5 | **Alternatives section, 3-4 rows:** stored events vs. projection; beat's best-ever vs. four categories; record list vs. dashboard; a "Best" suffix on the "From last time" line vs. no change to the logging screen. | D1, S1, Z12, Z8-4 | |
| A6 | **Risks section, at most 4 rows:** a false record from a unit mistake or typo (canonical unit plus tolerance; Correct recomputes); a record disappearing after correction (accepted); nudging max attempts (no celebration mid-workout, no rewards); recompute cost (measure first). Backup, rollback and schema: none. | D2, S2, Z8-4, C2, Z8-5 | Q10 |

## 🟡 Major

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A7 | **Categories:** weight PRs, plus rep-at-load PRs, using beat's comparison. No e1RM (rejected, `:241`), no volume (it's per session, noisy, and fakes PRs when set counts change), no rep-max frontier. | Z6, C3, C8, P4, P5, P6, P20, Y6, D8 (formula), Z8-6 | Q5 |
| A8 | **Where records show:** the after-Finish summary, plus one record list per exercise (Mockup 3) reached from History or the exercise row. No mid-workout notification, no dashboard, no trophies. The Undo-hold, retraction and per-category style problems go away with the notification. | Z9, Z8-7, Z8-15, C9, D9, Y7, Y18, Y20, Y21, Y26, Y27, P16, Z16 | Q6 |
| A9 | **One eligibility sentence:** `status == done`, not voided, `setKind != warmup`, load and reps not nil; the same filter `lastTime` uses. The first comparable performance sets the reference, and isn't a record. Bodyweight and blank-load sets are excluded. | Z7, C4, C5, P3, P9, P11, Y3, Y9, D8 (empty history), Z8-14 | Q7 |
| A10 | **Comparable = same exercise name** (the `lastTime` key), as a stated known limit. Delete the identity schema, the mapping, the rename rule and AC 10. | Z5, C6, D7, P7, Z8-9 | Q8 |
| A11 | **Units:** compare in a canonical unit within beat's 0.5 kg; cite `Weight.converted`. | Z8, D8 (units), P6 | |
| A12 | **One implementation, after the gate:** either a small Swift `Domain/` function to be replaced by core's beat scorer, with one shared fixture diary as their agreement test, or wait and build once in `core` with PixelLift R0b. | Z11, Z8-12 | Q9 |
| A13 | **Architecture parts table, v0-sized:** one pure file, its inputs, one list view, the after-Finish summary, no schema change. Replace the section 9 chain with "diary → record function; diary → suggestion function, independently". | S4, Z10, P14, C5, Z8-4 | |
| A14 | **NFR, 4 lines** (offline, reload signpost, accessibility of the list, no weights in the system log), copied from the sibling design. | D11, Z8-4 | |
| A15 | **Scope consistency:** acceptance criteria tied to what v0 actually ships. AC 6 becomes "the record list equals the projection recomputed from an exported diary". | S6, D10, Z8-15, Y11 | |
| A16 | **Structure: copy the sibling design's pattern:** goals with "Check:" lines, a decisions table, Open Questions, a short Terms list ("record", "eligible set", "comparable"), front matter. No separate requirement-ID scheme, no owner and status log, no MUST/SHOULD convention. | S7, S8, S10, Y1, Y2, Z14, Z15, P15, S11, Z8-10 | |
| A17 | **No typo-check card in v0.** Under the projection, a typo heals itself once corrected. One Risks row. | C2, Z8-5 | Q10 |
| A18 | **Undo is handled by construction:** a voided set leaves the projection. Cite the existing write path, duplicate guard and Retry. | D9, C9, Z3 (duplicate guard) | |

## 🟢 Nit

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A19 | Rename PixelGrind to PixelLift in the new document. | Z13, P19, S11, Y13, D12 | |
| A20 | Conversion fidelity: the diagram labels were partly reconstructed ("rec[ognize]" isn't supported by Mockup 5). Moot once section 9 is cut. | Y12, D13, S13 | |
| A21 | Show dates the way History does; note the travel edge case as a known limit. No new date field. | C10, D14, Z8-13 | |
| A22 | Wording cleanup in the new document: "meaningful", filler, Title Case, slashes, lb vs. lbs, captions, and the repeated principle. | Y4, Y14-Y17, Y19, Y24, Y25, Y28, Y29, S12, S14, S15, D15 | |
| A23 | Remove trophies and character unlocks from the priorities; at most, one pointer to the PixelLift design. | Z16, P18 | |
| A24 | `"Version 1.0"` with `"Proposed"`: the new document is a draft, dated, with a review link. | Y29, S11 | |

---

## Traceability matrix (raw finding to action item)

| Raw findings | Action |
| :--- | :--- |
| Z1, D5, S3, P1, Z8-2 | A2 |
| Z2, Z8-3 | A3 |
| Z3, C1, D3, Y5, Z8-11 | A4 (Z3 also A18) |
| Z4, D4, C7, Z8-1, Z8-8, P2 | A1 |
| Z5, C6, D7, P7, Z8-9 | A10 |
| Z6, C3, C8, P4, P5, P20, Y6, Z8-6 | A7 |
| Z7, C4, P3, P9, P11, Y3, Y9, Z8-14 | A9 |
| Z8, P6 | A11 (P6 also A7) |
| Z9, Y26, Y27, P16, Z8-15 | A8 (Z8-15 also A15) |
| Z10, P14 | A13 |
| Z11, Z8-12 | A12 |
| Z12 | A5 |
| Z13, P19, Y13, D12 | A19 |
| Z14, Z15, P15 | A16 |
| Z16 | A3, A8, A23 |
| C2, Z8-5 | A17, A6 |
| C5 | A9, A13 |
| C9, D9 | A8, A18 |
| C10, D14, Z8-13 | A21 |
| P8, P10, P12, P13, P17, D6, Y8, Y10, Y22, Y23 | A1 (cut along with the recommendation half) |
| P18 | A23 |
| D1, S1 | A5 |
| D2, S2 | A6 |
| D8 | A7 (formula), A9 (empty history), A11 (units), A4 (backfill) |
| D10, S6 | A15 |
| D11 | A14 |
| D13, S13, Y12 | A20 |
| D15 | A22, A15 |
| S4 | A13 |
| S7, S8, S10, Y1, Y2, Z8-10 | A16 |
| S9 | A1, A3 |
| S11 | A19, A16, A24 |
| S12, S14, S15 | A22 |
| S5 | A16 (the restructure happens in the new document) |
| Y4, Y14, Y15, Y16, Y17, Y19, Y24, Y25, Y28 | A22 |
| Y7, Y18, Y20, Y21 | A8 |
| Y11 | A15 |
| Y29 | A22, A24 |
| Z8-4 | A5, A6, A13, A14 |
| Z8-7 | A8 |
