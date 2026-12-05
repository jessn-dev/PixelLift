import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// "Write a program" (JBN-decision 2026-12-04, option B): the form's rows
/// become program text the core reads with no problems.
@MainActor
struct ProgramDraftTests {
    private func exercise(_ name: String, _ reps: [String], weight: String = "", toFailure: Bool = false,
                          dropSet: Bool = false, dropSetReps: String = "") -> ProgramDraft.Exercise {
        ProgramDraft.Exercise(name: name, sets: reps.map { ProgramDraft.WorkSet(reps: $0) }, weight: weight,
                              toFailure: toFailure, dropSet: dropSet, dropSetReps: dropSetReps)
    }

    private var sample: ProgramDraft {
        ProgramDraft(name: "My Plan", unit: .kg, days: [
            ProgramDraft.Day(title: "Upper A", exercises: [
                exercise("Bench press", ["5", "5", "5"], weight: "100"),
                exercise("Barbell row", ["12", "10", "8", "6"]),
                exercise("Push-up", ["10", "10"], toFailure: true),
                exercise("Triceps pushdown", ["12", "10", "8"], dropSet: true, dropSetReps: "15"),
            ]),
            ProgramDraft.Day(exercises: [
                exercise("Back squat", ["8-10", "8-10", "8-10"], weight: "62,5"),
                exercise("Plank", ["30 sec", "30 sec"]),
                exercise("  ", ["5"]),
            ]),
            ProgramDraft.Day(title: "Empty"),
        ])
    }

    @Test func rowsBecomeProgramText() {
        #expect(sample.text() == """
        Day 1 - Upper A
        Bench press - 3 x 5 @ 100 kg
        Barbell row - 4sets 12,10,8,6
        Push-up - 2 sets to failure
        Triceps pushdown - 3sets 12,10,8 + 1 dropset 15

        Day 2
        Back squat - 3 x 8-10 @ 62.5 kg
        Plank - 2 x 30 sec
        """)
        #expect(sample.fileName == "My Plan.txt")
    }

    /// Every line the form writes reads cleanly in the core, as one program
    /// with two days and six exercises.
    @Test func theCoreReadsEveryLine() async throws {
        let text = sample.text()
        let draft = try await CoreBridge.parseText(text, sourceBytes: Data(text.utf8), fileName: sample.fileName,
                                                   source: .text)
        let rows = draft.rows.filter { $0.kind == .exercise }
        #expect(rows.map(\.exerciseText) == ["Bench press", "Barbell row", "Push-up", "Triceps pushdown",
                                             "Back squat", "Plank"])
        #expect(rows.allSatisfy { $0.status == .ok }, "\(rows.map { ($0.exerciseText, $0.status) })")
        #expect(draft.program.weeks[0].days.count == 2)
    }

    @Test func theFormShowsHowTheCoreReadsEachExercise() {
        let ok = ExerciseWriterView.read(exercise("Bench press", ["5", "5", "5"], weight: "100"), unit: .lb)
        #expect(ok.error == nil)
        #expect(!ok.summary.isEmpty)
        #expect(ExerciseWriterView.read(exercise("Bench press", ["5", ""]), unit: .kg).error
            == "Add reps or a time to every set.")
        #expect(ExerciseWriterView.read(exercise("Bench press", ["", ""], toFailure: true), unit: .kg).error == nil,
                "to failure needs no reps")
        #expect(ExerciseWriterView.read(exercise("Bench press", ["five"]), unit: .kg).error != nil)
    }

    @Test func nextNeedsANameAndAnExercise() {
        #expect(ProgramDraft().missing == "Name the program.")
        #expect(ProgramDraft(name: "Plan").missing == "Add an exercise.")
        #expect(ProgramDraft(name: "Plan", days: [ProgramDraft.Day(exercises: [exercise("", ["5"])])]).missing
            == "Add an exercise.")
        #expect(sample.missing == nil)
    }

    @Test func theDraftIsKeptUntilCleared() {
        let name = "writer-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(ProgramDraft.load(defaults: defaults).isEmpty)
        let draft = sample
        draft.save(defaults: defaults)
        #expect(ProgramDraft.load(defaults: defaults) == draft)
        ProgramDraft.clear(defaults: defaults)
        #expect(ProgramDraft.load(defaults: defaults).isEmpty)
        #expect(!draft.isEmpty)
        #expect(ProgramDraft(days: [ProgramDraft.Day(title: "Upper A")]).isEmpty == false)
    }
}
