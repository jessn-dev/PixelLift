import Foundation

/// Next-day logic as pure functions (design entry #54). The calendar weekday
/// is never used; free sessions never reach this code (A7).
nonisolated struct Rotation: Equatable, Sendable {
    var activeVersionId: UUID?
    var programId: UUID?
    var lastPosition: Int = -1
    var week: Int = 1
    var pendingVersionId: UUID?
    var pickedDayIndex: Int?

    /// The suggested day for the next session.
    func next(dayCount: Int) -> Int? {
        guard dayCount > 0, activeVersionId != nil else { return nil }
        if let picked = pickedDayIndex { return picked }
        return (lastPosition + 1) % dayCount
    }

    /// After a day is finished or skipped. Returns true if the rotation
    /// wrapped past the last day (the week counter went up).
    @discardableResult
    mutating func advance(after dayIndex: Int, dayCount: Int) -> Bool {
        lastPosition = dayIndex
        pickedDayIndex = nil
        if dayCount > 0, dayIndex >= dayCount - 1 {
            week += 1
            return true
        }
        return false
    }

    mutating func pick(_ dayIndex: Int) {
        pickedDayIndex = dayIndex
    }

    /// Activates a version. `startDayIndex` is where the next session starts.
    /// `startOver` also starts the cycle count again at 1 (program reset,
    /// JBN-decision 2026-12-04, R1 A and R3 A); `now` and `scheduled` keep it.
    /// A pending switch to another version stays pending (follow-up
    /// decision 2).
    mutating func activate(versionId: UUID, programId: UUID, startDayIndex: Int, mode: ActivationMode) {
        activeVersionId = versionId
        self.programId = programId
        pickedDayIndex = nil
        switch mode {
        case .now:
            lastPosition = startDayIndex - 1
        case .startOver:
            lastPosition = -1
            week = 1
        case .scheduled:
            lastPosition = -1
        }
        if mode == .scheduled || pendingVersionId == versionId {
            pendingVersionId = nil
        }
    }

    /// True when a wrap should activate the scheduled version.
    var hasPendingSwitch: Bool { pendingVersionId != nil }
}
