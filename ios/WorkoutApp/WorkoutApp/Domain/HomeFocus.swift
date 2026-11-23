import Foundation

/// Which card Home shows first (glance pass §5, decisions D3, E4).
enum HomeFocus: Equatable {
    case active(title: String, cycle: Int?, dayNumber: Int?, done: Int, total: Int)
    case activeFree
    case completedToday(title: String, done: Int, total: Int, skipped: Int)
    case next
    case noProgram

    /// `dayStart` and `nextDayStart` bound "today" (`[dayStart, nextDayStart)`,
    /// applied to `startedAt`), computed by the caller with the same calendar
    /// as `WeekStats`. A session that crosses midnight belongs to the day it
    /// started.
    static func compute(openSession: SessionView?, latestFinishedProgramSession: SessionView?,
                        dayStart: Date, nextDayStart: Date,
                        progress: (SessionView) -> (done: Int, skipped: Int, total: Int),
                        hasActiveVersion: Bool) -> HomeFocus {
        if let s = openSession {
            if s.isFree { return .activeFree }
            let p = progress(s)
            return .active(title: DayLabel.title(s.dayLabel ?? "Workout"), cycle: s.week,
                           dayNumber: s.dayIndex.map { $0 + 1 }, done: p.done, total: p.total)
        }
        if let s = latestFinishedProgramSession, !s.isFree, s.finishedAt != nil,
           s.startedAt >= dayStart, s.startedAt < nextDayStart {
            let p = progress(s)
            return .completedToday(title: DayLabel.title(s.dayLabel ?? "Workout"), done: p.done, total: p.total,
                                   skipped: p.skipped)
        }
        return hasActiveVersion ? .next : .noProgram
    }
}
