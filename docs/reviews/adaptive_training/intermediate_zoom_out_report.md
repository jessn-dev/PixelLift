# Stage 8: Intermediate Zoom Out report

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md`, lines 1-380. It hasn't changed since Stage 5.
*   **Reviewer:** `egm-zoom-out`, using `zoom-out-standard.md`.
*   **What it read:** the target, plus the Stage 5, 6 and 7 reports in this folder. It skipped the figures; no finding depends on them.

**Code checks.** The reviewer re-checked every reuse claim its findings rely on, and all of them hold:
*   `Performed.rpe` already exists (`ios/WorkoutApp/WorkoutApp/Storage/Events.swift:27`). Every writer passes `rpe: nil` (`GuidedSetView.swift:583`, `:617`; `HistoryView.swift:180`).
*   `Suggestion.WeightSource { thisSession, lastTime(Date), none }` is in `GuidedSetView.swift:37`.
*   `EventStore.lastTime(exercise:setIndex:excluding:)` is in `Storage/EventStore.swift:269`.
*   `SetProgress.shouldWrite` is in `Domain/SetProgress.swift:13`.
*   `DraftBook`, `UndoHold`, `SetSequence` and `SessionListView` exist.
*   `Intensity::Rpe` is at `core/src/model.rs:241`, and `Target::Reps(Qty)` is at `:219`.
*   Prescribed loads are a non-goal (`docs/designs/epic1_import_and_offline_logging.md:951`; `docs/designs/workout_program_importer.md:171`).
*   The non-goals in `docs/designs/glance_log_put_down.md` are at lines 88 (double progression), 91 (week-by-week targets) and 96 (drafts across relaunch).
*   The M5 freeze of `core/`, `ffi/`, `Storage/` and the writer files runs until about 2026-12-08 (`README.md:17`).

**Verdict: re-scope and split before revising.**

Stages 6 and 7 raised about 75 findings, and most of their fixes add text: new sections, entities, states and settings. Applied to the current document, they'd turn a generic spec that already over-reaches into a bigger one. It would still have no problem statement, and it would still not fit the existing diary. About half of those findings go away once the scope is cut.

So: rewrite the document smaller first, then apply only the findings that still apply.

---

## Blocker

### Z8-1. Re-scope and split before applying any Stage 6 or 7 fix

*   **Where:** the whole document. Scope (line 19), section 5 vs sections 6-8, section 15 (M1-M5).
*   **Problem:** the reports point two ways at once:
    *   Stage 5 (Z2, Z4, Z6) says cut and reuse.
    *   Stage 7 (D1-D3, D8, S2, S5) and the Catalyst (C2, C3, C5, C6) say add sections, entities and infrastructure.

    The two feature areas don't depend on each other:
    *   Spreadsheet mode is about logging speed, and most of its M1 already ships: All sets, `DraftBook`, `SetProgress.shouldWrite`, `UndoHold` and the diary.
    *   Autoregulation is about what load to lift.
*   **Why it matters:** fixing the current document in place spends effort polishing text that will be deleted.
    *   Every Stage 7 finding about snapshots, versioning, a WorkingPlan entity, recommendation lifecycle states and snapshot-growth risk belongs to scope that shouldn't exist in v0.
    *   The many Style rewrites (Y3, Y4, Y5, Y9, Y12) mostly target sentences in sections 6-9 that a re-scope removes.
*   **Direction:**
    1. Split it into two documents:
        *   **"Effort-aware set suggestions":** the core, holding the v0 below.
        *   **"Spreadsheet logging":** may not need a PRD at all. First ask whether making the existing All sets list (`Features/Session/SessionListView.swift`) editable inline is enough.
    2. Write the suggestions document new, in the repo's design format, using `docs/designs/glance_log_put_down.md` as the model. Keep the converted PDF transcript as source material; don't edit it toward approval, since line 4 says its text is "unchanged" from the PDF.
    3. Re-triage the Stage 6 and 7 findings against the new document only.

---

## Major

### Z8-2. The root problem is still missing, and no proposal adds one

*   **Where:** sections 1-2 (lines 33-66). Stage 5 Z3, Stage 7 S4.
*   **Problem:**
    *   Stage 7's Blockers add Alternatives, Risks and Architecture sections, which all describe the solution. Only S4 asks for a problem statement, and only as a Major.
    *   The deeper gap stands: the author's program has no RPE and no loads (`docs/designs/pixellift_rpg_concepts.md:241`). Without a problem statement, nothing shows the main user has a target RPE.
    *   The daily setup screen (4.1), the band model (C6) and readiness all work around that missing target.
*   **Why it matters:** what to cut depends on the problem.
    *   If the observed pain is "I don't know when to go lighter mid-session", the v0 below is enough.
    *   If there's no observed pain, the right v0 is RPE capture only.
*   **Direction:** open the new document with a Problem section built from the M5 two-week real-use log, which ends about 2026-12-08. Say which programs actually carry `Intensity::Rpe`.

### Z8-3. The event-sourced recommendation log, snapshots, versioning and WorkingPlan entity over-build

*   **Where:** Catalyst C2 and C3. Design D6 (AT-14 to P1), D8 (WorkingPlan, lock state, states proposed/accepted/edited/rejected/superseded/stale), D12 (snapshot size limits). The Structural S2 rows on snapshot growth and migration.
*   **Problem:**
    *   The app is already event-sourced: the diary records `SetLogged`, `SetCorrected` and `SetVoided` (with `reason: undo`), plus `prescriptionSnapshot`.
    *   C2 rightly says to build on the existing event model, but then adds `RecommendationIssued` and `RecommendationResolved` with snapshots: a second audit stream.
    *   D6 and C3 make storing snapshots P1 so that every past suggestion can be explained. That serves "future tuning", and no tuning is planned.
*   **Why it matters:**
    *   Each new event type is a schema change to the frozen `Storage/` folder. It also falls under G9 (a diary must stay readable by the previous build) and the backup contract.
    *   Snapshots bring storage growth, versioning and migration, which are exactly the risks Stage 7 then asks a Risks section to mitigate. Cutting the feature removes those rows.
*   **Direction:**
    *   Keep C3's pure deterministic function. It's cheap and testable, and it can live in `Domain/` next to `SetSequence`, following the existing pattern.
    *   Drop stored snapshots, algorithm versions, `RecommendationFeedback`, `WorkingPlan`, lock state and the recommendation lifecycle.
    *   The rule is deterministic over data already in the diary (previous sets, reps, RPE), so any past suggestion can be recomputed.
    *   If "what was suggested" ever needs recording, add one optional field to `SetLogged` after the gate (Stage 5 Z6), not a new family of events.

### Z8-4. Shadow mode isn't needed

*   **Where:** Catalyst C5.
*   **Problem:** shadow mode runs a hidden engine on the device and records would-be suggestions. Getting those logs off the device then needs consent, privacy work and export plumbing. That's a lot to build for a small internal cohort (line 350).
*   **Why it matters:** once RPE is captured, the diary and the existing Epic 1b backup export already hold every input. Any candidate rule can be replayed offline against an exported diary, so shadow mode adds nothing a pure function over the diary doesn't already give.
*   **Direction:** cut it. Replace it with: "v0 captures RPE; candidate rules are evaluated by replaying exported diaries".

### Z8-5. The per-set RPE band model over-builds; use an objective trigger instead

*   **Where:** Catalyst C6, section 7.2 (line 203), Style Y7.
*   **Problem:** C6 rightly finds that a single session target misreads normal fatigue drift. But a per-set band needs calibration for each exercise category (line 365), a new input and new data, and harder explanations. All of it sits on top of a target RPE that the main user's program doesn't have.
*   **Why it matters:** it's the most expensive part of the engine, and it exists only to rescue the daily-target design.
*   **Direction:** in v0, trigger only on signals that need no target:
    *   logged reps below the floor of the `Target::Reps` range, or
    *   a logged RPE of 10 (or the nearest equivalent on the chosen scale)

    Drift that stays below failure triggers nothing. Revisit bands only if real logs show this misses cases.

### Z8-6. Equipment-increment settings are hidden scope; use a fixed step

*   **Where:** Design D7, Catalyst C13 (an increment entity), Style Y21. Sections 5.2, 6.3, 7.1, 12 and 13.
*   **Problem:** the proposals add an equipment-increment entity or setting, with variants per equipment type (dumbbells vs. plates). `Domain/Units.swift` has no step concept today.
*   **Why it matters:** it's a settings feature, and every suggestion would depend on it.
*   **Direction:**
    *   v0 uses one fixed step per unit (5 lb or 2.5 kg) and always rounds down. The user's own edit covers unusual equipment.
    *   State this rule once.
    *   Defer increment settings until users ask for them.

### Z8-7. Leave pain-flag capture out of v0, on the condition that v0 never suggests more load

*   **Where:** Catalyst C11, Design D11, Stage 5 Z9. Sections 7.3 and 12 (line 321).
*   **Problem:**
    *   The proposals add a per-set flag, a rule for how long the lockout lasts, liability wording, a data field and export-privacy handling.
    *   7.3's only job is to "stop ordinary progression", and a v0 that only keeps or lowers the load has no progression to stop.
*   **Why it matters:** keeping it means building and testing a safety subsystem that guards a behavior v0 doesn't have. It also adds health data to backups (S2), which then needs its own privacy statement.
*   **Direction:**
    *   Make "v0 never suggests a heavier load or more reps than last time" a hard rule.
    *   Put that rule in the Risks table, where it also serves as D2's "hard safety ceiling".
    *   Move pain capture to the release that introduces upward suggestions, and make it a condition for that release.

### Z8-8. Adopt C1 (logging a set counts as accepting the suggestion) as the main simplification, with a Supersedes note

*   **Where:** Catalyst C1. Sections 5.4, 6.3, 9, AT-08. Style Y3 and Design D13 (reject vs. keep original).
*   **Problem:** the accept/edit/reject/keep-original card produces all of these:
    *   the reject vs. keep-original ambiguity that four reviewers flagged
    *   `RecommendationFeedback`
    *   lock states
    *   most of the "eligible set" complexity (P1, D9, C7)
    *   a decision before every set, which works against glance-and-log
*   **Why it matters:** under C1, an adjusted value is pre-filled into the next set's draft and labelled with its reason, and all of the above goes away:
    *   Logging the value accepts it, typing a different value edits it, and a one-tap "use last time's value" keeps the original.
    *   For load, "original" can only mean last time's weight, because programs carry no load (Stage 5 Z1).
    *   Eligibility becomes one sentence: "the next pending set of the same exercise (`SetSequence`), only if the user hasn't typed a draft for it".
    *   It reuses `Suggestion` and `WeightSource`, with one new case, for example `.adjusted(reason)`.
*   **Caveat:** this changes what gets pre-filled. `glance_log_put_down.md:88` rejected double progression for exactly that reason ("it changes what gets prefilled, and therefore what gets saved"). The new document needs a Supersedes entry that cites that line (Stage 5 Z5), and the change ships only after the M5 gate.

### Z8-9. Size the three missing Stage 7 sections to v0, not to the current document

*   **Where:** Design D1-D3, Structural S1, S2 and S5.
*   **Problem:** the three missing sections (Alternatives, Risks, Architecture) are needed. But Stage 7 scoped them to today's document: risk rows for snapshot growth, compute time, algorithm migration and health data in exports, and an architecture with a draft store, engine, history store and export components.
*   **Why it matters:** written that way, these sections would spec the over-build in Z8-3 to Z8-7 and make it look settled.
*   **Direction:** after the re-scope, write them small:
    *   **Architecture:** a short table of the changes to the diary:
        *   writing `Performed.rpe` (the field already exists, so there's no schema change)
        *   a new `WeightSource` case
        *   a pure rule function in `Domain/`
        *   no new event types in v0
        *   export and restore come for free
    *   **Alternatives:** three entries, each with a concrete trade-off:
        *   double progression (already rejected in `glance_log_put_down.md`, Alternative C, line 457)
        *   a daily target RPE plus readiness
        *   capture RPE only and suggest nothing
    *   **Risks:** at most four rows:
        *   a wrong suggestion (handled by the down-only ceiling)
        *   logging a pre-fill without noticing it (handled by the label)
        *   reopening the pre-fill and data-integrity risk (handled by shipping after the gate, with a Supersedes note)
        *   the RPE scale, and the friction of entering it

### Z8-10. Cut readiness, the daily intended RPE, manual recalculation and recency weighting

*   **Where:** sections 4.1-4.2, 6.1 (manual recalculation), 8, AT-06, AT-11, AT-12. Catalyst C4 and C10, Design D5, Stage 5 Z6, Z7 and Z10.
*   **Problem:**
    *   Readiness has no defined effect. C10's Option B ("capture it only for validation") stores data with nothing that uses it.
    *   C4 splits history between M3 and M5, which keeps the 3-5 session weighting and the comparability checks. Those need variation, equipment and working-set data that doesn't exist; history is keyed by exercise name.
    *   Manual recalculation duplicates the after-set reassessment, because the inputs change only when a set is logged.
*   **Why it matters:** each one adds a setup step, data and test cases, and none changes v0's output.
*   **Direction:**
    *   History is `lastTime` only.
    *   No daily setup screen. That also removes the 4.1 mockup and AT-06.
    *   Where a program carries `Intensity::Rpe`, show it as a target, but don't let it drive the v0 rule.

### Z8-11. The spreadsheet-side proposals don't belong in the suggestions document

*   **Where:** Catalyst C8 (debounced draft saving to a store) and C9 (a single session store). Design D14, Style Y8, Structural S14. Sections 9.2-9.3, AT-04.
*   **Problem:**
    *   C8 makes drafts survive relaunch. That reverses the non-goal at `glance_log_put_down.md:96`, and it pulls UI state toward the backup contract (Stage 5 Z5).
    *   C9 solves a sync problem that exists only if a second mode is built.
*   **Why it matters:** carried into the revision, they'd keep the persistence rework tied to autoregulation.
*   **Direction:** move them to the spreadsheet document, if that document survives Z8-1. Don't back up drafts in either document.

---

## Nit

### Z8-12. Defer the polish findings until after the re-scope

*   **Where:** Style Y1-Y24. Structural S3, S6, S11-S13. Comprehension P9 and P13-P19.
*   **Problem:** most of these target text the re-scope removes, for example RIR (P9, S9, Y9), the history-window wording (Y5) and the action names (Y3).
*   **Direction:** carry over only three of them, then re-run Style on the new document:
    *   the MUST/SHOULD/MAY convention (Y1)
    *   one glossary term per concept (Y4)
    *   requirement IDs mapped to tests (S6)

### Z8-13. Cite the existing duplicate guard instead of re-specifying it

*   **Where:** Design D12, sections 5.3 and 9.2.
*   **Problem:** a duplicate-proof key and an idempotent Log already exist: `SetProgress.shouldWrite` (`Domain/SetProgress.swift:13`, used at `GuidedSetView.swift:527` and `:556`) and the diary's event IDs.
*   **Direction:** add one sentence that references them, and one line saying syncing across devices is out of scope.

### Z8-14. Measure v0 from the local diary

*   **Where:** section 14, Style Y2, Stage 5 Z13.
*   **Problem:** the acceptance and override rates assume analytics the app doesn't have.
*   **Direction:** v0's one metric is the share of adjusted pre-fills logged unchanged vs. edited, recomputed from an exported diary. Drop the other recommendation metrics.

---

## A minimal shippable v0: "Effort-aware next set"

**v0a: RPE capture.** This is a UI-only change.
*   An optional RPE control at Log in Guided mode, writing the existing `Performed.rpe` field.
*   Last time's RPE shown in the existing "From last time" line.
*   No new event types. The previous build can still read the diary (G9), and backup and export are unchanged.
*   It produces the real logs that lines 215 and 364 say are needed.

**v0b: one rule, down only.**
*   After a set is logged, the rule fires if reps fall below the floor of the `Target::Reps` range, or if RPE is 10.
*   When it fires, the next pending set of that exercise is pre-filled one fixed step lighter (5 lb or 2.5 kg, rounded down), with a label such as "Lighter: set 2 was RPE 10".
*   It applies only if the user hasn't typed a draft for that set.
*   Logging the set accepts it, and one tap restores last time's value.
*   It never suggests more load or reps than last time.
*   It's a pure function in `Domain/`, with a new `WeightSource` case.

**Out of v0:**
*   readiness and the daily target RPE
*   manual recalculation, 3-5 session weighting and the comparability checks
*   equipment settings and the pain flag
*   snapshots and versioning, `RecommendationFeedback`, `WorkingPlan` and lock states
*   shadow mode and the band model
*   spreadsheet mode, and drafts kept across relaunch

**Sequencing:**
*   Everything ships after the M5 gate (about 2026-12-08), with a Supersedes note for `glance_log_put_down.md:88`.
*   v0a can ship first, and on its own, if the Problem section (Z8-2) shows no mid-session pain.
*   Upward suggestions, and the pain capture they need, wait for evidence from the v0a and v0b logs.

## Recommended next step

Re-scope first; Z8-1 and Z8-2 have to be settled before anything else.
1. Write a new, short "Effort-aware set suggestions" design in the repo's format, scoped to the v0 above.
2. Re-triage the Stage 6 and 7 findings against it.
3. Treat spreadsheet mode as a separate decision that starts from the existing All sets list.
