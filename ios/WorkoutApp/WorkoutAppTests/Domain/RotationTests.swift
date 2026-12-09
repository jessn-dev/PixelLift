import Foundation
import Testing
@testable import WorkoutApp

struct RotationTests {
    private func started() -> Rotation {
        var r = Rotation()
        r.activate(versionId: UUID(), programId: UUID(), startDayIndex: 0, mode: .startOver)
        return r
    }

    @Test func nextFinishSkipAndWrap() {
        var r = started()
        #expect(r.next(dayCount: 3) == 0)
        #expect(r.advance(after: 0, dayCount: 3) == false)
        #expect(r.next(dayCount: 3) == 1)
        r.advance(after: 1, dayCount: 3) // skipped or finished: same rule
        #expect(r.advance(after: 2, dayCount: 3) == true)
        #expect(r.week == 2)
        #expect(r.next(dayCount: 3) == 0)
    }

    @Test func pickedDayThenContinuesFromIt() {
        var r = started()
        r.pick(2)
        #expect(r.next(dayCount: 4) == 2)
        r.advance(after: 2, dayCount: 4)
        #expect(r.next(dayCount: 4) == 3)
    }

    @Test func activateNowContinuesAtTheGivenPosition() {
        var r = started()
        r.advance(after: 0, dayCount: 5)
        r.activate(versionId: UUID(), programId: UUID(), startDayIndex: 1, mode: .now)
        #expect(r.next(dayCount: 5) == 1)
    }

    @Test func noVersionMeansNoSuggestion() {
        #expect(Rotation().next(dayCount: 3) == nil)
    }

    /// Program reset (JBN-decisions 2026-12-04, R1 A and R3 A).
    @Test func startOverStartsAtCycle1Day1() {
        var r = started()
        let version = r.activeVersionId!, program = r.programId!
        for _ in 0..<6 { r.advance(after: 0, dayCount: 3); r.advance(after: 1, dayCount: 3); r.advance(after: 2, dayCount: 3) }
        r.advance(after: 0, dayCount: 3)
        #expect(r.week == 7)
        r.activate(versionId: version, programId: program, startDayIndex: 0, mode: .startOver)
        #expect(r.week == 1)
        #expect(r.next(dayCount: 3) == 0)
    }

    @Test func nowAndScheduledKeepTheCycle() {
        var r = started()
        r.advance(after: 2, dayCount: 3)
        #expect(r.week == 2)
        r.activate(versionId: UUID(), programId: UUID(), startDayIndex: 1, mode: .now)
        #expect(r.week == 2)
        r.activate(versionId: UUID(), programId: UUID(), startDayIndex: 0, mode: .scheduled)
        #expect(r.week == 2)
    }

    /// Follow-up decision 2: a reset keeps a scheduled switch to another
    /// version pending until the restarted cycle wraps.
    @Test func aResetKeepsAScheduledSwitchPending() {
        var r = started()
        let version = r.activeVersionId!, program = r.programId!
        let next = UUID()
        r.pendingVersionId = next
        r.activate(versionId: version, programId: program, startDayIndex: 0, mode: .startOver)
        #expect(r.pendingVersionId == next)
        #expect(r.advance(after: 2, dayCount: 3) == true, "the restarted cycle wraps")
        #expect(r.hasPendingSwitch)
    }
}
