# Intermediate Zoom Out Review (Stage 8)

**Target:** `/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/designs/glance_log_put_down.md` (lines 1-790; not edited since Stage 5)
**Standard:** `/Users/mrbubbles/.claude/plugins/cache/egm/egm/0.1.1/resources/document_standards/zoom-out-standard.md`
**Inputs:** Stage 5 `zoom_out_report.md`, Stage 6 `comprehension_report.md`, Stage 7 `critic_report.md`, the Epic 1 design, `CHANGELOG.md`.
**Code checked by the reviewer:** `GuidedSetView.swift`, `EventStore.swift`, `HistoryView.swift`, `SetSequence.swift`, `Projector.swift`, `Models.swift`, `WeekStats.swift`, `Log.swift`, `HomeView.swift`.

## Reviewer Status

| Reviewer | Status |
| --- | --- |
| `egm-zoom-out` | completed |

**Severity breakdown:** 0 Blocker, 8 Major, 6 Nit.

**Summary:** If the Stage 6 and Stage 7 fixes go in one by one, the document grows a lot. The fixes would add a kind filter on the Undo hold, a timed hint for Correct, shared "today" logic, a list of writers, a log ring buffer, a Risks table of 12 or more rows, and a glossary. Most of these problems go away if the author adopts two Stage 5 cuts (#1 Cut and #5 Shrink) and one new cut (no Correct on skipped rows). What is left is mostly wording.

---

## 🔴 Blocker

None.

---

## 🟡 Major

### zoom_out-8-1. Don't fix warm-up, extra and ad-hoc Undo inside the Undo hold. Adopt the Stage 5 #1 Cut.
* **Lines:** 63, 105, 141, 154, 213-229, 404-420, 478, 494-497, 505-506, 548-554, 592-594, 612-613, 687-698, 751
* **Related:** Stage 7 Major 1, Nit 12, Nit 13; Stage 6 Nit 13, Major 3; Stage 5 #1, #11, #12
* **Problem:** The reviewer confirmed the warm-up defect in code:
  * A warm-up is logged with the planned set's `setIndex` (`GuidedSetView.swift:294`).
  * `SetSequence.isLogged` counts only `kind == .prescribed` (`SetSequence.swift:97`). So voiding a warm-up leaves its planned set pending.
  * `UndoHold.find` (line 553) has no kind check. After a relaunch it rebuilds a hold on a warm-up void. Line 613 says warm-ups get no hold.

  Stage 7's suggested fix adds more to the hold: a kind filter, a restored draft that keeps `setKind`, rebuilding values from the voided `SetView`, `seq` ordering, and a sized query limit.
* **Rationale:** All of these problems come from carrying the hold across a relaunch. In the common case, sets are done in plan order, and plan order already lands on the voided set. Values are not restored after a relaunch anyway, because drafts live in memory. So the relaunch path brings back a position the app already reaches. It also shows a "Restored" banner over values it did not restore.
* **Suggested direction:** Adopt the Stage 5 #1 Cut, with one rule:
  * Undo appends a plain `SetVoided` with no new field.
  * For a prescribed set only, Undo sets `adHoc = .planned(p)` (the existing pick override, `GuidedSetView.swift:121, :224`). It also fills the fields with the voided values.
  * For a warm-up, extra or ad-hoc set, Undo only voids.
  * After a relaunch, Resume uses plan order.

  This removes T1, the `reason` field, `UndoHold`, `recentUndoVoids`, `setView(eventId:)`, plan items 7 and 22, Alternatives P/Q/R, the D5 deviation (line 229), and the Future Improvement at line 478. Stage 7 Nits 12 and 13, most of Stage 6 Nit 13, and Stage 5 #11 and #12 become moot.
* **Author sign-off needed:** G5's clause "including across an app relaunch" and the last sentence of CUJ 3 change. The D4 acceptance test (G3) still passes, because it locks and unlocks the phone and never relaunches the app.

### zoom_out-8-2. Don't add a timed hint to Correct. Don't offer Correct on skipped rows.
* **Lines:** 215, 233, 277, 660 (conflict with 66 and 75)
* **Related:** Stage 7 Major 2; Stage 6 Nit 13 (the Undo-of-skip part)
* **Problem:** Stage 7 suggests storing `prescriptionSnapshot` on Skip, or looking up the plan from Correct. `SetView` has no snapshot field (`Models.swift:95-116`). Either option needs a new projection read path.
* **Rationale:** Line 277 lets Correct turn a skipped set into a done set. That adds a done set to a finished session and changes past counts. Non-Goal line 75 excludes exactly this, and G8 asserts that the count does not change. Line 277 also calls this "current behaviour". But nothing writes `skipped` today, so no skipped rows exist yet.
* **Suggested direction:** Don't make skipped rows tappable, and hide the Correct swipe on them. To reverse a skip, use Undo (if it is the latest set) or History Void, then log the set. Add one sentence: "Undo of a skipped set voids it and reopens the set with prefill values." The timed-reps defect then becomes moot.

### zoom_out-8-3. HomeFocus vs D3: narrow G6 instead of building shared "today" logic.
* **Lines:** 64, 251-257, 561
* **Related:** Stage 7 Major 3
* **Problem:** One proposed fix makes the card and the ring share one set of sessions and sum several plans. That adds logic for a rare case: two program sessions in one day, or one that crosses midnight.
* **Rationale:** The rare case does not justify new merge logic. A clear definition removes the conflict.
* **Suggested direction:**
  * Define the completed card as "the latest program session that started today (`startedAt >= startOfDay`, as at `WeekStats.swift:46-47`) and is finished".
  * Reword G6: "The card, the session header and Sets today count done prescribed sets through `SetProgress`."
  * State that a second session on the same day shows only the latest one on the card.

  That is two sentences and no new code.

### zoom_out-8-4. Next-set tap after the lock: state the remaining risk instead of adding an intent guard.
* **Lines:** 33, 59, 142, 180-195, 434-438
* **Related:** Stage 7 Major 4, Nit 19; Stage 5 #2 (and its N3 counterpoint)
* **Problem:** Two fixes are on the table. One is Stage 5 #2's intent guard: hold Log set while every field is still `suggested`. The other is a lock tied to the next render. Either needs per-field origin state and more timing logic, in a file that is on the clock-restart list.
* **Rationale:** A wrong next-set save is visible and one tap from fixed. It gives a second haptic, the Last logged line names set 3, and Undo reverts it. No timeout can tell intent apart, so a bigger guard does not remove the case.
* **Suggested direction:**
  * Keep the 700 ms lock. Give its basis in one clause: it covers an accidental double tap, and it is not proof of intent.
  * Add one Risks row: "A tap after the lock can save the next set. Mitigated by the haptic, the Last logged line and Undo."
  * Rewrite the rejection of Alternative U to say the pair covers only a repeat of the same set.
  * Use `doubleTap()` for the G1 test.
  * Stage 5 #2's inventive-catalyst direction is superseded. The N3 counterpoint stays as an optional Nit: if `logged` is refreshed inline after `append`, the re-read is redundant.

### zoom_out-8-5. Clock rule: make it file-based and back it with a local git commit. Don't list writers or extract code.
* **Lines:** 19, 293-296, 762
* **Related:** Stage 7 Major 5; Stage 5 #6
* **Problem:** Stage 7 wants every writer listed: Skip, Undo, Correct, `TargetEvent`. Stage 5 #6 proposed a `SessionLogger` extraction plus a checksum. Both grow the document or the code.
* **Rationale:** The repository already exists: git status shows untracked files and no commits. CHANGELOG line 7 defers only the GitHub remote, not local git. One local commit at upload makes every later clock decision a mechanical diff.
* **Suggested direction:**
  * Rule: "After upload, any diff that touches `Storage/`, `core/`, `ffi/`, or a Swift file that calls `EventStore.append` restarts the clock. Make a local git commit at upload."
  * Accept that layout edits in `GuidedSetView`, `SessionListView` and `HistoryView` restart the clock. That errs on the safe side.
  * Stage 5 #6: the git-commit option becomes the primary. The extraction and the checksum are superseded.

### zoom_out-8-6. DiaryCheck: take the Stage 5 #5 Shrink, not a watermark, and not a value comparison.
* **Lines:** 11, 144, 154, 280-291, 452-456, 510-520, 663-673, 717-724, 786
* **Related:** Stage 5 #5, #13; Stage 7 Nits 1, 7, 15, 16, and the DiaryCheck and AppTransaction rows of Major 7
* **Problem:** The open fixes are a `Meta.lastSeq` watermark or a re-run on mismatch, the AppTransaction wording, reconciling the cost figures, a purity relabel, and new Risks rows. The Stage 5 #13 value comparison adds more.
* **Rationale:** An on-demand check needs none of this machinery.
* **Suggested direction:** Add a "Check diary" button next to "Rebuild projections". It runs the pure fold synchronously on `store.context` and shows the counts. One context means no race. It runs on demand, so there is no launch cost, no `AppTransaction`, no status holder, and no launch arguments.
  * Stage 7 Nits 1, 7 (in part), 15 and 16, and two Major 7 rows, become moot.
  * Keep the check membership-only. Drop Stage 5 #13: comparing values duplicates what ProjectorTests already check.
  * Plan items 18 and 19 shrink to a few lines. Item 25 loses its `run`/`shouldRun` cases.

### zoom_out-8-7. Risks: keep a short list with mitigations, not a 12-row table.
* **Lines:** 298-302
* **Related:** Stage 7 Major 7, Nits 17, 18, 21; Stage 5 #7
* **Problem:** The proposed four-column table has rows that the cuts above remove: DiaryCheck cost, AppTransaction offline, the D5 deviation, the Codable unknown-key dependency, and log expiry.
* **Rationale:** A Risks section should list what remains after the design is cut, not what the cuts removed.
* **Suggested direction:** Rename the section "Risks and mitigations" and keep four bullets:
  1. A next-set tap after the lock (zoom_out-8-4).
  2. Home recomputing under the session screen. Name `XPPreview` as well as `WeekStats`.
     * Mitigation: gate `.task(id: store.revision)` on `path.isEmpty` (`HomeView.swift:28, :82, :84`) and recompute once on return. This is the Stage 5 #7 direction, which still stands.
     * Threshold: Epic 1's "saved within 100 ms".
     * Drop the program cache.
  3. After a rollback, an older build counts skipped sets as empty working sets (Stage 7 Nit 18). This affects display only.
  4. iOS ending the app loses drafts (cross-reference Non-Goal line 79).

  Move the UI-test bullet into plan item 27. Remove the "void cannot be reversed" bullet, because Non-Goal line 78 already covers it.

### zoom_out-8-8. D1-D8 and Terms: link to sources and add one table. Don't write a glossary.
* **Lines:** 11, 19, 61, 65-66, 85, 135-144, 296, 407, 419, 472
* **Related:** Stage 6 Majors 1, 2, 7; Stage 7 Majors 8, 9
* **Problem:** A full Terms section plus a separate D table, with the D8 wording table copied in, adds about a page of restated content.
* **Rationale:** The Epic 1 design already defines most terms:
  * diary, `EventRecord`, projections and `SetView` (`:382-418`)
  * rotation, wrap and the week counter (`:420-426`)
  * warm-up and extra (`:472-478`)
  * off-program exercise (`:411`)
* **Suggested direction:**
  * Add one metadata line that links `concepts_brief.md` and the Epic 1 design, with section names. This also fixes the bare "design doc `:NNN`" references.
  * Add one-line definitions only for "slot", "prescribed" and "covered".
  * Merge the D1-D8 and T rows into one table, "Decisions this plan is built on". After the cuts above, T1 is gone and T4 is smaller.
  * Say that the string list in section 6 *is* the D8 table, instead of copying it.
  * Drop the Q1-Q4 history at line 85.

---

## 🟢 Nit

### zoom_out-8-9. `append` returning ids: Stage 5 #3 still stands.
* **Lines:** 162, 173, 422-426, 503, 508
* **Related:** Stage 5 #3; Stage 6 Major 3; Stage 7 Nit 20
* **Problem:** Stage 7 Nit 20 confirms that the returned ids serve only `Log.session`.
* **Rationale:** If logging moves into `EventStore` (Stage 5 #10), nothing uses the ids.
* **Suggested direction:** Leave `append` unchanged. The contradictory signature (Stage 6 Major 3) then goes away.

### zoom_out-8-10. Drafts: store edited values only. Stage 5 #4 is partly superseded.
* **Lines:** 199-209, 591, 594-595, 612
* **Related:** Stage 5 #4; Stage 7 Nit 14; zoom_out-8-1; zoom_out-8-4
* **Problem:** The draft model carries an origin enum and a dated `Source` that nothing needs once the intent guard is rejected.
* **Rationale:** The D4 test still needs the set 3 draft to survive Undo, so a per-set store is justified. Per-field origin is not.
* **Suggested direction:**
  * Store an entry only when the lifter edits, plus the Undo values: `[PlannedSet.id: (weight, reps)]`. Compute prefill whenever no entry exists. This also settles Stage 7 Nit 14.
  * Drop the origin enum and the dated `Source`.
  * Show the caption when the set has no entry, and work out its date at display time.
  * The "Restored" banner follows the Undo pick from zoom_out-8-1.

### zoom_out-8-11. Log in one place, and promise no retention.
* **Lines:** 282, 291, 456, 507, 522-526
* **Related:** Stage 7 Major 6; Stage 5 #10
* **Problem:** The plan promises logs kept "for a few days" and implies a ring buffer and a sysdiagnose routine.
* **Rationale:** The diary and "Check diary" already provide the gate evidence. Logs only need to cover what the diary cannot show.
* **Suggested direction:**
  * Log only two events: duplicate tap blocked, and tap ignored by the lock. Logging them through `Log.db` is fine.
  * Drop the "for a few days" claim.
  * Name the diary export plus "Check diary" as the gate evidence.
  * Rewrite the rejection of Alternative X to match.
  * No ring buffer and no sysdiagnose routine. This strengthens Stage 5 #10.

### zoom_out-8-12. Cut the on-screen renumbering of extra sets.
* **Lines:** 615
* **Related:** Stage 6 Nit 14; Stage 7 Major 1 (extra-set part)
* **Problem:** Line 615 adds a new display rule that no goal needs.
* **Rationale:** D4's "extra-set ids stay stable" is already met, because the stored `setIndex` does not change.
* **Suggested direction:** Remove line 615.

### zoom_out-8-13. Optional cut: `DayLabel`.
* **Lines:** 129, 152, 261, 564-568, 637-639, 703
* **Related:** Stage 6 Major 6
* **Problem:** Reordering "Wednesday · Full Body B" into "Full Body B · Wednesday" is cosmetic. It also makes the weekday look like a schedule.
* **Rationale:** Showing the sheet label as it is today removes a file and its tests. Stage 6 Major 6 then needs no new wording.
* **Suggested direction:** The author decides. Showing the label unchanged is the smaller option.

### zoom_out-8-14. Trim `isCovered` and `SetProgress`: Stage 5 #9 still stands.
* **Lines:** 239-247, 263, 532-536, 543
* **Related:** Stage 5 #9; Stage 7 Major 13
* **Problem:** The plan adds coverage logic the code already has.
* **Rationale:** The reviewer confirmed that `isLogged` already counts any status for prescribed sets (`SetSequence.swift:95-99`), so it already passes over skipped sets.
* **Suggested direction:** `SetProgress` needs only `progress`, the done filter, `isWorking`, and the shared plan helper. Fix line 263 ("rings keep their values") as a wording change.

**Wording only, no scope impact:** Stage 6 Majors 4 and 5; Stage 7 Majors 10, 11, 12, 14, 15, 16 and 17; and the remaining Stage 6/7 Nits. Fix them in place. None of them needs a new section or new code.

---

## Status of Stage 5 proposals

| Stage 5 | Status |
| --- | --- |
| #1 Undo hold | **Stands.** The Cut direction is now strongly preferred (Stage 7 M1, N12, N13; Stage 6 N13). The keep-and-complete direction is superseded. |
| #2 Next-set guard | **Partly superseded.** The intent guard is rejected. A Risks row replaces the extra G1 case. N3 stays as a Nit. |
| #3 `append` ids | **Stands.** Stage 7 N20 reinforces it. It makes Stage 6 M3 moot. |
| #4 Draft model | **Partly superseded.** Keep a dictionary of edited values only. The origin enum is cut. The tension with #2 is resolved. |
| #5 DiaryCheck | **Stands.** Shrink is chosen. Keep-automatic is superseded. |
| #6 Clock rule | **Modified.** The local git commit becomes the primary. Extraction and checksum are superseded. Absorbs Stage 7 M5. |
| #7 Home recompute | **Stands.** Stage 7 N17 adds the 100 ms threshold. The cache is dropped. |
| #8 D2 cost | **Stands** (Nit). The cuts shrink the cost it names. |
| #9 `isCovered` | **Stands.** Verified in code. |
| #10 Logging | **Stands.** Stage 7 M6 strengthens it. |
| #11 `seq` ordering | **Moot** under the #1 Cut. |
| #12 D5 pick key | **Moot** under the #1 Cut. |
| #13 DiaryCheck values | **Not recommended.** It grows scope. |

---

## Smallest design that meets the goals

* **G1 (one tap, one set):** a 700 ms lock that disables Log set and the "+ Warm-up or extra set" menu. The covered check (or an inline refresh after `append`). A `doubleTap()` UI test. A Risks row for the next-set tap.
* **G2 (confirmed without looking):** `.sensoryFeedback` success and error counters. A Last logged line built from storage: the newest non-voided set of the session. Remove the "Saved ✓" flash.
* **G3 (one-tap fix in session):** Undo appends a plain `SetVoided` on `lastLogged.eventId`. For a prescribed set, it sets the pick override (`adHoc = .planned(p)`), fills the fields with the voided values, and shows the "Restored" banner. For other kinds, it only voids. The set 3 draft survives through the edited-drafts dictionary, so the D4 test passes.
* **G4 (typed values kept):** remove `prefill()` from `reload()`. Prefill on a NOW change only when the set has no edited entry.
* **G5 (Resume lands right):** plan order through the existing `isLogged`, which already passes over skipped sets. The pick override keeps an Undo correction within one app run. Narrow G5 by dropping the relaunch clause (needs author sign-off).
* **G6 (Home shows what's next):** `HomeFocus` (pure). `SetProgress.progress` with the shared plan helper. The completed card is the latest program session that started today and is finished. G6 is narrowed to the card, the header and Sets today. Card order changes. The tab bar "+" shows the "Resume" label.
* **G7 (labels say what they count):** the "Cycle" rename (Home, History, Program screen). The "Program note:" label. The `describe()` strings, declared to be the D8 table. "+ Warm-up or extra set". The sheet day label shown unchanged (`DayLabel` optional).
* **G8 (fix after the workout):** tapping a History row opens Correct, with a pencil cue. Save validation. No Correct on voided or skipped rows.
* **G9 (diary stays readable by the previous build):** no diary format change, because the `reason` field is cut. The SwiftData schema stays at `SchemaV1`. One NFR line notes that an older build shows skips as empty sets.
* **Gate support (not a goal):** a "Check diary" Settings button that runs the pure fold. Logs for the two guard events. Fixture exclusion from Release. A file-based clock rule backed by a local git commit at upload.
* **Removed from the 30-file plan:** items 7, 19 and 22. Item 9 (optional). Most of items 2, 3, 18 and 25. Alternatives P, Q, R and S shrink to one line each, or go.
