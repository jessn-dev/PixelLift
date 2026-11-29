import Foundation
import SwiftData
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Glance pass item 23.
@MainActor
struct SetProgressTests {
    @Test func progressCountsDoneAndSkippedSeparately() {
        let plan = (0..<20).map { plannedSet(slot: $0 / 3, setIndex: $0 % 3) }
        var logged = plan.dropLast().map { setView(for: $0) }
        logged.append(setView(for: plan[19], status: .skipped))
        let p = SetProgress.progress(plan: plan, logged: logged)
        #expect(p.done == 19 && p.skipped == 1 && p.total == 20)
    }

    @Test func voidedSetsAreNotCounted() {
        let plan = [plannedSet(setIndex: 0), plannedSet(setIndex: 1)]
        let logged = [setView(for: plan[0], voided: true), setView(for: plan[1], status: .skipped, voided: true)]
        let p = SetProgress.progress(plan: plan, logged: logged)
        #expect(p.done == 0 && p.skipped == 0)
        #expect(!SetProgress.isDone(plan[0], in: logged))
    }

    @Test func workingExcludesWarmupsSkipsAndVoided() {
        let p = plannedSet(setIndex: 0)
        #expect(SetProgress.isWorking(setView(for: p)))
        #expect(SetProgress.isWorking(setView(for: p, kind: .extra)))
        #expect(!SetProgress.isWorking(setView(for: p, kind: .warmup)))
        #expect(!SetProgress.isWorking(setView(for: p, status: .skipped)))
        #expect(!SetProgress.isWorking(setView(for: p, voided: true)))
    }

    @Test func nowPrecedence() {
        let plan = (0..<3).map { plannedSet(setIndex: $0) }
        let held = plan[1], picked = plan[2]
        // A pending pick wins over the hold.
        #expect(SetSequence.now(plan: plan, logged: [], picked: picked, hold: held) == picked)
        // A pick that is already logged falls through to the hold.
        #expect(SetSequence.now(plan: plan, logged: [setView(for: picked)], picked: picked, hold: held) == held)
        // No pick, no hold: first pending in plan order (skips count as covered).
        #expect(SetSequence.now(plan: plan, logged: [setView(for: plan[0], status: .skipped)], picked: nil, hold: nil) == plan[1])
        #expect(SetSequence.next(plan: plan, logged: [], now: plan[0]) == plan[1])
    }

    /// TestFlight feedback: after logging a set picked out of order, NOW
    /// carries on from it instead of going back to the set passed over.
    @Test func aPickedSetContinuesWithItsNextSet() {
        let squat = (0..<3).map { plannedSet(slot: 0, setIndex: $0, name: "Barbell squat") }
        let incline = (0..<3).map { plannedSet(slot: 1, setIndex: $0, name: "Incline dumbbell press") }
        let plan = squat + incline
        let logged = [setView(for: incline[0])]
        #expect(SetSequence.pendingAfter(incline[0], plan: plan, logged: logged) == incline[1])
        // NOW is the continuation (the view sets `picked` to it); Next follows it.
        #expect(SetSequence.next(plan: plan, logged: logged, now: incline[1]) == incline[2])
        // At the end of the plan, Next falls back to the sets passed over.
        let rest = logged + [setView(for: incline[1])]
        #expect(SetSequence.pendingAfter(incline[2], plan: plan, logged: rest) == nil)
        #expect(SetSequence.next(plan: plan, logged: rest, now: incline[2]) == squat[0])
    }

    @Test func allSetsShowsWhatWasLogged() {
        let p = plannedSet(setIndex: 0)
        let s = setView(for: p) // 100 lb × 12
        #expect(SetSequence.loggedSet(p, in: [s])?.eventId == s.eventId)
        #expect(SetSequence.valuesText(s, unit: .lb) == "100 lb × 12")
        #expect(SetSequence.valuesText(setView(for: p, status: .skipped), unit: .lb) == "Skipped")
        #expect(SetSequence.loggedSet(p, in: [setView(for: p, voided: true)]) == nil)
    }

    @Test func planCachesEachVersionAndResolvesTimedSkips() async throws {
        let (json, labels) = try await fixtureProgramJson()
        let store = try makeStore()
        let versionId = UUID()
        try store.append(.programVersionSaved(ProgramVersionSaved(
            programId: UUID(), versionId: versionId, versionNo: 1, programJson: json, dayLabels: labels,
            sourceFileName: "p.xlsx", sourceSha256: "x", parseReportJson: "{}")))
        var cache: [UUID: Program] = [:]
        let plan = try SetProgress.plan(versionId: versionId, dayIndex: 0, cache: &cache, in: store.context)
        _ = try SetProgress.plan(versionId: versionId, dayIndex: 1, cache: &cache, in: store.context)
        #expect(plan.count == 20)
        #expect(cache.count == 1)

        // A skipped Plank (no duration stored) resolves to its timed planned set.
        let plank = try #require(plan.last)
        let skipped = setView(for: plank, status: .skipped)
        #expect(skipped.durationSeconds == nil)
        #expect(SetProgress.planned(for: skipped.slotRef, setIndex: skipped.setIndex, in: plan)?.isTimed == true)
        // A slot the plan no longer has resolves to nil.
        let gone = SlotRefValue(weekTemplate: 0, day: 0, block: 99, slot: 0)
        #expect(SetProgress.planned(for: gone, setIndex: 0, in: plan) == nil)
        #expect(SetProgress.planned(for: nil, setIndex: 0, in: plan) == nil)
    }
}
