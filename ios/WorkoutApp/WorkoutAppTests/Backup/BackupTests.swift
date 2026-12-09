import Foundation
import Testing
@testable import WorkoutApp

/// Vectors produced by botocore's SigV4Auth (awscli 2.42.3) at
/// 2015-08-30T12:36:00Z. `getVanilla` is also AWS's published test-suite value.
struct SigV4SignerTests {
    let date = Date(timeIntervalSince1970: 1_440_938_160) // 20150830T123600Z
    let key = "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY"

    @Test func getVanilla() {
        let signer = SigV4Signer(region: "us-east-1", service: "service")
        let r = signer.sign(URLRequest(url: URL(string: "https://example.amazonaws.com/")!),
                            credentials: AWSCredentials(accessKeyId: "AKIDEXAMPLE", secretAccessKey: key,
                                                        sessionToken: nil, expiration: nil), now: date)
        #expect(r.value(forHTTPHeaderField: "X-Amz-Date") == "20150830T123600Z")
        #expect(r.value(forHTTPHeaderField: "Authorization") ==
            "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20150830/us-east-1/service/aws4_request, SignedHeaders=host;x-amz-date, Signature=5fa00fa31553b73ebf1942676e86291e8372ff2a2260956d9b8aae1d763fbf31")
    }

    private var lambdaCredentials: AWSCredentials {
        AWSCredentials(accessKeyId: "AKIDEXAMPLE", secretAccessKey: key, sessionToken: "SESSIONTOKEN/with+chars=", expiration: nil)
    }

    @Test func lambdaPostWithSessionToken() {
        var req = URLRequest(url: URL(string: "https://abc123.lambda-url.ap-southeast-1.on.aws/v1/events")!)
        req.httpMethod = "POST"
        req.httpBody = Data(#"{"a":1}"#.utf8)
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let r = SigV4Signer(region: "ap-southeast-1", service: "lambda").sign(req, credentials: lambdaCredentials, now: date)
        #expect(r.value(forHTTPHeaderField: "X-Amz-Security-Token") == "SESSIONTOKEN/with+chars=")
        #expect(r.value(forHTTPHeaderField: "Authorization") ==
            "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20150830/ap-southeast-1/lambda/aws4_request, SignedHeaders=content-type;host;x-amz-date;x-amz-security-token, Signature=e64b5d66abf35860bccf0ab2d85ac3c0a7459ec9d7e87af08f85a11352788757")
    }

    @Test func lambdaGetWithQuery() {
        let url = URL(string: "https://abc123.lambda-url.ap-southeast-1.on.aws/v1/events?after=0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a04")!
        let r = SigV4Signer(region: "ap-southeast-1", service: "lambda")
            .sign(URLRequest(url: url), credentials: lambdaCredentials, now: date)
        #expect(r.value(forHTTPHeaderField: "Authorization") ==
            "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20150830/ap-southeast-1/lambda/aws4_request, SignedHeaders=host;x-amz-date;x-amz-security-token, Signature=315d2ea125ce7d3782e6be461853926efcd43845abddfa2c558f3a0de4c8e06a")
    }
}

struct BackupBatchBuilderTests {
    /// Rebuilds `contracts/upload/valid_upload.json` from its own events: the
    /// body must mean the same JSON, and each payload's bytes must be spliced in.
    @Test func matchesTheUploadContract() throws {
        let contract = try backupContract("upload/valid_upload.json")
        let json = try #require(JSONSerialization.jsonObject(with: contract) as? [String: Any])
        let rawEvents = try #require(json["events"] as? [[String: Any]])
        let text = String(decoding: contract, as: UTF8.self)
        let events = try rawEvents.map { e -> BackupEvent in
            // The payload's exact text in the contract file.
            let id = e["id"] as! String
            let line = try #require(text.split(separator: "\n").first { $0.contains(#""id":"\#(id)""#) })
            let payload = try #require(line.split(separator: #""payload":"#).last?.split(separator: #","schema_version""#).first)
            return BackupEvent(seq: e["seq"] as! Int, id: UUID(uuidString: id)!, type: e["type"] as! String,
                               schemaVersion: e["schema_version"] as! Int,
                               createdAtUtc: DiaryJSON.dateFormatter.date(from: e["created_at_utc"] as! String)!,
                               tzOffsetMinutes: e["tz_offset_minutes"] as! Int, payload: Data(payload.utf8))
        }
        let batches = try BackupBatchBuilder.batches(diaryId: events[0].id, events: events)
        #expect(batches.count == 1)
        let body = try #require(batches.first?.body)
        // Event ids are compared in lower case: the app sends Swift's upper
        // case, the contract has one lower-case id, and the server lowercases.
        func normalized(_ d: [String: Any]) -> NSDictionary {
            var d = d
            d["events"] = (d["events"] as! [[String: Any]]).map { e -> [String: Any] in
                var e = e
                e["id"] = (e["id"] as! String).lowercased()
                return e
            }
            return d as NSDictionary
        }
        let got = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(normalized(got) == normalized(json))
        for e in events {
            #expect(body.range(of: e.payload) != nil, "payload of seq \(e.seq) not spliced verbatim")
        }
        #expect(batches[0].firstSeq == 1 && batches[0].lastSeq == 10 && batches[0].stubSeqs.isEmpty)
    }

