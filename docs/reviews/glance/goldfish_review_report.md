**Status:** resolved (round 1) (2026-11-23). E1–E6 decided in chat; Issues 1–7 accepted in chat with additions; Issues 8–44 answered in `review_answers.md`; Issues 45–47 declined. All accepted edits applied to `docs/designs/glance_log_put_down.md`.

# Goldfish Annotated Review Report

**Target:** `docs/designs/glance_log_put_down.md` (full file)

**Sources:** `zoom_out_report.md` (Z5), `comprehension_report.md` (C6), `critic_report.md` (C7), `intermediate_zoom_out_report.md` (Z8), `implementation_readiness_report.md` (IR). About 125 raw findings are merged into 53 issues below (6 escalations E1–E6, then issues 1–47). Each issue lists its source ids.

**Line numbers:** quoted as the reviewers cited them. The document gained one line at the top (the Review line) after the reviews, so current line numbers are one higher.

**Summary of categories:**

| Category | Count | Meaning |
| --- | --- | --- |
| ESCALATE | 6 | The fix depends on a decision only the author can make (E1–E6). Several are proposals to reverse a recorded author decision. |
| PROPOSE FIX | 42 | The finding is valid. A precise edit is given. Some edits depend on an escalation (marked "if E1 = keep" and so on). |
| CONTEST | 2 | The finding is wrong, with evidence the reviewer could read. |
| DECLINE | 3 | Nits not worth an edit. |

---

## Escalations (author decisions needed first)

