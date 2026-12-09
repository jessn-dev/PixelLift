import Foundation
import WorkoutCore

/// A progression rule for one exercise in one program (Automated
/// Progression, JBN-decisions 2026-12-04, `docs/designs/automated_progression.md`).
/// Kept in the diary as `ProgressionRuleSet` (Q3 A); the newest one for a
/// program and exercise name wins, and `kind: .none` turns the rule off.
nonisolated struct ProgressionRule: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case none, linear, topSet, repTotal

        var title: String {
            switch self {
            case .none: "None"
            case .linear: "Linear"
            case .topSet: "Top set"
            case .repTotal: "Rep total"
            }
        }
    }

    var kind: Kind
    /// The step, as typed (`2.5`), in `unit`: any multiple of 0.5 (Q4 A).
    var step: String
    var unit: WeightUnit
    /// Rep total: the reps of all working sets that earn a step up.
    var repTotal: Int?
    /// Optional deload, off by default (Q5 A).
    var deload: Bool = false
    /// Missed workouts in a row before a deload (default 3).
    var deloadAfter: Int = 3
    /// How much lighter, in percent (default 10).
    var deloadPercent: Int = 10

    /// The default rule: 5 lb or 2.5 kg, no deload.
    static func defaults(_ unit: WeightUnit) -> ProgressionRule {
        ProgressionRule(kind: .none, step: unit == .lb ? "5" : "2.5", unit: unit)
    }

    /// The step as a weight, if it is a positive multiple of 0.5.
    var stepWeight: Weight? {
        guard let w = Weight(text: step, unit: unit), w.value > 0, Weight.roundToHalf(w.value) == w.value else { return nil }
        return w
    }

    /// "Adds 2.5 kg when every set reaches 10 reps." The top of the target
    /// fills the sentence when known.
    func sentence(top: Int?) -> String {
        let reps = top.map { "\($0) reps" } ?? "the top of its target"
        let add = "Adds \(step) \(unit.rawValue)"
        var text: String
        switch kind {
        case .none: return "No rule: the heavier suggestion works as before."
        case .linear: text = "\(add) when every set reaches \(reps)."
        case .topSet: text = "\(add) when the first set reaches \(reps)."
        case .repTotal: text = "\(add) when all sets add up to \(repTotal.map(String.init) ?? "?") reps."
        }
        if deload {
            text += " \(deloadPercent)% lighter after \(deloadAfter) missed workouts in a row."
        }
        return text
    }

    /// "Next time: 102.5 kg if every set reaches 10 reps" (the design's
    /// preview), from last time's weight; nil with no rule, no valid step,
    /// no rep target or no history.
    func preview(lastWeight: Weight?, top: Int?) -> String? {
        guard let lastWeight, let top, let step = stepWeight else { return nil }
        let next = Weight(value: lastWeight.converted(to: unit).value + step.value, unit: unit).display
        switch kind {
        case .none: return nil
        case .linear: return "Next time: \(next) if every set reaches \(top) reps"
        case .topSet: return "Next time: \(next) if the first set reaches \(top) reps"
        case .repTotal:
            guard let repTotal else { return nil }
            return "Next time: \(next) if all sets add up to \(repTotal) reps"
        }
    }
}

/// The diary event that sets or clears a rule (Q3 A). Older builds keep it
/// as an unknown event (A5).
nonisolated struct ProgressionRuleSet: Codable, Equatable, Sendable {
    var programId: UUID
    var exerciseName: String
    var rule: ProgressionRule
}

