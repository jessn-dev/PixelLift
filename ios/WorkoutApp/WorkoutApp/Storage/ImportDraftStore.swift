import Foundation
import WorkoutCore

/// The app's own Codable mirror of `RowText` (review round 1 Item 4: Swift
/// defines a Codable mirror of `RowText` only; Rust owns the draft JSON).
nonisolated struct RowTextDTO: Codable, Equatable, Hashable, Sendable, Identifiable {
    enum Kind: String, Codable, Sendable { case exercise, dayHeading, sectionLabel, note }

    var rowId: UInt32
    var kind: Kind
    var exerciseText: String
    var prescriptionText: String
    var acknowledged: Bool

    var id: UInt32 { rowId }

    init(rowId: UInt32, kind: Kind, exerciseText: String, prescriptionText: String, acknowledged: Bool = false) {
        self.rowId = rowId
        self.kind = kind
        self.exerciseText = exerciseText
        self.prescriptionText = prescriptionText
        self.acknowledged = acknowledged
    }

    init(_ r: RowText) {
        self.init(rowId: r.rowId, kind: Kind(r.kind), exerciseText: r.exerciseText,
                  prescriptionText: r.prescriptionText, acknowledged: r.acknowledged)
    }

    var rowText: RowText {
        RowText(rowId: rowId, kind: kind.core, exerciseText: exerciseText,
                prescriptionText: prescriptionText, acknowledged: acknowledged)
    }
}

extension RowTextDTO.Kind {
    nonisolated init(_ k: RowKind) {
        switch k {
        case .exercise: self = .exercise
        case .dayHeading: self = .dayHeading
        case .sectionLabel: self = .sectionLabel
        case .note: self = .note
        }
    }

    nonisolated var core: RowKind {
        switch self {
        case .exercise: .exercise
        case .dayHeading: .dayHeading
        case .sectionLabel: .sectionLabel
        case .note: .note
        }
    }
}

/// One unfinished review (design entry #52). Drafts are not diary events.
nonisolated struct ImportDraftFile: Codable, Equatable, Sendable, Identifiable {
    var draftId: UUID
    var fileName: String
    var sha256: String
    /// Relative to `Caches/ImportInbox/` (review round 1 Item 4).
    var cachedFileName: String
    var selectedSheets: [String]
    /// The `ImportDraft` as JSON, written by Rust.
    var draftJson: String
    var editedRows: [RowTextDTO]?
    var updatedAt: Date
    /// Saves as a new program instead of a new version of the active one
    /// (templates, "Write your own", Programs › Import; 2026-12-01).
    var asNewProgram: Bool? = nil

    var id: UUID { draftId }
}

/// Saves drafts as JSON files in `Application Support/Drafts/`, atomically.
nonisolated struct ImportDraftStore: Sendable {
    let directory: URL

    static let standard = ImportDraftStore(directory: URL.applicationSupportDirectory.appending(path: "Drafts"))

    private func url(_ id: UUID) -> URL { directory.appending(path: "\(id.uuidString).json") }

    func save(_ draft: ImportDraftFile) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var d = draft
        d.updatedAt = Date()
        try DiaryJSON.encoder().encode(d).write(to: url(d.draftId), options: .atomic)
    }

    func load(_ id: UUID) throws -> ImportDraftFile {
        try DiaryJSON.decoder().decode(ImportDraftFile.self, from: Data(contentsOf: url(id)))
    }

    func list() -> [ImportDraftFile] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? DiaryJSON.decoder().decode(ImportDraftFile.self, from: Data(contentsOf: $0)) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
    }
}
