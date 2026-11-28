# Review answers: Adaptive Training PRD

*   **Target:** `docs/Adaptive Training/adaptive_training_prd.md`, converted from the PDF.
*   **Full detail:** [consolidated_review_report.md](consolidated_review_report.md). Action items are numbered A1-A30, and each lists the raw findings it merges.

## How to answer

Write one of these after each **Answer:** line:
*   **A letter** (for example `A`) to pick that option.
*   **Accept** to take the recommended option.
*   **Discuss** if you want me to explain it in chat before you decide.
*   **Your own words** for anything else, for example "B, but 2.5 lb steps".

If you leave an answer blank, I'll ask you about it. When you're done, tell me in chat. I'll then write the new design from your answers. The converted PRD stays as source material and isn't edited.

The questions build on each other. Q1-Q3 decide the scope, and the rest only matter for what stays in scope.

---

## Scope

### Q1. One document or two? (A1)

The PRD mixes two features that don't depend on each other:
*   **Spreadsheet mode** is about logging faster.
*   **Autoregulation** is about what weight to lift.

The reviewers found that most of spreadsheet mode's first milestone already ships: the All sets list, drafts, the 700 ms double-tap guard, Undo and resume.

**Example:** you want weight suggestions after a hard set. In one combined document, that work waits behind a spreadsheet mode that has to keep its drafts in sync with Guided mode. In two documents, the suggestions ship on their own.

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. Two documents** | "Effort-aware set suggestions" is written new, at v0 size. Spreadsheet logging becomes a separate decision (Q2). | Two documents to keep current |
| B. One document, revised in place | Apply the ~75 fixes to the current PRD | It grows larger; Stage 8 found about half the fixes polish text that should be cut |
| C. One new document covering both, at v0 size | A single smaller document | The two features stay coupled in planning |

**Recommended:** A.

**Answer:** A (accepted)

### Q2. Spreadsheet mode (A1, A16)

The PRD wants a compact grid of the whole workout, with inline editing. The app already has an All sets list for a session, but it isn't editable inline.

**Example:** between sets you want to fix last set's reps and glance at what's left. With the All sets list made editable, you tap the row and type. A separate spreadsheet mode does the same, but every switch between it and Guided mode must carry the drafts and the cursor across without losing them. The reviewers rate that as a P0 data-loss risk.

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. Make the All sets list editable inline first** | A small change to one existing screen | It may not feel like a "spreadsheet" |
| B. A separate spreadsheet mode, specified later | Its own document after v0 | Needs a single shared session store (C9) and new draft handling |
| C. Drop it | Guided mode only | The PRD's logging-speed goal goes unaddressed |

**Recommended:** A. Revisit B only if the editable list falls short in real use.

**Answer:** A (accepted)

### Q3. What problem does this solve for you? (A2)

There's no problem statement, and your coach program has no RPE and no weights. The new document needs a Problem section based on real sessions. The M5 two-week log ends around 2026-12-08.

Which of these have you actually run into? Pick any number:
*   **A.** Mid-session, a set was much harder than expected, and I didn't know whether to go lighter on the next one.
*   **B.** I want to record how hard sets felt (RPE), even without suggestions.
*   **C.** Day to day, I'd like the app to account for how I feel before I start (readiness).
*   **D.** I'd like the app to tell me when to go heavier.
*   **E.** None yet. This is planned for later.

What your answer does:
*   **A** supports v0b, the down-only suggestion.
*   **B** supports v0a, RPE capture.
*   **C or D** would bring back readiness, or upward suggestions with a pain check (Q7), and both need more design.
*   **E** means v0a only, or waiting.

**Answer:** B, C, D (the author picked these on 2026-11-27; not A, not E)

---

## The engine (only if suggestions stay in scope)

### Q4. Where does a suggestion start, and when does it fire? (A3, A15)

Your imported programs prescribe rep ranges, and sometimes an RPE, but never a weight. So "start from the original prescription" has nothing to start from for weight. Today the app pre-fills the weight from earlier in this session or from last time.

**Example:** last time you benched 135 for 8. Today's set 1 is 135 for 5, at RPE 10, and the target range is 6-8.
*   **A** pre-fills set 2 at 130, labelled "Lighter: set 1 was 5 reps at RPE 10".
*   **B** does the same, but only if your program set an RPE target.
*   **C** changes nothing; it only records RPE.

| Option | Start point | Fires when | Needs |
| :--- | :--- | :--- | :--- |
| **A. Objective signals** | Last time's weight (the existing pre-fill) | Reps fall below the range floor, or RPE is 10 | RPE capture; nothing else |
| B. RPE target | Last time's weight | RPE is 1 or more above a target RPE | A target RPE, which your program usually lacks |
| C. No rule yet | Last time's weight | Never; RPE is captured only (v0a) | Nothing |

