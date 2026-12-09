import Foundation
import SwiftData
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Warm-up sets in programs (JBN-decisions 2026-12-07, W1 to W5) and the
/// three implementation requirements: identity, matching by exercise and
/// warm-up position, and edits that never touch logged warm-ups.
@MainActor
struct WarmUpTests {
    private let text = "Day 1\nSquat - warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg\n"

    private func plan() async throws -> [PlannedSet] {
        let draft = try await CoreBridge.parseText(text, sourceBytes: Data(text.utf8), fileName: "w.txt", source: .text)
        return SetSequence.plan(program: draft.program, dayIndex: 0)
    }

    /// A logged set for `p`; a menu warm-up has no group index.
    private func logged(_ p: PlannedSet, kind: SetKind, menu: Bool = false, load: String = "60",
                        session: UUID = UUID(), status: SetStatus = .done) -> SetLogged {
        SetLogged(sessionId: session, versionId: nil, dayIndex: 0, slotRef: p.slotRef, memberIndex: p.memberIndex,
                  roundIndex: p.roundIndex, setIndex: p.setIndex, setKind: kind, exerciseName: p.exerciseName,
                  setGroupIndex: menu ? nil : p.setGroupIndex, techniqueKind: nil,
                  performed: Performed(reps: 5, load: status == .done ? load : nil, unit: .kg, durationSeconds: nil,
                                       distance: nil, rpe: nil, status: status, note: nil),
                  prescriptionSnapshot: nil)
    }

    @Test func warmUpsComeFirstAndKeepWorkingSetNumbers() async throws {
        let plan = try await plan()
        #expect(plan.map(\.isWarmUp) == [true, true, false, false, false])
        #expect(plan.map(\.setIndex) == [0, 1, 0, 1, 2])
        #expect(plan.map(\.positionText) == ["Warm-up 1 of 2", "Warm-up 2 of 2", "Set 1 of 3", "Set 2 of 3", "Set 3 of 3"])
        #expect(Set(plan.map(\.id)).count == 5, "warm-up ids don't collide with working set ids")
        #expect(plan[0].programLoad?.lo == 60)
        #expect(plan[2].programLoad?.lo == 100)
        #expect(plan[0].targetText == "Warm-up · Target 5 reps")
    }

    /// Requirement 1: a planned warm-up covers only its warm-up position; a
    /// menu warm-up covers nothing; warm-ups never count toward progress.
    @Test func warmUpsStayApartFromWorkingSets() async throws {
        let plan = try await plan()
        let warm0 = plan[0], work0 = plan[2]
        let planned = SetView(eventId: UUID(), logged: logged(warm0, kind: .warmup), at: Date())
        let menu = SetView(eventId: UUID(), logged: logged(warm0, kind: .warmup, menu: true), at: Date())
        #expect(SetSequence.isLogged(warm0, in: [planned]))
        #expect(!SetSequence.isLogged(work0, in: [planned]), "a warm-up never covers a working set")
        #expect(!SetSequence.isLogged(warm0, in: [menu]), "a menu warm-up never takes a planned position")
        #expect(SetSequence.isPlannedWarmUp(planned) && !SetSequence.isPlannedWarmUp(menu))
        #expect(!SetProgress.isWorking(planned))
        let progress = SetProgress.progress(plan: plan, logged: [planned])
        #expect(progress.total == 3 && progress.done == 0)
        #expect(SetProgress.workingCount(plan) == 3, "History and the week rings count working sets only")
        #expect(SetSequence.nowAndNext(plan, logged: [planned]).now == plan[1])
        #expect(!SetProgress.shouldWrite(warm0, kind: .warmup, logged: [planned]), "no double log")
    }

