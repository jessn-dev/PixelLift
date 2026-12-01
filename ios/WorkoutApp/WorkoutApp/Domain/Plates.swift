import Foundation

/// How a barbell was loaded, saved with the set (author's design,
/// 2026-11-30): the bar, and the plates on one side, or on each side when
/// loaded independently. The set's `load` is the computed total.
nonisolated struct PlateLoad: Codable, Equatable, Sendable {
    struct Count: Codable, Equatable, Sendable {
        /// The plate's weight, a decimal string ("45", "2.5").
        var plate: String
        var count: Int
    }

    /// The bar's weight, a decimal string.
    var bar: String
    var unit: WeightUnit
    /// One side; both sides when `right` is nil (symmetric, the default).
    var left: [Count]
    /// The right side when loaded independently.
    var right: [Count]?

    var isIndependent: Bool { right != nil }

    static func empty(bar: Decimal, unit: WeightUnit) -> PlateLoad {
        PlateLoad(bar: Weight(value: bar, unit: unit).storageString, unit: unit, left: [], right: nil)
    }

    private static func sum(_ side: [Count]) -> Decimal {
        side.reduce(Decimal(0)) { $0 + (Decimal(string: $1.plate) ?? 0) * Decimal($1.count) }
    }

    var leftTotal: Decimal { Self.sum(left) }
    var rightTotal: Decimal { Self.sum(right ?? left) }
    var barWeight: Decimal { Decimal(string: bar) ?? 0 }
    /// Bar plus both sides.
    var total: Decimal { barWeight + leftTotal + rightTotal }
    /// Sides of different weight: shown as a warning, never changed for you.
    var isUneven: Bool { leftTotal != rightTotal }
    var hasPlates: Bool { !left.isEmpty || !(right ?? []).isEmpty }

    /// How many of `plate` on a side.
    func count(of plate: Decimal, right useRight: Bool = false) -> Int {
        let side = useRight ? (right ?? left) : left
        return side.first { Decimal(string: $0.plate) == plate }?.count ?? 0
    }

    /// Sets how many of `plate` are on a side (both sides when symmetric).
    mutating func set(_ plate: Decimal, count: Int, right useRight: Bool = false) {
        func update(_ side: inout [Count]) {
            let key = Weight(value: plate, unit: unit).storageString
            side.removeAll { $0.plate == key }
            if count > 0 { side.append(Count(plate: key, count: count)) }
            side.sort { (Decimal(string: $0.plate) ?? 0) > (Decimal(string: $1.plate) ?? 0) }
        }
        if useRight, right != nil { update(&right!) } else { update(&left) }
    }

    /// Turns independent sides on (a copy of the left) or off (keeping the
    /// side the lifter chose).
    mutating func setIndependent(_ on: Bool, keepRight: Bool = false) {
        if on { right = right ?? left } else {
            if keepRight, let r = right { left = r }
            right = nil
        }
    }

    /// "45 + 25 per side" or "Left 45 + 25 · Right 45 + 10", with the bar.
    var summary: String {
        func side(_ s: [Count]) -> String {
            s.isEmpty ? "no plates" : s.flatMap { Array(repeating: $0.plate, count: $0.count) }.joined(separator: " + ")
        }
        let barText = "\(bar) \(unit.rawValue) bar"
        if let right { return "\(barText) · left \(side(left)) · right \(side(right))" }
        return "\(barText) · \(side(left)) per side"
    }
}

/// Plate denominations, bar presets and which exercises likely use a barbell.
nonisolated enum Plates {
    static func denominations(_ unit: WeightUnit) -> [Decimal] {
        unit == .lb ? [45, 35, 25, 10, 5, 2.5] : [25, 20, 15, 10, 5, 2.5, 1.25]
    }

    static func defaultBar(_ unit: WeightUnit) -> Decimal { unit == .lb ? 45 : 20 }

    static func barPresets(_ unit: WeightUnit) -> [(name: String, weight: Decimal)] {
        unit == .lb
            ? [("Olympic bar", 45), ("Women's bar", 35), ("EZ curl bar", 25), ("Technique bar", 15)]
            : [("Olympic bar", 20), ("Women's bar", 15), ("EZ curl bar", 10), ("Technique bar", 7)]
    }

    private static let notBarbell = ["dumbbell", "db ", "cable", "machine", "smith", "pulldown", "pull-down",
                                     "pushdown", "push-down", "kettlebell", "band", "leg press", "hack squat",
                                     "pec deck", "push-up", "pull-up", "chin-up", "goblet", "bulgarian"]
    private static let barbell = ["barbell", "bench press", "squat", "deadlift", "overhead press", "ohp",
                                  "military press", "barbell row", "bent-over row", "bent over row", "pendlay",
                                  "rdl", "romanian", "hip thrust", "good morning", "floor press", "clean",
                                  "snatch", "jerk"]

    /// A guess from the name, used only when the lifter hasn't chosen: plate
    /// entry is suggested for bench press, squat, deadlift, overhead press,
    /// barbell row, RDL and hip thrust, never for dumbbell, cable, machine,
    /// Smith machine or pulldown exercises.
    static func isLikelyBarbell(_ name: String) -> Bool {
        let lower = " " + name.lowercased() + " "
        guard !notBarbell.contains(where: { lower.contains($0) }) else { return false }
        return barbell.contains { lower.contains($0) }
    }
}

/// Per-exercise plate choices, kept across sessions (UserDefaults): whether
/// plate entry is shown (overriding the guess) and the bar weight.
nonisolated struct PlateSettings {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ name: String, _ field: String) -> String {
        "plates.\(field).\(name.trimmingCharacters(in: .whitespaces).lowercased())"
    }

    /// Shown or hidden by the lifter, or nil when they haven't chosen.
    func shown(for name: String) -> Bool? {
        defaults.object(forKey: key(name, "shown")) as? Bool
    }

    func setShown(_ on: Bool, for name: String) { defaults.set(on, forKey: key(name, "shown")) }

    /// Whether plate entry shows for this exercise: the lifter's choice, else
    /// the guess from the name.
    func isShown(for name: String) -> Bool { shown(for: name) ?? Plates.isLikelyBarbell(name) }

    /// The bar weight chosen for this exercise in `unit`, or the default.
    func bar(for name: String, unit: WeightUnit) -> Decimal {
        (defaults.string(forKey: key(name, "bar.\(unit.rawValue)")).flatMap { Decimal(string: $0) })
            ?? Plates.defaultBar(unit)
    }

    func setBar(_ weight: Decimal, for name: String, unit: WeightUnit) {
        defaults.set(Weight(value: weight, unit: unit).storageString, forKey: key(name, "bar.\(unit.rawValue)"))
    }
}
