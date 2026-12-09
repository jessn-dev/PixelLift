import Foundation
import WorkoutCore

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
        for s in sets where SetProgress.isWorking(s) {
            if latest[s.exerciseName].map({ s.loggedAt > $0.loggedAt }) ?? true { latest[s.exerciseName] = s }
        }
        // Ties (same time) by name: a dictionary's order changes between runs.
        return latest.values
            .sorted { ($0.loggedAt, $1.exerciseName) > ($1.loggedAt, $0.exerciseName) }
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
        filterByName(list, \.name, query: query)
    }

    /// Entries of `list` whose `name` contains `query`, case and accents
    /// ignored; the whole list when `query` is blank. Shared with
    /// `ProgramExercises.filter`.
    static func filterByName<T>(_ list: [T], _ name: KeyPath<T, String>, query: String) -> [T] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return list }
        return list.filter { $0[keyPath: name].range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The existing spelling when `typed` matches a recent name apart from
    /// case and spaces ("dumbbell curl" becomes "Dumbbell curl"), or else a
    /// program exercise's name; otherwise `typed`, trimmed.
    static func canonicalName(_ typed: String, in list: [RecentExercise],
                              program: [ProgramExercise] = []) -> String {
        let t = typed.trimmingCharacters(in: .whitespaces)
        let names = list.map(\.name) + program.map(\.name)
        return names.first { sameName($0, t) } ?? t
    }

    /// Equal apart from case and accents.
    static func sameName(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// An exercise in the active program, offered in the Add exercise sheet
/// (JBN-decision, 2026-12-01), so a free session can log a program exercise
/// under the program's spelling. Any other name can still be typed.
struct ProgramExercise: Identifiable, Equatable {
    var id: String { name }
    let name: String
    /// The program prescribes seconds (plank) rather than reps.
    let timed: Bool
    /// Where it first appears, and its target: "Day 1 – Full Body A · Target 5–8 reps".
    let summary: String
}

/// Builds and filters the program-exercise list.
enum ProgramExercises {
    /// Each exercise once, in program order (first week template, day by
    /// day), skipping names already in `recent`: those show under Recent
    /// with their last set.
    static func list(program: Program, dayLabels: [String], excluding recent: [RecentExercise] = []) -> [ProgramExercise] {
        var out: [ProgramExercise] = []
        guard let week = program.weeks.first else { return out }
        for day in week.days.indices {
            let label = day < dayLabels.count ? "Day \(day + 1) – \(dayLabels[day])" : "Day \(day + 1)"
            for p in SetSequence.plan(program: program, dayIndex: day) where !p.isDropSet {
                let name = p.exerciseName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty,
                      !out.contains(where: { RecentExercises.sameName($0.name, name) }),
                      !recent.contains(where: { RecentExercises.sameName($0.name, name) }) else { continue }
                out.append(ProgramExercise(name: name, timed: p.isTimed, summary: "\(label) · \(p.targetText)"))
            }
        }
        return out
    }

    /// Entries whose name contains `query` (case and accents ignored); the
    /// whole list when `query` is blank.
    static func filter(_ list: [ProgramExercise], query: String) -> [ProgramExercise] {
        RecentExercises.filterByName(list, \.name, query: query)
    }
}