    @Test func splitsAt500Events() throws {
        let reader = FakeDiaryReader(count: 1200)
        let b = try BackupBatchBuilder.batches(diaryId: reader.all[0].id, events: reader.all)
        #expect(b.map(\.eventCount) == [500, 500, 200])
        #expect(b.map(\.firstSeq) == [1, 501, 1001])
        #expect(b.map(\.lastSeq) == [500, 1000, 1200])
    }

    @Test func splitsByBytes() throws {
        let reader = FakeDiaryReader(count: 50)
        let b = try BackupBatchBuilder.batches(diaryId: reader.all[0].id, events: reader.all, maxBytes: 2_000)
        #expect(b.count > 1)
        #expect(b.allSatisfy { $0.body.count <= 2_000 })
        #expect(zip(b, b.dropFirst()).allSatisfy { $0.lastSeq + 1 == $1.firstSeq })
        #expect(b.reduce(0) { $0 + $1.eventCount } == 50)
    }

    @Test func oversizedAndBrokenPayloadsBecomeStubs() throws {
        var events = FakeDiaryReader(count: 3).all
        events[1] = BackupEvent(seq: 2, id: events[1].id, type: "ProgramVersionSaved", schemaVersion: 1,
                                createdAtUtc: events[1].createdAtUtc, tzOffsetMinutes: 0,
                                payload: Data(("{\"x\":\"" + String(repeating: "a", count: 400_000) + "\"}").utf8))
        events[2] = BackupEvent(seq: 3, id: events[2].id, type: "SetLogged", schemaVersion: 1,
                                createdAtUtc: events[2].createdAtUtc, tzOffsetMinutes: 0, payload: Data("{not json".utf8))
        let b = try BackupBatchBuilder.batches(diaryId: events[0].id, events: events)
        #expect(b[0].stubSeqs == [2, 3])
        let json = try #require(JSONSerialization.jsonObject(with: b[0].body) as? [String: Any])
        let sent = try #require(json["events"] as? [[String: Any]])
        #expect(sent[1]["stub"] as? Bool == true && sent[1]["payload"] == nil)
        #expect(sent[0]["stub"] == nil && sent[0]["payload"] != nil)
    }
}

struct BackupReplyTests {
    @Test func mapsStatuses() {
        func r(_ s: Int, _ body: String = "{}") -> BackupReply { BackupReply.from(status: s, body: Data(body.utf8)) }
        #expect(r(200, #"{"high_water_seq":10}"#) == .stored(highWaterSeq: 10))
        #expect(r(412, #"{"error":"not_next","high_water_seq":7}"#) == .notNext(highWaterSeq: 7))
        #expect(r(409) == .otherDiary)
        #expect(r(429) == .throttled)
        #expect(r(403, #"{"error":"forbidden"}"#) == .unauthorized)
        #expect(r(403, #"{"Message":"Forbidden"}"#) == .forbidden(code: "iam_denied"))
        #expect(r(400, #"{"error":"seq_not_contiguous"}"#) == .rejected(status: 400, code: "seq_not_contiguous"))
        #expect(r(503) == .serverError(status: 503))
    }
}

