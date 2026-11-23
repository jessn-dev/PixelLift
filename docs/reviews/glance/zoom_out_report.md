# Goldfish Review Report

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/glance_log_put_down.md` (lines 1-790)
**Stage:** 5, Initial Zoom Out Review
**Baseline context given to reviewers:** `docs/designs/epic1_import_and_offline_logging.md`, `CHANGELOG.md`

## Reviewer Status

| Reviewer | Status |
| --- | --- |
| `egm-zoom-out` | completed |
| `egm-inventive-catalyst` | completed |

**Severity breakdown:** 🔴 0 Blocker, 🟡 7 Major, 🟢 6 Nit.

**Overall:** Both reviewers agree the problem is real. They traced it in the code. `reload()` calls `prefill()` after every write (`GuidedSetView.swift:225`), and `logged` is refreshed only by the async `.task(id: store.revision)` (`:117`, `:222`). So both the double-tap race and the wipe of typed values exist today. Both reviewers also accept the overall structure: the diary is the only source of truth, the SwiftData schema does not change, and the screens are derived from projections.

The findings are about scope and seams:

* The zoom-out reviewer finds that several parts of the pass are heavier than the defects need: the Undo hold across relaunch, the `append` ids, the draft dictionary and the DiaryCheck wiring. These parts also sit in files whose changes restart the 2-week clock (line 296).
* The inventive-catalyst reviewer finds three places where the design does not fully remove the defect class it targets:
  * the next-set double tap
  * "Restored" values after a relaunch
  * the Home recompute

The synthesizer checked these claims against the source:

* `SetView.eventId` is the diary record id (`Projector.swift:81`).
* `SetSequence.isLogged` ignores status (`SetSequence.swift:95-99`).
* `prefill()` takes the weight from the newest non-voided set of the exercise (`GuidedSetView.swift:254`).
* `XPPreview.compute` fetches every non-voided `SetView` (`XPPreview.swift:67`).

The two reviewers disagree in two places, noted under findings 2 and 4. The author has to decide those.

---

## 🔴 Blocker

None.

---

## 🟡 Major

### 1. The Undo hold across relaunch costs a lot and restores the position but not the values - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`, `egm-inventive-catalyst`
* **Affected Scope:** Lines 63 (G5), 79, 105 (CUJ 3), 141 (T1), 199-207, 219-229, 404-415, 478, 494-497, 505-506, 548-554, 592-594, 607, 612, 687-698, 751
* **Discrepancy Description:**
  * **Cost (zoom-out).** To keep an Undo correction across an app relaunch, the design adds:
    * the only diary format change in the pass (`reason` on `SetVoided`)
    * `EventStore.recentUndoVoids`
    * `EventStore.setView(eventId:)`
    * `UndoHold.swift` and its tests
    * a `hold` state with `SetSequence.now(plan:logged:hold:)`
    * an accepted deviation from brief D5 (line 229)

    The case it serves is narrow. The lifter taps Undo, the app dies before the set is logged again, and an earlier set in plan order is still pending. When sets are done in plan order, the voided set is already the first pending set, so plain plan order lands on it with no hold.
  * **Gap (inventive-catalyst).** After a relaunch, the hold comes back from the diary, but the `restored` draft does not, because drafts live in memory only (Non-Goal, line 79). The "Restored · edit and log again" banner depends only on `hold` (line 607), so it shows anyway. With no draft, `prefill()` runs. It takes the weight from the newest non-voided set of the exercise, which is set 1 because set 2 is voided (`GuidedSetView.swift:254`). It takes the reps from the low end of the target. The banner says "Restored" over values that did not come from the voided record. If the lifter trusts it and taps Log set, the diary gets values the lifter never entered. That is the defect class this pass exists to remove.
* **Rationale & Recommendation:** Choose one of these two directions. Do not keep the current half-way state.
  * **Cut (zoom-out).** Reuse the existing pick override. `adHoc = .planned(p)` already overrides NOW (`GuidedSetView.swift:121`) and is cleared once that set is logged (`:224`). On Undo:
    1. Void the set.
    2. Set `adHoc = .planned(p)`.
    3. Put the voided values in the fields.

    After a relaunch, Resume falls back to plan order. This removes T1, Alternatives P, Q and R, `UndoHold`, both store queries, plan item 22 and the D5 deviation. It does change D5's relaunch clause and CUJ 3's last sentence, so the author has to sign off.
  * **Keep it and complete it (inventive-catalyst).** Have `UndoHold.find` return the target `SetView`, not a `PlannedSet`. The voided `SetView` keeps its values, because `Projector.swift:89` only sets `voided = true`. When a hold is active and no draft exists, build the `restored` draft from that `SetView` before falling back to prefill. Extend the "Undo then relaunch" UI test (line 751) to check the values. In either case, never show "Restored" over values that did not come from the voided record.

