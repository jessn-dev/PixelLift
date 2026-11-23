import Foundation
import Testing
@testable import WorkoutApp

@MainActor
struct DiaryFileTests {
    private func filledStore() throws -> EventStore {
        let store = try makeStore()
        let version = UUID()
        try store.append(programEvents(versionId: version))
        let s = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: s, versionId: version, dayIndex: 0, week: 1)))
        try store.append(setEvent(session: s))
        try store.append(.activityLogged(ActivityLogged(activityId: UUID(), sessionId: s, kind: .recovery, durationMinutes: 20, note: "walk")))
        try store.append(.sessionFinished(SessionFinished(sessionId: s)))
        return store
    }

    @Test func exportAndRestoreRoundTrip() throws {
        let source = try filledStore()
        let file = try DiaryFile(records: try source.allEvents(), appVersion: "1.0", coreVersion: "core 0.1.0")
        let decoded = try DiaryFile.decode(try file.encoded())
        let target = try makeStore()
        try target.restore(from: decoded)
        #expect(try projectionDump(target) == projectionDump(source))
        #expect(try target.allEvents().map(\.seq) == source.allEvents().map(\.seq))
        #expect(try target.allEvents().map(\.id) == source.allEvents().map(\.id))
    }

    @Test func restoreRefusesANonEmptyStore() throws {
        let source = try filledStore()
        let file = try DiaryFile(records: try source.allEvents(), appVersion: "1.0", coreVersion: "c")
        #expect(throws: EventStoreError.notEmpty) { try source.restore(from: file) }
    }

    @Test func unknownEventsAreAcceptedAndKeptByteForByte() throws {
        let source = try filledStore()
        let payload = Data(#"{"reason":"injury","until_date":"2026-12-01"}"#.utf8)
        try source.append(.unknown(type: "PauseStarted", schemaVersion: 1, payload: payload))
        let file = try DiaryFile.decode(try DiaryFile(records: try source.allEvents(), appVersion: "1", coreVersion: "c").encoded())
        let target = try makeStore()
        try target.restore(from: file)
        let restored = try #require(try target.allEvents().last)
        #expect(restored.type == "PauseStarted")
        #expect(try JSONValue.from(data: restored.payload) == JSONValue.from(data: payload))
    }

    @Test func invalidFilesAreRefused() throws {
        let source = try filledStore()
        var file = try DiaryFile(records: try source.allEvents(), appVersion: "1", coreVersion: "c")
        var wrong = file
        wrong.format = "something-else"
        #expect(throws: DiaryFileError.self) { try wrong.validate() }
        var dup = file
        dup.events[1].id = dup.events[0].id
        #expect(throws: DiaryFileError.self) { try dup.validate() }
        file.events.swapAt(0, 1)
        #expect(throws: DiaryFileError.self) { try file.validate() }
    }
}