**Recommended:** A. If your answer to Q3 is only B, then C.

**Answer:** A (accepted; see the conflict note)

### Q5. Step size and rounding (A13, A22)

The PRD needs "configured equipment increments", but the app has no concept of plates or steps.

**Example:** a suggestion one step lighter than 135 lb.
*   **A** gives 130 lb.
*   **B** depends on what you configured, for example 132.5 with fractional plates.
*   **C** gives no number, only "go lighter".

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. One fixed step per unit (5 lb or 2.5 kg), always rounding down** | Simple and predictable; your own edit covers odd equipment | Dumbbell jumps may not match |
| B. Increment settings per equipment type | Accurate for every machine | A new settings feature; every suggestion depends on it |
| C. Direction only | "Go lighter", no number | Less useful mid-set |

**Recommended:** A. The band model and shadow mode are also dropped (A22): replaying exported diaries covers the tuning.

**Answer:** A (accepted)

### Q6. Recording suggestions: is new storage needed? (A4, A11)

The PRD stores an input snapshot, an algorithm version and a feedback record for every suggestion. The app's diary already records every set event, so a rule that's a pure function of the diary can recompute any past suggestion.

**Example:** in three months you wonder why set 2 was suggested at 130.
*   **A** recomputes it from the diary: set 1 was 5 reps at RPE 10.
*   **B** reads it from a stored snapshot.
*   **C** reads a single stored "suggested 130" field on that set.

| Option | Storage | Cost |
| :--- | :--- | :--- |
| **A. Nothing new; recompute from the diary** | None. No new event types, so the previous app build can still read the diary | Recomputing becomes wrong if the rule changes later (fixable by versioning the rule in code) |
| B. Snapshots, versions and feedback (as in the PRD) | Several new event types | Changes to the frozen storage layer, backup format and migration; it grows with every set |
| C. One optional "suggested value" field on the logged set | A small additive field, after the gate | One schema change |

**Recommended:** A for v0, and C later if you want it.

**Answer:** A (accepted)

### Q7. Safety ceiling and pain reporting (A6, A14)

The PRD stops "progression" when you report pain, but gives no way to report pain.

**Example:** your shoulder twinges on set 2.
*   Under **A**, the app never suggested going heavier in the first place, so there's nothing to stop. You just log lighter or skip the set, as today.
*   Under **B**, you tap a "pain" flag, and suggestions stop for that exercise.

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. v0 only keeps or lowers load (never above last time); no pain flag yet** | No upward suggestions, so nothing to guard | Pain capture becomes required before any release that suggests going heavier |
| B. Allow upward suggestions now, with a pain flag | Full PRD behavior | A per-set flag, a lockout rule, liability wording, and health data in backups |

**Recommended:** A.

**Answer:** A (accepted; CONFLICTS with Q3 D, see the note at the end)

### Q8. Superseding the glance-pass non-goals, and timing (A7, A24)

The glance pass ruled out double progression because "it changes what gets prefilled, and therefore what gets saved" (`glance_log_put_down.md:88`). A down-only pre-fill (Q4 A) also changes what gets pre-filled.

| Option | What happens |
| :--- | :--- |
| **A. Supersede line 88 for down-only suggestions, with the reason written down; ship after the M5 gate (about 2026-12-08)** | The new document carries a Supersedes section. Nothing touches frozen code before the gate. |
| B. Keep the non-goal; suggestions are shown as text only and never pre-filled | No pre-fill change. You type the lighter weight yourself. |

**Recommended:** A.

**Answer:** A (accepted)

### Q9. Accepting a suggestion (A8, A9)

The PRD's card asks you to Accept, Edit, Reject or Keep original before each set. Four reviewers flagged that Reject and Keep original are never told apart.

**Example:** set 2 is pre-filled at 130, labelled "Lighter: set 1 was RPE 10".
*   Under **A**, you press Log and it's accepted. Or you type 135 and that's your edit. Or you tap "Use 135 (last time)".
*   Under **B**, a card appears first, and you tap Accept before logging.

| Option | Taps per suggested set | Cost |
| :--- | :--- | :--- |
| **A. Pre-filled with a label; Log counts as acceptance; one tap restores last time's value** | 0 extra | The label must be clearly visible, or you may log a value you didn't notice |
| B. An explicit card (Accept, Edit, Keep original; Reject merged into Keep original) | 1 extra | A decision before every set, against glance-and-log |

With A, the eligibility rule is one sentence: the next pending set of the same exercise, only if you haven't typed a draft for it. A suggestion never overwrites your typing.

