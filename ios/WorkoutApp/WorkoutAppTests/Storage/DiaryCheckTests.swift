import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

/// Glance pass item 25.
@MainActor
struct DiaryCheckTests {
    private func record(_ seq: Int, _ event: DiaryEvent, id: UUID = UUID()) throws -> DiaryCheck.Record {
        DiaryCheck.Record(seq: seq, type: event.typeName, schemaVersion: event.schemaVersion, id: id,
                          payload: try event.payloadData())
    }

    private func logged(_ session: UUID, set: Int) -> DiaryEvent {
        let p = plannedSet(setIndex: set)
        return .setLogged(SetLogged(
            sessionId: session, versionId: nil, dayIndex: 0, slotRef: p.slotRef, memberIndex: 0, roundIndex: set,
            setIndex: set, setKind: .prescribed, exerciseName: p.exerciseName, setGroupIndex: 0, techniqueKind: nil,
            performed: Performed(reps: 12, load: "100", unit: .lb, durationSeconds: nil, distance: nil, rpe: nil,
                                 status: .done, note: nil),
            prescriptionSnapshot: nil))
    }

    @Test func foldIsLoggedMinusVoided() throws {
        let s = UUID(), a = UUID(), b = UUID()
        let records = [
            try record(1, logged(s, set: 0), id: a),
            try record(2, logged(s, set: 1), id: b),
            try record(3, .setCorrected(SetCorrected(targetEventId: a, performed: Performed(
                reps: 10, load: nil, unit: .lb, durationSeconds: nil, distance: nil, rpe: nil, status: .done, note: nil)))),
            try record(4, .setVoided(TargetEvent(targetEventId: b, reason: VoidReason.undo.rawValue))),
            DiaryCheck.Record(seq: 5, type: "SetLogged", schemaVersion: DiaryEvent.currentSchemaVersion, id: UUID(),
                              payload: Data("not json".utf8)),
            DiaryCheck.Record(seq: 6, type: "FutureThing", schemaVersion: 99, id: UUID(), payload: Data()),
        ]
        let (ids, undecodable) = DiaryCheck.expectedActiveSetIds(records)
        #expect(ids == [a])
        #expect(undecodable == 1)
    }

    @Test func consistentStoreAndAMissingProjection() async throws {
        let store = try makeStore()
        let s = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: nil, dayIndex: 0, week: 1)))
        try store.append(logged(s, set: 0))
        try store.append(logged(s, set: 1))
        let ok = try await DiaryCheck.run(store: store)
        #expect(ok.outcome == .consistent(setCount: 2))
        #expect(ok.revision == store.revision)

        let gone = try #require(try store.sets(in: s).first)
        let goneId = gone.eventId
        store.context.delete(gone)
        try store.context.save()
        let bad = try await DiaryCheck.run(store: store)
        #expect(bad.outcome == .mismatch(missingFromScreens: [goneId], extraOnScreens: []))
    }

    @Test func aWriteAfterTheSnapshotMakesTheResultStale() async throws {
        let store = try makeStore()
        let status = DiaryCheckStatus()
        await status.check(store: store)
        #expect(status.isCurrent(storeRevision: store.revision))
        try store.append(.sessionStarted(SessionStarted(sessionId: UUID(), versionId: nil, dayIndex: nil, week: nil)))
        #expect(!status.isCurrent(storeRevision: store.revision))
    }

    @Test func reportsGetUniqueNames() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "diarycheck-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let outcome = DiaryCheck.Outcome.mismatch(missingFromScreens: [UUID()], extraOnScreens: [])
        let now = Date()
        let a = try DiaryCheck.writeReport(outcome, now: now, directory: dir)
        let b = try DiaryCheck.writeReport(outcome, now: now, directory: dir)
        #expect(a != b)
        #expect(DiaryCheck.reportFiles(directory: dir).count == 2)
        let json = try String(contentsOf: a, encoding: .utf8)
        #expect(json.contains("missing_count"))
        #expect(!json.contains("Lat pulldown"))
    }
}
