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

    /// One "Back up now" (or turning backup on) with its outcome, for the
    /// progress card (JBN-decision, 2026-12-01).
    struct Run: Equatable {
        var status: BackupStatus
        /// Entries that weren't backed up before this run.
        var entries: Int
    }

    /// Entries not yet confirmed by the backup, before a run starts.
    func pendingEntries() async -> Int {
        await engine?.pendingEntries() ?? 0
    }

    /// Runs a backup now and reports it: waits for a sync already running,
    /// then syncs. `entries` is 0 when nothing differed from the backup.
    func backUpNow() async -> Run {
        guard engine != nil else { return Run(status: status, entries: 0) }
        pending?.cancel()
        while syncing { try? await Task.sleep(for: .milliseconds(200)) }
        let before = await pendingEntries()
        await syncNow()
        return Run(status: status, entries: before)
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
        case .signInAgain, .notOnFamilyList, .dailyLimitReached, .otherDevice, .notActiveDevice:
            // Needs the user (or tomorrow): no automatic retry.
            break
        }
    }

    /// One backup before Log out, whether or not "Back up this iPhone" is on
    /// (JBN-decision, 2026-12-01). Waits for a sync already running, then
    /// stops backup. Returns the status; only `.backedUp` means every entry
    /// is stored.
    func finalBackup(store: EventStore) async -> BackupStatus {
        guard let config = BackupConfig.current, let file = try? BackupStateFile.default() else {
            return .problem(code: "not_configured")
        }
        pending?.cancel()
        while syncing { try? await Task.sleep(for: .milliseconds(200)) }
        let client = BackupClient(config: config, credentials: AppAuth.session, transport: URLSessionTransport())
        let engine = self.engine ?? BackupEngine(client: client, reader: StoreDiaryReader(store: store), stateFile: file)
        syncing = true
        let result = await engine.sync()
        syncing = false
        stop()
        status = result
        return result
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

    /// What a device claim ended with (one active phone per account,
    /// JBN-decisions 2026-12-02 and 2026-12-04).
    nonisolated enum ClaimOutcome: Equatable, Sendable {
        /// This iPhone is the active device (or the server is older than the
        /// check and has no claim route).
        case active
        /// Another iPhone is active; it last backed up at `lastBackupAt`.
        case otherPhone(lastBackupAt: Date?)
        case failed(String)
    }

    nonisolated static func outcome(_ reply: Result<DeviceClaimReply, BackupReplyError>) -> ClaimOutcome {
        switch reply {
        case .success: return .active
        case .failure(let e):
            switch e.reply {
            case .deviceNotActive(let at): return .otherPhone(lastBackupAt: at)
            // A backend deployed before 2026-12-04 has no claim route.
            case .rejected(404, _): return .active
            case .unauthorized: return .failed("Sign in again")
            case .forbidden(let code): return .failed("Not on the family list (\(code))")
            case .rejected(let status, let code): return .failed(code.isEmpty ? "http_\(status)" : code)
            case .serverError(let status): return .failed("http_\(status)")
            case .throttled: return .failed("Backup is busy; try again later")
            case .stored, .notNext, .otherDiary: return .failed("bad_reply")
            }
        }
    }

    /// Makes this iPhone the account's active device. With `takeOver`, it
    /// replaces the other iPhone, which stops backing up; its entries not
    /// backed up stay only on it. On success the "active elsewhere" stop is
    /// cleared, so the next sync runs.
    func claim(takeOver: Bool) async -> ClaimOutcome {
        guard let config = BackupConfig.current else { return .failed("not_configured") }
        let client = BackupClient(config: config, credentials: AppAuth.session, transport: URLSessionTransport())
        let result: ClaimOutcome
        do {
            result = Self.outcome(try await client.claim(takeOver: takeOver))
        } catch {
            result = .failed(error.localizedDescription)
        }
        if result == .active, let file = try? BackupStateFile.default() {
            var state = file.load()
            if state.activeElsewhere != nil {
                state.activeElsewhere = nil
                try? file.save(state)
                if engine != nil { status = lastBackupAt.map { .backedUp(at: $0) } ?? .waitingForNetwork(entries: 0) }
            }
        }
        return result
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
