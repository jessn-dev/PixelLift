import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

@MainActor
struct EventStoreTests {
    @Test func seqIsStrictlyRisingAcrossAppends() throws {
        let store = try makeStore()
        try store.append(programEvents())
        try store.append(.sessionStarted(SessionStarted(sessionId: UUID(), versionId: nil, dayIndex: nil, week: nil)))
        let seqs = try store.allEvents().map(\.seq)
        #expect(seqs == [1, 2, 3])
    }

    @Test func failedSaveLeavesNeitherEventNorProjection() throws {
        let store = try makeStore()
        try store.append(programEvents())
        store.failNextSave = true
        let session = UUID()
        #expect(throws: EventStoreError.self) {
            try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: nil, dayIndex: nil, week: nil)))
        }
        #expect(try store.allEvents().count == 2)
        #expect(try Projector.session(session, in: store.context) == nil)
        // The next append still gets the next seq.
        try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: nil, dayIndex: nil, week: nil)))
        #expect(try store.allEvents().map(\.seq) == [1, 2, 3])
    }

    @Test func quickLogBatchIsAllOrNothing() throws {
        let store = try makeStore()
        let s = UUID()
        store.failNextSave = true
        #expect(throws: (any Error).self) {
            try store.append([
                .sessionStarted(SessionStarted(sessionId: s, versionId: nil, dayIndex: nil, week: nil)),
                .activityLogged(ActivityLogged(activityId: UUID(), sessionId: s, kind: .cardio, durationMinutes: 30, note: nil)),
                .sessionFinished(SessionFinished(sessionId: s)),
            ])
        }
        #expect(try store.isEmpty())
        #expect(try store.context.fetchCount(FetchDescriptor<ActivityView>()) == 0)
    }

    @Test func scheduledSwitchActivatesInTheSameBatchAsTheWrap() throws {
        let store = try makeStore()
        let program = UUID(), v1 = UUID(), v2 = UUID()
        try store.append(programEvents(programId: program, versionId: v1, labels: ["A", "B"]))
        try store.append(programEvents(programId: program, versionId: v2, labels: ["X", "Y", "Z"], versionNo: 2, activate: false))
        try store.append(.versionSwitchScheduled(VersionSwitch(programId: program, versionId: v2)))
        try store.append(.daySkipped(DaySkipped(versionId: v1, dayIndex: 0, week: 1)))
        #expect(try store.rotation().activeVersionId == v1)
        try store.append(.daySkipped(DaySkipped(versionId: v1, dayIndex: 1, week: 1))) // wraps
        let r = try store.rotation()
        #expect(r.activeVersionId == v2)
        #expect(r.pendingVersionId == nil)
        #expect(r.next(dayCount: 3) == 0)
        #expect(try store.allEvents().last?.type == "VersionActivated")
    }
}