/// The rule's result for set 1 of an exercise: a pure function of the
/// diary, the program and the rule (P4), so any past suggestion can be
/// recomputed. Nothing is stored and the program never changes (Q2 A).
nonisolated enum Progression {
    /// One earlier workout with this exercise: its working sets in order.
    struct Workout: Equatable, Sendable {
        var sets: [HeavierSuggestion.LastSet]
        /// The workout was started with Low readiness (rule 4).
        var lowReadiness: Bool

        var hasPain: Bool { sets.contains(where: \.pain) }
    }

    struct Result: Equatable, Sendable {
        var weight: Weight
        /// Last time's weight, for "Use 100".
        var lastWeight: Weight
        /// "Linear: every set reached 10 reps last time".
        var reason: String
        var isDeload: Bool
    }

    /// The suggestion, or nil for last time's weight.
    ///
    /// * **Up** (last weight + step) when last time met the rule, every set
    ///   the rule reads has an RPE at or under the limit (the top of the
    ///   target RPE, else 8; a missing RPE means no increase, Q1 B and rule
    ///   2), last time had no pain flag, and today has neither pain nor Low
    ///   readiness (rules 1 and 5).
    /// * **Down** (deload, when on): after `deloadAfter` missed workouts in a
    ///   row, last weight minus `deloadPercent`, rounded down to the step. A
    ///   miss is a workout with no step up and a set below the bottom of the
    ///   target. A pain-flagged workout neither counts nor ends the streak
    ///   (rule 6). A workout started with Low readiness isn't a miss (rule
    ///   4), so it ends the streak.
    ///
    /// `history` is newest first. The weight read is each workout's first
    /// set. Only rep targets have a top, so other targets give nil.
    static func suggest(rule: ProgressionRule, target: Target, targetRPE: Qty?, history: [Workout],
                        readiness: Readiness?, painToday: Bool) -> Result? {
        guard rule.kind != .none, let step = rule.stepWeight, case .reps(let range) = target,
              let last = history.first, let lastWeight = last.sets.first?.weight else { return nil }
        let limit = targetRPE.map { Int($0.hi) } ?? HeavierSuggestion.defaultRPELimit

        if let reason = metRule(rule, last: last, top: Int(range.hi), limit: limit),
           !last.hasPain, !painToday, readiness != .low {
            let base = lastWeight.converted(to: rule.unit)
            return Result(weight: Weight(value: base.value + step.value, unit: rule.unit), lastWeight: lastWeight,
                          reason: reason, isDeload: false)
        }

        guard rule.deload, rule.deloadAfter > 0 else { return nil }
        var streak = 0
        for workout in history {
            if workout.hasPain { continue }
            guard !workout.lowReadiness, isMiss(workout, rule: rule, range: range, limit: limit) else { break }
            streak += 1
            if streak >= rule.deloadAfter { break }
        }
        guard streak >= rule.deloadAfter else { return nil }
        let base = lastWeight.converted(to: rule.unit)
        let lighter = base.value * Decimal(100 - rule.deloadPercent) / 100
        let floored = floorToStep(lighter, step: step.value)
        guard floored > 0, floored < base.value else { return nil }
        return Result(weight: Weight(value: floored, unit: rule.unit), lastWeight: lastWeight,
                      reason: "Deload: \(streak) missed workouts in a row, \(rule.deloadPercent)% lighter",
                      isDeload: true)
    }

    /// The reason when `workout` met the rule with every read set's RPE at or
    /// under `limit`, else nil.
    static func metRule(_ rule: ProgressionRule, last workout: Workout, top: Int, limit: Int) -> String? {
        let sets = workout.sets
        guard !sets.isEmpty else { return nil }
        let easy: ([HeavierSuggestion.LastSet]) -> Bool = { $0.allSatisfy { ($0.rpe ?? Int.max) <= limit } }
        switch rule.kind {
        case .none:
            return nil
        case .linear:
            guard sets.allSatisfy({ $0.reps >= top }), easy(sets) else { return nil }
            return "Linear: every set reached \(top) reps last time"
        case .topSet:
            guard sets[0].reps >= top, easy([sets[0]]) else { return nil }
            return "Top set: the first set reached \(top) reps last time"
        case .repTotal:
            let total = sets.reduce(0) { $0 + $1.reps }
            guard let goal = rule.repTotal, total >= goal, easy(sets) else { return nil }
            return "Rep total: \(total) reps last time (goal \(goal))"
        }
    }

    /// No step up, and at least one set below the bottom of the target.
    static func isMiss(_ w: Workout, rule: ProgressionRule, range: Qty, limit: Int) -> Bool {
        metRule(rule, last: w, top: Int(range.hi), limit: limit) == nil && w.sets.contains { $0.reps < Int(range.lo) }
    }

    /// `value` rounded down to a multiple of `step`.
    static func floorToStep(_ value: Decimal, step: Decimal) -> Decimal {
        var q = value / step
        var floored = Decimal()
        NSDecimalRound(&floored, &q, 0, .down)
        return floored * step
    }
}
