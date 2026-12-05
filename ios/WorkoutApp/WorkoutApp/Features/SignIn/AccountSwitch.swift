import Foundation

/// Log out and sign in, with the diary following the account (JBN-decision,
/// 2026-12-01):
/// * **Log out:** back up every entry, then erase the diary, the profile and
///   the settings from this iPhone, then show the sign-in screen. If the
///   backup can't confirm every entry, nothing is erased: the lifter can
///   cancel, or log out and keep the workouts on this iPhone.
/// * **Sign in:** on an iPhone with no entries, download the account's backup
///   and restore it. If another iPhone is the account's active device, ask
///   "Take over?" first (one active phone per account, 2026-12-04). "Back up this iPhone" stays off (JBN-decision 2026-12-02,
///   open question 8): if the original device still logs, two devices would
///   back up one diary. The lifter turns it on once this is the iPhone they
///   log on.
@MainActor
enum AccountSwitch {
    enum LogOutResult: Equatable {
        case erased
        /// The backup didn't confirm every entry; nothing was erased.
        case notBackedUp(BackupStatus)
    }

    enum SignInRestore: Equatable {
        case restored(entries: Int)
        /// The account has no backup yet, or this iPhone already has entries.
        case nothingToRestore
        /// The download or the restore failed; the diary is unchanged.
        case failed(String)
        /// Another iPhone is this account's active device: ask "Take over?"
        /// before restoring (one active phone per account, 2026-12-04).
        case activeElsewhere(lastBackupAt: Date?)
    }

    /// Only a confirmed backup of every entry allows erasing.
    nonisolated static func mayErase(after status: BackupStatus) -> Bool {
        if case .backedUp = status { return true }
        return false
    }

    /// Backs up, then erases this iPhone and signs out.
    static func logOutErasing(store: EventStore, backup: BackupController, auth: AuthState) async -> LogOutResult {
        let status = await backup.finalBackup(store: store)
        guard mayErase(after: status) else { return .notBackedUp(status) }
        do {
            try store.eraseAll()
        } catch {
            return .notBackedUp(.problem(code: "erase_failed"))
        }
        eraseLocalFiles()
        await auth.signOut()
        eraseSettings()
        return .erased
    }

    /// Signs out and keeps every entry on this iPhone (the fallback when the
    /// backup fails).
    static func logOutKeeping(backup: BackupController, auth: AuthState) async {
        backup.stop()
        await auth.signOut()
    }

    /// After sign-in: restores the account's backup into an empty diary.
    /// Reading the backup never claims this iPhone (only a backup or Take
    /// over does), so signing in doesn't stop the other iPhone. If another
    /// iPhone is the active device, it restores nothing and returns
    /// `.activeElsewhere`; the caller asks "Take over?" and calls again with
    /// `takeOver`, which claims first (JBN-decisions 2026-12-04: Cancel keeps
    /// the lifter signed in, with no restore and backup off).
    static func restoreAfterSignIn(store: EventStore, backup: BackupController, appVersion: String,
                                   takeOver: Bool = false) async -> SignInRestore {
        guard (try? store.isEmpty()) == true, backup.isConfigured else { return .nothingToRestore }
        if takeOver {
            switch await backup.claim(takeOver: true) {
            case .active: break
            case .otherPhone(let at): return .activeElsewhere(lastBackupAt: at)
            case .failed(let why): return .failed(why)
            }
        }
        do {
            let file = try await backup.downloadForRestore(appVersion: appVersion)
            try store.restore(from: file)
            return .restored(entries: file.events.count)
        } catch BackupRestoreError.nothingBackedUp {
            return .nothingToRestore
        } catch BackupRestoreError.server(.deviceNotActive(let at)) {
            return .activeElsewhere(lastBackupAt: at)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// Unfinished imports, the import inbox, items shared from Safari, and
    /// the backup state file.
    private static func eraseLocalFiles() {
        let fm = FileManager.default
        try? fm.removeItem(at: ImportDraftStore.standard.directory)
        try? fm.removeItem(at: ImportInbox.standard.directory)
        if let shared = SharedInbox.standard { try? fm.removeItem(at: shared.directory) }
        try? BackupStateFile.default().delete()
    }

    /// Every app setting (units, featured lifts, plates, the backup switch),
    /// keeping only that this iPhone has signed in before, so the sign-in
    /// screen says "Welcome back".
    private static func eraseSettings(defaults: UserDefaults = .standard) {
        guard let domain = Bundle.main.bundleIdentifier else { return }
        defaults.removePersistentDomain(forName: domain)
        defaults.set(true, forKey: SignInGate.hasSignedInKey)
    }

    static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
