import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

/// Glance pass item 22: Decoding and Store (P1), Pure rule (P2).
@MainActor
struct UndoHoldTests {
    // MARK: Pure rule

    private let set2 = plannedSet(setIndex: 1)
    private let warmupTarget = UUID(), set2Target = UUID()

    private func hold(newestLogged: Int?, _ voids: [UndoHold.VoidRecord], covered: Bool = false)
        -> (planned: PlannedSet, voidId: UUID, targetId: UUID)? {
        UndoHold.find(newestLoggedSeq: newestLogged, voids: voids,
                      targetKind: { $0 == warmupTarget ? .warmup : .prescribed },
                      targetPlanned: { _ in set2 },
                      isCovered: { _ in covered })
    }

    private let undo = VoidReason.undo.rawValue

    @Test func undoNewerThanLastLogGivesHold() {
        let voidId = UUID()
        let h = hold(newestLogged: 5, [(6, voidId, undo, set2Target)])
        #expect(h?.planned == set2 && h?.voidId == voidId && h?.targetId == set2Target)
        #expect(UndoHold.hidesLastLogged(newestLoggedSeq: 5, voids: [(6, voidId, undo, set2Target)]))
    }

    @Test func laterLogEndsHoldAndShowsLastLogged() {
        let voids: [UndoHold.VoidRecord] = [(6, UUID(), undo, set2Target)]
        #expect(hold(newestLogged: 7, voids) == nil)
        #expect(!UndoHold.hidesLastLogged(newestLoggedSeq: 7, voids: voids))
    }

    @Test func historyVoidGivesNoHold() {
        #expect(hold(newestLogged: 5, [(6, UUID(), nil, set2Target)]) == nil)
    }

    @Test func historyVoidAfterUndoCancelsHoldButKeepsLastLoggedHidden() {
        let voids: [UndoHold.VoidRecord] = [(6, UUID(), undo, set2Target), (7, UUID(), nil, UUID())]
        #expect(hold(newestLogged: 5, voids) == nil)
        #expect(UndoHold.hidesLastLogged(newestLoggedSeq: 5, voids: voids))
    }

    @Test func warmupUndoGivesNoHoldButHidesLastLogged() {
        let voids: [UndoHold.VoidRecord] = [(6, UUID(), undo, warmupTarget)]
        #expect(hold(newestLogged: 5, voids) == nil)
        #expect(UndoHold.hidesLastLogged(newestLoggedSeq: 5, voids: voids))
    }

    @Test func undoneSetAlreadyReloggedGivesNoHold() {
        #expect(hold(newestLogged: 5, [(6, UUID(), undo, set2Target)], covered: true) == nil)
    }

    // MARK: Decoding

    /// What an older build knows: the payload without `reason`.
    private struct LegacyTargetEvent: Decodable { var targetEventId: UUID }

    @Test func nilReasonWritesNoKey() throws {
        let data = try DiaryEvent.setVoided(TargetEvent(targetEventId: UUID())).payloadData()
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(!json.contains("reason"))
    }

    @Test func legacyPayloadDecodesWithNilReason() throws {
        let id = UUID()
        let legacy = Data(#"{"target_event_id":"\#(id.uuidString)"}"#.utf8)
        let event = try DiaryEvent.decode(type: "SetVoided", schemaVersion: DiaryEvent.currentSchemaVersion, payload: legacy)
        #expect(event == .setVoided(TargetEvent(targetEventId: id, reason: nil)))
    }

    @Test func undoPayloadRoundTripsAndOlderBuildIgnoresReason() throws {
        let id = UUID()
        let event = DiaryEvent.setVoided(TargetEvent(targetEventId: id, reason: VoidReason.undo.rawValue))
        let data = try event.payloadData()
        #expect(try DiaryEvent.decode(type: "SetVoided", schemaVersion: DiaryEvent.currentSchemaVersion, payload: data) == event)
        let old = try DiaryJSON.decoder().decode(LegacyTargetEvent.self, from: data)
        #expect(old.targetEventId == id)
    }

    // MARK: Store

    private func logSet(_ store: EventStore, session: UUID, setIndex: Int) throws -> UUID {
        try store.append(.setLogged(SetLogged(
            sessionId: session, versionId: nil, dayIndex: nil,
            slotRef: SlotRefValue(weekTemplate: 0, day: 0, block: 0, slot: 1), memberIndex: 1,
            roundIndex: setIndex, setIndex: setIndex, setKind: .prescribed, exerciseName: "Lat pulldown",
            setGroupIndex: 0, techniqueKind: nil,
            performed: Performed(reps: 12, load: "100", unit: .lb, durationSeconds: nil, distance: nil, rpe: nil,
                                 status: .done, note: nil),
            prescriptionSnapshot: nil)))
        return try #require(try store.sets(in: session).last?.eventId)
    }

    @Test func sessionVoidsReturnsIdAndReasonForThisSessionOnly() throws {
        let store = try makeStore()
        let session = UUID(), other = UUID()
        for s in [session, other] {
            try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: nil, dayIndex: nil, week: nil)))
        }
        let set1 = try logSet(store, session: session, setIndex: 0)
        let otherSet = try logSet(store, session: other, setIndex: 0)
        try store.append(.setVoided(TargetEvent(targetEventId: otherSet)))
        try store.append(.setVoided(TargetEvent(targetEventId: set1, reason: VoidReason.undo.rawValue)))

        let voids = try store.sessionVoids(sessionId: session)
        #expect(voids.count == 1)
        let v = try #require(voids.first)
        #expect(v.target == set1)
        #expect(v.reason == VoidReason.undo.rawValue)
        let record = try #require(try store.allEvents().first { $0.id == v.id })
        #expect(record.seq == v.seq && record.type == "SetVoided")
    }

    @Test func newestSetLoggedSeqIncludesVoidedRows() throws {
        let store = try makeStore()
        let session = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: nil, dayIndex: nil, week: nil)))
        #expect(try store.newestSetLoggedSeq(sessionId: session) == nil)
        _ = try logSet(store, session: session, setIndex: 0)
        let set2 = try logSet(store, session: session, setIndex: 1)
        let set2Seq = try #require(try store.allEvents().first { $0.id == set2 }?.seq)
        try store.append(.setVoided(TargetEvent(targetEventId: set2, reason: VoidReason.undo.rawValue)))
        #expect(try store.newestSetLoggedSeq(sessionId: session) == set2Seq)
    }
}
