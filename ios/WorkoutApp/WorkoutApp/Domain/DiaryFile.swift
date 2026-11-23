import Foundation

nonisolated enum DiaryFileError: Error, LocalizedError, Equatable {
    case wrongFormat(String)
    case unsupportedVersion(Int)
    case duplicateId(UUID)
    case seqNotRising(Int)

    var errorDescription: String? {
        switch self {
        case .wrongFormat(let f): "This isn't a diary export (format '\(f)')."
        case .unsupportedVersion(let v): "This export is format version \(v), which this app can't read."
        case .duplicateId(let id): "The export has a repeated event id (\(id.uuidString))."
        case .seqNotRising(let s): "The export's events are out of order near #\(s)."
        }
    }
}

/// Export and restore format (design entry #57). The same event shape epic 1b
/// will upload. Payloads are embedded as JSON objects, not base64.
nonisolated struct DiaryFile: Codable, Equatable, Sendable {
    static let formatName = "workout-diary"
    static let currentFormatVersion = 1

    struct Event: Codable, Equatable, Sendable {
        var seq: Int
        var id: UUID
        var type: String
        var schemaVersion: Int
        var createdAtUtc: Date
        var tzOffsetMinutes: Int
        var payload: JSONValue
    }

    var format: String
    var formatVersion: Int
    var appVersion: String
    var coreVersion: String
    var exportedAt: Date
    var events: [Event]

    @MainActor
    init(records: [EventRecord], appVersion: String, coreVersion: String, exportedAt: Date = Date()) throws {
        format = Self.formatName
        formatVersion = Self.currentFormatVersion
        self.appVersion = appVersion
        self.coreVersion = coreVersion
        self.exportedAt = exportedAt
        events = try records.map {
            Event(seq: $0.seq, id: $0.id, type: $0.type, schemaVersion: $0.schemaVersion,
                  createdAtUtc: $0.createdAtUTC, tzOffsetMinutes: $0.tzOffsetMinutes,
                  payload: try JSONValue.from(data: $0.payload))
        }
    }

    /// Checks the format, version, unique ids and strictly rising `seq`.
    /// Unknown event types and newer schema versions are accepted and kept (A5).
    func validate() throws {
        guard format == Self.formatName else { throw DiaryFileError.wrongFormat(format) }
        guard formatVersion <= Self.currentFormatVersion else { throw DiaryFileError.unsupportedVersion(formatVersion) }
        var ids = Set<UUID>()
        var last = 0
        for e in events {
            guard ids.insert(e.id).inserted else { throw DiaryFileError.duplicateId(e.id) }
            guard e.seq > last else { throw DiaryFileError.seqNotRising(e.seq) }
            last = e.seq
        }
    }

    func encoded() throws -> Data {
        let e = DiaryJSON.encoder()
        e.outputFormatting.insert(.prettyPrinted)
        return try e.encode(self)
    }

    static func decode(_ data: Data) throws -> DiaryFile {
        try DiaryJSON.decoder().decode(DiaryFile.self, from: data)
    }
}