struct BackupStatusReducerTests {
    let t0 = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func a_lasting_429_means_paused_by_the_owner() {
        var s = BackupState()
        var status: BackupStatus
        (s, status) = BackupStatusReducer.reduce(s, .throttled(at: t0, waiting: 5))
        #expect(status == .waitingForNetwork(entries: 5))
        (s, status) = BackupStatusReducer.reduce(s, .throttled(at: t0.addingTimeInterval(3600), waiting: 5))
        #expect(status == .waitingForNetwork(entries: 5), "1 hour is not lasting")
        (s, status) = BackupStatusReducer.reduce(s, .throttled(at: t0.addingTimeInterval(7200), waiting: 5))
        #expect(status == .pausedByOwner, "2 hours and 3 tries")
        (s, status) = BackupStatusReducer.reduce(s, .upToDate(at: t0.addingTimeInterval(9000)))
        #expect(status == .backedUp(at: t0.addingTimeInterval(9000)))
        #expect(s.throttledSince == nil && s.throttledAttempts == 0)
    }

    @Test func two_hours_with_only_two_tries_is_not_paused() {
        var s = BackupState()
        var status: BackupStatus
        (s, _) = BackupStatusReducer.reduce(s, .throttled(at: t0, waiting: 1))
        (s, status) = BackupStatusReducer.reduce(s, .throttled(at: t0.addingTimeInterval(8000), waiting: 1))
        #expect(status == .waitingForNetwork(entries: 1))
    }

    @Test func stubs_show_as_entries_not_backed_up() {
        var s = BackupState()
        s.stubSeqs = [4]
        let (_, status) = BackupStatusReducer.reduce(s, .upToDate(at: t0))
        #expect(status == .entriesNotBackedUp(count: 1, at: t0))
        #expect(status.title == "1 entry couldn't be backed up")
    }

    @Test func each_result_has_one_status() {
        let s = BackupState()
        #expect(BackupStatusReducer.reduce(s, .unauthorized).1 == .signInAgain)
        #expect(BackupStatusReducer.reduce(s, .forbidden(code: "iam_denied")).1 == .notOnFamilyList(code: "iam_denied"))
        #expect(BackupStatusReducer.reduce(s, .dailyLimit).1 == .dailyLimitReached)
        #expect(BackupStatusReducer.reduce(s, .otherDiary).1 == .problem(code: "other_diary"))
        #expect(BackupStatusReducer.reduce(s, .otherDevice).1 == .otherDevice)
        #expect(BackupStatus.otherDevice.title == "Another device backs up this diary")
        #expect(BackupStatusReducer.reduce(s, .offline(waiting: 3)).1.title == "Waiting for network (3 entries)")
    }
}

struct BackupStateFileTests {
    @Test func roundTripsAndStartsFreshWhenMissing() throws {
        let file = tempStateFile()
        #expect(file.load() == BackupState())
        var s = BackupState()
        s.boundIdentity = "id"
        s.diaryId = UUID()
        s.highWaterSeq = 42
        s.lastBackupAt = Date(timeIntervalSince1970: 1_790_000_000)
        try file.save(s)
        #expect(file.load() == s)
        try file.delete()
        #expect(file.load() == BackupState())
    }

    /// A state file written before `otherDeviceAt` existed still loads.
    @Test func anOlderFileStillLoads() throws {
        let file = tempStateFile()
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"bound_identity":"id","high_water_seq":65,"calls_today":2,"throttled_attempts":0,"stub_seqs":[]}"#.utf8)
            .write(to: file.url)
        let s = file.load()
        #expect(s.highWaterSeq == 65 && s.boundIdentity == "id" && s.otherDeviceAt == nil)
    }

    @Test func aCorruptFileIsAFreshStart() throws {
        let file = tempStateFile()
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: file.url)
        #expect(file.load() == BackupState())
    }
}

struct RestorePlannerTests {
    @Test func theGoldenPageBecomesAValidDiaryFile() throws {
        let page = try BackupPage.decode(try backupContract("restore/valid_upload.page.json"))
        let file = try RestorePlanner.assemble([page], appVersion: "1.0", coreVersion: "c")
        #expect(file.events.map(\.seq) == Array(1...10))
        #expect(file.events.first?.id == UUID(uuidString: "0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A01"))
        #expect(file.events.contains { $0.type == "SomethingFromTheFuture" && $0.schemaVersion == 7 })
        #expect(file.format == DiaryFile.formatName)
    }

    @Test func pagesInAnyOrderAreSorted() async throws {
        let server = FakeBackupServer()
        let reader = FakeDiaryReader(count: 9)
        for b in try BackupBatchBuilder.batches(diaryId: reader.all[0].id, events: reader.all) {
            _ = try await server.send(SigV4Signer(region: "us-east-1", service: "lambda")
                .sign(post(b), credentials: AWSCredentials(accessKeyId: "a", secretAccessKey: "b", sessionToken: nil, expiration: nil)))
        }
        let pages = try await RestorePlanner.download(testClient(server))
        #expect(pages.count == 3)
        let file = try RestorePlanner.assemble(pages.reversed(), appVersion: "1", coreVersion: "c")
        #expect(file.events.map(\.seq) == Array(1...9))
    }

