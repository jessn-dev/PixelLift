import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

@MainActor
struct ProjectorTests {
    @Test func rebuildEqualsStepByStep() throws {
        let store = try makeStore()
        let version = UUID(), program = UUID()
        try store.append(programEvents(programId: program, versionId: version))
        let s1 = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: s1, versionId: version, dayIndex: 0, week: 1)))
        try store.append(setEvent(session: s1, index: 0))
        try store.append(setEvent(session: s1, index: 0, kind: .warmup, reps: 10, load: "40"))
        try store.append(setEvent(session: s1, index: 3, kind: .extra))
        let toCorrect = try #require(try store.allEvents().first { $0.type == "SetLogged" }?.id)
        try store.append(.setCorrected(SetCorrected(targetEventId: toCorrect, performed: performed(6, "102.5"))))
        let toVoid = try #require(try store.allEvents().last { $0.type == "SetLogged" }?.id)
        try store.append(.setVoided(TargetEvent(targetEventId: toVoid)))
        try store.append(.activityLogged(ActivityLogged(activityId: UUID(), sessionId: s1, kind: .cardio, durationMinutes: 30, note: nil)))
        let act = try #require(try store.allEvents().last?.id)
        try store.append(.activityCorrected(ActivityCorrected(targetEventId: act, kind: nil, durationMinutes: 35, note: nil)))
        try store.append(.sessionFinished(SessionFinished(sessionId: s1)))
        try store.append(.dayPicked(DayPicked(versionId: version, dayIndex: 2)))

        let stepByStep = try projectionDump(store)
        try store.rebuild()
        #expect(try projectionDump(store) == stepByStep)

        let corrected = try store.context.fetch(FetchDescriptor<SetView>()).first { $0.eventId == toCorrect }
        #expect(corrected?.reps == 6)
        #expect(corrected?.load == "102.5")
        #expect(try store.context.fetch(FetchDescriptor<ActivityView>()).first?.durationMinutes == 35)
    }

    @Test func unknownEventChangesNoProjection() throws {
        let store = try makeStore()
        try store.append(programEvents())
        let before = try projectionDump(store)
        try store.append(.unknown(type: "PauseStarted", schemaVersion: 1, payload: Data(#"{"reason":"injury"}"#.utf8)))
        #expect(try projectionDump(store) == before)
        #expect(try store.hasUnknownEvents())
    }

    @Test func freeSessionNeverMovesTheRotation() throws {
        let store = try makeStore()
        let version = UUID()
        try store.append(programEvents(versionId: version))
        let free = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: free, versionId: nil, dayIndex: nil, week: nil)))
        try store.append(.sessionFinished(SessionFinished(sessionId: free)))
        #expect(try store.rotation().next(dayCount: 3) == 0)
        let s = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: version, dayIndex: 0, week: 1)))
        try store.append(.sessionFinished(SessionFinished(sessionId: s)))
        #expect(try store.rotation().next(dayCount: 3) == 1)
    }

    /// Program reset (R1 A, R3 A): earlier sessions keep their cycle and
    /// day; the next one is Cycle 1, Day 1, also after a rebuild.
    @Test func aResetKeepsHistoryAndRestartsTheCycle() throws {
        let store = try makeStore()
        let version = UUID(), program = UUID()
        try store.append(programEvents(programId: program, versionId: version, labels: ["A", "B"]))
        var sessions: [UUID] = []
        for (day, week) in [(0, 1), (1, 1), (0, 2)] {
            let s = UUID()
            sessions.append(s)
            try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: version, dayIndex: day, week: week)))
            try store.append(.sessionFinished(SessionFinished(sessionId: s)))
        }
        #expect(try store.rotation().week == 2)
        #expect(try store.rotation().next(dayCount: 2) == 1)
        try store.append(.versionActivated(VersionActivated(programId: program, versionId: version, startDayIndex: 0,
                                                            mode: .startOver)))
        for _ in 0..<2 {
            #expect(try store.rotation().week == 1)
            #expect(try store.rotation().next(dayCount: 2) == 0)
            let weeks = try store.context.fetch(FetchDescriptor<SessionView>())
                .map { "day \($0.dayIndex ?? -1) cycle \($0.week ?? -1)" }
            #expect(weeks.sorted() == ["day 0 cycle 1", "day 0 cycle 2", "day 1 cycle 1"], "history keeps its cycle and day")
            try store.rebuild()
        }
    }
}
