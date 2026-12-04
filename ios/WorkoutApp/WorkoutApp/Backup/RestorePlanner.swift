import Foundation

nonisolated enum BackupRestoreError: Error, Equatable, LocalizedError {
    case nothingBackedUp
    /// Some entries were stored as stubs. Restore from file gets every entry back.
    case incomplete(stubSeqs: [Int])
    /// `seq` does not run from 1 to the high-water mark exactly once.
    case gap(expectedSeq: Int)
    case pagesDisagree
    case unreadableEntry(seq: Int)
    case server(BackupReply)

    var errorDescription: String? {
        switch self {
        case .nothingBackedUp: "There is no backup for this account yet."
        case .incomplete(let s):
            "The backup is missing \(s.count == 1 ? "1 entry" : "\(s.count) entries") that were too big to back up. Use Restore from file to get every entry back."
        case .gap(let seq): "The backup is incomplete near entry #\(seq)."
        case .pagesDisagree: "The backup changed while it was downloading. Try again."
        case .unreadableEntry(let seq): "Entry #\(seq) in the backup can't be read."
        case .server(.deviceNotActive):
            "This account is active on another iPhone. To restore here, take over in More › Profile and backup, then try again."
        case .server(let reply): "The backup server refused the download (\(reply))."
        }
    }
}

/// Restore from backup (Epic 1b design, "Restore", D8, D20): download every
/// page, check it, and build the same `DiaryFile` that Restore from file uses.
/// It never writes: the caller shows the summary, asks for `RESTORE`, and calls
/// the existing restore, which refuses a store that has events.
nonisolated enum RestorePlanner {
    static func download(_ client: BackupClient, maxPages: Int = 10_000) async throws -> [BackupPage] {
        var pages: [BackupPage] = []
        var token: String?
        repeat {
            switch try await client.page(after: token) {
            case .success(let p): pages.append(p); token = p.next
            case .failure(let e): throw BackupRestoreError.server(e.reply)
            }
        } while token != nil && pages.count < maxPages
        return pages
    }

    /// Steps 2-5 of the design's restore: sort, check `seq` 1...mark, refuse
    /// stubs, dry-run decode every event, then build and validate the file.
    static func assemble(_ pages: [BackupPage], appVersion: String, coreVersion: String,
                         exportedAt: Date = Date()) throws -> DiaryFile {
        guard let first = pages.first, let diaryId = first.diaryId, first.highWaterSeq > 0 else {
            throw BackupRestoreError.nothingBackedUp
        }
        let mark = first.highWaterSeq
        let consistent = pages.allSatisfy { (p: BackupPage) -> Bool in p.diaryId == diaryId && p.highWaterSeq == mark }
        let knownFormat = first.format == BackupWire.formatName && first.formatVersion <= BackupWire.formatVersion
        guard consistent, knownFormat else { throw BackupRestoreError.pagesDisagree }

        let events = pages.flatMap(\.events).sorted { $0.seq < $1.seq }
        for (expected, e) in zip(1..., events) where e.seq != expected {
            throw BackupRestoreError.gap(expectedSeq: expected)
        }
        guard events.count == first.highWaterSeq else {
            throw BackupRestoreError.gap(expectedSeq: events.count + 1)
        }
        guard events.first?.id == diaryId else { throw BackupRestoreError.pagesDisagree }

        let stubs = events.filter { $0.stub == true }.map(\.seq)
        guard stubs.isEmpty else { throw BackupRestoreError.incomplete(stubSeqs: stubs) }

        var out: [DiaryFile.Event] = []
        out.reserveCapacity(events.count)
        for e in events {
            guard let payload = e.payload else { throw BackupRestoreError.unreadableEntry(seq: e.seq) }
            // Restore saves events before rebuilding; a rebuild failure would
            // leave a non-empty store with no screens. Decode first.
            do {
                _ = try DiaryEvent.decode(type: e.type, schemaVersion: e.schemaVersion, payload: try payload.data())
            } catch {
                throw BackupRestoreError.unreadableEntry(seq: e.seq)
            }
            out.append(DiaryFile.Event(seq: e.seq, id: e.id, type: e.type, schemaVersion: e.schemaVersion,
                                       createdAtUtc: e.createdAtUtc, tzOffsetMinutes: e.tzOffsetMinutes, payload: payload))
        }
        // DiaryFile only has init(records:), so go through its own codec: the
        // result is exactly what Restore from file would read.
        let mirror = FileMirror(format: DiaryFile.formatName, formatVersion: DiaryFile.currentFormatVersion,
                                appVersion: appVersion, coreVersion: coreVersion, exportedAt: exportedAt, events: out)
        let file = try DiaryFile.decode(try DiaryJSON.encoder().encode(mirror))
        try file.validate()
        return file
    }

    private struct FileMirror: Encodable {
        let format: String
        let formatVersion: Int
        let appVersion: String
        let coreVersion: String
        let exportedAt: Date
        let events: [DiaryFile.Event]
    }
}
