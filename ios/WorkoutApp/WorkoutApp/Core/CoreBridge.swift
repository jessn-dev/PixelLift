import Foundation
import os
import WorkoutCore

/// A readable error for the screens (Technical Plan error table).
nonisolated struct UserFacingError: Error, LocalizedError, Equatable {
    var message: String
    var offerDiagnostics: Bool = false
    var errorDescription: String? { message }

    /// Shown when the file is a readable spreadsheet in a layout the importer
    /// doesn't recognize, so the lifter knows how to reshape it.
    static let unsupportedLayoutMessage = """
        PixelLift couldn't find any exercises in this file. It reads most layouts line by \
        line, and works best with a header table (Day, Exercise, Sets, Reps) with one exercise \
        per row, for example Day 1 | Squats | 3 | 12, or one row per day with the exercises in \
        one cell, one per line, for example Day 1 | Squats – 3 × 12.
        """

    init(message: String, offerDiagnostics: Bool = false) {
        self.message = message
        self.offerDiagnostics = offerDiagnostics
    }

    init(_ error: Error) {
        guard let e = error as? FfiError else {
            self.init(message: error.localizedDescription)
            return
        }
        switch e {
        case .UnsupportedFileType:
            self.init(message: "PDF files aren't supported yet. Support is planned.")
        case .UnsupportedLayout:
            // The only recognizer (core/src/recognize/header_table.rs) needs a header row
            // in the first 10 rows with Day, Exercise, Sets and Reps columns.
            self.init(message: Self.unsupportedLayoutMessage)
        case .TooLarge:
            self.init(message: "This file is too large (limit 25 MB).")
        case .NotASpreadsheet:
            self.init(message: "This file couldn't be read as a spreadsheet.")
        case .NoProgramFound:
            self.init(message: "No workout days were found in this file.", offerDiagnostics: true)
        case .InvalidText(_, let message):
            self.init(message: message)
        case .Internal:
            self.init(message: "Something went wrong reading this file.", offerDiagnostics: true)
        }
    }
}

/// Swift wrapper over the generated bindings (design entry #44). Every call
/// runs off the main actor and maps errors to `UserFacingError`.
nonisolated enum CoreBridge {
    private static func run<T: Sendable>(_ name: String, _ body: @escaping @Sendable () throws -> T) async throws -> T {
        Log.ffi.debug("call \(name, privacy: .public)")
        do {
            return try await Task.detached(priority: .userInitiated) { try body() }.value
        } catch {
            Log.ffi.error("\(name, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            throw UserFacingError(error)
        }
    }

    static func version() -> String { coreVersion() }

    static func parse(_ bytes: Data, fileName: String, sheets: [String]? = nil) async throws -> ImportDraft {
        try await run("parseSpreadsheet") { try parseSpreadsheet(bytes: bytes, fileName: fileName, sheetNames: sheets) }
    }

    /// Import phases 4-6: text the app pulled out of a PDF, photo, web page or paste.
    static func parseText(_ text: String, sourceBytes: Data, fileName: String,
                          source: TextSource) async throws -> ImportDraft {
        try await run("parseText") {
            try WorkoutCore.parseText(text: text, sourceBytes: sourceBytes, fileName: fileName, source: source)
        }
    }

    /// A text PDF read two ways (stored order and page layout); the core keeps
    /// the reading that finds more exercises.
    static func parsePDFText(_ text: String, layoutText: String, sourceBytes: Data,
                             fileName: String) async throws -> ImportDraft {
        try await run("parsePdfText") {
            try WorkoutCore.parsePdfText(text: text, layoutText: layoutText, sourceBytes: sourceBytes, fileName: fileName)
        }
    }

    static func build(draftJson: String, rows: [RowText]) async throws -> BuiltProgram {
        try await run("buildProgram") { try buildProgram(draftJson: draftJson, rows: rows) }
    }

    static func program(json: String) throws -> Program {
        do { return try programFromJson(json: json) } catch { throw UserFacingError(error) }
    }

    static func snapshot(programJson: String, slot: SlotRefValue) -> String? {
        let ref = SlotRef(weekTemplate: UInt32(slot.weekTemplate), day: UInt32(slot.day),
                          block: UInt32(slot.block), slot: UInt32(slot.slot))
        return try? slotSnapshotJson(programJson: programJson, slotRef: ref)
    }

    /// The draft's rows as editable text, unchanged.
    static func rowTexts(_ draft: ImportDraft) -> [RowText] {
        draft.rows.map {
            RowText(rowId: $0.rowId, kind: $0.kind, exerciseText: $0.exerciseText,
                    prescriptionText: $0.prescriptionText, acknowledged: false)
        }
    }
}
