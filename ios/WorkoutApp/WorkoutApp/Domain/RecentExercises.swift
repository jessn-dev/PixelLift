import Foundation

/// An exercise logged before, offered in the Add exercise sheet
/// (JBN-decision, 2026-12-01): tap it instead of typing, so one exercise keeps
/// one name in records and the estimated-1RM chart.
struct RecentExercise: Identifiable, Equatable {
    var id: String { name }
    let name: String
    /// Logged in seconds (plank) rather than weight and reps.
    let timed: Bool
    let lastUsed: Date
    /// The last done working set: its weight as stored ("30", nil for
    /// bodyweight), its unit, and its reps or seconds.
    let lastWeight: String?
    let lastUnit: WeightUnit
    let lastCount: Int?

    /// "Last: 30 lb × 12", "Last: 12 reps" or "Last: 45 sec".
    var summary: String {
        guard let count = lastCount else { return "Logged before" }
        if timed { return "Last: \(count) sec" }
        if let w = lastWeight, let weight = Weight(text: w, unit: lastUnit) {
            return "Last: \(weight.display) × \(count)"
        }
        return "Last: \(count) reps"
    }
}

/// Builds and filters the recent-exercise list.
enum RecentExercises {
    /// One entry per exercise name, most recently used first. Only done,
    /// non-voided working sets count (warm-ups and skipped sets don't).
    static func list(_ sets: [SetView]) -> [RecentExercise] {
        var latest: [String: SetView] = [:]
        for s in sets where !s.voided && s.kind != .warmup && s.status == SetStatus.done.rawValue {
            if latest[s.exerciseName].map({ s.loggedAt > $0.loggedAt }) ?? true { latest[s.exerciseName] = s }
        }
        return latest.values
            .sorted { $0.loggedAt > $1.loggedAt }
            .map { s in
                let timed = s.durationSeconds != nil && s.reps == nil
                return RecentExercise(name: s.exerciseName, timed: timed, lastUsed: s.loggedAt,
                                      lastWeight: timed ? nil : s.load, lastUnit: s.weightUnit,
                                      lastCount: timed ? s.durationSeconds : s.reps)
            }
    }

    /// Entries whose name contains `query` (case and accents ignored); the
    /// whole list when `query` is blank.
    static func filter(_ list: [RecentExercise], query: String) -> [RecentExercise] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return list }
        return list.filter { $0.name.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The existing spelling when `typed` matches a recent name apart from
    /// case and spaces ("dumbbell curl" becomes "Dumbbell curl"); otherwise
    /// `typed`, trimmed.
    static func canonicalName(_ typed: String, in list: [RecentExercise]) -> String {
        let t = typed.trimmingCharacters(in: .whitespaces)
        return list.first { $0.name.compare(t, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }?.name ?? t
    }
}
