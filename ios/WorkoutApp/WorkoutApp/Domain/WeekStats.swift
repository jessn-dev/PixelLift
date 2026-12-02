import Foundation
import SwiftData
import WorkoutCore

/// Numbers for the Home rings and the weekly card. A gym session counts when
/// it is finished, belongs to a program day, and has at least 3 working sets
/// (PixelLift brief glossary). The week is a local ISO week, Monday to Sunday.
struct WeekStats: Equatable {
    var gymSessions = 0
    /// Planned gym days in the active program (P).
    var plannedGymDays = 0
    /// Working sets logged in today's program sessions only (JBN-decision).
    var setsToday = 0
    /// Planned sets of today's program sessions; with none today, the next
    /// day's plan, so the ring reads 0/N before starting.
    var plannedSetsToday = 0
    var activityMinutes = 0
    var activityGoal = ActivityGoal.defaultMinutes

    /// The local ISO week, Monday to Sunday, containing `date`. This is the
    /// app's one definition of "week" (PixelLift brief glossary).
    nonisolated static func weekInterval(containing date: Date, timeZone: TimeZone = .current) -> DateInterval {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        return cal.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    /// Working sets a finished program-day session needs to count as a gym session.
    nonisolated static let minWorkingSets = 3

    /// Whether a session counts as a gym session: finished, on a program day,
    /// with at least ``minWorkingSets`` working sets. This is the app's one
    /// definition (PixelLift brief glossary); the Home rings and the XP
    /// preview both use it.
    nonisolated static func isGymSession(finished: Bool, isProgramDay: Bool, workingSets: Int) -> Bool {
        finished && isProgramDay && workingSets >= minWorkingSets
    }

    @MainActor
    static func compute(store: EventStore, nextDay: Int?, now: Date = Date()) throws -> WeekStats {
        let week = weekInterval(containing: now)
        let start = week.start, end = week.end
        let ctx = store.context
        let sessions = try ctx.fetch(FetchDescriptor<SessionView>(
            predicate: #Predicate { $0.startedAt >= start && $0.startedAt < end }))
        let sets = try ctx.fetch(FetchDescriptor<SetView>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end && $0.voided == false }))
        let working = sets.filter(SetProgress.isWorking)
        let workingBySession = Dictionary(grouping: working, by: \.sessionId).mapValues(\.count)

        var stats = WeekStats()
        stats.gymSessions = sessions.filter {
            isGymSession(finished: $0.finishedAt != nil, isProgramDay: !$0.isFree,
                         workingSets: workingBySession[$0.sessionId] ?? 0)
        }.count
        let version = try store.activeVersion()
        stats.plannedGymDays = version?.dayLabels.count ?? 0

        // Today's program sessions only.
        let dayStart = Calendar.current.startOfDay(for: now)
        let todays = sessions.filter { $0.startedAt >= dayStart && !$0.isFree }
        let todayIds = Set(todays.map(\.sessionId))
        // Done prescribed sets only: a skip is covered but never counts.
        stats.setsToday = working.filter { todayIds.contains($0.sessionId) && $0.kind == .prescribed }.count
        var programs: [UUID: Program] = [:]
        func planCount(versionId: UUID?, day: Int?) throws -> Int {
            try SetProgress.plan(versionId: versionId, dayIndex: day, cache: &programs, in: ctx).count
        }
        if todays.isEmpty {
            stats.plannedSetsToday = try planCount(versionId: version?.versionId, day: nextDay)
        } else {
            stats.plannedSetsToday = try todays.reduce(0) { $0 + (try planCount(versionId: $1.versionId, day: $1.dayIndex)) }
        }

        stats.activityMinutes = try ctx.fetch(FetchDescriptor<ActivityView>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end && $0.voided == false }))
            .reduce(0) { $0 + $1.durationMinutes }
        stats.activityGoal = ActivityGoal.current
        return stats
    }
}

/// The weekly activity goal (cardio and recovery minutes). Default 60, which
/// matches JBN's plan (two recovery walks of 10-30 min); adjustable in
/// Settings.
nonisolated enum ActivityGoal {
    static let key = "activityGoalMinutes"
    static let defaultMinutes = 60
    static let range = 10...600

    static var current: Int {
        let v = UserDefaults.standard.integer(forKey: key)
        return v == 0 ? defaultMinutes : min(max(v, range.lowerBound), range.upperBound)
    }
}