### [E1] [`egm-zoom-out`, `egm-inventive-catalyst`, `egm-design`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** Z5-1, Z5-11, Z5-12, C7-M1 (warm-up part), C7-N12, C7-N13, C6-N13 (part), Z8-1, IR-M5, IR-M6, IR-N1
*   **Affected Scope:** [Lines 63, 105, 141, 213-229, 404-420, 548-554, 592-613, 687-698](docs/designs/glance_log_put_down.md#L63-L698) (G5, CUJ 3, T1, §3, Alternatives P/Q/R, items 2, 7, 12, 22)
*   **Discrepancy Description:** The Undo hold across a relaunch has four defects. After a relaunch it shows "Restored" over prefilled values, not the voided values. It turns an Undo of a warm-up into a hold on the planned set, because `UndoHold.find` has no kind check and a warm-up keeps the planned set's `setIndex` (`GuidedSetView.swift:294`). It ignores a newer History void. Its precedence against the existing pick override (`adHoc`) is undefined. The zoom-out reviewer proposes cutting it; the other reviewers propose completing it.
*   **Rationale:** As written, the hold can write a prescribed set with warm-up values during the "no data loss" gate.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** Both directions are valid, and the choice reverses or keeps your D5 decision ("If I close the app before re-logging it, Resume should bring me back to that correction"), which you made in the brainstorm. Only you can decide.
    *   **Cut:** Undo appends a plain `SetVoided` (no `reason` field). For a prescribed set, Undo sets the existing pick override (`adHoc = .planned(p)`) and fills the fields with the voided values. For other kinds it only voids. After a relaunch, Resume uses plan order. Removes T1, `UndoHold`, `recentUndoVoids`, `setView(eventId:)`, items 7 and 22, Alternatives P/Q/R and the D5 difference. Changes G5 (drop "including across an app relaunch") and the last sentence of CUJ 3. The D4 acceptance test still passes (it locks the phone; it does not relaunch).
    *   **Keep and complete:** only a prescribed void with `reason: "undo"` can create a hold; the newest `SetVoided` of the session decides (a History void after it cancels the hold); order by `EventRecord.seq`, not wall-clock time; rebuild the restored values from the voided `SetView` (converted to the display unit); precedence is pick (`adHoc`), then hold, then plan order; a pick sets `holdDismissedFor = <void id>` in memory. Adds tests "Undo of a warm-up gives no hold" and "a History void after an Undo gives no hold".
*   ***Proposed Edit:***
    *   Location: G5, CUJ 3, T1 row, §3, Alternatives P/Q/R, items 2, 6, 7, 12, 22, Risks.
    *   Change: applied after you choose Cut or Keep.

### [E2] [`egm-zoom-out`, `egm-inventive-catalyst`, `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Blocker
*   **Source ids:** IR-B1, Z5-5, Z8-6, C7-N1, C7-N7, C7-N15, C7-N16, IR-N2, IR-N3, IR-N4, IR-M18, Z5-13
*   **Affected Scope:** [Lines 11, 144, 280-291, 452-456, 510-520, 663-673, 717-724](docs/designs/glance_log_put_down.md#L280-L291) (T4, §8, Alternative X, items 3, 18, 19, 25)
*   **Discrepancy Description:** `DiaryCheck` will not compile: the target defaults to MainActor isolation, so the `@Model` classes are main-actor and a `nonisolated` reader is rejected by Swift 6. With `SWIFT_APPROACHABLE_CONCURRENCY = YES` it would run on the main actor anyway. Its two reads can race. The `AppTransaction` branch never changes the outcome (Epic 1 ships to TestFlight only). The 32,000-events-a-year figure uses the Epic 1 rebuild target, not the real rate (about 5,000 a year). No test passes `-in-memory-store`, so the check would run in every test run.
*   **Rationale:** A Blocker: the plan does not build as written, and every fix requires a design choice.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** You chose an automatic launch check (T4, option C). The reviewers propose shrinking it to a button. Both are buildable; you decide.
    *   **Manual button:** "Check diary" in Settings next to "Rebuild projections". It runs the pure fold synchronously on `store.context` and shows the counts. No launch task, no `AppTransaction`, no status holder, no launch arguments, no race. Membership only. Items 18-19 shrink to a few lines in `SettingsView`; item 25 keeps only the fold tests.
    *   **Automatic, fixed:** at launch, fetch `(type, schemaVersion, id, payload)` tuples and non-voided `SetView` ids on the main actor in one pass (a snapshot, so no race), then run the pure fold in a detached task on those Sendable values. Run it always (Epic 1 is TestFlight only), so `AppTransaction` goes. Skip it when `-reset-store` is passed. Results go to an `@Observable DiaryCheckStatus` in `Support/DiaryCheckStatus.swift`; Settings shows the warning and a "Check again" button that re-runs the same function. Correct the event figures to "about 200 after 2 weeks, about 5,000 a year".
*   ***Proposed Edit:***
    *   Location: T4 row, §8, Alternative X, NFR Performance, items 3, 18, 19, 25, Verification.
    *   Change: applied after you choose.

### [E3] [`egm-design`, `egm-zoom-out`, `egm-implementation-readiness`] - Severity: Major
*   **Source ids:** C7-M2, Z8-2, IR-M14 (skipped part)
*   **Affected Scope:** [Lines 233, 277, 660](docs/designs/glance_log_put_down.md#L233-L277) (§4, §7, item 17)
*   **Discrepancy Description:** Correcting a skipped timed set saves seconds as reps, because `CorrectSetView` decides "timed" from `durationSeconds != nil` (`HistoryView.swift:119`) and a skipped set has no duration. Correcting a skipped set to done also adds a done set to a finished session, which changes past counts (the Non-Goal at line 75 and G8's "set count unchanged").
*   **Rationale:** A new path to wrong data created by this pass.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** You did not decide whether skipped rows can be corrected. Two options:
    *   **No Correct on skipped rows:** skipped rows are not tappable and have no Correct swipe. To reverse a skip: Undo (if it is the latest set) or History Void, then log the set. No timed hint needed.
    *   **Allow it with a timed hint:** Skip writes the slot's `prescriptionSnapshot` (as the prescribed branch does), and Correct decides "timed" from the snapshot's target when `durationSeconds` is nil.
*   ***Proposed Edit:***
    *   Location: §4, §7, item 17, Non-Goals.
    *   Change: applied after you choose.

### [E4] [`egm-design`, `egm-style`, `egm-zoom-out`] - Severity: Major
*   **Source ids:** C7-M3, Z8-3
*   **Affected Scope:** [Lines 64, 251-257](docs/designs/glance_log_put_down.md#L64-L257) (G6, §5)
*   **Discrepancy Description:** G6 says the card, header and rings "cannot disagree", but they can: the ring uses sessions *started* today and adds up every session's plan; the card uses one session "finished today". A session crossing midnight, or two sessions in one day, makes them differ.
*   **Rationale:** G6 claims more than the design delivers.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** G6 is your goal. Two options:
    *   **Narrow G6 (no new code):** "G6. Home shows what to do next before anything else. The card, the session header and the Sets today ring count done prescribed sets through `SetProgress`." Define the completed card as "the latest program session that started today and is finished". State that with two sessions in a day the card shows the latest and the ring shows both.
    *   **Keep G6 and share the logic:** the card and the ring use the same set of sessions, and the card sums the plans of every program session started today.
*   ***Proposed Edit:***
    *   Location: G6, §5 table, item 8.
    *   Change: applied after you choose.

### [E5] [`egm-comprehension`, `egm-zoom-out`] - Severity: Major
*   **Source ids:** C6-M6, Z8-13
*   **Affected Scope:** [Lines 73, 129, 261, 564-568](docs/designs/glance_log_put_down.md#L261) (Next card, `DayLabel`)
*   **Discrepancy Description:** "Next workout · Full Body B · Wednesday" makes the sheet's weekday label look like a due date, and `DayLabel` exists only to reorder the label.
*   **Rationale:** The weekday can read "Wednesday" on a Thursday.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** You chose this wording in D8 and knowingly kept the weekday. Options:
    *   **Keep D8:** keep `DayLabel` and add one sentence to §5 and CUJ 7: "The weekday is text from the sheet's day label, not a date the app computes. Accepted by the author (D8)."
    *   **Show the label unchanged:** "Next workout · Wednesday · Full Body B · Cycle 3 · Day 2", the sheet label as written. Removes `DayLabel.swift` and its tests.
*   ***Proposed Edit:***
    *   Location: §5, CUJ 7, items 9, 14, 23.
    *   Change: applied after you choose.

### [E6] [`egm-inventive-catalyst`, `egm-zoom-out`, `egm-design`] - Severity: Major
*   **Source ids:** Z5-6, Z8-5, C7-M5
*   **Affected Scope:** [Lines 19, 293-296](docs/designs/glance_log_put_down.md#L293-L296) (§9 clock rule)
*   **Discrepancy Description:** The clock rule leaves out Skip, Undo, History Correct and the `TargetEvent` change, and it cannot be checked: write code shares `GuidedSetView.swift` with layout code, and there is no git history. The reviewers propose a file-based rule backed by "a local git commit at upload".
*   **Rationale:** Without a diff, each fix during the gate needs an argument about whether the clock restarts.
*   ***AI Suggestion:*** ESCALATE
*   ***Justification:*** The reviewers could not know your project rule: nothing is committed to git until Epic 1 is finished, and `CHANGELOG.md` is the history until then (recorded in project memory, not in a file they read). Options:
    *   **Local git commit at upload:** one local commit (no remote) when the first TestFlight build is uploaded. Rule: "After upload, any diff that touches `Storage/`, `core/`, `ffi/`, or a Swift file that builds or appends a `DiaryEvent` (today: `GuidedSetView.swift`, `SessionListView.swift`, `HistoryView.swift`, `HomeView.swift`, `SettingsView.swift`) restarts the clock." Layout edits in those files also restart it, which errs on the safe side.
    *   **No git; checksum in the CHANGELOG:** same file list. At upload, record a SHA-256 of each listed file in the CHANGELOG entry (`shasum -a 256 <files>`). Any later build compares checksums.
*   ***Proposed Edit:***
    *   Location: §9, Overview line 19, item 29.
    *   Change: applied after you choose.

---

## Prioritized Findings & AI Suggestions

### [Issue 1] [`egm-codebase-details`, `egm-implementation-readiness`, `egm-style`] - Severity: Blocker
*   **Source ids:** IR-B2
*   **Affected Scope:** [Lines 288, 663-667, 786](docs/designs/glance_log_put_down.md#L663-L667) (§8, item 18, Verification Gate)
*   **Discrepancy Description:** The mismatch warning tells the user to tap "Rebuild projections", but that button is inside `#if DEBUG` (`SettingsView.swift:59-65`). TestFlight builds are Release builds, so during the gate there is no repair path.
*   **Rationale:** The gate's only repair path does not exist in the build the gate uses.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified in code. Needed under both E2 options.
*   ***Proposed Edit:***
    *   Location: item 18, plus a new bullet in §8.
    *   Change: add to item 18: "Move the 'Rebuild projections' button out of `#if DEBUG` into a 'Data' section, with a confirmation dialog ('Rebuild the screens from the diary? Your diary is not changed.'). It is the repair path during the TestFlight gate." Add to §8: "'Rebuild projections' is available in Release builds (today it is DEBUG-only)."

### [Issue 2] [`egm-codebase-details`, `egm-implementation-readiness`] - Severity: Blocker
*   **Source ids:** IR-B3
*   **Affected Scope:** [Lines 681-730, 776](docs/designs/glance_log_put_down.md#L726-L730) (item 26)
*   **Discrepancy Description:** Item 26 says `UnitsTests.swift` tests `SetSequence` and the target text. It does not. No test checks `describe`/`targetText`, and "a skipped set earns no XP" cannot be tested through `totalXP`.
*   **Rationale:** G7 and the D8 wording would ship with no automated check.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified: `UnitsTests.swift` has no `describe` or `targetText` case.
*   ***Proposed Edit:***
    *   Location: replace item 26.
    *   Change: "#### 26. `WorkoutAppTests/TargetTextTests.swift` (Create). One `describe`/`targetText` case per `Target` case: reps range ('Target 12–15 reps', en dash), single value, totalReps, seconds, failure, distance in each unit (m, km, ft, yd, mi), noTarget, unparsed, drop set. Plus a `@MainActor` store test of `XPPreview.compute`: a session with 2 done sets and 1 skipped set does not qualify (needs 3 working sets)." Update the Verification line to "existing 32 tests plus the new files".

### [Issue 3] [`egm-zoom-out`, `egm-comprehension`, `egm-style`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** Z5-3, C6-M3, C7-N20, Z8-9, IR-M4
*   **Affected Scope:** [Lines 162, 173, 219, 422-426, 503, 508](docs/designs/glance_log_put_down.md#L173) (§1, Alternative S, item 2)
*   **Discrepancy Description:** `append` returning ids has no consumer (Undo uses `SetView.eventId`, which is the record id, `Projector.swift:81`), and the single-event signature differs between line 173 and line 503.
*   **Rationale:** An unneeded Storage API change on the clock-restart list.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified. Nothing reads the ids.
*   ***Proposed Edit:***
    *   Location: §1 first bullet; item 2 first bullet; Alternative S rejection.
    *   Change: §1: "**`append` is unchanged.** Undo takes the record id from `SetView.eventId`, which the Projector sets to the `EventRecord.id` (`Projector.swift:81`). `lastEventId()` is removed, because nothing calls it and it can return the wrong record." Delete the `[UUID]` bullet from item 2. Alternative S rejection: "Undo uses `SetView.eventId`, which is always the voided set's own record id."

### [Issue 4] [`egm-zoom-out`, `egm-design`, `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** Z5-4, Z8-10, C7-N14, IR-M7, IR-M8
*   **Affected Scope:** [Lines 199-209, 591-595, 599, 612](docs/designs/glance_log_put_down.md#L199-L209) (§2, item 12)
*   **Discrepancy Description:** The draft model (origin enum per field, dated `Source`) is heavier than needed now that T2 rejected the intent guard. `nowItem?.id` does not exist (`NowItem` has no `id`). The existing `.onChange(of: nowItem) { prefill() }` is not replaced. Removing the draft after a warm-up or extra log blanks the planned set's fields. The reps source (target low end) has no `Source` case.
*   **Rationale:** As written it does not compile, and one path brings back the G4 wipe.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** T3 (same style, caption only) needs only "has the lifter edited this set?". Nothing needs a per-field origin.
*   ***Proposed Edit:***
    *   Location: §2 bullets 1-4; item 12 State, NOW and Prefill bullets.
    *   Change: §2: "Each set on screen may have a **draft**: the weight and reps the lifter typed, or the values Undo restored. Drafts are kept in a dictionary keyed by `NowItem.draftKey` (`PlannedSet.id` for a planned set, `adhoc:<name>` for an added exercise). Only edited or restored values are stored. Suggested values are never stored; they are recomputed whenever the set becomes NOW. The weight source caption shows while the set has no draft entry for the weight. A prescribed or ad-hoc log removes that set's draft; a warm-up or extra log keeps it." Item 12: replace `SetDraft`/`FieldValue`/`Source` with `drafts: [String: (weight: String?, reps: String?)]`; add `var draftKey: String` to `NowItem`; "Replace `.onChange(of: nowItem) { prefill() }` (`:118`) with `.onChange(of: nowItem?.draftKey, initial: true)`"; "Bind each field through a custom `Binding` that reads the draft value if present, else the computed suggestion, and writes into `drafts[key]`."

### [Issue 5] [`egm-inventive-catalyst`, `egm-design`, `egm-zoom-out`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** Z5-2, C7-M4, Z8-4, C7-N19, IR-M9
*   **Affected Scope:** [Lines 33, 59, 142, 180-195, 434-438, 597-609](docs/designs/glance_log_put_down.md#L180-L195) (G1, T2, §1, Alternative U, item 12)
*   **Discrepancy Description:** The 700 ms lock has no stated basis. A tap after it still saves the next set, and Risks does not say so. `lockedUntil: Date` with `.disabled(Date() < lockedUntil)` never re-enables the button (SwiftUI does not redraw on time). XCUITest cannot tap twice 100 ms apart.
*   **Rationale:** A remaining defect is unlisted, and the button can stay disabled.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Consistent with T2. The remaining case is visible and one tap from fixed.
*   ***Proposed Edit:***
    *   Location: §1 after the sequence; Alternative U; G1; item 12 Log set bullet.
    *   Change: §1: "The 700 ms lock covers an accidental double tap. It does not prove intent: a tap after the lock saves the next set. That set gets its own haptic and Last logged line, so it is visible and one tap from Undo (Risks)." Alternative U rejection: "The lock alone cannot stop a tap on a screen that has not reloaded from saving the same set twice. The pair covers a repeat of the same set and taps within 700 ms; it does not cover a deliberate-looking tap after 700 ms." G1 check: "a UI test that uses `doubleTap()` on Log set and asserts the count went up by 1, plus a unit test of the freshness check." Item 12: "`@State var locked = false`. On success: `locked = true`, then `Task { try? await Task.sleep(for: .milliseconds(700)); locked = false }`. `.disabled(locked)` on Log set, the add-set menu and Skip. A tap while locked is ignored and logged."

### [Issue 6] [`egm-zoom-out`, `egm-design`, `egm-style`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** Z5-10, C7-M6, Z8-11, IR-M19
*   **Affected Scope:** [Lines 190, 282, 291, 456, 507, 522-526, 597](docs/designs/glance_log_put_down.md#L282) (§1, §8, Alternative X, items 2, 4, 12)
*   **Discrepancy Description:** "Set saved" is logged in two places. "Tap ignored by the lock" is never logged. The "few days" retention claim has no source, and there is no collection step. Logging must happen after `context.save()` succeeds.
*   **Rationale:** The gate evidence is promised but not deliverable as written.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. The diary itself is the lasting evidence.
*   ***Proposed Edit:***
    *   Location: §8 first paragraph; §1 sequence; item 2 last bullet; item 12.
    *   Change: §8: "**`Log.session`** has one owner per event. `EventStore.append` logs each `SetLogged` and `SetVoided` after `context.save()` succeeds (record id, slot `block`/`slot`, set index, status; for a void, the target id). `SessionScreen` logs 'duplicate tap blocked' and 'tap ignored by the lock'. No weights, reps or exercise names. iOS keeps unified logs for a limited time that depends on log volume; there is no fixed retention. To collect them, connect the iPhone to Console.app or take a sysdiagnose soon after a suspected problem. The lasting gate evidence is the diary export plus the diary check." Remove "Log.session 'set saved'" from the §1 sequence.

### [Issue 7] [`egm-inventive-catalyst`, `egm-design`, `egm-style`, `egm-zoom-out`] - Severity: Major
*   **Source ids:** Z5-7, C7-N17, Z8-7 (part)
*   **Affected Scope:** [Lines 300, 470, 785](docs/designs/glance_log_put_down.md#L300) (Risks, NFR Performance, Verification)
*   **Discrepancy Description:** Home recomputes under the session screen after every write. The Risk names only the `WeekStats` decode; `XPPreview.compute` fetches every non-voided `SetView` too. "If it is slow" has no threshold.
*   **Rationale:** Competes with the haptic and save on the main actor.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified (`XPPreview.swift:67`).
*   ***Proposed Edit:***
    *   Location: Risks bullet 1; item 14 (new bullet); NFR Performance.
    *   Change: Risks: "Home recomputes `WeekStats` and `XPPreview` after every write, even under the session screen. Mitigation: item 14 recomputes only while Home is on screen. Threshold: Epic 1's 'show as saved within 100 ms' (Epic 1 design, NFR Performance, `:784`)." Item 14: "Gate `.task(id: store.revision)` (`HomeView.swift:82`) on `path.isEmpty`; when the path becomes empty, reload once if the revision changed." NFR: "The Log set path adds one fetch (the freshness check) to the existing save. Measure the tap-to-haptic time in Instruments before upload."

### [Issue 8] [`egm-design`, `egm-structural`, `egm-zoom-out`] - Severity: Major
*   **Source ids:** C7-M7, Z8-7, C7-N18, C7-N21
*   **Affected Scope:** [Lines 298-302](docs/designs/glance_log_put_down.md#L298-L302) (Risks)
*   **Discrepancy Description:** Risks has three bullets: one is a task, one repeats a Non-Goal, and none has a mitigation. Remaining failure modes are missing.
*   **Rationale:** The feature-spec standard asks for failure modes and mitigations.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. Keep it short; the escalations remove several candidate rows.
*   ***Proposed Edit:***
    *   Location: replace "### Risks".
    *   Change: "### 10. Risks and mitigations" with: (1) a tap after the lock saves the next set — mitigated by the haptic, the Last logged line and Undo; (2) the Home recompute (Issue 7); (3) after a rollback, an older build ignores `status` and shows skipped sets as empty working sets in counts and History — display only, the diary is unchanged; (4) iOS ending the app loses drafts (see Non-Goals); (5) if E1 = keep: rollback relies on the synthesized decoder ignoring the unknown `reason` key, which a test asserts (item 22). Move the UI-test bullet into item 27. Delete the "void cannot be reversed" bullet (Non-Goals covers it).

### [Issue 9] [`egm-comprehension`, `egm-structural`, `egm-zoom-out`, `egm-style`] - Severity: Major
*   **Source ids:** C6-M1, C7-M8, Z8-8, C6-N10, C7-N6
*   **Affected Scope:** [Lines 19, 61-66, 85, 135-144, 266-268](docs/designs/glance_log_put_down.md#L135-L144) (Goals, Open Questions, decisions table, §6)
*   **Discrepancy Description:** D1–D8 are cited everywhere but never stated. The D8 wording table is not in the doc. `concepts_brief.md` is not linked. Q1–Q4 are cited but never shown.
*   **Rationale:** A new reader cannot check G7 or follow the "Why" lines.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** A comprehension gap is not contestable.
*   ***Proposed Edit:***
    *   Location: rename "### Decisions made while drafting" to "### Decisions this plan is built on"; Open Questions; §6 first line.
    *   Change: add 8 rows above T1–T4, one line each (D1 clock starts at first TestFlight build; D2 one build; D3 counting unchanged, new card labels; D4 Last logged line until next log, Undo voids exact record, drafts stay with their set; D5 Resume = first pending set in plan order, Undo exception, Skip set; D6 "Cycle", "Week" = calendar week, template 0; D7 typo = weight/reps/duration, tap row to Correct; D8 wording = §6). Add to the header metadata: "**Brief:** [concepts_brief.md](../../concepts_brief.md) (decisions D1–D8) · **Builds on:** [Epic 1 design](./epic1_import_and_offline_logging.md)". Open Questions: "None." §6 first line: "This section is the complete D8 wording table."

### [Issue 10] [`egm-comprehension`, `egm-zoom-out`] - Severity: Major
*   **Source ids:** C6-M2, C6-N15, Z8-8 (terms part)
*   **Affected Scope:** [Lines 11, 133, 165-173, 203, 233-251](docs/designs/glance_log_put_down.md#L11) (Overview, Technical Plan)
*   **Discrepancy Description:** Core terms are undefined: diary, projection/`SetView`, slot, prescribed, covered, rotation and wrap, program version, added exercise, Epic 1, M1–M4, XP.
*   **Rationale:** Comprehension gap.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Most terms are defined in the Epic 1 design; link instead of copying (zoom-out's direction).
*   ***Proposed Edit:***
    *   Location: new "### Terms" at the start of the Technical Plan.
    *   Change: "Diary, `EventRecord`, projections and `SetView`, rotation, wrap and the `week` counter, warm-up and extra sets are defined in the Epic 1 design (Technical Plan, event table and rotation rules). This design adds: **slot** — one exercise line of a program day (`SlotRefValue`: `block`, `slot`); **prescribed set** — a planned set of a slot, as opposed to a warm-up or extra set; **covered** — a planned set that has a non-voided prescribed `SetView`, done or skipped; **added exercise** — an exercise added during a session, not in the plan; **XP preview** — the attendance-only level shown under the rings."

### [Issue 11] [`egm-comprehension`, `egm-structural`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** C6-M7, C7-M9, IR-N9 (anchor part)
*   **Affected Scope:** [Lines 295-296, 407, 419, 472](docs/designs/glance_log_put_down.md#L295-L296)
*   **Discrepancy Description:** "design doc `:NNN`" never names the file, and the rollback rule is never stated.
*   **Rationale:** `docs/designs/` holds three design docs, and the line numbers will move when item 29 edits that doc.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Comprehension gap.
*   ***Proposed Edit:***
    *   Location: every "design doc `:NNN`"; NFR Rollout.
    *   Change: replace with "Epic 1 design, <section> (`:NNN`)", for example "Epic 1 design, NFR > Rollout and rollback (`:789-790`)". NFR Rollout gets: "Rollback rule (Epic 1 design): data written by a newer build must open read-only in an older build, never be corrupted."

### [Issue 12] [`egm-comprehension`, `egm-style`, `egm-design`] - Severity: Major
*   **Source ids:** C6-M4, C7-M12, C7-M13
*   **Affected Scope:** [Lines 38, 50, 80-81, 263, 344](docs/designs/glance_log_put_down.md#L263)
*   **Discrepancy Description:** Home has three rings plus an XP line, not four rings. The four are never named. Line 263 says the rings keep their values, then changes one.
*   **Rationale:** Wrong count and a self-contradiction.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified (`HomeView.swift:108-117`).
*   ***Proposed Edit:***
    *   Location: all "four rings"; §5 bullet at line 263.
    *   Change: "the three rings and the XP preview". §5: "Home has three rings — **Workouts** (finished program sessions with at least 3 working sets this calendar week, out of planned days), **Sets today** (done prescribed sets of today's program sessions, out of their planned sets; with no session today, out of the next day's plan) and **Activity** (minutes this week, out of the goal) — plus the **XP preview**. Their formulas stay the same, except that skipped sets no longer count as sets (Sets today, Workouts qualification, XP)."

### [Issue 13] [`egm-comprehension`, `egm-style`] - Severity: Major
*   **Source ids:** C6-M5, C7-M16
*   **Affected Scope:** [Lines 40, 93, 111, 127-129, 256](docs/designs/glance_log_put_down.md#L127-L129)
*   **Discrepancy Description:** Full Body A has 20 planned sets in CUJ 1 and CUJ 4, and 21 in CUJ 7, the §5 table and the Problem section.
*   **Rationale:** These are acceptance texts.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** My error. The Problem section quotes what the screen showed during the author's test, so it keeps "20/21"; the examples use 20.
*   ***Proposed Edit:***
    *   Location: CUJ 7, §5 table, line 40.
    *   Change: CUJ 7 and the §5 table: "19 of 20 sets logged". Line 40 adds: "(from the author's test with the full program)".

### [Issue 14] [`egm-style`] - Severity: Major
*   **Source ids:** C7-M17
*   **Affected Scope:** [Line 129](docs/designs/glance_log_put_down.md#L129) (CUJ 7)
*   **Discrepancy Description:** "After a week without training, Home shows Cycle 3 · Day 1" contradicts the Given (next is Day 2). "Both are accurate" cannot be tested.
*   **Rationale:** Not testable.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: CUJ 7 last sentence.
    *   Change: replace with a new "### CUJ 8: Home after a week away. **Given:** the next workout is Cycle 3 · Day 2 and no session was logged in the current calendar week. **When:** the lifter opens Home. **Then:** the Next card reads 'Cycle 3 · Day 2', and This week reads '0 of 3 workouts'."

### [Issue 15] [`egm-style`, `egm-structural`] - Severity: Major
*   **Source ids:** C7-M11
*   **Affected Scope:** [Line 11](docs/designs/glance_log_put_down.md#L11)
*   **Discrepancy Description:** "Epic 1 milestones M1–M4 are done" is wrong: M3 has one manual check left.
*   **Rationale:** Status mismatch with `CHANGELOG.md` and the Epic 1 phase table.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified.
*   ***Proposed Edit:***
    *   Location: Overview line 11.
    *   Change: "Epic 1 (import and offline logging) has milestones M1–M5. M1, M2 and M4 are done. M3 has one manual check left: a full session logged on the iPhone in airplane mode."

### [Issue 16] [`egm-style`, `egm-structural`] - Severity: Major
*   **Source ids:** C7-M14
*   **Affected Scope:** [Lines 57-67](docs/designs/glance_log_put_down.md#L57-L67) (Goals)
*   **Discrepancy Description:** Not every goal has a CUJ or test, though line 57 says so.
*   **Rationale:** A tester cannot find each check.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: line 57 and each goal.
    *   Change: line 57: "Each goal names its check." Tags: G1 → UI `doubleTap()` test + freshness unit test; G2 → CUJ 2; G3 → CUJ 3 + D4 acceptance test; G4 → unit test (typed values survive an activity write) + manual; G5 → CUJ 1, CUJ 4; G6 → CUJ 1, CUJ 7, `HomeFocusTests`; G7 → `TargetTextTests` + review of §6; G8 → CUJ 6 + D7 acceptance test; G9 → `UndoHoldTests`/`EventsTests` decode test (if E1 = keep) or "no format change" (if Cut).

### [Issue 17] [`egm-style`] - Severity: Major
*   **Source ids:** C7-M15
*   **Affected Scope:** [Line 67](docs/designs/glance_log_put_down.md#L67) (G9)
*   **Discrepancy Description:** "Nothing in this pass can lose or corrupt diary data" is an absolute claim the design cannot prove.
*   **Rationale:** Issues E1 and E3 show ways it could.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: G9 heading.
    *   Change: "**G9. The diary stays readable by the previous build.**"

### [Issue 18] [`egm-structural`, `egm-design`, `egm-style`] - Severity: Major
*   **Source ids:** C7-M10, Z5-8
*   **Affected Scope:** [Lines 314-462](docs/designs/glance_log_put_down.md#L314-L462) (Alternatives)
*   **Discrepancy Description:** Rejections credit "the author" or named reviewers with no link. Alternatives C, G and O give no real trade-off. Alternative B's rejection counts clock time only.
*   **Rationale:** The standard's Alternatives Rule.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Links now exist: the brief records D1–D8 and the brainstorm review.
*   ***Proposed Edit:***
    *   Location: each "Reason for Rejection"; the Alternatives intro.
    *   Change: author rejections become "Rejected by author ([brief D<n>](../../concepts_brief.md)): <trade-off>"; T-decision rejections become "Rejected by author (T<n>, this document)". Brainstorm-review rejections become "Rejected in the brainstorm review ([brief, Analysis](../../concepts_brief.md)): <trade-off>", without reviewer names. Alternative C: "it would change prefill, and so the saved values, during the data-loss gate; the gain (automatic weight increases) can wait." Alternative G: "the dark glass style chosen for Epic 1 (CHANGELOG 2026-11-22, visual design)". Alternative O: Pros "'Set saved' is shorter"; reason "once the card has moved on, only a line that names the exercise identifies what Undo will remove". Alternative B: add "It delays the first upload by the size of this pass." Intro: describe the three groups and their sources.

### [Issue 19] [`egm-zoom-out`, `egm-codebase-details`, `egm-style`] - Severity: Nit
*   **Source ids:** Z5-9, Z8-14, IR-N6
*   **Affected Scope:** [Lines 239-247, 543, 598, 622](docs/designs/glance_log_put_down.md#L239-L247)
*   **Discrepancy Description:** `isLogged` already ignores status, so plan order already passes over skipped sets. The rename claims a behaviour change.
*   **Rationale:** Misleading, and the rename breaks callers mid-build (IR-M1).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Verified (`SetSequence.swift:95-99`).
*   ***Proposed Edit:***
    *   Location: §4 table and bullets; items 5, 6, 13.
    *   Change: keep `SetSequence.isLogged` unchanged, and add one sentence: "`isLogged` already counts a skipped set as covered, so Resume passes over it with no change." `SetProgress` keeps only `isDone`, `progress`, `isWorking` and `plan`. Remove the rename from items 6 and 13.

### [Issue 20] [`egm-comprehension`, `egm-implementation-readiness`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** C6-N13 (skip and repeat parts), IR-M20
*   **Affected Scope:** [Lines 213-219, 610-613](docs/designs/glance_log_put_down.md#L213-L219) (§3, item 12)
*   **Discrepancy Description:** The Last logged format leaves the unit, the 1-based set number, warm-up naming, timed and no-weight sets open. Undo of a skipped set has no values to restore. After an Undo, the line can fall back to an older set, so a second Undo could void it. Restored values must be converted to the display unit.
*   **Rationale:** Undefined behaviour on the write path.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Brief D4 says "Undo handles the last saved set", so a second Undo of an older set is not intended.
*   ***Proposed Edit:***
    *   Location: §3 Last logged bullets; item 12.
    *   Change: "The line is built with the existing `describe(_ s: SetView)` (`GuidedSetView.swift:240-248`): 'Last logged · Lat pulldown, set 2 · 100 lb × 12' (1-based set number; weight in the display unit; '· 45 sec' for a timed set; reps only when there is no weight; 'Warm-up' or 'Extra set 1' in place of 'set N' for those kinds; '· Skipped' for a skip). After an Undo, the line is hidden until the next successful log, so Undo only ever reaches the set just saved. Undo of a skipped set voids it and reopens the set with normal prefill (a skip has no values). Restored values are converted to the display unit as prefill does (`:256-257`)."

### [Issue 21] [`egm-zoom-out`] - Severity: Nit
*   **Source ids:** Z8-12
*   **Affected Scope:** [Line 615](docs/designs/glance_log_put_down.md#L615)
*   **Discrepancy Description:** The reviewer proposes cutting the on-screen consecutive numbering of extra sets, as no goal needs it.
*   **Rationale:** Scope.
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** The author asked for it in the brainstorm: "Keep extra-set IDs stable in the diary and show consecutive numbering on screen" (`concepts_brief.md`, Key Decisions, D4). The design failed to say so in the feature range (Issue 22 fixes that).
*   ***Proposed Edit:***
    *   Location: none.
    *   Change: none.

### [Issue 22] [`egm-comprehension`] - Severity: Nit
*   **Source ids:** C6-N14
*   **Affected Scope:** [Lines 266-271, 615, 672](docs/designs/glance_log_put_down.md#L266-L271)
*   **Discrepancy Description:** Extra-set renumbering appears only in the implementation plan.
*   **Rationale:** Visible behaviour missing from the feature range.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: §6, new bullet.
    *   Change: "Extra sets are numbered 1, 2, 3 on screen among the non-voided extras of a slot. The stored `setIndex` does not change (D4)."

### [Issue 23] [`egm-comprehension`, `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** C6-N12, IR-M12, IR-N8
*   **Affected Scope:** [Lines 251-257, 556-562, 633-645](docs/designs/glance_log_put_down.md#L556-L562) (§5, items 8, 14, 15)
*   **Discrepancy Description:** `HomeFocus` has no typed signature. Where cycle and day come from, whether day is 0-based, what an open free session shows, condition order and HomeView's new fetches are undefined. `RootView` has no `EventStore` environment.
*   **Rationale:** An implementer would guess.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: item 8; item 14 (new "Data" bullet); item 15.
    *   Change: item 8: "`enum HomeFocus: Equatable { case active(title: String, cycle: Int?, dayNumber: Int?, done: Int, total: Int); case activeFree; case completedToday(title: String, done: Int, total: Int, skipped: Int); case next; case noProgram }`. `static func compute(openSession: SessionView?, latestFinishedToday: SessionView?, progress: (SessionView) -> (done: Int, skipped: Int, total: Int), hasActiveVersion: Bool) -> HomeFocus`. Order: an open program session → `.active` (cycle = `SessionView.week`, dayNumber = `dayIndex + 1`); an open free session → `.activeFree` ('Free session' with Resume); else the latest finished program session started today → `.completedToday`; else `.next` if there is an active version; else `.noProgram`." Item 14 Data: "`reload()` also fetches the open session, the program sessions started today and their sets, and computes `progress` through `SetProgress`." Item 15: "Add `@Environment(EventStore.self)` to `RootView`."

### [Issue 24] [`egm-comprehension`] - Severity: Nit
*   **Source ids:** C6-N16
*   **Affected Scope:** [Line 257](docs/designs/glance_log_put_down.md#L257)
*   **Discrepancy Description:** The "Otherwise" row of the Home table is hard to parse.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Readability.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: §5 table, "Otherwise" row.
    *   Change: "| Otherwise | none (the Next card is first) | first |".

### [Issue 25] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M1, IR-M21, IR-N5
*   **Affected Scope:** [Lines 486-772](docs/designs/glance_log_put_down.md#L486) (whole plan)
*   **Discrepancy Description:** There are no phases. The stated order breaks the build (`Log.session` is used before it is added; renames break callers). Accessibility ids are listed in a test item. New types have no declaring type or isolation.
*   **Rationale:** The implementation-readiness standard requires buildable phases.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: start of the plan, and item headings.
    *   Change: add "### Phases" with: **P1** Storage and support (items 4, 1, 2; build; store tests). **P2** Domain (items 5–11; build; tests 21, 23, 24, 26). **P3** Session screen and All sets (items 12–13; build; tests 27–28 session parts). **P4** Home, Root, Program, History, Settings (items 14–18; build; remaining UI tests). **P5** Diary check (items 3, 19, 25 per E2). **P6** Project file and docs (items 20, 29, 30; Release build check). Each phase ends with a successful Debug build and its named tests passing. Move the accessibility ids (`lastLoggedLine`, `undoButton`, `restoredBanner`, `setChip`, `skipSetButton`, `focusCard`) into items 12–14. Declare `enum SetProgress` and `enum HomeFocus` as MainActor (they read `@Model` objects), `nonisolated enum DayLabel`; new tests use Swift Testing, `@MainActor` where they touch the store.

### [Issue 26] [`egm-style`, `egm-implementation-readiness`, `egm-codebase-details`, `egm-structural`, `egm-comprehension`] - Severity: Major
*   **Source ids:** IR-M2, C6-N8, C7-N10
*   **Affected Scope:** [Lines 133, 486, 757, 767, 775-777](docs/designs/glance_log_put_down.md#L775-L777)
*   **Discrepancy Description:** Two path bases. The test command has no `-project` flag. No command lists the Release `.app`.
*   **Rationale:** Commands fail from the repo root.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: header metadata; line 486; Verification.
    *   Change: metadata: "**Paths:** app source paths are relative to `ios/WorkoutApp/WorkoutApp/`; test and project paths to `ios/WorkoutApp/`; docs and commands to the repo root." Verification: `xcodebuild test -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WorkoutAppTests` (and `-only-testing:WorkoutAppUITests`); Release check: `xcodebuild build -project ios/WorkoutApp/WorkoutApp.xcodeproj -scheme WorkoutApp -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build` then `find build/Build/Products/Release-iphonesimulator/WorkoutApp.app -name '*.xlsx'` must print nothing; Rust: `cargo test --workspace`.

### [Issue 27] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M11
*   **Affected Scope:** [Lines 536, 576](docs/designs/glance_log_put_down.md#L536) (items 5, 10)
*   **Discrepancy Description:** `SetProgress.plan(for session:)` cannot serve WeekStats' no-session case (next day's plan). The cache is not explained; the duplicate is cited at two ranges.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Not buildable as specified.
*   ***Justification:*** Valid (`WeekStats.swift:56-57`).
*   ***Proposed Edit:***
    *   Location: item 5 last bullet.
    *   Change: "`static func plan(versionId: UUID?, dayIndex: Int?, cache: inout [UUID: Program], in ctx: ModelContext) throws -> [PlannedSet]`. `cache` holds decoded programs per version id for the duration of one computation. Replaces the copies at `WeekStats.swift:51-55` and `GuidedSetView.swift:216-220`. MainActor (it reads `VersionView` and calls `CoreBridge`)."

### [Issue 28] [`egm-codebase-details`, `egm-style`, `egm-implementation-readiness`] - Severity: Major
*   **Source ids:** IR-M13
*   **Affected Scope:** [Lines 634-639](docs/designs/glance_log_put_down.md#L634-L639) (item 14)
*   **Discrepancy Description:** The Next card has no rule for a missing weekday ("Day A" in the broken fixture). Existing accessibility ids (`nextDayLabel`, `startButton`, `programLink`) that four UI tests use are not kept. "Cycle" would appear twice on one card.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Would break existing UI tests.
*   ***Justification:*** Verified against `ImportReviewUITests.swift` and `WorkoutAppUITests.swift`.
*   ***Proposed Edit:***
    *   Location: item 14 Next card bullets.
    *   Change: "Keep every existing accessibility id (`nextDayLabel`, `startButton`, `programLink`, `resumeButton`, `loggedCountLabel`). Header: 'Next workout'. `nextDayLabel`: '<title> · <weekday> · Cycle <n> · Day <d>', leaving out the weekday segment when there is none. The header link (`programLink`) reads 'Program' (the cycle is already in the line)."

### [Issue 29] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M14 (Save rule part)
*   **Affected Scope:** [Lines 123, 276, 660, 753](docs/designs/glance_log_put_down.md#L660)
*   **Discrepancy Description:** Item 17 allows an empty weight, but the spec and item 28 say "Save stays disabled while a field is blank". "The number field" is not named.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Contradiction.
*   ***Justification:*** Bodyweight sets have no weight, so a blank weight must be allowed.
*   ***Proposed Edit:***
    *   Location: CUJ 6, §7, items 17 and 28.
    *   Change: one rule everywhere: "Save stays disabled while the reps field (or seconds, for a timed set) is blank or not a whole number, or while a non-blank weight does not parse. A blank weight is allowed (bodyweight)."

### [Issue 30] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M15
*   **Affected Scope:** [Lines 618-626](docs/designs/glance_log_put_down.md#L618-L626) (item 13)
*   **Discrepancy Description:** The Skip event leaves `unit`, `setGroupIndex`, `techniqueKind`, `prescriptionSnapshot`, `versionId`, `dayIndex`, sheet behaviour, draft, lock and haptic open.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Undefined write.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: item 13 Skip bullet.
    *   Change: "Skip builds the same `SetLogged` as the prescribed branch (`GuidedSetView.swift:297-305`), including `prescriptionSnapshot`, with `Performed(reps: nil, load: nil, unit: <current unit>, durationSeconds: nil, distance: nil, rpe: nil, status: .skipped, note: nil)`. It is blocked while locked, starts the lock, fires the success haptic, removes that set's draft, and leaves the All sets sheet open."

### [Issue 31] [`egm-codebase-details`, `egm-implementation-readiness`] - Severity: Major
*   **Source ids:** IR-M16
*   **Affected Scope:** [Lines 675-679](docs/designs/glance_log_put_down.md#L675-L679) (item 20)
*   **Discrepancy Description:** The JSON project format writes per-configuration settings as `"KEY[config=Release]"`; the pattern may not match a synchronized folder.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Not buildable as specified.
*   ***Justification:*** Matches `project.xcproj:179-209`.
*   ***Proposed Edit:***
    *   Location: item 20.
    *   Change: "Add `\"EXCLUDED_SOURCE_FILE_NAMES[config=Release]\": \"*.xlsx\"` to the `WorkoutApp` target's build settings. The app bundles no other `.xlsx`. Confirm with the Release check in Verification. If the setting does not exclude resources from the synchronized folder, move `DebugFixtures/` out of `WorkoutApp/` and add it as a folder with Debug-only membership."

### [Issue 32] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`, `egm-design`] - Severity: Major
*   **Source ids:** IR-M17, C7-N19
*   **Affected Scope:** [Lines 732-755](docs/designs/glance_log_put_down.md#L732-L755) (items 27, 28)
*   **Discrepancy Description:** The UI test steps cannot be built: the first slot is bench press with 3 sets, so `nowExercise` does not change; disabled-button taps; "3 of N"; two `tap()`s 100 ms apart; region-dependent units; unnamed fixtures.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Not buildable.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: items 27 and 28.
    *   Change: item 27: "Between taps, wait for `setChip` to read 'Set N of 3' and for `logSetButton.isEnabled`. Assert '3 of 20 sets logged'. After relaunch, assert the `focusCard` text and that `setChip` reads 'Set 1 of 3' for the second exercise." Item 28: launch with `-reset-store` and set the unit to lb in Settings first; G1 uses `doubleTap()`; each case names the exercise, the ids and the expected strings; "background and foreground" is stated as the stand-in for locking the phone; the D7 case logs '100 × 21' on Lat pulldown, finishes, then corrects; relaunch means launching with no arguments.

### [Issue 33] [`egm-style`, `egm-codebase-details`] - Severity: Major
*   **Source ids:** IR-M18 (non-DiaryCheck part)
*   **Affected Scope:** [Line 753](docs/designs/glance_log_put_down.md#L753)
*   **Discrepancy Description:** "Relaunch with `-in-memory-store` off" means nothing; no test uses that flag.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Not buildable.
*   ***Justification:*** Verified: the UI tests use `-reset-store`.
*   ***Proposed Edit:***
    *   Location: item 28, D7 case.
    *   Change: "relaunch with empty launch arguments (no `-reset-store`)".

### [Issue 34] [`egm-codebase-details`, `egm-implementation-readiness`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M10
*   **Affected Scope:** [Lines 600-609](docs/designs/glance_log_put_down.md#L600-L609) (item 12)
*   **Discrepancy Description:** Retry always calls `logSet(item, kind: .prescribed)`, but every `append` on the screen sets `saveError`. After a failed Undo, Skip, activity, warm-up or extra set, Retry would save the NOW set as prescribed.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Writes unintended data during the gate.
*   ***Justification:*** Verified (`GuidedSetView.swift:174`, `:271-281`).
*   ***Proposed Edit:***
    *   Location: item 12, new bullet.
    *   Change: "Store the failed action in `@State var pendingRetry: PendingRetry?`, where `enum PendingRetry { case log(NowItem, SetKind), undo(UUID), skip(PlannedSet), other(() -> Void) }`. The Retry button beside the save error replays only that action and clears it on success."

### [Issue 35] [`egm-implementation-readiness`, `egm-codebase-details`, `egm-style`] - Severity: Major
*   **Source ids:** IR-M3
*   **Affected Scope:** [Lines 494, 611](docs/designs/glance_log_put_down.md#L494) (item 1)
*   **Discrepancy Description:** The extra `TargetEvent` initializer clashes with the memberwise one and makes existing calls ambiguous; `VoidReason` has no isolation.
*   ***AI Suggestion:*** PROPOSE FIX (only if E1 = keep; removed if E1 = Cut)
*   **Rationale:** Will not compile.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: item 1.
    *   Change: "Add `var reason: String?` to `TargetEvent` and keep the memberwise initializer (its `reason` defaults to nil, so existing calls compile). Add `nonisolated enum VoidReason: String, Sendable { case undo }`. Undo writes `TargetEvent(targetEventId: id, reason: VoidReason.undo.rawValue)`. `TargetEvent` is the shared payload of `SetVoided` and `ActivityVoided`."

### [Issue 36] [`egm-design`, `egm-style`] - Severity: Nit
*   **Source ids:** C7-N9, IR-N11
*   **Affected Scope:** [Lines 203, 221, 276-277, 494, 574, 593, 602, 659](docs/designs/glance_log_put_down.md#L203)
*   **Discrepancy Description:** Stale code line references and a wrong type name (`SessionScreen`, not `GuidedSetView`).
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Accuracy.
*   ***Justification:*** Verified by the reviewers.
*   ***Proposed Edit:***
    *   Location: as listed.
    *   Change: `SetSequence.swift:17` → `:18`; `JSON.swift:24-36` → `:25-37`; `HistoryView.swift:126-130` → `:131-135`; `:130` → `:135`; `TargetEvent :86-88` → `:87-89`; WeekStats `:36` → `:35`; `reload :212-230` → `:213-229`; NOW card `:141-195` → `:144-196`; History swipe `:51-57` → `:52-59`; `describe :30-39` → `:30-41`. Write "`SessionScreen` (in `GuidedSetView.swift`)" at first mention.

### [Issue 37] [`egm-style`] - Severity: Nit
*   **Source ids:** C7-N2, C7-N3, C7-N4, C7-N5
*   **Affected Scope:** [Lines 13, 23, 33, 59](docs/designs/glance_log_put_down.md#L13-L59)
*   **Discrepancy Description:** Unmeasurable or imprecise wording: "without thinking about the app"; "records sets correctly" plus "found" for an inferred defect; "copied values"; "guard window" undefined.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Precision.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: lines 13, 23, 33, 59.
    *   Change: 13: "with one glance and one tap"; 23: "it saves each tapped set, but does not confirm the save, and has two defects (one observed, one inferred from the code) that can write wrong data"; 33: "prefilled values" and "The duplicate is hidden…"; 59: "within the 700 ms guard window (T2)".

### [Issue 38] [`egm-structural`, `egm-style`] - Severity: Nit
*   **Source ids:** C7-N8, C7-N7 (label part), C7-N11, C7-N24, C7-N25
*   **Affected Scope:** [Lines 135-161, 245, 306, 474](docs/designs/glance_log_put_down.md#L146-L161)
*   **Discrepancy Description:** Diagram borders off by one column; Domain labelled "pure"; citation formatting mixed; Alternatives intro says two groups; mixed H3 numbering; no Additional Resources.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Structure.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: as listed.
    *   Change: fix the diagram borders; label "Domain (logic, unit-tested)"; put every `file:line` in a code span with its file name; Alternatives intro names three groups; number all Technical Plan H3s (Terms and Decisions become 0a/0b, or unnumbered with Risks as 10); add "### Additional Resources" with the brief, the Epic 1 design and the five review reports.

### [Issue 39] [`egm-style`] - Severity: Nit
*   **Source ids:** C7-N22, C7-N23
*   **Affected Scope:** [Lines 431, 449, 469, 471](docs/designs/glance_log_put_down.md#L431-L471)
*   **Discrepancy Description:** "About 1 s longer" has no source; "one extra keystroke" undercounts; `Log.swift:3-4` covers coach text and weights only; VoiceOver does not announce a state "for 700 ms".
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Accuracy.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: as listed.
    *   Change: 431: "until the finger lifts, plus about 700 ms"; 449: "typing both values on every set"; 469: "This pass extends the rule at `Log.swift:3-4` to reps and exercise names"; 471: "During the 700 ms lock, VoiceOver reads the button as dimmed."

### [Issue 40] [`egm-codebase-details`, `egm-implementation-readiness`, `egm-style`] - Severity: Nit
*   **Source ids:** IR-N7
*   **Affected Scope:** [Lines 545, 625, 651](docs/designs/glance_log_put_down.md#L545)
*   **Discrepancy Description:** `ProgramDetailView.swift:80` also uses `describe`, so the Program screen changes too.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Unstated side effect.
*   ***Justification:*** Intended: one wording everywhere (G7).
*   ***Proposed Edit:***
    *   Location: item 6 and item 16.
    *   Change: item 6: "…The All sets list, the Next line and the Program screen chips (`ProgramDetailView.swift:80`) use the same function, so they change too." Item 16: add "The day cards' target chips change through item 6."

### [Issue 41] [`egm-codebase-details`, `egm-style`, `egm-implementation-readiness`] - Severity: Nit
*   **Source ids:** IR-N9 (placement part), IR-N10
*   **Affected Scope:** [Lines 757-771](docs/designs/glance_log_put_down.md#L757-L771) (items 29, 30)
*   **Discrepancy Description:** Item 29 inserts before `:1209`, which would put milestone text under the new heading. "Logging card" and "History Correct" have no anchors. The Epic 1 target-file list is not updated. The CHANGELOG entry goes under Unreleased in today's section, and `lastEventId()` and the flash need a Removed entry.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Accuracy.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: items 29 and 30.
    *   Change: item 29: "insert after line 1207"; "logging card (`:428`)"; "add the new files to the Epic 1 iOS target-file list (`:1543-1826`)"; cite by section name, since lines shift. Item 30: "Under **Unreleased**, in the section for the build date: Added, Changed, Fixed (double tap, prefill wipe), Removed (`lastEventId()`, the 'Saved ✓' flash). One entry per feature, not per file."

### [Issue 42] [`egm-style`] - Severity: Nit
*   **Source ids:** IR-N12, IR-N13, IR-N14, IR-N15, IR-N16
*   **Affected Scope:** [Lines 495, 507, 592, 602-613, 634-635, 696-784](docs/designs/glance_log_put_down.md#L495)
*   **Discrepancy Description:** Mixed rule and fact in the encoder sentence; slot field names; `lastLogged` described as state; fragments and loose pronouns; test and verification wording.
*   ***AI Suggestion:*** PROPOSE FIX
*   **Rationale:** Precision.
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Location: as listed.
    *   Change: apply IR N12–N16 as written in `implementation_readiness_report.md` (encoder sentence; "slot (`block`, `slot`)"; "`lastLogged`, re-read from storage on every reload"; imperative verbs in item 12; "set `hold` to that planned set"; enum case names in item 14; test wording at 696, 697, 710, 715, 776, 778, 784).

### [Issue 43] [`egm-comprehension`] - Severity: Nit
*   **Source ids:** C6-N11
*   **Affected Scope:** [Line 221](docs/designs/glance_log_put_down.md#L221)
*   **Discrepancy Description:** `TargetEvent` is not said to be the payload of `SetVoided` and `ActivityVoided`.
*   ***AI Suggestion:*** PROPOSE FIX (only if E1 = keep)
*   **Rationale:** Comprehension.
*   ***Justification:*** Covered by Issue 35's text when E1 = keep.
*   ***Proposed Edit:***
    *   Location: §3, `reason` paragraph.
    *   Change: "`TargetEvent`, the shared payload of `SetVoided` and `ActivityVoided`, gains…"

### [Issue 44] [`egm-comprehension`] - Severity: Nit
*   **Source ids:** C6-N9
*   **Affected Scope:** [Line 675](docs/designs/glance_log_put_down.md#L675)
*   **Discrepancy Description:** `project.xcproj` "is not the usual Xcode file name; the standard name is `project.pbxproj`".
*   **Rationale:** Possible wrong file name.
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** The file exists as `ios/WorkoutApp/WorkoutApp.xcodeproj/project.xcproj`, in Xcode's JSON project format. There is no `project.pbxproj`.
*   ***Proposed Edit:***
    *   Location: none.
    *   Change: none.

### [Issue 45] [`egm-inventive-catalyst`] - Severity: Nit
*   **Source ids:** Z5-13
*   **Affected Scope:** [Line 286](docs/designs/glance_log_put_down.md#L286)
*   **Discrepancy Description:** DiaryCheck compares membership, not values.
*   **Rationale:** A lost correction would go undetected.
*   ***AI Suggestion:*** DECLINE
*   ***Justification:*** ProjectorTests already check that a rebuild equals the step-by-step result, including corrections. Value comparison grows the check (Stage 8 also advises against it).
*   ***Proposed Edit:*** none.

### [Issue 46] [`egm-design`] - Severity: Nit
*   **Source ids:** C7-N1 (wording part)
*   **Affected Scope:** [Line 11](docs/designs/glance_log_put_down.md#L11)
*   **Discrepancy Description:** "No network" conflicts with `AppTransaction`.
*   **Rationale:** Accuracy.
*   ***AI Suggestion:*** DECLINE
*   ***Justification:*** Both E2 options remove `AppTransaction`, which makes the sentence true again.
*   ***Proposed Edit:*** none.

### [Issue 47] [`egm-implementation-readiness`] - Severity: Nit
*   **Source ids:** IR-N3 (TestSupport part)
*   **Affected Scope:** [Lines 717-724](docs/designs/glance_log_put_down.md#L717-L724)
*   **Discrepancy Description:** DiaryCheck tests need a container helper in `TestSupport.swift`.
*   **Rationale:** Missing file in the list.
*   ***AI Suggestion:*** DECLINE
*   ***Justification:*** Only applies to the automatic E2 option's separate context. Under either E2 option as now written, the check runs on the store's context, which `makeStore()` already provides.
*   ***Proposed Edit:*** none.

---

**Counts:** 6 ESCALATE, 42 PROPOSE FIX (issues 1–20, 22–43, with 35 and 43 conditional on E1), 2 CONTEST (21, 44), 3 DECLINE (45–47).
