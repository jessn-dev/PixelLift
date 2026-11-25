import Foundation
import Testing
@testable import WorkoutApp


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