**Recommended:** A.

**Answer:** A (accepted)

### Q10. History, readiness and a daily target RPE (A10, A12)

The PRD weights your last 3-5 comparable sessions and asks for readiness and an intended RPE before each workout. None of this has a defined effect on the output, and the comparability checks need data the app doesn't keep (variation, equipment, warm-up flags).

**Example:** you open today's workout.
*   Under **A**, there's no setup screen. The app knows last time's sets, and today's sets as you log them.
*   Under **B**, you first pick "Normal" readiness and "RPE 8", and the app weighs five past sessions.

| Option | What happens | Cost |
| :--- | :--- | :--- |
| **A. Last time only; no readiness or daily target; show the program's RPE as a target when it has one** | No setup step | Less "adaptive" |
| B. As in the PRD | Setup screen and weighted history | New data and settings, with no defined effect yet |

**Recommended:** A.

**Answer:** A (accepted; CONFLICTS with Q3 C, see the note at the end)

### Q11. Drafts across relaunch and in backups (A7, A16)

The PRD wants typed drafts to survive a force-quit, and to be included in export and restore. The glance pass ruled out drafts across relaunch (`glance_log_put_down.md:96`).

| Option | What happens |
| :--- | :--- |
| **A. Keep the non-goal; drafts never go into backups** | No change |
| B. Drafts survive relaunch, on the device only, never in backups (spreadsheet document only) | Debounced local draft saving. Supersedes line 96. |
| C. As in the PRD, including backups | UI state enters the backup contract |

**Recommended:** A for the suggestions document. B is a decision for the spreadsheet document, if Q2 leads there.

**Answer:** A (accepted)

---

## Smaller decisions

### Q12. RIR (A20)

| Option | What happens |
| :--- | :--- |
| **A. Help text only** ("RPE 8 ≈ 2 reps left") | Nothing new is stored |
| B. A captured field next to RPE | Another input and field |

**Recommended:** A.

**Answer:** A (accepted)

### Q13. Name (A25)

The new document says PixelLift throughout. The PDF and the figure file names keep PixelGrind, because they're source material. Should the figures be renamed?

| Option | What happens |
| :--- | :--- |
| **A. Leave the PDF and the figure file names as they are** | Source material untouched |
| B. Also rename the figure files | Old links break |

**Recommended:** A.

**Answer:** A (accepted)

### Q14. RPE entry (A28)

**Example:** after a set, you tap a number.

| Option | What happens |
| :--- | :--- |
| **A. Whole numbers 6-10, plus "skip"** | Five big buttons; fast with one hand |
| B. Half steps 6-10 (6, 6.5 ... 10) | Nine values; more precise, slower |
| C. Full 1-10 | Ten values; the low end is rarely used for working sets |

**Recommended:** A.

**Answer:** A (accepted)

---

## Applied without asking (tell me if you object)

*   **Writing improvements in the new document:** MUST/SHOULD/MAY wording, one glossary term per concept, requirement IDs mapped to tests and milestones, measurable release gates, and the decision tree written out as text.
*   **Cite what exists instead of re-specifying it:** the duplicate-tap guard (`SetProgress.shouldWrite`), diary event IDs, Undo, resume, and export and restore. Syncing across devices is out of scope.
*   **Units:** lb/kg are converted before comparing history.
*   **Overview criterion:** "every exercise appears as one row; the list scrolls".
*   **Closed, no action:** the figure placement (confirmed by the Structural reviewer), and the alignment of the priority column.

---

## Conflict to resolve (2026-11-27)

The answer to Q3 includes C (readiness) and D (upward suggestions). "Accept all others" includes Q10 A (no readiness) and Q7 A (down-only, no pain flag). Q3 also doesn't include A, which was the reason for the down-only rule (v0b). This is being settled in chat.

**Resolved 2026-11-27: phased.**
*   **v0 (after the M5 gate):** optional RPE capture at Log, writing the existing `Performed.rpe`, with last time's RPE shown. No new storage.
*   **v1 (in the same design, as a later milestone gated on v0 data):** a skippable readiness check, plus upward ("go heavier") suggestions with a required pain flag. Log counts as acceptance.
*   **Dropped:** the down-only "go lighter" rule (v0b), because Q3 didn't include A.
*   **Q7 and Q10 apply to v0 only.** v1 adds readiness and upward suggestions, under the conditions in Q7 (a pain flag is required) and Q9 (Log counts as acceptance).

**Pain flag and v1 gate, decided 2026-11-27:** both A. The pain flag holds for that session and the next session with the exercise. v1 starts after at least 3 weeks and at least 50 working sets with RPE.
