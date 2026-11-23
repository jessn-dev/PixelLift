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
}
