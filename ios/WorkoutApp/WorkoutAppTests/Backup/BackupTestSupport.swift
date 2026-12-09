import Foundation
@testable import WorkoutApp

/// Reads a golden file from the repository's `contracts/` folder (Epic 1b D14).
nonisolated func backupContract(_ name: String, file: String = #filePath) throws -> Data {
    let root = URL(filePath: file)
        .deletingLastPathComponent() // Backup
        .deletingLastPathComponent() // WorkoutAppTests
        .deletingLastPathComponent() // WorkoutApp
        .deletingLastPathComponent() // ios
        .deletingLastPathComponent() // repository root
    return try Data(contentsOf: root.appending(path: "contracts/\(name)"))
}

nonisolated struct FixedCredentials: BackupCredentialsProvider {
    var id = "us-east-1:test-identity"
    var signedOut = false

    func identity() async throws -> String {
        if signedOut { throw BackupCredentialsError.signedOut }
        return id
    }

    func credentials() async throws -> AWSCredentials {
        if signedOut { throw BackupCredentialsError.signedOut }
        return AWSCredentials(accessKeyId: "AKIDEXAMPLE", secretAccessKey: "secret", sessionToken: "token", expiration: nil)
    }
}

/// An in-memory backup server with the Lambda's rules (head, 409, 412, pages).
nonisolated final class FakeBackupServer: BackupTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var diaryId: String?
    private(set) var highWaterSeq = 0
    private(set) var stored: [Int: [String: Any]] = [:]
    private(set) var uploads = 0
    private(set) var heads = 0
    private(set) var pages = 0
    /// Answer every call with this status instead (e.g. 429, 503).
    var forcedStatus: Int?
    /// Fail every call with this transport error.
    var transportError: URLError?
    var pageSize = 4
    /// One active phone per account: the active device id, and its last
    /// backup as the backend writes it. Nil until a phone uploads or claims.
    var activeDevice: String?
    var activeLastBackupAt: String?
    /// Device ids seen on each call, in order.
    private(set) var devicesSeen: [String?] = []
    private(set) var claims = 0
    /// Runs before each request is handled, with its number (1, 2, ...): to
    /// make something happen while a sync is waiting on the network.
    var beforeSend: (@Sendable (Int) async -> Void)?
    private var sent = 0

    init(diaryId: String? = nil, highWaterSeq: Int = 0) {
        self.diaryId = diaryId
        self.highWaterSeq = highWaterSeq
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let n = lock.withLock { sent += 1; return sent }
        await beforeSend?(n)
        return try lock.withLock {
            if let e = transportError { throw e }
            precondition(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("AWS4-HMAC-SHA256 ") == true,
                         "unsigned request")
            let url = request.url!
            if let s = forcedStatus { return reply(url, s, ["error": "forced"]) }
            let device = request.value(forHTTPHeaderField: "X-Pixellift-Device")
            devicesSeen.append(device)
            if request.httpMethod == "POST", url.path() == "/v1/device/claim" {
                claims += 1
                let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
                let takeOver = body?["take_over"] as? Bool ?? false
                if let a = activeDevice, a != device, !takeOver { return notActive(url) }
                if activeDevice != device { activeLastBackupAt = nil }
                activeDevice = device
                return reply(url, 200, ["active": true])
            }
            if let a = activeDevice, a != device { return notActive(url) }
            if activeDevice == nil, request.httpMethod == "POST", let device { activeDevice = device }
            switch (request.httpMethod, url.path()) {
            case ("GET", "/v1/head"):
                heads += 1
                return reply(url, 200, ["diary_id": diaryId.map { $0 as Any } ?? NSNull(), "high_water_seq": highWaterSeq])
            case ("POST", "/v1/events"):
                uploads += 1
                return upload(url, request.httpBody ?? Data())
            case ("GET", "/v1/events"):
                pages += 1
                return page(url)
            default:
                return reply(url, 404, ["error": "not_found"])
            }
        }
    }

    private func upload(_ url: URL, _ body: Data) -> (Data, HTTPURLResponse) {
        let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        let diary = (json["diary_id"] as! String).lowercased()
        let events = json["events"] as! [[String: Any]]
        let first = events.first!["seq"] as! Int
        let last = events.last!["seq"] as! Int
        if let d = diaryId, d != diary { return reply(url, 409, ["error": "other_diary"]) }
        if first != highWaterSeq + 1 { return reply(url, 412, ["error": "not_next", "high_water_seq": highWaterSeq]) }
        for e in events { stored[e["seq"] as! Int] = e }
        diaryId = diary
        highWaterSeq = last
        return reply(url, 200, ["stored": events.count, "high_water_seq": last, "stubs": 0])
    }

    private func page(_ url: URL) -> (Data, HTTPURLResponse) {
        let after = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value.flatMap(Int.init) ?? 0
        let seqs = stored.keys.filter { $0 > after && $0 <= highWaterSeq }.sorted().prefix(pageSize)
        let events = seqs.map { seq -> [String: Any] in
            var e = stored[seq]!
            e["id"] = (e["id"] as! String).lowercased()
            return e
        }
        let more = (seqs.last ?? highWaterSeq) < highWaterSeq
        return reply(url, 200, ["format": "pixellift-backup", "format_version": 1, "diary_id": diaryId.map { $0 as Any } ?? NSNull(),
                                "high_water_seq": highWaterSeq, "events": events,
                                "next": more ? String(seqs.last!) : NSNull()])
    }

    private func notActive(_ url: URL) -> (Data, HTTPURLResponse) {
        reply(url, 409, ["error": "device_not_active", "claimed_at": "2026-12-01T08:00:00.000Z",
                         "last_backup_at": activeLastBackupAt.map { $0 as Any } ?? NSNull()])
    }

    private func reply(_ url: URL, _ status: Int, _ body: [String: Any]) -> (Data, HTTPURLResponse) {
        let data = try! JSONSerialization.data(withJSONObject: body)
        return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

/// A diary of `count` small events, `seq` 1...count.
nonisolated struct FakeDiaryReader: BackupDiaryReader {
    let all: [BackupEvent]

    init(count: Int, firstId: UUID = UUID(uuidString: "0190A1B2-C3D4-7E5F-8A9B-000000000001")!) {
        all = (1...max(count, 1)).prefix(count).map { seq in
            BackupEvent(seq: seq, id: seq == 1 ? firstId : UUID(), type: "SyntheticTestEvent", schemaVersion: 1,
                        createdAtUtc: Date(timeIntervalSince1970: 1_790_000_000 + Double(seq)), tzOffsetMinutes: 480,
                        payload: Data(#"{"n":\#(seq)}"#.utf8))
        }
    }

    init(events: [BackupEvent]) { all = events }

    /// This diary plus `extra` new entries with fresh IDs: what a device logs
    /// after a restore. Two forks of one diary differ at every new `seq`.
    func forked(adding extra: Int) -> FakeDiaryReader {
        let last = all.last?.seq ?? 0
        let more = (0..<extra).map { i in
            BackupEvent(seq: last + 1 + i, id: UUID(), type: "SyntheticTestEvent", schemaVersion: 1,
                        createdAtUtc: Date(timeIntervalSince1970: 1_790_100_000 + Double(i)), tzOffsetMinutes: 480,
                        payload: Data(#"{"fork":\#(i)}"#.utf8))
        }
        return FakeDiaryReader(events: all + more)
    }

    func diaryId() async throws -> UUID? { all.first?.id }
    func lastSeq() async throws -> Int { all.last?.seq ?? 0 }
    func events(after seq: Int, limit: Int) async throws -> [BackupEvent] {
        Array(all.filter { $0.seq > seq }.prefix(limit))
    }
}

nonisolated func tempStateFile() -> BackupStateFile {
    BackupStateFile(url: FileManager.default.temporaryDirectory
        .appending(path: "backup-tests-\(UUID().uuidString)/state.json"))
}

/// Phone A's device id in tests (one active phone per account).
nonisolated let testPhoneA = "aaaaaaaa-0000-4000-8000-000000000001"
nonisolated let testPhoneB = "bbbbbbbb-0000-4000-8000-000000000002"

nonisolated func testClient(_ server: FakeBackupServer, credentials: FixedCredentials = FixedCredentials(),
                            device: String? = testPhoneA) -> BackupClient {
    var client = BackupClient(config: BackupConfig(endpoint: URL(string: "https://abc123.lambda-url.us-east-1.on.aws/")!,
                                                   region: "us-east-1"),
                              credentials: credentials, transport: server)
    client.deviceId = device
    return client
}
