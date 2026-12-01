import Foundation
import Network
import Observation

/// Runs backup for the app (Epic 1b M6.4): one `BackupEngine`, started when
/// the family member is signed in and has turned on "Back up this iPhone".
///
/// Syncs run at launch, when the app becomes active, a few seconds after the
/// diary changes, when the network comes back, and on "Back up now". A failed
/// sync retries with `BackupBackoff`. The session screen never shows backup
/// state; only Profile does.
///
/// "Back up this iPhone" is off by default (JBN-decision, 2026-11-29: no test data
/// in the backup). The first device that backs up binds the account to its
/// diary (D7), so a simulator full of test entries must never back up first.
@MainActor
@Observable
final class BackupController {
    static let enabledKey = "backup.enabled"

    private(set) var status: BackupStatus = .off
    private(set) var syncing = false
    /// The last confirmed backup, from the state file.
    private(set) var lastBackupAt: Date?

    private var engine: BackupEngine?
    private var stateFile: BackupStateFile?
    private var failures = 0
    private var pending: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private var online = true
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        monitor.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(up: up) }
        }
        monitor.start(queue: DispatchQueue(label: "backup.network"))
    }

    /// The family member's choice; off until they turn it on.
    var isEnabledByUser: Bool { defaults.bool(forKey: Self.enabledKey) }

    /// True when the app has a backup endpoint (`BackupConfig.current`).
    var isConfigured: Bool { BackupConfig.current != nil }

    /// Starts or stops backup to match sign-in and the user's choice.
    func update(store: EventStore, signedIn: Bool) {
        guard signedIn, isEnabledByUser, let config = BackupConfig.current,
              let file = try? BackupStateFile.default() else {
            stop()
            return
        }
        if engine == nil {
            let client = BackupClient(config: config, credentials: AppAuth.session, transport: URLSessionTransport())
            engine = BackupEngine(client: client, reader: StoreDiaryReader(store: store), stateFile: file)
            stateFile = file
            lastBackupAt = file.load().lastBackupAt
            status = lastBackupAt.map { .backedUp(at: $0) } ?? .waitingForNetwork(entries: 0)
            syncSoon(after: 0)
        }
    }

    /// Turns "Back up this iPhone" on or off.
    func setEnabled(_ on: Bool, store: EventStore, signedIn: Bool) {
        defaults.set(on, forKey: Self.enabledKey)
        update(store: store, signedIn: signedIn)
    }

    /// Stops syncing (sign-out, or the switch turned off). The state file is
    /// kept: it's only a cache of the server's head.
    func stop() {
        pending?.cancel()
        pending = nil
        engine = nil
        failures = 0
        status = .off
    }

    /// Runs a sync now, unless one is running.
    func syncNow() async {
        guard let engine, !syncing else { return }
        pending?.cancel()
        syncing = true
        let result = await engine.sync()
        syncing = false
        status = result
        lastBackupAt = stateFile?.load().lastBackupAt
        switch result {
        case .backedUp, .entriesNotBackedUp, .off:
            failures = 0
        case .waitingForNetwork, .problem, .pausedByOwner:
            failures += 1
            syncSoon(after: BackupBackoff.delay(afterFailures: failures))
        case .signInAgain, .notOnFamilyList, .dailyLimitReached:
            // Needs the user (or tomorrow): no automatic retry.
            break
        }
    }

    /// After a diary change: wait a little, so a few quick sets go in one batch.
    func diaryChanged() { if engine != nil { syncSoon(after: 5) } }

    private func syncSoon(after seconds: TimeInterval) {
        pending?.cancel()
        pending = Task { [weak self] in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    private func networkChanged(up: Bool) {
        defer { online = up }
        if up, !online, engine != nil {
            failures = 0
            syncSoon(after: 1)
        }
    }

    /// Downloads the backup and checks it, for Restore from backup (M6.5). It
    /// never writes: the caller confirms and calls `EventStore.restore(from:)`.
    func downloadForRestore(appVersion: String) async throws -> DiaryFile {
        guard let config = BackupConfig.current else { throw BackupRestoreError.nothingBackedUp }
        let client = BackupClient(config: config, credentials: AppAuth.session, transport: URLSessionTransport())
        let pages = try await RestorePlanner.download(client)
        return try RestorePlanner.assemble(pages, appVersion: appVersion, coreVersion: CoreBridge.version())
    }
}
