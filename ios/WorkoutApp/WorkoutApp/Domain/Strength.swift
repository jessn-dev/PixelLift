import Foundation

/// Estimated one-rep max (JBN-decision, 2026-12-01): the strength trend
/// metric. Epley formula, `weight × (1 + reps / 30)`, on qualifying working
/// sets only. Computed from the diary on every read, so history is kept
/// exactly: a correction or void changes the result next time.
enum Strength {
    /// The most reps a set may have to count: Epley drifts past about 12.
    static let maxReps = 12

    /// One session's best estimate for an exercise.
    struct Point: Equatable, Sendable {
        var sessionId: UUID
        var date: Date
        /// Exact kilograms.
        var kilograms: Decimal
        /// The set it came from, for "145 lb × 5".
        var weight: Weight
        var reps: Int
    }

    /// `weight × (1 + reps / 30)`, in exact kilograms. One rep is the weight.
    static func epley(kilograms: Decimal, reps: Int) -> Decimal {
        reps <= 1 ? kilograms : kilograms * (1 + Decimal(reps) / 30)
    }

    /// Done, not voided, not a warm-up, a weight above 0, and 1 to 12 reps.
    static func qualifies(_ s: SetView) -> (Weight, Int)? {
        guard SetProgress.isWorking(s),
              let reps = s.reps, (1...maxReps).contains(reps),
              let load = s.load, let w = Weight(text: load, unit: s.weightUnit), w.value > 0 else { return nil }
        return (w, reps)
    }

    /// The best estimate per session, oldest first: the exercise's history.
    static func history(exercise: String, sets: [SetView]) -> [Point] {
        var best: [UUID: Point] = [:]
        for s in sets where s.exerciseName == exercise {
            guard let (w, reps) = qualifies(s) else { continue }
            let e = epley(kilograms: w.kilograms, reps: reps)
            if best[s.sessionId].map({ e > $0.kilograms }) ?? true {
                best[s.sessionId] = Point(sessionId: s.sessionId, date: s.loggedAt, kilograms: e, weight: w, reps: reps)
            }
        }
        // Ties (same time) by session id: a dictionary's order changes between runs.
        return best.values.sorted { ($0.date, $0.sessionId.uuidString) < ($1.date, $1.sessionId.uuidString) }
    }

    /// The highest estimate ever (the estimated-1RM record, kept apart from
    /// weight and rep records).
    static func best(_ history: [Point]) -> Point? { history.max { $0.kilograms < $1.kilograms } }

    /// Change from the first estimate in the window to the latest, as a
    /// fraction (0.12 = +12%). Nil with fewer than two sessions in the window.
    static func change(_ history: [Point], since start: Date) -> Double? {
        let window = history.filter { $0.date >= start }
        guard let first = window.first, let last = window.last, window.count >= 2, first.kilograms > 0 else { return nil }
        return NSDecimalNumber(decimal: (last.kilograms - first.kilograms) / first.kilograms).doubleValue
    }

    /// Exercises with a qualifying set, most sessions first: the default
    /// featured lifts.
    static func exercisesByUse(_ sets: [SetView]) -> [String] {
        var sessions: [String: Set<UUID>] = [:]
        for s in sets where qualifies(s) != nil { sessions[s.exerciseName, default: []].insert(s.sessionId) }
        return sessions.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }.map(\.key)
    }

    /// Exact kilograms as a weight in `unit`, rounded to 0.1 for display.
    static func display(_ kilograms: Decimal, in unit: WeightUnit) -> String {
        let value = unit == .kg ? kilograms : kilograms / Weight.kgPerLb
        var v = value, r = Decimal()
        NSDecimalRound(&r, &v, 0, .plain)
        return "\(NSDecimalNumber(decimal: r).intValue) \(unit.rawValue)"
    }
}

/// The three lifts featured on Home (JBN-decision: customizable),
/// remembered across launches.
struct FeaturedLifts {
    static let key = "home.featuredLifts"
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// The lifter's choice, or the three most-used lifts.
    func names(sets: [SetView]) -> [String] {
        let chosen = defaults.stringArray(forKey: Self.key) ?? []
        return chosen.isEmpty ? Array(Strength.exercisesByUse(sets).prefix(3)) : Array(chosen.prefix(3))
    }

    func set(_ names: [String]) { defaults.set(Array(names.prefix(3)), forKey: Self.key) }
}
