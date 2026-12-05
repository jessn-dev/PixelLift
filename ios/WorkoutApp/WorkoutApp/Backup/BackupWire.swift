import Foundation

/// The `pixellift-backup` v1 wire format (Epic 1b design D6, "Wire format").
/// The backend's golden files in `contracts/` pin it on both sides.
nonisolated enum BackupWire {
    static let formatName = "pixellift-backup"
    static let formatVersion = 1

    /// Most events in one upload call (D11).
    static let maxEventsPerRequest = 500
    /// Largest request body (D11: about 1 MB per call). Kept a little under the
    /// server's 1,048,576-byte limit for the envelope.
    static let maxBodyBytes = 1_000_000
    /// Largest payload sent in full. Larger events go as stubs (D10). The same
    /// number as `MAX_PAYLOAD_BYTES` in `backend/crates/backup/src/wire.rs`.
    static let maxPayloadBytes = 350 * 1024
}

/// A read-only copy of one diary row, safe to hand to a background task.
nonisolated struct BackupEvent: Sendable, Equatable {
    let seq: Int
    let id: UUID
    let type: String
    let schemaVersion: Int
    let createdAtUtc: Date
    let tzOffsetMinutes: Int
    /// The stored payload bytes (JSON), sent unchanged.
    let payload: Data
}

/// One upload call's body and what it covers.
nonisolated struct BackupBatch: Sendable, Equatable {
    let firstSeq: Int
    let lastSeq: Int
    let eventCount: Int
    /// Events sent as stubs because their payload was too big or not JSON.
    let stubSeqs: [Int]
    let body: Data
}

/// Builds upload bodies. Each payload's bytes are spliced in unchanged, so the
/// server stores exactly what the diary holds (a JSONEncoder round trip could
/// reorder keys or reformat numbers).
nonisolated enum BackupBatchBuilder {
    /// The event fields other than the payload, encoded with the diary's JSON
    /// style (snake_case, sorted keys, UTC dates with milliseconds).
    private struct Header: Encodable {
        let seq: Int
        let id: UUID
        let type: String
        let schemaVersion: Int
        let createdAtUtc: Date
        let tzOffsetMinutes: Int
        let stub: Bool?
    }

    /// Splits `events` (contiguous, rising `seq`) into bodies of at most
    /// `maxEvents` events and `maxBytes` bytes.
    static func batches(diaryId: UUID, events: [BackupEvent],
                        maxEvents: Int = BackupWire.maxEventsPerRequest,
                        maxBytes: Int = BackupWire.maxBodyBytes,
                        maxPayloadBytes: Int = BackupWire.maxPayloadBytes) throws -> [BackupBatch] {
        let encoder = DiaryJSON.encoder()
        let prefix = Data("{\"diary_id\":\"\(diaryId.uuidString)\",\"events\":[".utf8)
        let suffix = Data("],\"format\":\"\(BackupWire.formatName)\",\"format_version\":\(BackupWire.formatVersion)}".utf8)

        var out: [BackupBatch] = []
        var parts: [Data] = []
        var size = prefix.count + suffix.count
        var first = 0, last = 0, stubs: [Int] = []

        func flush() {
            guard !parts.isEmpty else { return }
            var body = prefix
            body.append(contentsOf: parts.joined(separator: Data(",".utf8)))
            body.append(suffix)
            out.append(BackupBatch(firstSeq: first, lastSeq: last, eventCount: parts.count, stubSeqs: stubs, body: body))
            parts = []; stubs = []
            size = prefix.count + suffix.count
        }

        for e in events {
            let stub = e.payload.count > maxPayloadBytes || !isJSON(e.payload)
            let header = try encoder.encode(Header(seq: e.seq, id: e.id, type: e.type, schemaVersion: e.schemaVersion,
                                                   createdAtUtc: e.createdAtUtc, tzOffsetMinutes: e.tzOffsetMinutes,
                                                   stub: stub ? true : nil))
            var part = header
            if !stub {
                // `{...}` becomes `{...,"payload":<bytes>}`.
                part.removeLast()
                part.append(Data(",\"payload\":".utf8))
                part.append(e.payload)
                part.append(Data("}".utf8))
            }
            let added = part.count + (parts.isEmpty ? 0 : 1)
            if !parts.isEmpty && (parts.count >= maxEvents || size + added > maxBytes) {
                flush()
            }
            if parts.isEmpty { first = e.seq }
            parts.append(part)
            size += part.count + (parts.count > 1 ? 1 : 0)
            last = e.seq
            if stub { stubs.append(e.seq) }
        }
        flush()
        return out
    }

    private static func isJSON(_ data: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }
}

/// What the server answered to one call.
nonisolated enum BackupReply: Equatable, Sendable {
    /// 200 on upload: every event stored; the server's high-water mark.
    case stored(highWaterSeq: Int)
    /// 412: the batch did not start at the server's mark + 1.
    case notNext(highWaterSeq: Int)
    /// 409: the backup holds a different diary (D7).
    case otherDiary
    /// 409 `device_not_active`: another iPhone is this account's active
    /// device (one active phone per account, 2026-12-04). `lastBackupAt` is
    /// that iPhone's last stored batch, if any.
    case deviceNotActive(lastBackupAt: Date?)
    /// 429: throttled, usually the kill switch.
    case throttled
    /// 401 or 403 with no backup identity: sign in again.
    case unauthorized
    /// 403 from the allowlist (not on the family list).
    case forbidden(code: String)
    /// Any other 4xx: a client bug. Retrying will not help.
    case rejected(status: Int, code: String)
    /// 5xx: resend later.
    case serverError(status: Int)

    static func from(status: Int, body: Data) -> BackupReply {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let code = json["error"] as? String ?? ""
        let mark = json["high_water_seq"] as? Int ?? 0
        switch status {
        case 200: return .stored(highWaterSeq: mark)
        case 412: return .notNext(highWaterSeq: mark)
        case 409 where code == "device_not_active":
            return .deviceNotActive(lastBackupAt: (json["last_backup_at"] as? String).flatMap(Self.serverDate))
        case 409: return .otherDiary
        case 429: return .throttled
        case 401: return .unauthorized
        // The Lambda says "forbidden" when the caller has no backup identity;
        // a 403 from IAM itself (allowlist, policy) has no such body.
        case 403: return code == "forbidden" ? .unauthorized : .forbidden(code: code.isEmpty ? "iam_denied" : code)
        case 500...599: return .serverError(status: status)
        default: return .rejected(status: status, code: code)
        }
    }

    /// The backend's RFC 3339 times, with or without milliseconds.
    static func serverDate(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: text)
    }
}

/// `GET /v1/head`.
nonisolated struct BackupHead: Decodable, Equatable, Sendable {
    let diaryId: UUID?
    let highWaterSeq: Int
}

/// One `GET /v1/events` page. Event fields match `DiaryFile.Event`, so pages
/// decode with the diary's own decoder.
nonisolated struct BackupPage: Decodable, Sendable {
    struct Event: Decodable, Sendable {
        let seq: Int
        let id: UUID
        let type: String
        let schemaVersion: Int
        let createdAtUtc: Date
        let tzOffsetMinutes: Int
        let payload: JSONValue?
        let stub: Bool?
    }

    let format: String
    let formatVersion: Int
    let diaryId: UUID?
    let highWaterSeq: Int
    let events: [Event]
    let next: String?

    static func decode(_ data: Data) throws -> BackupPage {
        try DiaryJSON.decoder().decode(BackupPage.self, from: data)
    }
}
