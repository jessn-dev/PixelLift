import Foundation
import Observation
import os
import UIKit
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
        // Phase 5: photos of a written plan or a whiteboard.
        .image,
    ]

    func importFile(at url: URL, asNewProgram: Bool = false) async {
        // One import at a time: two at once shared temp files and the review.
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let received: ImportInbox.Received
        do {
            received = try inbox.receive(url: url)
        } catch {
            failure = Failure(error: UserFacingError(message: "This file couldn't be opened."), fileName: url.lastPathComponent, bytes: Data())
            return
        }
        await finish(received, asNewProgram: asNewProgram) {
            switch TextExtractor.kind(ofFileNamed: received.fileName) {
            case .spreadsheet:
                return try await CoreBridge.parse(received.bytes, fileName: received.fileName)
            case .pdf:
                // A text PDF reads directly; a scan goes through recognition.
                if let text = TextExtractor.pdfText(received.bytes) {
                    return try await CoreBridge.parsePDFText(text, layoutText: TextExtractor.pdfLayoutText(received.bytes),
                                                             sourceBytes: received.bytes, fileName: received.fileName)
                }
                let text = try await TextExtractor.recognize(TextExtractor.pdfPageImages(received.bytes))
                return try await CoreBridge.parseText(text, sourceBytes: received.bytes,
                                                      fileName: received.fileName, source: .photo)
            case .image:
                guard let image = UIImage(data: received.bytes)?.cgImage else {
                    throw TextExtractor.ExtractError.noText
                }
                let text = try await TextExtractor.recognize([image])
                return try await CoreBridge.parseText(text, sourceBytes: received.bytes,
                                                      fileName: received.fileName, source: .photo)
            }
        }
    }

    /// Phase 6: text the lifter pasted.
    func importText(_ text: String, fileName: String = "Pasted text.txt", asNewProgram: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await importExtracted(text, fileName: fileName, source: .text, asNewProgram: asNewProgram)
    }

    /// Opens a starter template in the review screen as a new program.
    func importTemplate(_ template: ProgramTemplates.Template) async {
        await importText(template.text, fileName: "\(template.name).txt", asNewProgram: true)
    }

    /// Phase 6: a web page the lifter linked, fetched once and reduced to
    /// its visible text.
    func importWebPage(_ url: URL) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let text = try await TextExtractor.webText(url)
            await importExtracted(text, fileName: "\(url.host() ?? "web page").txt", source: .web)
        } catch {
            failure = Failure(error: UserFacingError(message: error.localizedDescription),
                              fileName: url.absoluteString, bytes: Data())
        }
    }

    /// Imports what was shared from Safari or another app while PixelLift was
    /// closed (phase 6). One item at a time: each opens its own review, and
    /// the next waits in the inbox for the next time the app becomes active
    /// (taking them all lost every item after the first).
    func importShared(from inbox: SharedInbox? = .standard) async {
        guard !busy, let inbox, let shared = inbox.takeOldest() else { return }
        let item = SharedInbox.resolve(shared)
        switch item.kind {
        case .url:
            if let url = URL(string: item.value) { await importWebPage(url) }
        case .text:
            await importText(item.value)
        }
    }

    /// A photo picked from the library (phase 5).
    func importPhoto(_ data: Data) async {
        // `importFile` sets `busy`; nothing suspends between here and there.
        guard !busy else { return }
        let url = FileManager.default.temporaryDirectory.appending(path: "Photo \(Int(Date().timeIntervalSince1970)).jpg")
        do {
            try data.write(to: url, options: .atomic)
            await importFile(at: url)
            try? FileManager.default.removeItem(at: url)
        } catch {
            failure = Failure(error: UserFacingError(message: "This photo couldn't be opened."), fileName: "Photo", bytes: Data())
        }
    }

    /// Keeps the text as the draft's cached file, then parses it. The caller
    /// holds `busy` (it used to clear it here, under a web import still running).
    private func importExtracted(_ text: String, fileName: String, source: TextSource, asNewProgram: Bool = false) async {
        // A name like "Upper/Lower 4-day" must not become a folder path.
        let safeName = fileName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory.appending(path: safeName)
        let received: ImportInbox.Received
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            defer { try? FileManager.default.removeItem(at: url) }
            received = try inbox.receive(url: url)
        } catch {
            failure = Failure(error: UserFacingError(message: "This text couldn't be saved for import."),
                              fileName: fileName, bytes: Data())
            return
        }
        await finish(received, asNewProgram: asNewProgram) {
            try await CoreBridge.parseText(text, sourceBytes: received.bytes, fileName: received.fileName, source: source)
        }
    }

    /// Saves the draft and opens the review screen, or reports the failure.
    private func finish(_ received: ImportInbox.Received, asNewProgram: Bool = false,
                        parse: () async throws -> ImportDraft) async {
        do {
            let draft = try await parse()
            let file = ImportDraftFile(draftId: received.draftId, fileName: received.fileName, sha256: received.sha256,
                                       cachedFileName: received.cachedFileName, selectedSheets: draft.selectedSheets,
                                       draftJson: draft.draftJson, editedRows: nil, updatedAt: Date(),
                                       asNewProgram: asNewProgram ? true : nil)
            try drafts.save(file)
            Log.importing.info("draft created")
            openDraftId = file.draftId
        } catch {
            inbox.delete(cachedFileName: received.cachedFileName)
            let e = (error as? UserFacingError)
                ?? (error as? TextExtractor.ExtractError).map { UserFacingError(message: $0.localizedDescription) }
                ?? UserFacingError(error)
            failure = Failure(error: e, fileName: received.fileName, bytes: received.bytes)
        }
    }

    /// Re-parses the cached file with other sheets. Edits are discarded. Not
    /// saved here: the caller saves it only if it is still the newest
    /// request, so a slow earlier reparse can't overwrite a later one on disk.
    func reparse(_ file: ImportDraftFile, sheets: [String]) async throws -> ImportDraftFile {
        guard let bytes = inbox.bytes(cachedFileName: file.cachedFileName) else {
            throw UserFacingError(message: "The original file is no longer cached. Pick the file again to change sheets.")
        }
        let draft = try await CoreBridge.parse(bytes, fileName: file.fileName, sheets: sheets)
        var updated = file
        updated.selectedSheets = draft.selectedSheets
        updated.draftJson = draft.draftJson
        updated.editedRows = nil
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
