# Adaptive Training PRD: consolidated review report

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md` (380 lines), converted from `PixelGrind_Adaptive_Training_PRD.pdf` on 2026-11-27.
*   **Mode:** consolidated, run without stopping. The document wasn't edited between stages.
*   **Stages run:**

| Stage | Reviewers | Report |
| :--- | :--- | :--- |
| 5. Initial Zoom Out | Zoom Out, Inventive Catalyst | [zoom_out_report.md](zoom_out_report.md) (Z1-Z14, C1-C13) |
| 6. Comprehension | Comprehension | [comprehension_report.md](comprehension_report.md) (P1-P19) |
| 7. Critic | Design, Structural, Style | [critic_report.md](critic_report.md) (D1-D17, S1-S14, Y1-Y24) |
| 8. Intermediate Zoom Out | Zoom Out | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) (Z8-1 to Z8-14) |
| 9. Implementation Readiness | Not run | The document has no implementation-plan section |

*   **Decisions for you:** [review_answers.md](review_answers.md).

## Overall verdict

**Not ready. Re-scope and split before revising.**

The PRD is a generic spec, written without this codebase in view:
*   **Its engine has no starting point.** It starts from "the original prescription", but imported programs carry no loads (a recorded non-goal), and the author's program has no RPE either.
*   **It duplicates what already exists.** It proposes six new persistence concepts and a spreadsheet "foundation", but the app already has these: the append-only diary, `Performed.rpe`, `DraftBook`, `SetProgress.shouldWrite`, `UndoHold`, `SetSequence`, the All sets list, and export and restore through the diary and the backup contracts.
*   **It reverses three recorded non-goals without saying so:** double progression, week-by-week targets, and drafts kept across relaunch.
*   **It has no problem statement.** Nothing shows observed pain.

Stages 6 and 7 found 74 issues, and most of their fixes add text. Stage 8 judged that about half of them disappear if the document is cut to a minimal v0 first.

**Recommended v0** (Stage 8, Z8-1 to Z8-10), shipping after the M5 gate (about 2026-12-08):
*   **v0a:** optional RPE capture at Log in Guided mode, writing the existing `Performed.rpe` field. No new events.
*   **v0b:** one rule that only lowers the load. When reps fall below the rep-range floor, or RPE is 10, the next pending set is pre-filled one fixed step lighter, with a label. Logging the set counts as accepting it. It never suggests more than last time.

Everything else waits for evidence: readiness, the daily target RPE, recalculation, recency weighting, equipment settings, the pain flag, snapshots, versioning and spreadsheet mode.

## Counts

| Stage | Blocker | Major | Nit |
| :--- | :--- | :--- | :--- |
| 5. Zoom Out | 2 | 8 | 4 |
| 5. Inventive Catalyst | 0 (advisory mode) | 9 | 4 |
| 6. Comprehension | 0 | 12 | 7 |
| 7. Design | 3 | 9 | 5 |
| 7. Structural | 2 | 6 | 6 |
| 7. Style | 0 | 9 | 15 |
| 8. Intermediate Zoom Out | 1 | 10 | 3 |
| **Raw total** | **8** | **63** | **44** |

After merging duplicates there are **30 action items**: 6 Blocker, 18 Major and 6 Nit. Each action item lists the raw findings it merges. The matrix at the end maps the other way, from each raw finding to its action item.

---

## 🔴 Blockers

### A1. Re-scope and split the document

*   **What:** split it into two documents:
    *   **"Effort-aware set suggestions":** written new, in the repo's design format (the model is `glance_log_put_down.md`) and scoped to v0.
    *   **"Spreadsheet logging":** start by asking whether making the existing All sets list editable inline is enough.
*   Keep the converted PRD as source material only.
*   **Merges:** Z8-1, Z4, Z8-11, Z8-12.
*   **Decision:** Q1, Q2.

### A2. Add a problem statement with evidence

*   **What:** state the current behavior, the observed pain, who has it, and why now, using the M5 real-use log.
*   **Merges:** Z3, S4, Z8-2.
*   **Decision:** Q3.

### A3. Define the engine's starting point and one v0 rule

*   **What:**
    *   Starting point: the existing `Suggestion` (last time's weight, plus the low end of the rep target).
    *   One deterministic v0 rule. Define "fallback" as that starting point, labelled.
    *   The rule fires on objective signals (reps below the floor, or RPE 10), not on a band around a target.
*   **Merges:** Z1, D4, D10, P7, Z8-5, C6.
*   **Decision:** Q4, Q5.

### A4. Build on the diary, not beside it, and size the architecture section to v0

*   **What:**
    *   Rewrite section 9 and M1 as changes to the diary.
    *   Add no new event types for v0.
    *   Follow G9 (a diary must stay readable by the previous build), A5 (the unknown-event rule) and `currentSchemaVersion`.
    *   Add a short architecture table: `Performed.rpe`, a new `WeightSource` case, a pure rule in `Domain/`.
    *   Link the existing Guided mode and the sequence rules instead of re-describing them.
*   **Merges:** Z2, D3, S5, C2, Z8-3, Z8-9, P3, P4.
*   **Decision:** Q6.

### A5. Add an Alternatives section

*   **What:** three entries, each with a concrete trade-off:
    *   double progression (already rejected, `glance_log_put_down.md:457`)
    *   a daily target RPE plus readiness
    *   capture RPE only
*   **Merges:** D1, S1, Z8-9.

### A6. Add a Risks section, with a down-only safety ceiling

*   **What:**
    *   A hard rule: v0 never suggests more load or reps than last time.
    *   At most four risk rows:
        *   a wrong suggestion
        *   logging a pre-fill without noticing it
        *   reopening the pre-fill risk
        *   the RPE scale, and the friction of entering it
    *   One line saying whether effort data in exports is sensitive.
*   **Merges:** D2, S2, Z8-7, Z8-9.
*   **Decision:** Q7.

## 🟡 Major

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A7 | Add a "Supersedes" section that cites `glance_log_put_down.md:88` (double progression), `:91` (week-by-week targets) and `:96` (drafts across relaunch), with the new reason for each. Never back up drafts. | Z5, Z8-8 caveat, Z8-11 | Q8, Q11 |
| A8 | Interaction model. "Log counts as acceptance" (the pre-fill carries a label; one tap restores last time's value) replaces the accept/edit/reject/keep card. If the card stays, define reject vs. keep original and align the mockup. | C1, Z8-8, P10, D13, Y3, C12, S7 (actions part) | Q9 |
| A9 | Define eligibility in one sentence: the next pending set of the same exercise, only if the user hasn't typed a draft for it. A suggestion never overwrites a draft. Suggestions derived from an undone set are dropped. | P1, D9, C7, P12 | Q9 |
| A10 | Fix the phasing: v0 uses `lastTime` only. Recency weighting, the 3-5 session window and the comparability checks are out until there's evidence. | C4, Z10, P11, D5, Z8-10, Y5 | Q10 |
| A11 | Traceability without new storage: the rule is a pure deterministic function over the diary, so past suggestions can be recomputed. No snapshots, versions, `RecommendationFeedback`, `WorkingPlan` or lifecycle states in v0. | C3, D6, D8, Z6, Z8-3, C2, P6 | Q6 |
| A12 | Readiness and the daily target RPE: cut both from v0. Where a program carries `Intensity::Rpe`, show it as a target, but don't let it drive the rule. | Z7, C10, P19, Z8-10 | Q10 |
| A13 | Equipment increments: one fixed step per unit (5 lb or 2.5 kg), always rounding down. No settings in v0. | Z8, D7 (increments), C13, Y21, Z8-6 | Q5 |
| A14 | Pain input: out of v0, because v0 is down-only. Pain capture becomes a condition for any later release that suggests increases. | Z9, C11, P8, D11, Y20, Z8-7 | Q7 |
| A15 | List which fields of an imported program the rule needs (`Target::Reps`, optional `Intensity::Rpe`), with a fallback when a field is missing. Drop "program permits" and the category assumptions. | P5, D7 | Q4 |
| A16 | Move draft persistence and the shared session state to the spreadsheet document: C8 (debounced draft saving) and C9 (one session store). The save model goes with them. | C8, C9, P16, Z8-11, C9/P3 | Q2, Q11 |
| A17 | Replace the image-only decision tree with text (or Mermaid). Close its dead-end branches, label every edge, and add the reject and pain paths, or remove them if v0 drops them. | P2, S8 | |
| A18 | Make the release gates and metrics measurable. v0's metric: the share of adjusted pre-fills logged unchanged vs. edited, recomputed from an exported diary. No analytics. | Y2, Z13, Z8-14, D (observation) | |
| A19 | Terminology and requirement strength. Add a MUST/SHOULD/MAY convention, and one glossary term per concept: Recommendation, Working plan (if kept), Target RPE, Load, Logged set, Dynamic reassessment. Reuse the app's status names (done, skipped, voided). | Y1, Y4, S7 (terms part), Z12, S14, P13 | |
| A20 | Decide the role of RIR: display-only help text, or a captured field. | P9, S9, Y9 | Q12 |
| A21 | Requirement traceability: requirement IDs on the user stories, regression tests and milestones. | S6 | |
| A22 | Record why shadow mode and the RPE band model are rejected: replaying exported diaries replaces shadow mode, and objective triggers replace bands. | C5, C6, Z8-4, Z8-5 | Q5 |
| A23 | Duplicate protection and sync scope: cite `SetProgress.shouldWrite` and the diary event IDs, and state that syncing across devices is out of scope. | D12, Z8-13 | |
| A24 | Sequencing against the gate: every change ships after the M5 gate (about 2026-12-08), because `core/`, `ffi/`, `Storage/` and the writer files are frozen until then. | Z10 (freeze), Z8-8, Z8 sequencing | Q8 |

## 🟢 Nit

| # | Action | Merges | Decision |
| :--- | :--- | :--- | :--- |
| A25 | Rename PixelGrind to PixelLift in the new document. | Z11, P17, S10, Y6, D17 | Q13 |
| A26 | Structure: an H2 for core decisions, a front-matter block, goals and non-goals as top-level sections, requirements before design, and merge the repeats in section 13. | S3, S11, S12, S13, Z14, Y13 | |
| A27 | Wording: drop the tagline, the buzzwords, the vague qualifiers, the hedges, the repeated disclaimers, "agreed" with no source, the empty non-goal, the "suggested decision policy" heading, slashes, and undefined references. Define e1RM or drop it. | Y10-Y12, Y14-Y19, Y22-Y24 | |
| A28 | RPE input rules: the scale and step (whole or half numbers), the valid range, and validation without silent clamping. | D15 | Q14 |
| A29 | Units: convert lb/kg before comparing history, so switching units doesn't lose it. | D16 | |
| A30 | Overview acceptance criterion: say "every exercise appears as one row; the overview scrolls" instead of "no exercise data is hidden". The figure caption says it's a scrolled view. | D14, Y8, S14 (figure count) | |

**Closed:**
*   **P18 (figure placement):** Structural opened the overview figure and confirmed it matches section 5.1.
*   **P11 (priority alignment):** the priority column has 13 values for 13 rows in the PDF's own order, so it's reliable. See the note in `comprehension_report.md`.

---

## Traceability matrix (raw finding to action item)

| Raw findings | Action |
| :--- | :--- |
| Z1, D4, D10, P7, C6, Z8-5 | A3 |
| Z2, D3, S5, C2, P3, P4, Z8-3, Z8-9 | A4 (C2, Z8-3 also A11) |
| Z3, S4, Z8-2 | A2 |
| Z4, Z8-1, Z8-11, Z8-12 | A1 (Z8-11 also A16; Z8-12 also A19) |
| Z5 | A7 |
| Z6, C3, D6, D8, P6 | A11 |
| Z7, C10, P19, Z8-10 | A12 (Z8-10 also A10) |
| Z8, C13, Y21, Z8-6 | A13 |
| Z9, C11, P8, D11, Y20, Z8-7 | A14 (Z8-7 also A6) |
| Z10 | A10, A24 |
| Z11, P17, S10, Y6, D17 | A25 |
| Z12, P13, S14 | A19 (S14 also A30) |
| Z13, Y2, Z8-14 | A18 |
| Z14, Y13, S3, S11, S12, S13 | A26 |
| C1, C12, P10, D13, Y3, Z8-8 | A8 (Z8-8 also A7, A24) |
| C4, P11, D5, Y5 | A10 |
| C5, Z8-4 | A22 |
| C7, P1, D9, P12 | A9 |
| C8, C9, P16 | A16 |
| D1, S1 | A5 |
| D2, S2 | A6 |
| D7 | A15, A13 |
| P5 | A15 |
| D12, Z8-13 | A23 |
| D14, Y8 | A30 |
| D15 | A28 |
| D16 | A29 |
| P2, S8 | A17 |
| P9, S9, Y9 | A20 |
| P14 | A10 (the working-set flag is only needed for the comparability checks, which are out of v0) |
| P15 | A10 (manual recalculation is cut) |
| P18 | Closed |
| S6 | A21 |
| S7 | A8 (actions), A19 (terms) |
| Y1, Y4 | A19 |
| Y7 | A3 |
| Y10, Y11, Y12, Y14, Y15, Y16, Y17, Y18, Y19, Y22, Y23, Y24 | A27 |
| Stage 7 Design observation (metrics) | A18 |
