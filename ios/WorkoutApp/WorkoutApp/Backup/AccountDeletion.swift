import Foundation

/// Deletes the lifter's PixelLift account (App Store Review Guideline
/// 5.1.1(v); Epic 1b design, "Account deletion", 2026-12-02):
/// 1. Backup stops.
/// 2. `DELETE /v1/account` deletes the backup (repeated while the server
///    says `more`) and, with Apple's fresh authorization code, revokes
///    Sign in with Apple.
/// 3. The Cognito user is deleted with its own access token, which signs out.
///
/// The diary on this iPhone stays. Each step can be repeated: if one fails,
/// nothing after it runs, and "Try again" starts over with a new Apple code.
nonisolated struct AccountDeletion: Sendable {
    /// One `DELETE /v1/account` call.
    var deleteBackup: @Sendable (_ appleCode: String?) async throws -> Result<AccountDeleteReply, BackupReplyError>
    /// Cognito `DeleteUser`, then local sign-out.
    var deleteUser: @Sendable () async throws -> Void
    /// Most backup calls in one deletion: 500 events each, so 25,000 events.
    var maxCalls = 50

    enum Outcome: Equatable {
        /// Deleted. `appleRevoked` is false when Apple's grant couldn't be
        /// revoked: the lifter removes PixelLift under Settings › Apple ID.
        case deleted(appleRevoked: Bool)
        /// The backup couldn't be deleted; nothing else was deleted.
        case backupFailed(String)
        /// The backup was deleted, but the sign-in wasn't.
        case signInFailed(String)
    }

    func run(appleCode: String?) async -> Outcome {
        var revoked: Bool?
        var code = appleCode
        var calls = 0
        while true {
            calls += 1
            let reply: AccountDeleteReply
            do {
                switch try await deleteBackup(code) {
                case .success(let r): reply = r
                case .failure(let e): return .backupFailed(Self.describe(e.reply))
                }
            } catch {
                return .backupFailed(error.localizedDescription)
            }
            // The code is single-use: send it only once.
            if code != nil { revoked = reply.appleRevoked }
            code = nil
            if !reply.more { break }
            if calls >= maxCalls { return .backupFailed("The backup is too large to delete in one go. Try again.") }
        }
        do {
            try await deleteUser()
        } catch {
            return .signInFailed(error.localizedDescription)
        }
        return .deleted(appleRevoked: revoked ?? false)
    }

    /// What a refused backup call means, for the alert.
    static func describe(_ reply: BackupReply) -> String {
        switch reply {
        case .throttled: "The server is busy. Try again in a few minutes."
        case .unauthorized: "Your sign-in has expired. Sign in again, then delete your account."
        case .forbidden: "This account isn't on the family list."
        case .serverError(let status): "The server had a problem (error \(status)). Try again."
        // 404: the server doesn't have the delete endpoint yet (its deploy
        // waits for the public beta, JBN-decision 2026-12-02).
        case .rejected(404, _): "Deleting an account isn't switched on in this test build yet. Nothing was deleted: your account, backup and workouts are unchanged."
        case .rejected(let status, let code): "The server refused the request (\(status) \(code))."
        default: "The server sent an unexpected answer."
        }
    }
}

@MainActor
extension AccountDeletion {
    /// The real steps: the backup endpoint (skipped when the app has none)
    /// and the app's Cognito session. Backup is stopped first, waiting for an
    /// upload in flight. "Back up this iPhone" is switched off only once the
    /// backup is gone: after a failure that deleted nothing (offline, a
    /// refused request) it stays as the lifter set it, and backup starts
    /// again on the next update. After a deletion the state file is removed. The caller signs the screens out once it has shown the
    /// outcome (`AuthState.signOut`): doing it here removed the Delete account
    /// button, and its alert with it, before the alert could show.
    static func deleteAccount(appleCode: String?, backup: BackupController) async -> Outcome {
        await backup.stopAndWait()
        let client = BackupConfig.current.map {
            BackupClient(config: $0, credentials: AppAuth.session, transport: URLSessionTransport())
        }
        let deletion = AccountDeletion(
            deleteBackup: { code in
                guard let client else {
                    return .success(AccountDeleteReply(deleted: 0, more: false, appleRevoked: nil))
                }
                return try await client.deleteAccount(appleAuthorizationCode: code)
            },
            deleteUser: { try await AppAuth.session.deleteUser() })
        let outcome = await deletion.run(appleCode: appleCode)
        switch outcome {
        case .deleted, .signInFailed:
            // The backup is deleted (the sign-in may not be).
            UserDefaults.standard.set(false, forKey: BackupController.enabledKey)
            try? BackupStateFile.default().delete()
        case .backupFailed:
            break
        }
        return outcome
    }
}
