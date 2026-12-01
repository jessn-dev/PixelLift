import Foundation
import Testing
@testable import WorkoutApp

/// Workout Complete (redesign 2026-12-01): sets, volume, time, records.
@MainActor
struct WorkoutSummaryTests {
    @Test func countsWorkingSetsAndVolumeInTheAppUnit() throws {
        let store = try makeStore()
        let session = UUID()
        let p = plannedSet(setIndex: 0)
        var sets = [setView(for: p, session: session), setView(for: p, session: session)] // 100 lb × 12 each
        sets.append(setView(for: p, kind: .warmup, session: session))
        sets.append(setView(for: p, voided: true, session: session))
        sets.append(setView(for: p, status: .skipped, session: session))
        let start = Date(timeIntervalSince1970: 1_000_000)
        let s = WorkoutSummary.compute(sessionId: session, sets: sets, startedAt: start,
                                       finishedAt: start.addingTimeInterval(45 * 60), unit: .lb, store: store)
        #expect(s.sets == 2, "warm-ups, voided and skipped sets don't count")
        #expect(abs(NSDecimalNumber(decimal: s.volume).doubleValue - 2400) < 0.001)
        #expect(s.minutes == 45)
        #expect(s.volumeText == "2400")
    }

    @Test func bigVolumesAreShortened() {
        let s = WorkoutSummary(sets: 20, volume: 12_500, unit: .lb, minutes: 45, records: [])
        #expect(s.volumeText == "12.5k")
    }
}
