import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Glance pass item 26: the §6 target wording, the reps caption rule, and XP
/// ignoring skipped sets.
@MainActor
struct TargetTextTests {
    private func q(_ lo: UInt32, _ hi: UInt32) -> Qty { Qty(lo: lo, hi: hi) }

    @Test func targetHeadlines() {
        #expect(PlannedSet.describe(.reps(qty: q(12, 15))) == "Target 12\u{2013}15 reps")
        #expect(PlannedSet.describe(.reps(qty: q(10, 10))) == "Target 10 reps")
        #expect(PlannedSet.describe(.totalReps(qty: q(50, 50))) == "Exercise target · 50 reps total")
        #expect(PlannedSet.describe(.seconds(qty: q(30, 45))) == "Target 30\u{2013}45 sec")
        #expect(PlannedSet.describe(.failure) == "To failure")
        #expect(PlannedSet.describe(.noTarget) == "No target in your sheet")
        #expect(PlannedSet.describe(.unparsed(text: "AMRAP-ish")) == "Sheet says: AMRAP-ish")
        let units: [(DistanceUnit, String)] = [(.m, "m"), (.km, "km"), (.ft, "ft"), (.yd, "yd"), (.mi, "mi")]
        for (unit, name) in units {
            #expect(PlannedSet.describe(.distance(qty: q(400, 400), unit: unit)) == "Target 400 \(name)")
        }
    }

    /// Import, 2026-12-02: a to-failure set shows its label ("at least 5"
    /// from `3 x 5+`, "in 60 sec" from `max reps in 60 sec`); other targets
    /// never show one.
    @Test func failureLabels() {
        var p = plannedSet(setIndex: 2, target: .failure)
        p.failureLabel = "at least 5"
        #expect(p.targetText == "To failure · at least 5")
        var r = plannedSet(setIndex: 0, target: .reps(qty: q(5, 5)))
        r.failureLabel = "ignored"
        #expect(r.targetText == "Target 5 reps")
    }

    /// JBN-decision 2026-12-02: the sheet's weight fills in only the first
    /// time a lift is logged, converted to the lifter's unit.
    @Test func programWeightFirstTimeOnly() {
        let kg100 = Load(lo: 100, hi: 100, unit: .kg)
        #expect(SetSequence.programWeight(kg100, everLogged: false, unit: .kg) == Weight(value: 100, unit: .kg))
        #expect(SetSequence.programWeight(kg100, everLogged: true, unit: .kg) == nil)
        #expect(SetSequence.programWeight(nil, everLogged: false, unit: .kg) == nil)
        #expect(SetSequence.programWeight(kg100, everLogged: false, unit: .lb) == Weight(value: Decimal(string: "220.5")!, unit: .lb))
        let range = Load(lo: 102.5, hi: 107.5, unit: .kg)
        #expect(SetSequence.programWeight(range, everLogged: false, unit: .kg) == Weight(value: Decimal(string: "102.5")!, unit: .kg))
    }

    @Test func dropSetPrefix() {
        var p = plannedSet(setIndex: 2, target: .reps(qty: q(8, 10)))
        p.isDropSet = true
        #expect(p.targetText == "Drop set · Target 8\u{2013}10 reps")
    }

    @Test func repsCaptionRule() {
        #expect(SetSequence.repsSuggestionIsTargetLow(plannedSet(setIndex: 0, target: .reps(qty: q(12, 15)))))
        #expect(!SetSequence.repsSuggestionIsTargetLow(plannedSet(setIndex: 0, target: .seconds(qty: q(30, 45)))))
        #expect(!SetSequence.repsSuggestionIsTargetLow(plannedSet(setIndex: 0, target: .failure)))
        #expect(!SetSequence.repsSuggestionIsTargetLow(plannedSet(setIndex: 0, target: .totalReps(qty: q(50, 50)))))
    }

    /// A session with 2 done sets and 1 skip has 2 working sets, so it does
    /// not qualify for XP; with 3 done sets it does.
    @Test func skippedSetEarnsNoXP() throws {
        func xp(statuses: [SetStatus]) throws -> Int {
            let store = try makeStore()
            let s = UUID()
            try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: nil, dayIndex: 0, week: 1)))
            for (i, status) in statuses.enumerated() {
                let p = plannedSet(setIndex: i)
                try store.append(.setLogged(SetLogged(
                    sessionId: s, versionId: nil, dayIndex: 0, slotRef: p.slotRef, memberIndex: 0, roundIndex: i,
                    setIndex: i, setKind: .prescribed, exerciseName: p.exerciseName, setGroupIndex: 0, techniqueKind: nil,
                    performed: Performed(reps: status == .done ? 12 : nil, load: nil, unit: .lb, durationSeconds: nil,
                                         distance: nil, rpe: nil, status: status, note: nil),
                    prescriptionSnapshot: nil)))
            }
            try store.append(.sessionFinished(SessionFinished(sessionId: s)))
            return try XPPreview.compute(store: store).totalXP
        }
        #expect(try xp(statuses: [.done, .done, .skipped]) == 0)
        #expect(try xp(statuses: [.done, .done, .done]) > 0)
    }
}
