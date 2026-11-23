import Foundation

/// Weights and units (design entry #56). Stored values never change; only the
/// display is converted.
nonisolated struct Weight: Equatable, Sendable {
    static let kgPerLb = Decimal(string: "0.45359237")!

    var value: Decimal
    var unit: WeightUnit

    /// Converted to `target` and rounded to the nearest 0.5.
    func converted(to target: WeightUnit) -> Weight {
        guard target != unit else { return self }
        let raw = unit == .lb ? value * Self.kgPerLb : value / Self.kgPerLb
        return Weight(value: Self.roundToHalf(raw), unit: target)
    }

    static func roundToHalf(_ d: Decimal) -> Decimal {
        var doubled = d * 2
        var rounded = Decimal()
        NSDecimalRound(&rounded, &doubled, 0, .plain)
        return rounded / 2
    }

    /// Parses a typed weight ("62.5" or "62,5").
    init?(text: String, unit: WeightUnit) {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let d = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")), d >= 0 else { return nil }
        value = d
        self.unit = unit
    }

    init(value: Decimal, unit: WeightUnit) {
        self.value = value
        self.unit = unit
    }

    /// The stored decimal string: `.` separator, no exponent, no trailing zeros.
    var storageString: String {
        var s = NSDecimalNumber(decimal: value).stringValue
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }

    var display: String { "\(storageString) \(unit.rawValue)" }
}

nonisolated enum UnitSetting {
    static let key = "weightUnit"

    /// Default from the phone's region.
    static var regionDefault: WeightUnit {
        Locale.current.measurementSystem == .us ? .lb : .kg
    }

    static var current: WeightUnit {
        if let raw = UserDefaults.standard.string(forKey: key), let u = WeightUnit(rawValue: raw) { return u }
        return regionDefault
    }
}
