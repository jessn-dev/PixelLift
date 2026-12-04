import Foundation
import Testing
@testable import WorkoutApp

/// Account deletion (Guideline 5.1.1(v), 2026-12-02): the backup goes over
/// as many calls as the server needs, Apple's code is sent once, and the
/// sign-in is deleted only after the backup.
struct AccountDeletionTests {
    actor Calls {
        var codes: [String?] = []
        var userDeleted = false
        func add(_ c: String?) { codes.append(c) }
        func deleteUser() { userDeleted = true }
    }

    private func reply(_ more: Bool, revoked: Bool? = nil) -> Result<AccountDeleteReply, BackupReplyError> {
        .success(AccountDeleteReply(deleted: more ? 500 : 20, more: more, appleRevoked: revoked))
    }

    @Test func deletesTheBackupThenTheSignIn() async {
        let calls = Calls()
        let replies = [reply(true, revoked: true), reply(true), reply(false)]
        let deletion = AccountDeletion(
            deleteBackup: { code in
                await calls.add(code)
                return replies[min(await calls.codes.count, replies.count) - 1]
            },
            deleteUser: { await calls.deleteUser() })
        let outcome = await deletion.run(appleCode: "c-1")
        #expect(outcome == .deleted(appleRevoked: true))
        #expect(await calls.codes == ["c-1", nil, nil], "the single-use code is sent once")
        #expect(await calls.userDeleted)
    }

    @Test func aFailedBackupDeletionKeepsTheSignIn() async {
        let calls = Calls()
        let deletion = AccountDeletion(
            deleteBackup: { _ in .failure(BackupReplyError(reply: .throttled)) },
            deleteUser: { await calls.deleteUser() })
        let outcome = await deletion.run(appleCode: "c-1")
        #expect(outcome == .backupFailed("The server is busy. Try again in a few minutes."))
        #expect(await calls.userDeleted == false)
    }

    @Test func anUnrevokedAppleGrantIsReported() async {
        let deletion = AccountDeletion(
            deleteBackup: { _ in .success(AccountDeleteReply(deleted: 3, more: false, appleRevoked: false)) },
            deleteUser: {})
        #expect(await deletion.run(appleCode: "c-1") == .deleted(appleRevoked: false))
        #expect(await deletion.run(appleCode: nil) == .deleted(appleRevoked: false), "no code: nothing revoked")
    }

    @Test func aFailedSignInDeletionIsReported() async {
        struct Boom: LocalizedError { var errorDescription: String? { "no network" } }
        let deletion = AccountDeletion(
            deleteBackup: { _ in .success(AccountDeleteReply(deleted: 0, more: false, appleRevoked: true)) },
            deleteUser: { throw Boom() })
        #expect(await deletion.run(appleCode: "c-1") == .signInFailed("no network"))
    }

    @Test func aRunawayDeletionStops() async {
        var deletion = AccountDeletion(deleteBackup: { _ in .success(AccountDeleteReply(deleted: 500, more: true, appleRevoked: nil)) },
                                       deleteUser: {})
        deletion.maxCalls = 3
        if case .backupFailed = await deletion.run(appleCode: nil) {} else { Issue.record("expected backupFailed") }
    }

    @Test func theReplyDecodes() throws {
        let r = try JSONDecoder().decode(AccountDeleteReply.self,
                                         from: Data(#"{"deleted":12,"more":false,"apple_revoked":null}"#.utf8))
        #expect(r == AccountDeleteReply(deleted: 12, more: false, appleRevoked: nil))
    }

    /// Build 13 showed "404 not_found": the server has no delete endpoint yet.
    /// The alert says so and that nothing was deleted.
    @Test func a404SaysDeletionIsNotOnYet() {
        let text = AccountDeletion.describe(.rejected(status: 404, code: "not_found"))
        #expect(text.contains("isn't switched on"))
        #expect(text.contains("Nothing was deleted"))
        #expect(AccountDeletion.describe(.rejected(status: 409, code: "x")) == "The server refused the request (409 x).")
    }
}