### 2. The next-set double tap is guarded only by the 700 ms timer - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst` (with a counterpoint from `egm-zoom-out`)
* **Affected Scope:** Lines 33, 59 (G1), 142 (T2), 175-195, 428-438, 597-599
* **Discrepancy Description:** The freshness check (`isCovered`) catches only a second save of the *same* planned set. Line 33 describes two defects, and the worse one saves the *next* set with copied values. After the reload, NOW is the next set. A second tap that lands after the 700 ms lock but inside the old 1-second flash window still saves that set with prefilled values the lifter never entered. G1 tests only a 100 ms gap, so it cannot see this case. Alternative U (lines 434-438) reads as if the lock plus the check covers everything. It covers only the same-set case.
* **Counterpoint (zoom-out, N3):** The zoom-out reviewer goes the other way and calls the guard over-built. `EventStore.append` is synchronous on the main actor. If `logSet` refreshes `logged` right after a successful append, the screen is never stale, so the lock plus *either* an inline refresh *or* the re-read is enough. The two reviewers agree the current pair is the wrong shape. They disagree on whether it needs more or less.
* **Rationale & Recommendation:**
  * Settle what the guard must protect against. If it is "a tap that was not meant for the next set", a time window alone cannot prove that.
  * The inventive-catalyst direction uses intent: hold Log set while every field of the new NOW set is still `suggested` *and* the last save was under N seconds ago, where N is well below any real set plus rest. Any edit to a field releases the hold at once. The 700 ms lock can stay as visual feedback. This needs per-field origin tracking, which bears on finding 4. Warm-up and extra sets need the same rule, keyed on their draft.
  * Whichever direction is chosen, add a G1 case for a second tap between 700 ms and 1 s, and rewrite Alternative U's rejection so it states what the pair does and does not cover.

### 3. `append` returning record ids has no consumer - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (confirmed by the synthesizer against `Projector.swift:81`)
* **Affected Scope:** Lines 162, 173, 219, 422-426, 503, 508
* **Discrepancy Description:** Line 219 and plan item 2 say Undo needs the id that `append` returned. But the Last logged line is derived from storage (line 213, plan item 12 at line 593), and Undo uses `lastLogged.eventId` (line 611). `SetView.eventId` is already the record id: the Projector inserts `SetView(eventId: record.id, ...)`. Nothing in the design reads the return value of `append`.
* **Rationale & Recommendation:** This change touches a `Storage/` API and the signature every caller sees. That file is on the clock-restart list (line 296), and the change gains nothing. Leave `append` as it is. Removing the unused `lastEventId()` is still fine. Rewrite Alternative S's rejection (line 426) to say that Undo uses `SetView.eventId`.

### 4. The draft model is heavier than the wipe fix needs - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 61 (G3 draft clause), 199-209, 591, 594-595, 612, 749
* **Discrepancy Description:** The plan replaces two strings with three things:
  * a dictionary of drafts keyed by planned set
  * an origin enum for each field (`suggested(Source)`, `edited`, `restored`)
  * dated prefill sources

  The root defect is one line: `prefill()` inside `reload()` (`GuidedSetView.swift:225`). `.onChange(of: nowItem) { prefill() }` (`:118`) already handles a change of NOW. The dictionary exists only so that a set 3 draft survives an Undo of set 2 (the D4 acceptance test). At most, that saves retyping two numbers, and prefill mostly restores them anyway.
* **Rationale & Recommendation:** Prefill is on the clock-restart list (line 296), so extra machinery here carries risk during the gate.
  * Simplest fix: remove `prefill()` from `reload()`. Keep one `weightEdited` flag to hide the source caption. On Undo, overwrite the fields with the voided values.
  * If the author keeps the D4 draft clause, keep a single parked draft (one optional value), not a dictionary.
  * Tension with finding 2: the intent-based guard proposed there needs per-field origin. If the author adopts that guard, keep the origin enum and drop only the dictionary.