    /// Requirement 2: the weight comes from the last planned warm-up of the
    /// exercise at the same position, never a working set or a menu warm-up.
    @Test func lastWarmUpIsMatchedByPosition() async throws {
        let plan = try await plan()
        let store = try makeStore()
        let earlier = UUID(), today = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: earlier, versionId: nil, dayIndex: nil, week: nil)))
        try store.append(.setLogged(logged(plan[0], kind: .warmup, load: "70", session: earlier)))
        try store.append(.setLogged(logged(plan[1], kind: .warmup, load: "90", session: earlier)))
        try store.append(.setLogged(logged(plan[0], kind: .warmup, menu: true, load: "40", session: earlier)))
        try store.append(.setLogged(logged(plan[2], kind: .prescribed, load: "120", session: earlier)))

        let first = try store.lastPlannedWarmUp(exercise: "Squat", position: 0, excluding: today)
        let second = try store.lastPlannedWarmUp(exercise: "Squat", position: 1, excluding: today)
        #expect(first?.load == "70")
        #expect(second?.load == "90")
        #expect(try store.lastPlannedWarmUp(exercise: "Squat", position: 2, excluding: today) == nil)
        #expect(try store.lastPlannedWarmUp(exercise: "Squat", position: 0, excluding: earlier) == nil)
        #expect(try store.lastTime(exercise: "Squat", setIndex: 0, excluding: today)?.load == "120",
                "working sets still read working sets only")
    }

    /// A skipped set lifted nothing: last time's weight comes from the newest
    /// done set (a skip in between blanked it), and a skipped warm-up finds
    /// its own planned warm-up for Correct, not the working set at its index.
    @Test func skippedSetsNeverStandInForDoneOnes() async throws {
        let plan = try await plan()
        let store = try makeStore()
        let first = UUID(), second = UUID(), today = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: first, versionId: nil, dayIndex: nil, week: nil)))
        try store.append(.setLogged(logged(plan[2], kind: .prescribed, load: "100", session: first)))
        try store.append(.sessionStarted(SessionStarted(sessionId: second, versionId: nil, dayIndex: nil, week: nil)))
        try store.append(.setLogged(logged(plan[2], kind: .prescribed, session: second, status: .skipped)))
        #expect(try store.lastTime(exercise: "Squat", setIndex: 0, excluding: today)?.load == "100")

        let slot = plan[0].slotRef
        #expect(SetProgress.planned(for: slot, setIndex: 0, warmUp: true, in: plan) == plan[0])
        #expect(SetProgress.planned(for: slot, setIndex: 0, in: plan) == plan[2])
    }

    /// Requirement 3: a correction keeps the warm-up a planned warm-up, and a
    /// new program version leaves logged warm-ups as they were.
    @Test func editsNeverChangeLoggedWarmUps() async throws {
        let plan = try await plan()
        let store = try makeStore()
        let version = UUID(), program = UUID(), session = UUID()
        try store.append(programEvents(programId: program, versionId: version))
        try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: version, dayIndex: 0, week: 1)))
        try store.append(.setLogged(logged(plan[0], kind: .warmup, session: session)))
        let id = try #require(try store.allEvents().last?.id)
        try store.append(.setCorrected(SetCorrected(targetEventId: id, performed: Performed(
            reps: 6, load: "62.5", unit: .kg, durationSeconds: nil, distance: nil, rpe: nil, status: .done, note: nil))))
        try store.append(programEvents(programId: program, versionId: UUID(), versionNo: 2))
        for _ in 0..<2 {
            let s = try #require(try store.setView(eventId: id))
            #expect(s.kind == .warmup && s.setGroupIndex == 0 && s.load == "62.5" && s.reps == 6)
            #expect(SetSequence.isPlannedWarmUp(s))
            try store.rebuild()
        }
    }

    @Test func theFormWritesWarmUpsFirst() async throws {
        let exercise = ProgramDraft.Exercise(
            name: "Squat",
            warmUps: [ProgramDraft.WorkSet(reps: "5", weight: "40"), ProgramDraft.WorkSet(reps: "5", weight: "60"),
                      ProgramDraft.WorkSet(reps: "", weight: "")],
            sets: [ProgramDraft.WorkSet(reps: "5", weight: "100"), ProgramDraft.WorkSet(reps: "5", weight: "100")])
        let line = ProgramDraft.prescription(exercise, unit: .kg)
        #expect(line == "warm-up 2 x 5 @ 40, 60 kg, then 2 x 5 @ 100 kg", "an empty row writes nothing")
        #expect(ExerciseWriterView.read(exercise, unit: .kg).error == nil)
        let p = try previewPrescription(text: line)
        #expect(p.warnings.isEmpty)

        var missing = exercise
        missing.warmUps[1].weight = ""
        #expect(ExerciseWriterView.read(missing, unit: .kg).error
            == "Add a weight to every set, or leave them all empty.")
    }
}
