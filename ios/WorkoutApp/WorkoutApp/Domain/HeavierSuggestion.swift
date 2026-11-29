import Foundation
import WorkoutCore

/// How the lifter feels today, from the optional check at the start of a
/// session (Effort-Aware v1, §4). Only Low changes anything: it holds back
/// heavier suggestions. High never adds one (G6).
nonisolated enum Readiness: String, CaseIterable, Sendable {
    case low, normal, high

    var title: String { rawValue.capitalized }
}

/// The heavier pre-fill for set 1 of an exercise (Effort-Aware v1, §5,
/// `docs/designs/effort_aware_set_suggestions.md`). A pure function of the
/// diary and the program: no clock, no settings, so any past suggestion can
/// be recomputed. Change the rule only with a comment and a test.
nonisolated enum HeavierSuggestion {
    /// One working set from the last session with this exercise.
    struct LastSet: Equatable, Sendable {
        var weight: Weight
        var reps: Int
        /// Saved RPE (10 − reps left), if the lifter chose one.
        var rpe: Int?
        var pain: Bool
    }

    struct Result: Equatable, Sendable {
        /// Last time's weight plus one step.
        var weight: Weight
        /// Last time's weight, for "Use 135".
        var lastWeight: Weight
        /// "Heavier: every set last time reached 8 reps with 2+ reps left".
        var reason: String
    }

    /// The RPE limit when the program gives no target: RPE 8, 2 reps left.
    static let defaultRPELimit = 8

    /// One step up, in the unit the weight was saved in: 5 lb or 2.5 kg.
    static func step(_ unit: WeightUnit) -> Decimal { unit == .lb ? 5 : Decimal(string: "2.5")! }

    /// The suggestion, or `nil` unless every condition of §5 holds:
    /// 1. a rep range `lo-hi` with `hi > lo` (fixed, timed and AMRAP never fire);
    /// 2. last time, every working set reached `hi` reps at the same weight;
    /// 3. every one of those sets has an RPE at or under the limit (the top of
    ///    the program's target RPE, else 8); a missing RPE means no suggestion;
    /// 4. readiness today isn't Low;
    /// 5. no pain flag on this exercise today or in its previous session.
    static func suggest(target: Target, targetRPE: Qty?, lastTime: [LastSet],
                        readiness: Readiness?, painToday: Bool) -> Result? {
        guard case .reps(let range) = target, range.hi > range.lo else { return nil }
        guard let first = lastTime.first else { return nil }
        let limit = targetRPE.map { Int($0.hi) } ?? defaultRPELimit
        let sameWeight = lastTime.allSatisfy { $0.weight.kilograms == first.weight.kilograms }
        let reachedTop = lastTime.allSatisfy { $0.reps >= Int(range.hi) }
        let easyEnough = lastTime.allSatisfy { ($0.rpe ?? Int.max) <= limit }
        let painLastTime = lastTime.contains { $0.pain }
        guard sameWeight, reachedTop, easyEnough, readiness != .low, !painToday, !painLastTime else { return nil }
        let heavier = Weight(value: first.weight.value + step(first.weight.unit), unit: first.weight.unit)
        let left = max(0, 10 - limit)
        return Result(weight: heavier, lastWeight: first.weight,
                      reason: "Heavier: every set last time reached \(range.hi) reps with \(left)+ reps left")
    }
}