    private func post(_ b: BackupBatch) -> URLRequest {
        var r = URLRequest(url: URL(string: "https://abc123.lambda-url.us-east-1.on.aws/v1/events")!)
        r.httpMethod = "POST"
        r.httpBody = b.body
        return r
    }

    private func page(_ events: String, mark: Int, diary: String = "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01") throws -> BackupPage {
        try BackupPage.decode(Data(#"{"format":"pixellift-backup","format_version":1,"diary_id":"\#(diary)","high_water_seq":\#(mark),"events":[\#(events)],"next":null}"#.utf8))
    }

    private func event(_ seq: Int, id: String? = nil, stub: Bool = false) -> String {
        let id = id ?? String(format: "0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a%02x", seq)
        let tail = stub ? #""stub":true"# : #""payload":{"n":1}"#
        return #"{"seq":\#(seq),"id":"\#(id)","type":"X","schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z","tz_offset_minutes":0,\#(tail)}"#
    }

    @Test func refusesGapsStubsAndEmptyBackups() throws {
        #expect(throws: BackupRestoreError.gap(expectedSeq: 2)) {
            try RestorePlanner.assemble([try page([event(1), event(3)].joined(separator: ","), mark: 3)], appVersion: "1", coreVersion: "c")
        }
        #expect(throws: BackupRestoreError.gap(expectedSeq: 3)) {
            try RestorePlanner.assemble([try page([event(1), event(2)].joined(separator: ","), mark: 3)], appVersion: "1", coreVersion: "c")
        }
        #expect(throws: BackupRestoreError.incomplete(stubSeqs: [2])) {
            try RestorePlanner.assemble([try page([event(1), event(2, stub: true)].joined(separator: ","), mark: 2)], appVersion: "1", coreVersion: "c")
        }
        #expect(throws: BackupRestoreError.nothingBackedUp) {
            try RestorePlanner.assemble([try BackupPage.decode(Data(#"{"format":"pixellift-backup","format_version":1,"diary_id":null,"high_water_seq":0,"events":[],"next":null}"#.utf8))],
                                        appVersion: "1", coreVersion: "c")
        }
    }

    @Test func refusesAnEventThatWouldBreakTheRebuild() throws {
        let bad = #"{"seq":1,"id":"0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a01","type":"SetLogged","schema_version":1,"created_at_utc":"2026-11-24T10:00:00.000Z","tz_offset_minutes":0,"payload":{"nonsense":true}}"#
        #expect(throws: BackupRestoreError.unreadableEntry(seq: 1)) {
            try RestorePlanner.assemble([try page(bad, mark: 1)], appVersion: "1", coreVersion: "c")
        }
    }
}

