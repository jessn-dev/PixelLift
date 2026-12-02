import Foundation

/// What the backup row in Settings shows (Epic 1b design, "Status"). Each case
/// has one meaning and one user action. The app says "entries", never
/// "events" or "sets". The session screen never shows backup state.
nonisolated enum BackupStatus: Equatable, Sendable {
    /// Backup is not set up: no AWS endpoint yet, or the user never signed in.
    case off
    case backedUp(at: Date)
    case waitingForNetwork(entries: Int)
    /// The kill switch is on: 429 on every attempt for at least 2 hours across at least 3 tries.
    case pausedByOwner
    case signInAgain
    case notOnFamilyList(code: String)
    case dailyLimitReached
    case problem(code: String)
    case entriesNotBackedUp(count: Int, at: Date)
    /// Another device backs up this diary (open question 8): both hold the
    /// same diary, restored from the backup, and logged different entries.
    /// Backup stops so it never skips or mixes entries.
    case otherDevice

    var title: String {
        switch self {
        case .off: "Backup is off"
        case .backedUp: "Backed up"
        case .waitingForNetwork(let n): n == 1 ? "Waiting for network (1 entry)" : "Waiting for network (\(n) entries)"
        case .pausedByOwner: "Paused by the app owner"
        case .signInAgain: "Sign in again"
        case .notOnFamilyList(let code): "Not on the family list (\(code))"
        case .dailyLimitReached: "Daily limit reached"
        case .problem(let code): "Backup problem (\(code))"
        case .entriesNotBackedUp(let n, _): n == 1 ? "1 entry couldn't be backed up" : "\(n) entries couldn't be backed up"
        case .otherDevice: "Another device backs up this diary"
        }
    }
}

/// What one sync attempt ended with. The engine reports one of these; the
/// reducer turns it into the status and the next state.
nonisolated enum SyncResult: Equatable, Sendable {
    case upToDate(at: Date)
    case offline(waiting: Int)
    case throttled(at: Date, waiting: Int)
    case unauthorized
    case forbidden(code: String)
    case dailyLimit
    /// 409, or a different identity than the one bound to this diary (D7).
    case otherDiary
    /// The backup holds entries this phone doesn't have at the same `seq`.
    case otherDevice
    case failed(code: String)
}

/// The pure, unit-tested part of backup status (Epic 1b design, "Status").
nonisolated enum BackupStatusReducer {
    /// A lasting 429 means the kill switch, not a blip.
    static let pausedAfter: TimeInterval = 2 * 60 * 60
    static let pausedAfterAttempts = 3

    static func reduce(_ state: BackupState, _ result: SyncResult) -> (BackupState, BackupStatus) {
        var s = state
        if case .throttled = result {} else {
            s.throttledSince = nil
            s.throttledAttempts = 0
        }
        switch result {
        case .upToDate(let at):
            s.lastBackupAt = at
            return (s, s.stubSeqs.isEmpty ? .backedUp(at: at) : .entriesNotBackedUp(count: s.stubSeqs.count, at: at))
        case .offline(let n):
            return (s, .waitingForNetwork(entries: n))
        case .throttled(let at, let n):
            if s.throttledSince == nil { s.throttledSince = at }
            s.throttledAttempts += 1
            let lasting = at.timeIntervalSince(s.throttledSince ?? at) >= pausedAfter
                && s.throttledAttempts >= pausedAfterAttempts
            return (s, lasting ? .pausedByOwner : .waitingForNetwork(entries: n))
        case .unauthorized:
            return (s, .signInAgain)
        case .forbidden(let code):
            return (s, .notOnFamilyList(code: code))
        case .dailyLimit:
            return (s, .dailyLimitReached)
        case .otherDiary:
            return (s, .problem(code: "other_diary"))
        case .otherDevice:
            return (s, .otherDevice)
        case .failed(let code):
            return (s, .problem(code: code))
        }
    }
}
