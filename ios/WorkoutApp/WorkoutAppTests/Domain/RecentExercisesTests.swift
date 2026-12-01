import Foundation
import Testing
@testable import WorkoutApp

/// The Add exercise sheet's recent list (JBN-decision, 2026-12-01).
@MainActor
struct RecentExercisesTests {
    private func set(_ name: String, load: String? = nil, unit: WeightUnit = .lb, reps: Int? = nil, seconds: Int? = nil,
                     days: Double, kind: SetKind = .extra, status: SetStatus = .done) -> SetView {
        let logged = SetLogged(
            sessionId: UUID(), versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil, roundIndex: 0,
            setIndex: 0, setKind: kind, exerciseName: name, setGroupIndex: nil, techniqueKind: nil,
            performed: Performed(reps: reps, load: load, unit: unit, durationSeconds: seconds, distance: nil, rpe: nil,
                                 status: status, note: nil),
            prescriptionSnapshot: nil)
        return SetView(eventId: UUID(), logged: logged, at: Date(timeIntervalSince1970: 1_790_000_000 + days * 86_400))
    }

    @Test func mostRecentFirstWithTheLastWorkingSet() {
        let list = RecentExercises.list([
            set("Dumbbell curl", load: "25", reps: 12, days: 0),
            set("Dumbbell curl", load: "30", reps: 10, days: 7),
            set("Dumbbell curl", load: "15", reps: 15, days: 8, kind: .warmup),
            set("Plank", seconds: 45, days: 3),
            set("Pull-up", reps: 8, days: 5),
        ])
        #expect(list.map(\.name) == ["Dumbbell curl", "Pull-up", "Plank"])
        #expect(list[0].summary == "Last: 30 lb × 10", "the warm-up isn't the last working set")
        #expect(list[1].summary == "Last: 8 reps", "bodyweight")
        #expect(list[2].timed)
        #expect(list[2].summary == "Last: 45 sec")
    }

    @Test func skippedSetsDontCount() {
        let list = RecentExercises.list([set("Row", load: "100", reps: 8, days: 0, status: .skipped)])
        #expect(list.isEmpty)
    }

    @Test func filterAndCanonicalName() {
        let list = RecentExercises.list([set("Dumbbell curl", load: "30", reps: 10, days: 0),
                                         set("Barbell row", load: "135", reps: 8, days: 1)])
        #expect(RecentExercises.filter(list, query: "CURL").map(\.name) == ["Dumbbell curl"])
        #expect(RecentExercises.filter(list, query: "  ").count == 2)
        #expect(RecentExercises.canonicalName(" dumbbell CURL ", in: list) == "Dumbbell curl")
        #expect(RecentExercises.canonicalName("Hammer curl", in: list) == "Hammer curl")
    }
}