### 5. DiaryCheck is over-built, can raise false warnings, and checks a build type Epic 1 never ships - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`, `egm-inventive-catalyst`
* **Affected Scope:** Lines 144, 154, 161, 280-291, 452-456, 510-520, 663-673, 717-724, 786
* **Discrepancy Description:**
  * **App Store detection has no effect.** `shouldRun()` awaits `AppTransaction.shared` to skip App Store builds. The Epic 1 design (line 118) says there is no App Store release and distribution is TestFlight only. When the call throws, the check runs anyway. So the branch never changes the outcome, and it adds an await at launch that may need the network.
  * **The cost argument is inconsistent.** Line 290 says about 200 events after 2 weeks and about 32,000 after a year. At 200 per 2 weeks, a year is about 5,000. The detached task with its own `ModelContext` is justified by the larger figure. It also goes against the as-built choice of one main context (Epic 1 design, line 989).
  * **The two reads can race (inventive-catalyst).** `EventRecord`s and `SetView`s are read on a separate context. If the main context saves a set between the two reads, the check reports a false "extra on screens". This is most likely at launch, during Resume and logging.
  * **The plumbing is out of scale (zoom-out).** The check needs an `@Observable` `DiaryCheckStatus`, an environment injection, launch arguments and a red Settings row. The verification plan already has the author open Settings by hand after each session (line 786).
  * **It can catch little.** An event and its projection are written in one save (`EventStore.swift:46-78`). ProjectorTests already check that a full rebuild equals the step-by-step result. So the check can catch only a Projector bug that those tests miss.
* **Rationale & Recommendation:** Two directions:
  * **Shrink (zoom-out).** Replace the launch task with a "Check diary" button next to "Rebuild projections". It runs synchronously on the store's context and shows the counts. Keep the pure fold and its test. Drop `shouldRun`, `AppTransaction`, the status holder, the launch wiring and the separate context. Running on the main context also removes the race. Plan items 18 and 19 shrink to a few lines in `SettingsView`.
  * **Keep it automatic (inventive-catalyst).** Bound the read with a watermark: read `Meta.lastSeq` once, fold events up to it, and ignore `SetView`s whose record is above it. Alternatively, re-run once on a mismatch and warn only if the same ids differ again. Replace the `AppTransaction` check with a build setting, or run the check always while distribution is TestFlight only. Optionally cache the last checked seq so that later launches do not scan the whole diary.
  * Either way, correct the 32,000 figure.

### 6. The clock rule depends on judgement, because write code shares a file with layout and there is no git history - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 19, 293-296, 586-616, 767-771
* **Discrepancy Description:** Line 296 says display-only changes do not restart the 2-week clock. But `logSet`, Skip, Undo, the lock, the freshness check and `prefill` are all private functions inside `GuidedSetView`, the same file as the NOW card layout. Any wording or layout fix to the card touches a write-path file, so each UI fix during the gate needs an argument about whether the clock restarts. `CHANGELOG.md` says nothing is committed to git yet, so there is no diff to settle the question after the fact.
* **Rationale & Recommendation:**
  * Move the write logic (log, skip, undo, lock, freshness check, prefill) into a non-view type, for example `Domain/SessionLogger.swift`, which `GuidedSetView` calls. The clock rule then becomes a list of paths.
  * At TestFlight upload, record a checksum of those paths, for example in the CHANGELOG entry. Any later build can then show without argument whether the clock restarts.
  * The extraction must ship in the first TestFlight build, or it restarts the clock itself.
  * Alternatively, make the first git commit before the upload, so that later diffs settle the question.

### 7. Home recomputes under the session screen, and the planned cache covers only part of the cost - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst` (confirmed by the synthesizer against `XPPreview.swift:67`)
* **Affected Scope:** Lines 300, 470, 785
* **Discrepancy Description:** The Risk at line 300 names the `WeekStats` program decode and proposes caching the decoded program. `HomeView.reload()` also runs `XPPreview.compute`, which fetches every non-voided `SetView` in the store on every revision. That cost grows with the diary for as long as the app is used, and a program cache does not reduce it. All of this runs on the main actor during the save, haptic and reload sequence that G2 depends on.
* **Rationale & Recommendation:**
  * Recompute only while Home is visible. Gate the `.task(id: store.revision)` on Home being on screen (the `path.isEmpty` it already tracks), and recompute once on return if the revision changed. While a session is open, the conflict then does not arise, and the program cache becomes optional.
  * Add a test that Home shows correct numbers after returning from a session.
  * At minimum, name `XPPreview` in the Risk and in the Instruments check (line 785).

