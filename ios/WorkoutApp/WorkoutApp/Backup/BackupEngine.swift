import Foundation
import os
import SwiftData

/// Read-only access to the diary for backup. Never writes.
nonisolated protocol BackupDiaryReader: Sendable {
    /// The id of the `seq` 1 event, or `nil` for an empty diary.
    func diaryId() async throws -> UUID?
    func lastSeq() async throws -> Int
    /// Up to `limit` events with `seq` above `after`, in `seq` order.
    func events(after seq: Int, limit: Int) async throws -> [BackupEvent]
}

/// Reads `EventRecord` rows through the store's context, as DiaryCheck does.
/// Lives outside `Storage/` and only fetches, so it is not protected code.
nonisolated struct StoreDiaryReader: BackupDiaryReader {
    let store: EventStore

    func diaryId() async throws -> UUID? {
        try await MainActor.run {
            var d = FetchDescriptor<EventRecord>(predicate: #Predicate { $0.seq == 1 })
            d.fetchLimit = 1
            return try store.context.fetch(d).first?.id
        }
    }

    func lastSeq() async throws -> Int {
        try await MainActor.run {
            var d = FetchDescriptor<EventRecord>(sortBy: [SortDescriptor(\.seq, order: .reverse)])
            d.fetchLimit = 1
            return try store.context.fetch(d).first?.seq ?? 0
        }
    }

    func events(after seq: Int, limit: Int) async throws -> [BackupEvent] {
        try await MainActor.run {
            var d = FetchDescriptor<EventRecord>(predicate: #Predicate { $0.seq > seq },
                                                 sortBy: [SortDescriptor(\.seq)])
            d.fetchLimit = limit
            return try store.context.fetch(d).map {
                BackupEvent(seq: $0.seq, id: $0.id, type: $0.type, schemaVersion: $0.schemaVersion,
                            createdAtUtc: $0.createdAtUTC, tzOffsetMinutes: $0.tzOffsetMinutes, payload: $0.payload)
            }
        }
    }
}

/// Retry delay after a failed sync: 30 s doubling to at most 1 hour.
nonisolated enum BackupBackoff {
    static func delay(afterFailures n: Int) -> TimeInterval {
        guard n > 0 else { return 0 }
        return min(30 * pow(2, Double(n - 1)), 3600)
    }
}

/// One sync at a time: read new diary rows, upload them in batches, follow the
/// server's high-water mark (Epic 1b design, "Upload loop" and "Diary guard").
///
/// Not wired to app launch or network changes yet: that edit
/// (`WorkoutAppApp.swift`, the Settings row) waits for the M5 gate.
actor BackupEngine {
    /// Calls per device per day, restore included (D11).
    static let dailyCeiling = 200
    /// Diary rows read per round; each round becomes one or more batches.
    static let readChunk = 2000

    private let client: BackupClient
    private let reader: any BackupDiaryReader
    private let stateFile: BackupStateFile
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private var running = false
    /// This iPhone was made the active device while a sync was running: the
    /// sync clears `activeElsewhere` in the state it saves, which would
    /// otherwise overwrite the change.
    private var becameActive = false
    private(set) var status: BackupStatus = .off

    init(client: BackupClient, reader: any BackupDiaryReader, stateFile: BackupStateFile,
         now: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar = .current) {
        self.client = client
        self.reader = reader
        self.stateFile = stateFile
        self.now = now
        self.calendar = calendar
    }

    /// Runs one sync and returns the new status. A call while a sync is
    /// running returns the current status at once.
    @discardableResult
    /// Entries on this iPhone that the backup hasn't confirmed yet, as far
    /// as the state file knows (all of them before the first backup).
    func pendingEntries() async -> Int {
        max(0, ((try? await reader.lastSeq()) ?? 0) - stateFile.load().highWaterSeq)
    }

    /// After a successful claim or Take over: clears `activeElsewhere`. While a
    /// sync runs it is applied when that sync saves its state; otherwise at
    /// once. Returns whether the state said another iPhone was active.
    func becameActiveDevice() -> Bool {
        if running {
            becameActive = true
            return true
        }
        var state = stateFile.load()
        guard state.activeElsewhere != nil else { return false }
        state.activeElsewhere = nil
        try? stateFile.save(state)
        return true
    }

    func sync() async -> BackupStatus {
        guard !running else { return status }
        running = true
        defer { running = false }

        var state = stateFile.load()
        var result = await run(&state)
        var (next, newStatus) = BackupStatusReducer.reduce(state, result)
        if becameActive {
            next.activeElsewhere = nil
            becameActive = false
            // This run was refused before the take-over landed; the server takes
            // this iPhone now, so run once more instead of reporting "another
            // iPhone is active" with no retry.
            if case .notActiveDevice = newStatus {
                state = next
                result = await run(&state)
                (next, newStatus) = BackupStatusReducer.reduce(state, result)
                if becameActive {
                    next.activeElsewhere = nil
                    becameActive = false
                }
            }
        }
        do { try stateFile.save(next) } catch {
            Log.backup.error("state file save failed: \(error.localizedDescription, privacy: .public)")
        }
        status = newStatus
        Log.backup.info("sync done: \(newStatus.title, privacy: .public) mark=\(next.highWaterSeq)")
        return newStatus
    }

    private func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Counts one call against the daily ceiling; `false` when it is reached.
    private func takeCall(_ state: inout BackupState) -> Bool {
        let today = dayKey(now())
        if state.callDay != today {
            state.callDay = today
            state.callsToday = 0
        }
        guard state.callsToday < Self.dailyCeiling else { return false }
        state.callsToday += 1
        return true
    }

    private func waiting(_ state: BackupState) async -> Int {
        max(0, ((try? await reader.lastSeq()) ?? 0) - state.highWaterSeq)
    }

    private func run(_ state: inout BackupState) async -> SyncResult {
        do {
            guard let localDiary = try await reader.diaryId() else { return .upToDate(at: now()) }

            let identity: String
            do { identity = try await client.credentials.identity() } catch { return .unauthorized }

            // D7: the diary is bound to the first identity that backs it up,
            // and this phone backs up one diary.
            if let bound = state.boundIdentity, bound != identity { return .otherDiary }
            if let known = state.diaryId, known != localDiary { return .otherDiary }
            // Open question 8: once another device is found, stay stopped.
            if state.otherDeviceAt != nil { return .otherDevice }
            // One active phone per account: stay stopped until Take over.
            if let other = state.activeElsewhere { return .notActiveDevice(lastBackupAt: other.lastBackupAt) }

            if state.boundIdentity == nil || state.diaryId == nil {
                guard takeCall(&state) else { return .dailyLimit }
                switch try await client.head() {
                case .success(let head):
                    if let cloud = head.diaryId, cloud != localDiary { return .otherDiary }
                    // A fresh state file starts at the server's mark, so first
                    // check the server's entries up to it are this phone's.
                    if head.highWaterSeq > 0 {
                        switch try await check(mark: head.highWaterSeq, state: &state) {
                        case .same: break
                        case .different: return otherDevice(&state)
                        case .stopped(let r): return r
                        }
                    }
                    state.boundIdentity = identity
                    state.diaryId = localDiary
                    state.highWaterSeq = head.highWaterSeq
                case .failure(let e):
                    return await result(for: e.reply, state: state)
                }
            }

            var lastNotNext: Int?
            while true {
                let events = try await reader.events(after: state.highWaterSeq, limit: Self.readChunk)
                if events.isEmpty { return .upToDate(at: now()) }
                let batches = try BackupBatchBuilder.batches(diaryId: localDiary, events: events)
                roundLoop: for batch in batches {
                    guard takeCall(&state) else { return .dailyLimit }
                    let reply = try await client.upload(batch)
                    switch reply {
                    case .stored(let mark):
                        state.highWaterSeq = mark
                        state.stubSeqs = Array(Set(state.stubSeqs).union(batch.stubSeqs)).sorted()
                        try? stateFile.save(state)
                    case .notNext(let mark):
                        // The server knows better (D9). Move there and re-read,
                        // but only after checking that the entries it has past
                        // our cursor are ours (a lost reply), not another
                        // device's (open question 8).
                        if lastNotNext == mark { return .failed(code: "not_next_loop") }
                        lastNotNext = mark
                        if mark > state.highWaterSeq {
                            switch try await check(mark: mark, state: &state) {
                            case .same: break
                            case .different: return otherDevice(&state)
                            case .stopped(let r): return r
                            }
                        }
                        state.highWaterSeq = mark
                        break roundLoop
                    default:
                        return await result(for: reply, state: state)
                    }
                }
            }
        } catch let e as URLError where Self.isOffline(e) {
            return .offline(waiting: await waiting(state))
        } catch {
            let result = Self.result(forThrown: error)
            Log.backup.error("sync failed: \(String(describing: error), privacy: .public)")
            return result
        }
    }

    enum MarkCheck: Equatable {
        case same
        case different
        /// A call failed or the daily ceiling was reached.
        case stopped(SyncResult)
    }

    /// Whether the server's entry at `seq == mark` is this phone's entry at
    /// that `seq` (same event ID). Two devices that share a restored diary and
    /// then log different entries differ at every `seq` after the fork, so if
    /// they fork anywhere at or below `mark`, they differ at `mark`. Missing
    /// locally counts as different. Pages are read until the entry is found
    /// (the server orders them by event ID, so it is usually near the end).
    private func check(mark: Int, state: inout BackupState) async throws -> MarkCheck {
        let local = try await reader.events(after: mark - 1, limit: 1).first
        guard let local, local.seq == mark else { return .different }
        var token: String?
        repeat {
            guard takeCall(&state) else { return .stopped(.dailyLimit) }
            switch try await client.page(after: token) {
            case .success(let page):
                if let server = page.events.first(where: { $0.seq == mark }) {
                    return server.id == local.id ? .same : .different
                }
                token = page.next
            case .failure(let e):
                return .stopped(await result(for: e.reply, state: state))
            }
        } while token != nil
        return .different
    }

    private func otherDevice(_ state: inout BackupState) -> SyncResult {
        state.otherDeviceAt = now()
        Log.backup.error("another device backs up this diary; backup stopped")
        return .otherDevice
    }

    /// What an error thrown on this phone means (2026-12-01: build 9 showed
    /// only "client_error", which hid the step that failed).
    /// * The identity pool refuses credentials (`NotAuthorizedException`) to
    ///   anyone outside the `invited` group: "Not on the family list".
    /// * A lost session: "Sign in again".
    /// * Anything else keeps a short code naming the cause, shown in the
    ///   status ("Backup problem (cognito_ResourceNotFoundException)").
    static func result(forThrown error: Error) -> SyncResult {
        switch error {
        case CognitoError.service(let type, _) where type == "NotAuthorizedException":
            return .forbidden(code: "not_invited")
        case CognitoError.service(let type, _):
            return .failed(code: "cognito_\(type)")
        case CognitoError.unexpectedResponse:
            return .failed(code: "cognito_unexpected")
        case CognitoError.signedOut, BackupCredentialsError.signedOut:
            return .unauthorized
        case is DecodingError:
            return .failed(code: "bad_reply")
        case let e as URLError:
            return .failed(code: "network_\(e.code.rawValue)")
        default:
            return .failed(code: "client_\(String(describing: type(of: error)))")
        }
    }

    private func result(for reply: BackupReply, state: BackupState) async -> SyncResult {
        switch reply {
        case .stored, .notNext: return .upToDate(at: now())
        case .otherDiary: return .otherDiary
        case .deviceNotActive(let at): return .notActiveDevice(lastBackupAt: at)
        case .throttled: return .throttled(at: now(), waiting: await waiting(state))
        case .unauthorized: return .unauthorized
        case .forbidden(let code): return .forbidden(code: code)
        case .rejected(let status, let code): return .failed(code: code.isEmpty ? "http_\(status)" : code)
        case .serverError(let status): return .failed(code: "http_\(status)")
        }
    }

    private static func isOffline(_ e: URLError) -> Bool {
        [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
         .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff].contains(e.code)
    }
}
