import Foundation
import Testing
import WorkoutCore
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

    /// The active program's exercises: each once, in program order, with the
    /// day and target; names already under Recent are left out.
    @Test func programExercisesInOrderWithoutRecentOnes() async throws {
        let text = """
        Day 1 - Upper
        Bench press - 3 x 5-8
        Plank - 3 x 30 sec

        Day 2 - Lower
        Back squat - 3 x 5
        bench press - 2 x 10
        """
        let draft = try await CoreBridge.parseText(text, sourceBytes: Data(text.utf8), fileName: "p.txt", source: .text)
        let built = try await CoreBridge.build(draftJson: draft.draftJson, rows: CoreBridge.rowTexts(draft))
        let program = try CoreBridge.program(json: built.programJson)

        let all = ProgramExercises.list(program: program, dayLabels: built.dayLabels)
        #expect(all.map(\.name) == ["Bench press", "Plank", "Back squat"], "each name once, case ignored")
        #expect(all[0].summary.hasPrefix("Day 1 – "))
        #expect(all[0].summary.contains("Target 5–8 reps"))
        #expect(all[1].timed)
        #expect(!all[2].timed)

        let recent = RecentExercises.list([set("BENCH PRESS", load: "135", reps: 5, days: 0)])
        let rest = ProgramExercises.list(program: program, dayLabels: built.dayLabels, excluding: recent)
        #expect(rest.map(\.name) == ["Plank", "Back squat"], "Recent already shows bench press")

        #expect(ProgramExercises.filter(all, query: "SQU").map(\.name) == ["Back squat"])
        #expect(RecentExercises.canonicalName("back SQUAT", in: [], program: all) == "Back squat")
        #expect(RecentExercises.canonicalName("Face pull", in: [], program: all) == "Face pull", "any other name is kept")
    }
}