---

## 🟢 Nit

### 8. The case for putting everything in one build counts clock time only - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 19, 296, 316-320
* **Discrepancy Description:** Alternative B is rejected because one build "costs nothing and restarts nothing". That ignores two costs:
  * A 30-file pass delays the first TestFlight upload.
  * It adds `SetProgress` and `UndoHold` to the clock-restart list, so a later fix in either restarts the clock.
* **Rationale & Recommendation:** D2 is the author's decision. The rejection reason should name these costs. Findings 1, 3, 4 and 5 would shorten the list.

### 9. The rename to `isCovered` describes a behaviour change that does not happen - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (confirmed by the synthesizer against `SetSequence.swift:95-99`)
* **Affected Scope:** Lines 239, 244, 543, 622
* **Discrepancy Description:** `SetSequence.isLogged` already ignores status, so plan order already passes over skipped sets today. Line 244 presents the rename as what makes Resume skip them. The brief's note that this check "must read the status" applies to `WeekStats` and `XPPreview`, not to this function.
* **Rationale & Recommendation:** Keep `isLogged` as it is, or rename it without claiming a behaviour change. Put only the status-aware counts in `SetProgress`.

### 10. Logging is duplicated, and the Technical Plan drops to code-level detail - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 171-197, 190 vs 507, 223-229, 282
* **Discrepancy Description:**
  * "Set saved" is logged in both `logSet` (line 190) and `EventStore.append` (line 507).
  * The diary already records every `SetLogged` and `SetVoided` with a timestamp. Only "duplicate tap blocked" and "tap ignored by the lock" add information.
  * iOS may not keep `.notice` lines for the whole 2-week window, so the diary export is the lasting evidence.
* **Rationale & Recommendation:** Log in one place. `EventStore` is the better place because it also covers History voids. Move the `logSet` flow chart and the hold-query details (variable names, `seq` limits) into the Detailed Implementation Plan.

### 11. The Undo hold orders events by wall clock when the diary already has `seq` - Severity: Nit
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 225-227, 553
* **Discrepancy Description:** The rule compares `SetView.loggedAt` with the void's `createdAtUTC`. Both come from `Date()` at append time (`EventStore.swift:54-56`). If the device clock moves backwards, for example through a manual change or a network time correction, a hold can end or come back wrongly. `seq` gives a total order that a clock change cannot affect.
* **Rationale & Recommendation:** Compare `seq` instead. This applies only if the hold is kept (finding 1).

### 12. The accepted D5 difference rests on reasoning that does not apply to a safer option - Severity: Nit
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 229, 410-414
* **Discrepancy Description:** Remembering the lifter's pick is declined because it would be "state outside the diary", the same reason Alternative Q was rejected. But Q's risk was losing the hold. Losing a stored pick only falls back to the behaviour the design already accepts, so the key acts like a cache, not a second source of truth.
* **Rationale & Recommendation:** If the hold is kept, store one `UserDefaults` key holding the id of the Undo void the lifter moved away from, and have the hold rule ignore a void with that id. A newer void has a different id, so a stale key does nothing. This removes the D5 difference. `-reset-store` and restore must clear the key.

### 13. DiaryCheck compares which sets exist, not their values - Severity: Nit
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Line 286
* **Discrepancy Description:** `SetCorrected` is ignored, so if a correction is lost from the projections, the check cannot see it. The History Correct path (CUJ 6, G8) is exactly such a case.
* **Rationale & Recommendation:** If DiaryCheck is kept in any form, fold the values in the same pass (the last correction wins), compare them with the `SetView` values, and report a value-mismatch count. Normalize the decimal load strings before comparing.

---

## Confirmed as sound (no change needed)

* T1's optional `reason` key decodes on older builds as claimed (`Storage/JSON.swift`). This matters only if the hold is kept (finding 1).
* T3, the `HomeFocus` logic, Skip as `SetLogged(status: skipped)` using the existing `skipped` status (`Events.swift:8`), and the rejection of the delayed write (Alternative J).
* The tab bar "+" reuse: `.startNext` already resumes an open session (`HomeView.swift:295`), and the four actions already exist (`RootView.swift:47-52`).
* Correct already saves status `done` for a skipped set.
* The decision to measure the Home recompute before caching it. Finding 7 widens what to measure.