struct BackupEngineTests {
    @Test func backsUpAYearInBatchesAndThenIsUpToDate() async throws {
        let server = FakeBackupServer()
        let file = tempStateFile()
        let engine = BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 1200), stateFile: file)
        let status = await engine.sync()
        guard case .backedUp = status else { Issue.record("got \(status)"); return }
        #expect(server.highWaterSeq == 1200)
        #expect(server.uploads == 3)
        #expect(server.heads == 1)
        #expect(file.load().highWaterSeq == 1200)
        #expect(file.load().boundIdentity == "us-east-1:test-identity")

        _ = await engine.sync()
        #expect(server.uploads == 3, "nothing new: no upload")
    }

    @Test func aLostStateFileCostsNoDuplicates() async throws {
        let server = FakeBackupServer()
        let reader = FakeDiaryReader(count: 600)
        _ = await BackupEngine(client: testClient(server), reader: reader, stateFile: tempStateFile()).sync()
        // Reinstall: no state file. The head tells the engine where to resume.
        let status = await BackupEngine(client: testClient(server), reader: reader, stateFile: tempStateFile()).sync()
        guard case .backedUp = status else { Issue.record("got \(status)"); return }
        #expect(server.uploads == 2, "second engine uploaded nothing")
    }

    @Test func aStaleCursorFollowsThe412() async throws {
        let server = FakeBackupServer()
        let reader = FakeDiaryReader(count: 30)
        let file = tempStateFile()
        _ = await BackupEngine(client: testClient(server), reader: reader, stateFile: file).sync()
        var s = file.load()
        s.highWaterSeq = 10 // cache behind the server
        try file.save(s)
        let status = await BackupEngine(client: testClient(server), reader: reader, stateFile: file).sync()
        guard case .backedUp = status else { Issue.record("got \(status)"); return }
        #expect(file.load().highWaterSeq == 30)
    }

    /// Open question 8: two devices hold one restored diary, both log, and
    /// the second one's upload gets 412. It must stop, not skip its entries.
    @Test func aSecondDeviceThatForkedStopsAtThe412() async throws {
        let server = FakeBackupServer()
        let shared = FakeDiaryReader(count: 10)
        let fileA = tempStateFile(), fileB = tempStateFile()
        _ = await BackupEngine(client: testClient(server), reader: shared, stateFile: fileA).sync()
        // B restored the diary and backs up at mark 10 (its entry 10 matches).
        let first = await BackupEngine(client: testClient(server), reader: shared, stateFile: fileB).sync()
        guard case .backedUp = first else { Issue.record("got \(first)"); return }
        #expect(fileB.load().highWaterSeq == 10)

        _ = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 2), stateFile: fileA).sync()
        #expect(server.highWaterSeq == 12)
        let status = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 3), stateFile: fileB).sync()
        #expect(status == .otherDevice)
        #expect(server.highWaterSeq == 12, "nothing of B's stored")
        #expect(fileB.load().highWaterSeq == 10, "B's cursor didn't skip its entries")
        #expect(fileB.load().otherDeviceAt != nil)
        #expect(!AccountSwitch.mayErase(after: status), "Log out must not erase B's entries")

        // It stays stopped: no more calls until the diary is erased.
        let (uploads, pages, heads) = (server.uploads, server.pages, server.heads)
        let again = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 4), stateFile: fileB).sync()
        #expect(again == .otherDevice)
        #expect(server.uploads == uploads && server.pages == pages && server.heads == heads)
    }

    /// The same fork found on the first sync (a fresh state file starts at
    /// the server's mark, so it checks that entry first).
    @Test func aForkedDeviceWithAFreshStateFileStopsAtTheHead() async throws {
        let server = FakeBackupServer()
        let shared = FakeDiaryReader(count: 10)
        _ = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 2), stateFile: tempStateFile()).sync()
        let file = tempStateFile()
        let status = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 3), stateFile: file).sync()
        #expect(status == .otherDevice)
        #expect(server.highWaterSeq == 12)
        #expect(file.load().otherDeviceAt != nil)
    }

    /// Fewer entries than the server holds, with a fresh state file: the
    /// server's entries can't all be this phone's.
    @Test func aDeviceBehindTheServerIsAnotherDevice() async throws {
        let server = FakeBackupServer()
        let shared = FakeDiaryReader(count: 10)
        _ = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 5), stateFile: tempStateFile()).sync()
        let status = await BackupEngine(client: testClient(server), reader: shared.forked(adding: 1), stateFile: tempStateFile()).sync()
        #expect(status == .otherDevice)
        #expect(server.highWaterSeq == 15)
    }

    @Test func aDifferentDiaryInTheCloudIsRefused() async throws {
        let server = FakeBackupServer(diaryId: "0190ffff-0000-7000-8000-000000000001", highWaterSeq: 5)
        let status = await BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3),
                                        stateFile: tempStateFile()).sync()
        #expect(status == .problem(code: "other_diary"))
        #expect(server.uploads == 0)
    }

    @Test func aDifferentIdentityIsRefused() async throws {
        let server = FakeBackupServer()
        let file = tempStateFile()
        let reader = FakeDiaryReader(count: 3)
        _ = await BackupEngine(client: testClient(server), reader: reader, stateFile: file).sync()
        let other = testClient(server, credentials: FixedCredentials(id: "us-east-1:someone-else"))
        let status = await BackupEngine(client: other, reader: FakeDiaryReader(count: 5), stateFile: file).sync()
        #expect(status == .problem(code: "other_diary"))
        #expect(server.highWaterSeq == 3)
    }

    @Test func signedOutAndOfflineAndThrottled() async throws {
        let server = FakeBackupServer()
        let signedOut = testClient(server, credentials: FixedCredentials(signedOut: true))
        #expect(await BackupEngine(client: signedOut, reader: FakeDiaryReader(count: 3), stateFile: tempStateFile()).sync() == .signInAgain)

        server.transportError = URLError(.notConnectedToInternet)
        #expect(await BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3), stateFile: tempStateFile()).sync()
            == .waitingForNetwork(entries: 3))

        server.transportError = nil
        server.forcedStatus = 429
        #expect(await BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3), stateFile: tempStateFile()).sync()
            == .waitingForNetwork(entries: 3))
    }

    /// Take over landing while a sync is out: that sync was refused ("another
    /// iPhone is active"), so it runs again instead of leaving that status
    /// with no retry.
    @Test func takingOverDuringASyncRunsItAgain() async throws {
        let server = FakeBackupServer()
        server.activeDevice = "another-iphone"
        let engine = BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3), stateFile: tempStateFile())
        server.beforeSend = { n in
            if n == 1 { _ = await engine.becameActiveDevice() }
            if n == 2 { server.activeDevice = nil }
        }
        let status = await engine.sync()
        guard case .backedUp = status else {
            Issue.record("status \(status)")
            return
        }
        #expect(server.highWaterSeq == 3)
    }

    @Test func stopsAtTheDailyCeiling() async throws {
        let server = FakeBackupServer()
        let file = tempStateFile()
        var s = BackupState()
        // One fixed clock and calendar for the test and the engine: two live
        // `Date()` reads failed when midnight fell between them.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        let c = cal.dateComponents([.year, .month, .day], from: now)
        s.callDay = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        s.callsToday = BackupEngine.dailyCeiling
        try file.save(s)
        let status = await BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3), stateFile: file,
                                        now: { now }, calendar: cal).sync()
        #expect(status == .dailyLimitReached)
        #expect(server.uploads == 0 && server.heads == 0)
    }

    @Test func anEmptyDiaryMakesNoCalls() async throws {
        let server = FakeBackupServer()
        let status = await BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 0), stateFile: tempStateFile()).sync()
        guard case .backedUp = status else { Issue.record("got \(status)"); return }
        #expect(server.heads == 0 && server.uploads == 0)
    }
}

