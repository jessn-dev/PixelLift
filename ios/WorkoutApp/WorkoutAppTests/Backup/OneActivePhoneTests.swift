import Foundation
import Testing
@testable import WorkoutApp

/// One active phone per account (JBN-decisions 2026-12-02 and 2026-12-04):
/// the device header, the 409 `device_not_active` reply, the stop, Take over
/// and the words the lifter sees.
struct OneActivePhoneTests {
    @Test func everyCallCarriesTheDeviceIdAndIsSigned() async throws {
        let server = FakeBackupServer()
        let engine = BackupEngine(client: testClient(server), reader: FakeDiaryReader(count: 3), stateFile: tempStateFile())
        _ = await engine.sync()
        #expect(!server.devicesSeen.isEmpty)
        #expect(server.devicesSeen.allSatisfy { $0 == testPhoneA })
        #expect(server.activeDevice == testPhoneA, "the first phone to back up is the active one")
    }

    @Test func the409SaysWhichCase() {
        let body = Data(#"{"error":"device_not_active","claimed_at":"2026-12-01T08:00:00.000Z","last_backup_at":"2026-12-04T21:06:00.123Z"}"#.utf8)
        #expect(BackupReply.from(status: 409, body: body)
            == .deviceNotActive(lastBackupAt: Date(timeIntervalSince1970: 1_796_418_360.123)))
        let never = Data(#"{"error":"device_not_active","last_backup_at":null}"#.utf8)
        #expect(BackupReply.from(status: 409, body: never) == .deviceNotActive(lastBackupAt: nil))
        #expect(BackupReply.from(status: 409, body: Data(#"{"error":"other_diary"}"#.utf8)) == .otherDiary)
        #expect(BackupReply.serverDate("2026-12-04T21:06:00Z") == Date(timeIntervalSince1970: 1_796_418_360))
    }

    /// Phone B, with phone A active: backup stops and stays stopped with no
    /// calls until Take over.
    @Test func anotherActivePhoneStopsBackupWithNoMoreCalls() async throws {
        let server = FakeBackupServer()
        server.activeDevice = testPhoneA
        server.activeLastBackupAt = "2026-12-04T21:06:00.000Z"
        let file = tempStateFile()
        let engine = BackupEngine(client: testClient(server, device: testPhoneB), reader: FakeDiaryReader(count: 3), stateFile: file)
        let at = Date(timeIntervalSince1970: 1_796_418_360)
        #expect(await engine.sync() == .notActiveDevice(lastBackupAt: at))
        #expect(file.load().activeElsewhere == ActiveElsewhere(lastBackupAt: at))
        let calls = server.devicesSeen.count

        #expect(await engine.sync() == .notActiveDevice(lastBackupAt: at))
        #expect(server.devicesSeen.count == calls, "stopped: no calls")
        #expect(server.highWaterSeq == 0)
    }

    /// A build without a device id is refused once a phone has claimed.
    @Test func aBuildWithoutADeviceIdIsRefusedAfterAClaim() async throws {
        let server = FakeBackupServer()
        server.activeDevice = testPhoneA
        let status = await BackupEngine(client: testClient(server, device: nil), reader: FakeDiaryReader(count: 3),
                                        stateFile: tempStateFile()).sync()
        #expect(status == .notActiveDevice(lastBackupAt: nil))
    }

    /// Take over: the claim replaces phone A, the stop is cleared, and phone
    /// B backs up; phone A is then stopped.
    @Test func takeOverMovesBackupToThisPhone() async throws {
        let server = FakeBackupServer()
        let reader = FakeDiaryReader(count: 3)
        let fileA = tempStateFile()
        _ = await BackupEngine(client: testClient(server), reader: reader, stateFile: fileA).sync()

        let clientB = testClient(server, device: testPhoneB)
        #expect(BackupController.outcome(try await clientB.claim(takeOver: false)) == .otherPhone(lastBackupAt: nil))
        #expect(BackupController.outcome(try await clientB.claim(takeOver: true)) == .active)
        #expect(server.activeDevice == testPhoneB)

        let status = await BackupEngine(client: clientB, reader: reader.forked(adding: 0), stateFile: tempStateFile()).sync()
        guard case .backedUp = status else { Issue.record("got \(status)"); return }
        let a = await BackupEngine(client: testClient(server), reader: reader.forked(adding: 1), stateFile: fileA).sync()
        #expect(a == .notActiveDevice(lastBackupAt: nil))
    }

    @Test func claimOutcomes() {
        func failure(_ reply: BackupReply) -> Result<DeviceClaimReply, BackupReplyError> { .failure(BackupReplyError(reply: reply)) }
        #expect(BackupController.outcome(.success(DeviceClaimReply(active: true))) == .active)
        #expect(BackupController.outcome(failure(.deviceNotActive(lastBackupAt: nil))) == .otherPhone(lastBackupAt: nil))
        // A backend from before 2026-12-04 has no claim route: carry on.
        #expect(BackupController.outcome(failure(.rejected(status: 404, code: "not_found"))) == .active)
        #expect(BackupController.outcome(failure(.unauthorized)) == .failed("Sign in again"))
        #expect(BackupController.outcome(failure(.serverError(status: 503))) == .failed("http_503"))
    }

    @Test func theStatusAndItsWords() {
        let at = Date(timeIntervalSince1970: 1_796_418_360)
        let (state, status) = BackupStatusReducer.reduce(BackupState(), .notActiveDevice(lastBackupAt: at))
        #expect(status == .notActiveDevice(lastBackupAt: at))
        #expect(state.activeElsewhere?.lastBackupAt == at)
        #expect(status.title == "Signed in on another iPhone")

        let utc = TimeZone(identifier: "UTC")!
        let en = Locale(identifier: "en_US")
        let message = TakeOver.message(lastBackupAt: at, locale: en, timeZone: utc)
        #expect(message.hasPrefix("This account is active on another iPhone (last backup Dec 4, 2026"), "\(message)")
        #expect(message.hasSuffix("That iPhone stops backing up, and any of its entries that aren't backed up stay only on it."))
        #expect(TakeOver.message(lastBackupAt: nil, locale: en, timeZone: utc).contains("(no backup from it yet)"))
        #expect(BackupRestoreError.server(.deviceNotActive(lastBackupAt: nil)).errorDescription?
            .hasPrefix("This account is active on another iPhone.") == true)
    }

    /// The id is made once, kept, and is a lower-case UUID.
    @Test func theDeviceIdIsStable() {
        let service = "io.github.jessn-dev.WorkoutApp.device.test-\(UUID().uuidString)"
        defer { DeviceID.delete(service: service) }
        let first = DeviceID.loadOrCreate(service: service)
        #expect(UUID(uuidString: first) != nil)
        #expect(first == first.lowercased())
        #expect(DeviceID.loadOrCreate(service: service) == first)
    }

    /// A state file written before `activeElsewhere` existed still loads.
    @Test func anOlderStateFileHasNoStop() throws {
        let file = tempStateFile()
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"highWaterSeq":3,"callsToday":0,"throttledAttempts":0,"stubSeqs":[]}"#.utf8).write(to: file.url)
        #expect(file.load().highWaterSeq == 3)
        #expect(file.load().activeElsewhere == nil)
    }
}
