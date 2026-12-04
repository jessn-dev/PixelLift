import Foundation

/// What backup remembers between launches (Epic 1b design D9). Only a cache:
/// the server's head is the source of truth, and losing this file costs one
/// full re-upload and no data. It lives outside SwiftData, so 1b needs no
/// schema migration (G8).
nonisolated struct BackupState: Codable, Equatable, Sendable {
    /// The identity that first backed this diary up (D7). A different one is refused.
    var boundIdentity: String?
    /// The diary this phone backs up: the id of its `seq` 1 event.
    var diaryId: UUID?
    /// The last high-water mark the server confirmed.
    var highWaterSeq = 0
    var lastBackupAt: Date?
    /// Calls made on `callDay` (a `yyyy-MM-dd` local day), for the daily ceiling (D11).
    var callDay: String?
    var callsToday = 0
    /// First 429 of the current run of 429s, for "Paused by the app owner".
    var throttledSince: Date?
    var throttledAttempts = 0
    /// Events sent as stubs, shown as "N entries couldn't be backed up".
    var stubSeqs: [Int] = []
    /// When this phone found another device backing up the same diary
    /// (open question 8, 2026-12-02). Backup stays stopped while it is set;
    /// erasing the diary deletes this file and clears it. Optional, so state
    /// files written before it still decode.
    var otherDeviceAt: Date?
    /// Set when the backend says another iPhone is this account's active
    /// device (409 `device_not_active`, 2026-12-04). Backup makes no calls
    /// while it is set; Take over clears it. Optional, so older files decode.
    var activeElsewhere: ActiveElsewhere?
}

/// The other iPhone that is this account's active device.
nonisolated struct ActiveElsewhere: Codable, Equatable, Sendable {
    /// That iPhone's last stored batch, if it has backed up.
    var lastBackupAt: Date?
}

/// Reads and writes `Application Support/Backup/state.json` atomically.
nonisolated struct BackupStateFile: Sendable {
    let url: URL

    static func `default`() throws -> BackupStateFile {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return BackupStateFile(url: base.appending(path: "Backup/state.json"))
    }

    /// A missing or unreadable file is a fresh start, never an error: the next
    /// sync asks the server where it stands.
    func load() -> BackupState {
        guard let data = try? Data(contentsOf: url),
              let state = try? DiaryJSON.decoder().decode(BackupState.self, from: data) else {
            return BackupState()
        }
        return state
    }

    func save(_ state: BackupState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try DiaryJSON.encoder().encode(state).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func delete() throws {
        if FileManager.default.fileExists(atPath: url.path()) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
