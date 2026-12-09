import Foundation
import SwiftData
import WorkoutCore

/// Numbers for the Home rings and the weekly card.
///
/// * **Gym session:** a finished session with at least 3 working sets, at
///   most one per local date. Program days and free sessions both count
///   (R0b-Q4 Option B, JBN-decision 2026-12-02; built 2026-12-04).
/// * **Week:** a local ISO week, Monday to Sunday. Each entry falls in the
///   week, and on the date, of the place it was logged: its own UTC offset
///   decides, not the phone's zone today (Q-G8, JBN-decision 2026-12-02;
///   built 2026-12-04).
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

    /// The local ISO week, Monday to Sunday, containing `date` in `timeZone`.
    /// This is the app's one definition of "week" (PixelLift brief glossary).
    nonisolated static func weekInterval(containing date: Date, timeZone: TimeZone = .current) -> DateInterval {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        return cal.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    /// The time zone of an entry's own UTC offset.
    nonisolated static func zone(offsetMinutes: Int) -> TimeZone {
        TimeZone(secondsFromGMT: offsetMinutes * 60) ?? .current
    }

    /// The local calendar date of `date` in `timeZone`.
    nonisolated static func localDay(_ date: Date, timeZone: TimeZone) -> LocalDay {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return LocalDay(year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 0)
    }

    /// The local week of `date` in `timeZone`, named by its Monday's date.
    /// Two entries logged in different zones are in the same week when their
    /// Mondays match.
    nonisolated static func weekStart(_ date: Date, timeZone: TimeZone) -> LocalDay {
        localDay(weekInterval(containing: date, timeZone: timeZone).start, timeZone: timeZone)
    }

    /// Working sets a finished session needs to count as a gym session.
    nonisolated static let minWorkingSets = 3

    /// Whether a session counts as a gym session: finished, with at least
    /// ``minWorkingSets`` working sets. Free sessions count like program days
    /// (R0b-Q4 Option B). "At most one per local date" is applied by the
    /// callers that count sessions. This is the app's one definition (PixelLift
    /// brief glossary); the Home rings and the XP preview both use it.
    nonisolated static func isGymSession(finished: Bool, workingSets: Int) -> Bool {
        finished && workingSets >= minWorkingSets
    }

    @MainActor
    static func compute(store: EventStore, nextDay: Int?, now: Date = Date(), timeZone: TimeZone = .current) throws -> WeekStats {
        let thisWeek = weekStart(now, timeZone: timeZone)
        let today = localDay(now, timeZone: timeZone)
        let (start, end) = EntryZones.window(around: now, timeZone: timeZone)
        let ctx = store.context
        let zones = try EntryZones(ctx, from: start, to: end, fallback: timeZone)

        let sessions = try ctx.fetch(FetchDescriptor<SessionView>(
            predicate: #Predicate { $0.startedAt >= start && $0.startedAt < end }))
            .filter { weekStart($0.startedAt, timeZone: zones.zone(session: $0.sessionId)) == thisWeek }
        let sessionIds = Set(sessions.map(\.sessionId))
        let sets = try ctx.fetch(FetchDescriptor<SetView>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end && $0.voided == false }))
        let working = sets.filter { SetProgress.isWorking($0) && sessionIds.contains($0.sessionId) }
        let workingBySession = Dictionary(grouping: working, by: \.sessionId).mapValues(\.count)

        var stats = WeekStats()
        // At most one gym session per local date (of the place it was logged).
        let gymDays = Set(sessions.filter {
            isGymSession(finished: $0.finishedAt != nil, workingSets: workingBySession[$0.sessionId] ?? 0)
        }.map { localDay($0.startedAt, timeZone: zones.zone(session: $0.sessionId)) })
        stats.gymSessions = gymDays.count
        let version = try store.activeVersion()
        stats.plannedGymDays = version?.dayLabels.count ?? 0

        // Today's program sessions only.
        let todays = sessions.filter {
            !$0.isFree && localDay($0.startedAt, timeZone: zones.zone(session: $0.sessionId)) == today
        }
        let todayIds = Set(todays.map(\.sessionId))
        // Done prescribed sets only: a skip is covered but never counts.
        stats.setsToday = working.filter { todayIds.contains($0.sessionId) && $0.kind == .prescribed }.count
        var programs: [UUID: Program] = [:]
        func planCount(versionId: UUID?, day: Int?) throws -> Int {
            SetProgress.workingCount(try SetProgress.plan(versionId: versionId, dayIndex: day, cache: &programs, in: ctx))
        }
        if todays.isEmpty {
            stats.plannedSetsToday = try planCount(versionId: version?.versionId, day: nextDay)
        } else {
            stats.plannedSetsToday = try todays.reduce(0) { $0 + (try planCount(versionId: $1.versionId, day: $1.dayIndex)) }
        }

        stats.activityMinutes = try ctx.fetch(FetchDescriptor<ActivityView>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end && $0.voided == false }))
            .filter { weekStart($0.loggedAt, timeZone: zones.zone(event: $0.eventId)) == thisWeek }
            .reduce(0) { $0 + $1.durationMinutes }
        stats.activityGoal = ActivityGoal.current
        return stats
    }
}

/// A local calendar date, comparable across time zones.
nonisolated struct LocalDay: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    static func < (a: LocalDay, b: LocalDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// Each entry's own UTC offset, read from its diary record
/// (`EventRecord.tzOffsetMinutes`), for the week rule (Q-G8). A session's
/// zone is its `SessionStarted` record's. An entry without a record in the
/// window uses `fallback`.
@MainActor
struct EntryZones {
    private var byEvent: [UUID: Int] = [:]
    private var bySession: [UUID: Int] = [:]
    let fallback: TimeZone

    /// UTC offsets run from −12 h to +14 h, so a window 2 days wider on each
    /// side of this week (in `timeZone`) holds every entry of the local week.
    nonisolated static func window(around now: Date, timeZone: TimeZone) -> (Date, Date) {
        let week = WeekStats.weekInterval(containing: now, timeZone: timeZone)
        return (week.start.addingTimeInterval(-2 * 86_400), week.end.addingTimeInterval(2 * 86_400))
    }

    init(_ ctx: ModelContext, from start: Date, to end: Date, fallback: TimeZone) throws {
        self.fallback = fallback
        let records = try ctx.fetch(FetchDescriptor<EventRecord>(
            predicate: #Predicate { $0.createdAtUTC >= start && $0.createdAtUTC < end }))
        for r in records {
            byEvent[r.id] = r.tzOffsetMinutes
            if r.type == "SessionStarted",
               case .sessionStarted(let p)? = try? DiaryEvent.decode(type: r.type, schemaVersion: r.schemaVersion, payload: r.payload) {
                bySession[p.sessionId] = r.tzOffsetMinutes
            }
        }
    }

    func zone(event: UUID) -> TimeZone { byEvent[event].map(WeekStats.zone(offsetMinutes:)) ?? fallback }
    func zone(session: UUID) -> TimeZone { bySession[session].map(WeekStats.zone(offsetMinutes:)) ?? fallback }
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
