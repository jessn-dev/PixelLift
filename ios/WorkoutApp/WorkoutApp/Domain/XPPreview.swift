import Foundation
import SwiftData

/// A first, attendance-only XP preview (JBN-decision 2026-11-22, option b).
/// Calculated from the diary every time, never stored. The full rules come
/// with the PixelLift game skin (R0b) and may change these numbers.
///
/// Rules (preview):
/// * +100 per gym session: finished, at least 3 working sets, at most one
///   per local date. Free sessions count like program days (R0b-Q4 Option B,
///   built 2026-12-04).
/// * Weekly quota (local ISO week): +100 at ceil(P/2) gym sessions, +150 more
///   at P, where P is the program's planned gym days.
/// * Going from level L to L+1 costs 300 + 50 x (L - 1) XP.
nonisolated enum XPPreview {
    static let perSession = 100
    static let tier1Bonus = 100
    static let tier2Bonus = 150

    struct Session: Equatable, Sendable {
        var date: Date
        var workingSets: Int
        var finished: Bool
        /// The zone the session was started in (its `SessionStarted` record's
        /// offset, as WeekStats uses); nil uses the calendar's zone.
        var timeZone: TimeZone? = nil
    }

    struct Result: Equatable, Sendable {
        var totalXP: Int
        var level: Int
        /// XP earned inside the current level.
        var intoLevel: Int
        /// XP the current level needs in total.
        var levelCost: Int
    }

    static func levelCost(_ level: Int) -> Int { 300 + 50 * (level - 1) }

    static func level(for xp: Int) -> Result {
        var level = 1
        var left = xp
        while left >= levelCost(level) {
            left -= levelCost(level)
            level += 1
        }
        return Result(totalXP: xp, level: level, intoLevel: left, levelCost: levelCost(level))
    }

    static func totalXP(sessions: [Session], plannedGymDays p: Int, calendar: Calendar = .current) -> Int {
        // One qualifying session per local date.
        let qualifying = sessions.filter {
            WeekStats.isGymSession(finished: $0.finished, workingSets: $0.workingSets)
        }
        // Each session's date and week in its own zone, like WeekStats: the
        // phone's current zone moved past sessions to other days after travel.
        var weekOf: [LocalDay: LocalDay] = [:]
        for s in qualifying {
            let zone = s.timeZone ?? calendar.timeZone
            weekOf[WeekStats.localDay(s.date, timeZone: zone)] = WeekStats.weekStart(s.date, timeZone: zone)
        }
        var xp = weekOf.count * perSession
        guard p > 0 else { return xp }
        let byWeek = Dictionary(grouping: weekOf.keys) { weekOf[$0]! }
        let tier1 = (p + 1) / 2
        for (_, weekDays) in byWeek {
            if weekDays.count >= tier1 { xp += tier1Bonus }
            if weekDays.count >= p { xp += tier2Bonus }
        }
        return xp
    }

    @MainActor
    static func compute(store: EventStore) throws -> Result {
        let ctx = store.context
        let sets = try ctx.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.voided == false }))
        let working = Dictionary(grouping: sets.filter(SetProgress.isWorking), by: \.sessionId).mapValues(\.count)
        let started = "SessionStarted"
        var offsets: [UUID: Int] = [:]
        for r in try ctx.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.type == started })) {
            if case .sessionStarted(let p)? = try? DiaryEvent.decode(type: r.type, schemaVersion: r.schemaVersion,
                                                                    payload: r.payload) {
                offsets[p.sessionId] = r.tzOffsetMinutes
            }
        }
        let sessions = try ctx.fetch(FetchDescriptor<SessionView>()).map {
            Session(date: $0.startedAt, workingSets: working[$0.sessionId] ?? 0,
                    finished: $0.finishedAt != nil, timeZone: offsets[$0.sessionId].map(WeekStats.zone(offsetMinutes:)))
        }
        let p = try store.activeVersion()?.dayLabels.count ?? 0
        return level(for: totalXP(sessions: sessions, plannedGymDays: p))
    }
}
