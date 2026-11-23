import Foundation

/// Title-only day names for the active card, the completed card and the "+"
/// menu (glance pass §5, decision E5). The Next card shows the full sheet label.
nonisolated enum DayLabel {
    private static let weekdays = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    /// The separators the importer recognises after a day heading.
    private static let separators = [" · ", ":", " - "]

    /// "Wednesday · Full Body B" → "Full Body B". Any label that does not start
    /// with an English weekday plus a separator ("Day A", "Push day") is
    /// returned unchanged.
    static func title(_ label: String) -> String {
        let lower = label.lowercased()
        for day in weekdays where lower.hasPrefix(day) {
            let rest = label.dropFirst(day.count)
            for sep in separators where rest.hasPrefix(sep) {
                let title = rest.dropFirst(sep.count).trimmingCharacters(in: .whitespaces)
                return title.isEmpty ? label : title
            }
        }
        return label
    }
}
