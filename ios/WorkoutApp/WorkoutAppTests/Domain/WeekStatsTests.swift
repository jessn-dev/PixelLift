import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

/// Home rings and week bars (2026-12-04): each entry's own UTC offset decides
/// its week and date (Q-G8), free sessions count (R0b-Q4 Option B), at most
/// one gym session per local date, and the bars count working sets only.
@MainActor
struct WeekStatsTests {
    private let phone = TimeZone(secondsFromGMT: -7 * 3600)! // US West Coast after DST

    private func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// Appends `events` at `at` and stamps their records with `offset`
    /// minutes, as if the phone had been in that zone.
    private func log(_ store: EventStore, at: Date, offset: Int, _ events: [DiaryEvent]) throws {
        try store.append(events, now: at)
        for r in try store.context.fetch(FetchDescriptor<EventRecord>()) where r.createdAtUTC == at {
            r.tzOffsetMinutes = offset
        }
        try store.context.save()
    }

    private func set(_ session: UUID, _ i: Int, status: SetStatus = .done, kind: SetKind = .extra) -> DiaryEvent {
        .setLogged(SetLogged(
            sessionId: session, versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil, roundIndex: 0,
            setIndex: i, setKind: kind, exerciseName: "Barbell squat", setGroupIndex: nil, techniqueKind: nil,
            performed: Performed(reps: status == .done ? 5 : nil, load: status == .done ? "100" : nil, unit: .kg,
                                 durationSeconds: nil, distance: nil, rpe: nil, status: status, note: nil),
            prescriptionSnapshot: nil))
    }

    /// A free session at `start` (minute steps after it), finished.
    private func session(_ store: EventStore, start: Date, offset: Int, statuses: [SetStatus]) throws -> UUID {
        let id = UUID()
        try log(store, at: start, offset: offset, [.sessionStarted(SessionStarted(sessionId: id, versionId: nil, dayIndex: nil, week: nil))])
        for (i, s) in statuses.enumerated() {
            try log(store, at: start.addingTimeInterval(Double(i + 1) * 60), offset: offset, [set(id, i, status: s)])
        }
        try log(store, at: start.addingTimeInterval(Double(statuses.count + 1) * 60), offset: offset,
                [.sessionFinished(SessionFinished(sessionId: id))])
        return id
    }

    /// G8a: Mon 15 Mar 06:30 at +08:00 is Sun 14 Mar 15:30 on the West Coast.
    /// Its own offset puts it in the week of Mon 15 Mar.
    @Test func anEntryFallsInTheWeekOfThePlaceItWasLogged() throws {
        let store = try makeStore()
        _ = try session(store, start: utc(2027, 3, 14, 22, 30), offset: 480, statuses: [.done, .done, .done])
        let wed = utc(2027, 3, 17, 19) // Wed 17 Mar 12:00 at −07:00
        let stats = try WeekStats.compute(store: store, nextDay: nil, now: wed, timeZone: phone)
        #expect(stats.gymSessions == 1)
        let bars = try WeekBar.thisWeek(store: store, now: wed, timeZone: phone)
        #expect(bars.map(\.sets) == [3, 0, 0, 0, 0, 0, 0], "Monday's bar, the date where it was logged")

        // Read with the phone's zone only, it would be last week.
        #expect(WeekStats.weekStart(utc(2027, 3, 14, 22, 30), timeZone: phone) != WeekStats.weekStart(wed, timeZone: phone))
    }

    @Test func freeSessionsCountOncePerLocalDateWithThreeWorkingSets() throws {
        let store = try makeStore()
        // Tue: a free session (counts) and a second session the same date (doesn't add).
        _ = try session(store, start: utc(2027, 3, 16, 15), offset: -420, statuses: [.done, .done, .done])
        _ = try session(store, start: utc(2027, 3, 16, 23), offset: -420, statuses: [.done, .done, .done])
        // Wed: 2 done + 1 skipped = 2 working sets (doesn't count).
        _ = try session(store, start: utc(2027, 3, 17, 15), offset: -420, statuses: [.done, .done, .skipped])
        let stats = try WeekStats.compute(store: store, nextDay: nil, now: utc(2027, 3, 18, 19), timeZone: phone)
        #expect(stats.gymSessions == 1)
        #expect(WeekStats.isGymSession(finished: true, workingSets: 3))
        #expect(!WeekStats.isGymSession(finished: true, workingSets: 2))
        #expect(!WeekStats.isGymSession(finished: false, workingSets: 9))
    }

    /// The bars used to count skipped sets.
    @Test func weekBarsCountWorkingSetsOnly() throws {
        let store = try makeStore()
        _ = try session(store, start: utc(2027, 3, 17, 15), offset: -420, statuses: [.done, .skipped, .done])
        let bars = try WeekBar.thisWeek(store: store, now: utc(2027, 3, 17, 20), timeZone: phone)
        #expect(bars[2].sets == 2)
        #expect(bars[2].isToday)
        #expect(bars.filter(\.isToday).count == 1)
    }
}
