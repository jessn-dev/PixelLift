import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Automated Progression (JBN-decisions 2026-12-04, Q1 B, Q2 to Q6 A, rules
/// 1 to 6; `docs/designs/automated_progression.md`).
struct ProgressionTests {
    private let range = Target.reps(qty: Qty(lo: 8, hi: 10))

    private func kg(_ v: String) -> Weight { Weight(text: v, unit: .kg)! }

    private func workout(_ reps: [Int], at weight: String = "100", rpe: Int? = 8, pain: Bool = false,
                         low: Bool = false) -> Progression.Workout {
        Progression.Workout(sets: reps.map { HeavierSuggestion.LastSet(weight: kg(weight), reps: $0, rpe: rpe, pain: pain) },
                            lowReadiness: low)
    }

    private func rule(_ kind: ProgressionRule.Kind, step: String = "2.5", total: Int? = nil,
                      deload: Bool = false) -> ProgressionRule {
        ProgressionRule(kind: kind, step: step, unit: .kg, repTotal: total, deload: deload)
    }

    private func suggest(_ r: ProgressionRule, _ history: [Progression.Workout], readiness: Readiness? = nil,
                         pain: Bool = false) -> Progression.Result? {
        Progression.suggest(rule: r, target: range, targetRPE: nil, history: history, readiness: readiness, painToday: pain)
    }

    /// The design's table: 3 x 8-10 at 100 kg.
    @Test func linearTopSetAndRepTotal() {
        #expect(suggest(rule(.linear), [workout([10, 10, 10])])?.weight == kg("102.5"))
        #expect(suggest(rule(.linear), [workout([10, 10, 9])]) == nil)
        #expect(suggest(rule(.topSet), [workout([10, 8, 7])])?.weight == kg("102.5"))
        #expect(suggest(rule(.repTotal, total: 28), [workout([10, 9, 9])])?.weight == kg("102.5"))
        #expect(suggest(rule(.repTotal, total: 28), [workout([10, 9, 8])]) == nil)
        #expect(suggest(rule(.none), [workout([10, 10, 10])]) == nil)
        #expect(suggest(rule(.linear, step: "1.25"), [workout([10, 10, 10])]) == nil, "the step is a multiple of 0.5")
        #expect(suggest(rule(.linear, step: "1"), [workout([10, 10, 10])])?.weight == kg("101"))
        #expect(suggest(rule(.linear), [workout([10, 10, 10])])?.reason == "Linear: every set reached 10 reps last time")
    }

    /// Q1 B, rules 1, 2 and 5.
    @Test func effortPainAndReadinessHoldAnIncreaseBack() {
        let r = rule(.linear)
        #expect(suggest(r, [workout([10, 10, 10], rpe: nil)]) == nil, "a missing RPE means no increase")
        #expect(suggest(r, [workout([10, 10, 10], rpe: 9)]) == nil, "above the limit")
        #expect(suggest(r, [workout([10, 10, 10], pain: true)]) == nil, "pain last time")
        #expect(suggest(r, [workout([10, 10, 10])], pain: true) == nil, "pain today")
        #expect(suggest(r, [workout([10, 10, 10])], readiness: .low) == nil, "Low readiness today")
        #expect(suggest(r, [workout([10, 10, 10])], readiness: .high)?.weight == kg("102.5"))
        let target = Progression.suggest(rule: r, target: range, targetRPE: Qty(lo: 9, hi: 9),
                                         history: [workout([10, 10, 10], rpe: 9)], readiness: nil, painToday: false)
        #expect(target?.weight == kg("102.5"), "the program's target RPE is the limit")
    }

    /// Q5 A: 10% after 3 misses, rounded down to the step.
    @Test func deloadAfterThreeMisses() {
        let r = rule(.linear, deload: true)
        let misses = [workout([7, 7, 6], at: "140"), workout([7, 6, 6], at: "140"), workout([7, 7, 7], at: "140")]
        let result = suggest(r, misses)
        #expect(result?.weight == kg("125"))
        #expect(result?.isDeload == true)
        #expect(result?.lastWeight == kg("140"))
        #expect(suggest(r, Array(misses.prefix(2))) == nil, "two misses aren't enough")
        #expect(suggest(rule(.linear), misses) == nil, "off by default")
        #expect(suggest(r, [workout([8, 8, 8], at: "140")] + misses) == nil, "a workout in range ends the streak")
    }

    /// Rule 6: the pain-flagged workout neither adds a miss nor resets.
    @Test func painFlaggedWorkoutsAreLeftOutOfTheStreak() {
        let r = rule(.linear, deload: true)
        // Newest first: 4 missed, 3 pain, 2 missed, 1 missed.
        let history = [workout([7, 7, 7]), workout([5, 5, 5], pain: true), workout([7, 7, 7]), workout([7, 7, 7])]
        #expect(suggest(r, history)?.isDeload == true)
        #expect(suggest(r, Array(history.prefix(3))) == nil, "only 2 misses counted")
    }

    /// Rule 4: a Low readiness workout isn't a miss.
    @Test func lowReadinessWorkoutsAreNotMisses() {
        let r = rule(.linear, deload: true)
        let history = [workout([7, 7, 7]), workout([7, 7, 7], low: true), workout([7, 7, 7]), workout([7, 7, 7])]
        #expect(suggest(r, history) == nil)
    }

    @Test func otherTargetsHaveNoTop() {
        let r = rule(.linear)
        #expect(Progression.suggest(rule: r, target: .seconds(qty: Qty(lo: 30, hi: 30)), targetRPE: nil,
                                    history: [workout([30])], readiness: nil, painToday: false) == nil)
        #expect(Progression.floorToStep(126, step: Decimal(string: "2.5")!) == 125)
    }

    @Test func sentenceAndPreview() {
        let r = rule(.linear)
        #expect(r.sentence(top: 10) == "Adds 2.5 kg when every set reaches 10 reps.")
        #expect(r.preview(lastWeight: kg("100"), top: 10) == "Next time: 102.5 kg if every set reaches 10 reps")
        #expect(rule(.repTotal, total: 28).preview(lastWeight: kg("100"), top: 10)
            == "Next time: 102.5 kg if all sets add up to 28 reps")
        #expect(r.preview(lastWeight: nil, top: 10) == nil, "no history, no preview")
        #expect(rule(.none).preview(lastWeight: kg("100"), top: 10) == nil)
        var withDeload = rule(.topSet, deload: true)
        withDeload.step = "5"
        #expect(withDeload.sentence(top: 5)
            == "Adds 5 kg when the first set reaches 5 reps. 10% lighter after 3 missed workouts in a row.")
    }
}

