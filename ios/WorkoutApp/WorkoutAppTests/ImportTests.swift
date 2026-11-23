import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

private func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "t-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

struct ImportInboxTests {
    @Test func receiveCopiesAndHashes() throws {
        let src = tempDir().appending(path: "program.xlsx")
        try Data("hello".utf8).write(to: src)
        let inbox = ImportInbox(directory: tempDir())
        let r = try inbox.receive(url: src)
        #expect(r.fileName == "program.xlsx")
        #expect(r.cachedFileName.hasSuffix(".xlsx"))
        #expect(inbox.bytes(cachedFileName: r.cachedFileName) == Data("hello".utf8))
        #expect(r.sha256 == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        inbox.delete(cachedFileName: r.cachedFileName)
        #expect(inbox.bytes(cachedFileName: r.cachedFileName) == nil)
    }

    @Test func cleanupRemovesOnlyOldOrphans() throws {
        let inbox = ImportInbox(directory: tempDir())
        let src = tempDir().appending(path: "a.xlsx")
        try Data("x".utf8).write(to: src)
        let kept = try inbox.receive(url: src)
        let orphan = try inbox.receive(url: src)
        let fresh = try inbox.receive(url: src)
        let old = Date().addingTimeInterval(-31 * 86_400)
        for name in [kept.cachedFileName, orphan.cachedFileName] {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: inbox.directory.appending(path: name).path(percentEncoded: false))
        }
        inbox.cleanup(keeping: [kept.cachedFileName])
        #expect(inbox.bytes(cachedFileName: kept.cachedFileName) != nil)   // has a draft
        #expect(inbox.bytes(cachedFileName: orphan.cachedFileName) == nil) // old, no draft
        #expect(inbox.bytes(cachedFileName: fresh.cachedFileName) != nil)  // too new
    }
}

struct ImportDraftStoreTests {
    @Test func saveLoadListDelete() throws {
        let store = ImportDraftStore(directory: tempDir())
        let id = UUID()
        var draft = ImportDraftFile(draftId: id, fileName: "p.xlsx", sha256: "x", cachedFileName: "c.xlsx",
                                    selectedSheets: ["Training_#1"], draftJson: "{}", editedRows: nil, updatedAt: Date())
        try store.save(draft)
        #expect(try store.load(id).fileName == "p.xlsx")
        draft.editedRows = [RowTextDTO(rowId: 3, kind: .exercise, exerciseText: "Squat", prescriptionText: "3sets 5 reps")]
        try store.save(draft)
        #expect(try store.load(id).editedRows?.first?.exerciseText == "Squat")
        #expect(store.list().count == 1)
        store.delete(id)
        #expect(store.list().isEmpty)
    }
}

struct ReviewRowsTests {
    private func row(_ ex: String, _ rx: String, ack: Bool = false) -> RowTextDTO {
        RowTextDTO(rowId: 1, kind: .exercise, exerciseText: ex, prescriptionText: rx, acknowledged: ack)
    }

    @Test func statuses() {
        #expect(ReviewRows.status(of: row("Bench", "3sets 5-8 reps")) == .ok)
        #expect(ReviewRows.status(of: row("Plank", "2sets 60sec")) == .ok)
        if case .unsure = ReviewRows.status(of: row("Squat", "10-12 reps")) {} else { Issue.record("sets missing should be unsure") }
        if case .unsure = ReviewRows.status(of: row("Squat", "")) {} else { Issue.record("empty should be unsure") }
        #expect(ReviewRows.status(of: row("Row", "3sets twelve")).isUnreadable)
        #expect(ReviewRows.status(of: row("Fly (15 reps high)", "3sets 15 reps")).isUnreadable)
        #expect(ReviewRows.status(of: row("", "3sets 5 reps")).isUnreadable)
    }

    @Test func saveNeedsUnreadableRowsAcknowledged() {
        let bad = row("Row", "3sets twelve")
        #expect(!ReviewRows.canSave([row("Bench", "3sets 5 reps"), bad]))
        #expect(ReviewRows.canSave([row("Bench", "3sets 5 reps"), row("Row", "3sets twelve", ack: true)]))
        #expect(ReviewRows.nextId([row("A", ""), RowTextDTO(rowId: 9, kind: .note, exerciseText: "n", prescriptionText: "")]) == 10)
    }

    @Test func brokenFixtureStatusesMatchTheParser() async throws {
        let url = try #require(Bundle.main.url(forResource: "broken_program", withExtension: "xlsx"))
        let draft = try await CoreBridge.parse(try Data(contentsOf: url), fileName: "broken.xlsx")
        let rows = CoreBridge.rowTexts(draft).map(RowTextDTO.init)
        func st(_ name: String) -> ReviewStatus? { rows.first { $0.exerciseText == name }.map(ReviewRows.status) }
        #expect(st("Bench press") == .ok)
        #expect(st("Barbell row")?.isUnreadable == true)
        #expect(st("Walking lunge")?.isUnreadable == true)
        #expect(st("Cable fly (15 reps high)")?.isUnreadable == true)
        if case .unsure = st("Squat") {} else { Issue.record("Squat should be unsure") }
        #expect(!ReviewRows.canSave(rows))
    }
}

/// The store survives closing and reopening with the versioned schema
/// (harness for future migration stages).
@MainActor
struct MigrationTests {
    @Test func reopenKeepsTheDiary() throws {
        let url = tempDir().appending(path: "m.store")
        let schema = Schema(versionedSchema: SchemaV1.self)
        do {
            let c = try ModelContainer(for: schema, migrationPlan: WorkoutMigrationPlan.self,
                                       configurations: ModelConfiguration(schema: schema, url: url))
            let store = EventStore(context: ModelContext(c))
            try store.append(programEvents())
        }
        let c2 = try ModelContainer(for: schema, migrationPlan: WorkoutMigrationPlan.self,
                                    configurations: ModelConfiguration(schema: schema, url: url))
        let reopened = EventStore(context: ModelContext(c2))
        #expect(try reopened.allEvents().count == 2)
        #expect(try reopened.activeVersion() != nil)
    }
}
