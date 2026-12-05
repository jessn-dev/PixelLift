import Foundation

/// The words for "Take over?" (one active phone per account, JBN-decisions
/// 2026-12-02 and 2026-12-04), shown at sign-in and on Profile and backup.
nonisolated enum TakeOver {
    static func message(lastBackupAt: Date?, now: Date = Date(),
                        locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let when: String
        if let at = lastBackupAt {
            var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
            style.locale = locale
            style.timeZone = timeZone
            when = "last backup \(at.formatted(style))"
        } else {
            when = "no backup from it yet"
        }
        return "This account is active on another iPhone (\(when)). Take over? That iPhone stops backing up, and any of its entries that aren't backed up stay only on it."
    }
}
