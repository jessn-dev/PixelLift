import Foundation

/// An Undo correction in progress (glance pass §3, decision E1), worked out
/// from the diary so it survives a relaunch. Pure: the store queries
/// (`EventStore.sessionVoids`, `newestSetLoggedSeq`) feed it.
nonisolated enum UndoHold {
    typealias VoidRecord = (seq: Int, id: UUID, reason: String?, target: UUID)

    /// The newest void of the session decides. A hold exists when that void is
    /// newer than the session's newest `SetLogged`, is an Undo, targets a
    /// prescribed set, and that planned set is not covered.
    static func find(newestLoggedSeq: Int?, voids: [VoidRecord],
                     targetKind: (UUID) -> SetKind?,
                     targetPlanned: (UUID) -> PlannedSet?,
                     isCovered: (PlannedSet) -> Bool) -> (planned: PlannedSet, voidId: UUID, targetId: UUID)? {
        guard let newest = voids.max(by: { $0.seq < $1.seq }),
              newest.seq > (newestLoggedSeq ?? Int.min),
              newest.reason == VoidReason.undo.rawValue,
              targetKind(newest.target) == .prescribed,
              let planned = targetPlanned(newest.target),
              !isCovered(planned)
        else { return nil }
        return (planned, newest.id, newest.target)
    }

    /// The Last logged line is hidden while any Undo void is newer than the
    /// session's newest `SetLogged`, so Undo only reaches the set just saved.
    /// A later History void does not bring the line back; only a new log does.
    static func hidesLastLogged(newestLoggedSeq: Int?, voids: [VoidRecord]) -> Bool {
        voids.contains { $0.reason == VoidReason.undo.rawValue && $0.seq > (newestLoggedSeq ?? Int.min) }
    }
}
