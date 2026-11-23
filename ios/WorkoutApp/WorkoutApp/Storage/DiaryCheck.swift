import Foundation
import SwiftData

/// Compares the diary with the screens (glance pass §8, decision E2): the set
/// of `SetLogged` ids minus `SetVoided` targets must equal the non-voided
/// `SetView` ids. Membership only; corrections are not compared.
nonisolated enum DiaryCheck {
    struct Record: Sendable {
        let seq: Int
        let type: String
        let schemaVersion: Int
        let id: UUID
        let payload: Data
    }

    enum Outcome: Equatable, Sendable {
        case consistent(setCount: Int)
        case mismatch(missingFromScreens: [UUID], extraOnScreens: [UUID])
    }

    struct Snapshot: Sendable {
        let revision: Int
        let records: [Record]
        let screenIds: Set<UUID>
    }

    /// The pure fold. Undecodable payloads are skipped and counted.
    static func expectedActiveSetIds(_ records: [Record]) -> (ids: Set<UUID>, undecodable: Int) {
        var ids = Set<UUID>()
        var undecodable = 0
        for r in records.sorted(by: { $0.seq < $1.seq }) where r.type == "SetLogged" || r.type == "SetVoided" {
            do {
                switch try DiaryEvent.decode(type: r.type, schemaVersion: r.schemaVersion, payload: r.payload) {
                case .setLogged: ids.insert(r.id)
                case .setVoided(let p): ids.remove(p.targetEventId)
                default: break
                }
            } catch {
                undecodable += 1
            }
        }
        return (ids, undecodable)
    }

    static func compare(_ s: Snapshot) -> (outcome: Outcome, undecodable: Int) {
        let (expected, undecodable) = expectedActiveSetIds(s.records)
        let missing = expected.subtracting(s.screenIds).sorted { $0.uuidString < $1.uuidString }
        let extra = s.screenIds.subtracting(expected).sorted { $0.uuidString < $1.uuidString }
        let outcome: Outcome = missing.isEmpty && extra.isEmpty
            ? .consistent(setCount: expected.count) : .mismatch(missingFromScreens: missing, extraOnScreens: extra)
        return (outcome, undecodable)
    }

    /// Both reads in one main-actor call, so no save can land between them.
    @MainActor
    static func snapshot(store: EventStore) throws -> Snapshot {
        let records = try store.allEvents().map {
            Record(seq: $0.seq, type: $0.type, schemaVersion: $0.schemaVersion, id: $0.id, payload: $0.payload)
        }
        let screen = try store.context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.voided == false }))
        return Snapshot(revision: store.revision, records: records, screenIds: Set(screen.map(\.eventId)))
    }

    /// Snapshot on the main actor, comparison in the background.
    @MainActor
    static func run(store: EventStore) async throws -> (revision: Int, outcome: Outcome, undecodable: Int) {
        let snap = try snapshot(store: store)
        let result = await Task.detached(priority: .utility) { compare(snap) }.value
        return (snap.revision, result.outcome, result.undecodable)
    }

    // MARK: - Mismatch reports

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "DiaryCheck", directoryHint: .isDirectory)
    }

    /// Writes `<UTC timestamp>-<8-char UUID>.json` (ids only, never values).
    /// Unique names keep every report, even two in the same second.
    static func writeReport(_ outcome: Outcome, now: Date = Date(), directory: URL = defaultDirectory) throws -> URL {
        guard case let .mismatch(missing, extra) = outcome else { throw CocoaError(.featureUnsupported) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
        let url = directory.appending(path: "\(stamp)-\(suffix).json")
        let body: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: now),
            "missing_from_screens": missing.map(\.uuidString),
            "extra_on_screens": extra.map(\.uuidString),
            "missing_count": missing.count,
            "extra_count": extra.count,
        ]
        let data = try JSONSerialization.data(withJSONObject: body, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
        return url
    }

    static func reportFiles(directory: URL = defaultDirectory) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
