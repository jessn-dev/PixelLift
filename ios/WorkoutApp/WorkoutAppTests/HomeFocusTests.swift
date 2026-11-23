import Foundation
import Testing
@testable import WorkoutApp

/// Glance pass item 24.
@MainActor
struct HomeFocusTests {
    private let dayStart = Date(timeIntervalSince1970: 1_795_000_000)
    private var nextDayStart: Date { dayStart.addingTimeInterval(86_400) }

    private func session(dayIndex: Int? = 0, label: String? = "Monday · Full Body A", started: Date,
                         finished: Date? = nil) -> SessionView {
        let s = SessionView(sessionId: UUID(), versionId: UUID(), dayIndex: dayIndex, week: 3, dayLabel: label,
                            startedAt: started)
        s.finishedAt = finished
        return s
    }

    private func focus(open: SessionView? = nil, finished: SessionView? = nil, hasVersion: Bool = true) -> HomeFocus {
        HomeFocus.compute(openSession: open, latestFinishedProgramSession: finished, dayStart: dayStart,
                          nextDayStart: nextDayStart, progress: { _ in (19, 1, 20) }, hasActiveVersion: hasVersion)
    }

    @Test func openProgramSessionBeatsFinishedOne() {
        let open = session(started: dayStart.addingTimeInterval(3600))
        let done = session(started: dayStart.addingTimeInterval(60), finished: dayStart.addingTimeInterval(1800))
        #expect(focus(open: open, finished: done)
            == .active(title: "Full Body A", cycle: 3, dayNumber: 1, done: 19, total: 20))
    }

    @Test func openFreeSession() {
        #expect(focus(open: session(dayIndex: nil, label: nil, started: dayStart)) == .activeFree)
    }

    @Test func completedTodayWithSkips() {
        let done = session(started: dayStart.addingTimeInterval(60), finished: dayStart.addingTimeInterval(1800))
        #expect(focus(finished: done) == .completedToday(title: "Full Body A", done: 19, total: 20, skipped: 1))
    }

    @Test func sessionCrossingMidnightBelongsToItsStartDay() {
        let lateStart = dayStart.addingTimeInterval(-1800) // 23:30 the day before
        let done = session(started: lateStart, finished: dayStart.addingTimeInterval(1200))
        #expect(focus(finished: done) == .next)
        let atBoundary = session(started: nextDayStart, finished: nextDayStart.addingTimeInterval(600))
        #expect(focus(finished: atBoundary) == .next)
    }

    @Test func nextAndNoProgram() {
        #expect(focus() == .next)
        #expect(focus(hasVersion: false) == .noProgram)
    }

    @Test func dayLabelTitle() {
        #expect(DayLabel.title("Wednesday · Full Body B") == "Full Body B")
        #expect(DayLabel.title("monday: Push") == "Push")
        #expect(DayLabel.title("Friday - Legs") == "Legs")
        #expect(DayLabel.title("Day A") == "Day A")
        #expect(DayLabel.title("Full Body A") == "Full Body A")
        #expect(DayLabel.title("Mondays are hard") == "Mondays are hard")
    }
}
