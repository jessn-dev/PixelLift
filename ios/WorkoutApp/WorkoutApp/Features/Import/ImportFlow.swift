import Foundation
import Observation
import os
import UniformTypeIdentifiers
import WorkoutCore

/// Routes picked or opened files through the inbox, parses them and creates a
/// draft (design entry #59). The review screen opens on the new draft.
@Observable
final class ImportCoordinator {
    var inbox = ImportInbox.standard
    var drafts = ImportDraftStore.standard

    /// Set when an import fails, so the screen can offer the diagnostics export.
    var failure: Failure?
    /// The draft to open in the review screen.
    var openDraftId: UUID?
    var busy = false

    struct Failure: Identifiable {
        let id = UUID()
        var error: UserFacingError
        var fileName: String
        var bytes: Data
    }

    static let pickerTypes: [UTType] = [
        UTType("org.openxmlformats.spreadsheetml.sheet") ?? .spreadsheet,
        UTType("org.oasis-open.opendocument.spreadsheet") ?? .spreadsheet,
        // Import phase 3: legacy Excel and CSV.
        UTType("com.microsoft.excel.xls") ?? .spreadsheet,
        .commaSeparatedText,
        .tabSeparatedText,
        .pdf,
    ]

    func importFile(at url: URL) async {
        busy = true
        defer { busy = false }
        let received: ImportInbox.Received
        do {
            received = try inbox.receive(url: url)
        } catch {
            failure = Failure(error: UserFacingError(message: "This file couldn't be opened."), fileName: url.lastPathComponent, bytes: Data())
            return
        }
        do {
            let draft = try await CoreBridge.parse(received.bytes, fileName: received.fileName)
            let file = ImportDraftFile(draftId: received.draftId, fileName: received.fileName, sha256: received.sha256,
                                       cachedFileName: received.cachedFileName, selectedSheets: draft.selectedSheets,
                                       draftJson: draft.draftJson, editedRows: nil, updatedAt: Date())
            try drafts.save(file)
            Log.importing.info("draft created")
            openDraftId = file.draftId
        } catch {
            inbox.delete(cachedFileName: received.cachedFileName)
            let e = (error as? UserFacingError) ?? UserFacingError(error)
            failure = Failure(error: e, fileName: received.fileName, bytes: received.bytes)
        }
    }

    /// Re-parses the cached file with other sheets. Edits are discarded.
    func reparse(_ file: ImportDraftFile, sheets: [String]) async throws -> ImportDraftFile {
        guard let bytes = inbox.bytes(cachedFileName: file.cachedFileName) else {
            throw UserFacingError(message: "The original file is no longer cached. Pick the file again to change sheets.")
        }
        let draft = try await CoreBridge.parse(bytes, fileName: file.fileName, sheets: sheets)
        var updated = file
        updated.selectedSheets = draft.selectedSheets
        updated.draftJson = draft.draftJson
        updated.editedRows = nil
        try drafts.save(updated)
        return updated
    }

    /// Deletes a draft and its cached file (after Save or Discard).
    func discard(_ file: ImportDraftFile) {
        drafts.delete(file.draftId)
        inbox.delete(cachedFileName: file.cachedFileName)
    }

    /// On launch: remove cached files older than 30 days with no draft.
    func cleanup() {
        inbox.cleanup(keeping: Set(drafts.list().map(\.cachedFileName)))
    }
}