/// Errors thrown on the phone name their cause (2026-12-01: build 9 showed
/// only "client_error").
struct BackupThrownErrorTests {
    @Test func eachThrownErrorHasAClearResult() {
        #expect(BackupEngine.result(forThrown: CognitoError.service(type: "NotAuthorizedException", message: ""))
                == .forbidden(code: "not_invited"))
        #expect(BackupEngine.result(forThrown: CognitoError.service(type: "ResourceNotFoundException", message: ""))
                == .failed(code: "cognito_ResourceNotFoundException"))
        #expect(BackupEngine.result(forThrown: CognitoError.unexpectedResponse) == .failed(code: "cognito_unexpected"))
        #expect(BackupEngine.result(forThrown: CognitoError.signedOut) == .unauthorized)
        #expect(BackupEngine.result(forThrown: BackupCredentialsError.signedOut) == .unauthorized)
        #expect(BackupEngine.result(forThrown: URLError(.badServerResponse)) == .failed(code: "network_-1011"))
        let decoding = DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))
        #expect(BackupEngine.result(forThrown: decoding) == .failed(code: "bad_reply"))
    }
}

/// The progress card after turning backup on or "Back up now"
/// (JBN-decision, 2026-12-01).
@MainActor
struct BackupCardTests {
    @Test func resultsReadClearly() {
        let at = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(BackupCard(.init(status: .backedUp(at: at), entries: 12)) == .done(entries: 12, at: at))
        #expect(BackupCard.done(entries: 12, at: at).title == "Backed up")
        #expect(BackupCard.done(entries: 12, at: at).detail == "12 entries saved to your family backup.")
        #expect(BackupCard.done(entries: 0, at: at).title == "Already backed up", "nothing differed")
        #expect(BackupCard.working(entries: 3).detail == "Saving 3 entries.")
        #expect(BackupCard.working(entries: 0).detail == "Checking your backup.")
        let failed = BackupCard(.init(status: .notOnFamilyList(code: "not_invited"), entries: 5))
        #expect(failed == .failed(.notOnFamilyList(code: "not_invited")))
        #expect(failed.detail.hasPrefix("Not on the family list (not_invited)."))
        #expect(BackupCard(.init(status: .entriesNotBackedUp(count: 1, at: at), entries: 2)) == .failed(.entriesNotBackedUp(count: 1, at: at)))
    }
}