/// The rule's diary entry and the history the rule reads.
@MainActor
struct ProgressionStoreTests {
    @Test func theNewestRuleWinsAndNoneClearsIt() throws {
        let store = try makeStore()
        let program = UUID(), other = UUID()
        let linear = ProgressionRule(kind: .linear, step: "2.5", unit: .kg)
        try store.append(.progressionRuleSet(ProgressionRuleSet(programId: program, exerciseName: "Squat", rule: linear)))
        try store.append(.progressionRuleSet(ProgressionRuleSet(programId: other, exerciseName: "Squat",
                                                                rule: ProgressionRule(kind: .topSet, step: "5", unit: .lb))))
        var top = linear
        top.kind = .topSet
        try store.append(.progressionRuleSet(ProgressionRuleSet(programId: program, exerciseName: "Bench", rule: top)))
        #expect(try store.progressionRules(programId: program) == ["Squat": linear, "Bench": top])
        try store.append(.progressionRuleSet(ProgressionRuleSet(programId: program, exerciseName: "Squat",
                                                                rule: .defaults(.kg))))
        #expect(try store.progressionRules(programId: program) == ["Bench": top])
        try store.rebuild()
        #expect(try store.progressionRules(programId: program) == ["Bench": top], "kept in the diary (Q3 A)")
        #expect(!(try store.hasUnknownEvents()))
    }

    @Test func historyIsNewestFirstWithRPEPainAndReadiness() throws {
        let store = try makeStore()
        let old = UUID(), recent = UUID(), today = UUID()
        for s in [old, recent] {
            try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: nil, dayIndex: nil, week: nil)))
        }
        var first = setEvent(session: old, index: 0, reps: 8, load: "100")
        if case .setLogged(var e) = first {
            e.readiness = Readiness.low.rawValue
            e.performed.rpe = "7"
            first = .setLogged(e)
        }
        try store.append(first)
        var painful = setEvent(session: recent, index: 0, reps: 10, load: "102.5")
        if case .setLogged(var e) = painful {
            e.performed.pain = true
            painful = .setLogged(e)
        }
        try store.append(painful)
        try store.append(setEvent(session: recent, index: 1, reps: 9, load: "102.5"))
        try store.append(setEvent(session: recent, index: 0, kind: .warmup, reps: 5, load: "60"))

        let history = try store.progressionHistory(exercise: "Squat", excluding: today)
        #expect(history.count == 2)
        #expect(history[0].sets.map(\.reps) == [10, 9], "working sets only, in order")
        #expect(history[0].hasPain && !history[0].lowReadiness)
        #expect(history[1].lowReadiness && history[1].sets.first?.rpe == 7)
        #expect(try store.progressionHistory(exercise: "Squat", excluding: recent).count == 1)
    }
}
