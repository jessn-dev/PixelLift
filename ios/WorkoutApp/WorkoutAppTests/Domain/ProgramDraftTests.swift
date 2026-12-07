import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// "Write a program" (JBN-decision 2026-12-04, option B): the form's rows
/// become program text the core reads with no problems.
@MainActor
struct ProgramDraftTests {
    /// `weight` goes on every set; `weights` gives each set its own.
    private func exercise(_ name: String, _ reps: [String], weight: String = "", weights: [String]? = nil,
                          toFailure: Bool = false, dropSet: Bool = false,
                          dropSetReps: String = "") -> ProgramDraft.Exercise {
        let w = weights ?? Array(repeating: weight, count: reps.count)
        return ProgramDraft.Exercise(name: name,
                                     sets: zip(reps, w).map { ProgramDraft.WorkSet(reps: $0, weight: $1) },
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
                exercise("Deadlift", ["5", "5", "5"], weights: ["140", "150", "160"]),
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
        Deadlift - 3 x 5 @ 140, 150, 160 kg
        """)
        #expect(sample.fileName == "My Plan.txt")
    }

    /// Every line the form writes reads cleanly in the core, as one program
    /// with two days and seven exercises.
    @Test func theCoreReadsEveryLine() async throws {
        let text = sample.text()
        let draft = try await CoreBridge.parseText(text, sourceBytes: Data(text.utf8), fileName: sample.fileName,
                                                   source: .text)
        let rows = draft.rows.filter { $0.kind == .exercise }
        #expect(rows.map(\.exerciseText) == ["Bench press", "Barbell row", "Push-up", "Triceps pushdown",
                                             "Back squat", "Plank", "Deadlift"])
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

/// A weight per set (JBN-decision 2026-12-06, option A).
@MainActor
struct ProgramDraftWeightTests {
    private func sets(_ pairs: [(String, String)]) -> ProgramDraft.Exercise {
        ProgramDraft.Exercise(name: "Bench press", sets: pairs.map { ProgramDraft.WorkSet(reps: $0.0, weight: $0.1) })
    }

    @Test func differentWeightsWriteAList() {
        #expect(ProgramDraft.prescription(sets([("8", "60"), ("6", "70"), ("4", "80,5")]), unit: .kg)
            == "3sets 8,6,4 @ 60, 70, 80.5 kg")
        #expect(ProgramDraft.prescription(sets([("5", "100"), ("5", "100")]), unit: .lb) == "2 x 5 @ 100 lb")
        #expect(ProgramDraft.prescription(sets([("5", ""), ("5", "")]), unit: .kg) == "2 x 5")
    }

    @Test func theCoreGivesEachSetItsWeight() throws {
        let p = try previewPrescription(text: ProgramDraft.prescription(sets([("5", "100"), ("5", "105")]), unit: .kg))
        #expect(p.warnings.isEmpty)
        let ok = ExerciseWriterView.read(sets([("8", "60"), ("6", "70"), ("4", "80")]), unit: .kg)
        #expect(ok.error == nil)
    }

    @Test func someSetsWithoutAWeightAreAProblem() {
        #expect(ExerciseWriterView.read(sets([("5", "100"), ("5", "")]), unit: .kg).error
            == "Add a weight to every set, or leave them all empty.")
    }

    /// Build 17 saved one weight for the whole exercise.
    @Test func aBuild17DraftMovesItsWeightToEverySet() throws {
        let id = UUID()
        let json = """
        {"id":"\(id)","name":"Squat","weight":"100","toFailure":false,"dropSet":false,"dropSetReps":"",
         "sets":[{"id":"\(UUID())","reps":"5"},{"id":"\(UUID())","reps":"5"}]}
        """
        let exercise = try JSONDecoder().decode(ProgramDraft.Exercise.self, from: Data(json.utf8))
        #expect(exercise.id == id)
        #expect(exercise.sets.map(\.weight) == ["100", "100"])
        #expect(ProgramDraft.prescription(exercise, unit: .kg) == "2 x 5 @ 100 kg")
        let again = try JSONDecoder().decode(ProgramDraft.Exercise.self, from: JSONEncoder().encode(exercise))
        #expect(again == exercise)
    }
}
