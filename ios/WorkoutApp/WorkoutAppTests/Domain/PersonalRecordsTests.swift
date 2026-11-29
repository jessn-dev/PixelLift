import Foundation
import Testing
@testable import WorkoutApp

/// Personal Records v0 (`docs/designs/personal_records_v0.md`, §4 and AC 1-12).
@MainActor
struct PersonalRecordsTests {
    private let day = TimeInterval(86_400)

    /// A logged set of `name` in session `session`, `daysIn` days after a
    /// fixed start.
    private func set(_ session: UUID, daysIn: Double, load: String?, reps: Int?, unit: WeightUnit = .kg,
                     name: String = "Squat", kind: SetKind = .prescribed, status: SetStatus = .done,
                     voided: Bool = false) -> SetView {
        let logged = SetLogged(
            sessionId: session, versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil, roundIndex: 0,
            setIndex: 0, setKind: kind, exerciseName: name, setGroupIndex: nil, techniqueKind: nil,
            performed: Performed(reps: reps, load: load, unit: unit, durationSeconds: nil, distance: nil, rpe: nil,
                                 status: status, note: nil),
            prescriptionSnapshot: nil)
        let v = SetView(eventId: UUID(), logged: logged, at: Date(timeIntervalSince1970: 1_790_000_000 + daysIn * day))
        v.voided = voided
        return v
    }

    @Test func theFirstSessionIsTheReference() {
        let s1 = UUID()
        let summary = PersonalRecords.summary(exercise: "Squat", sets: [
            set(s1, daysIn: 0, load: "100", reps: 5), set(s1, daysIn: 0.01, load: "105", reps: 3),
        ])
        #expect(summary.records.isEmpty, "AC 6: the first session is not a record")
        #expect(summary.bestWeightIsReference)
        #expect(summary.bestWeight?.weight.storageString == "105")
    }

    @Test func weightRecordsNeedMoreThanHalfAKilo() {
        let s1 = UUID()
        func records(_ load: String, _ unit: WeightUnit = .kg) -> [PersonalRecords.Kind] {
            PersonalRecords.summary(exercise: "Squat", sets: [
                set(s1, daysIn: 0, load: "100", reps: 5),
                set(UUID(), daysIn: 7, load: load, reps: 3, unit: unit),
            ]).records.map(\.kind)
        }
        #expect(records("100.5").isEmpty, "exactly 0.5 kg doesn't qualify")
        #expect(records("100.3").isEmpty)
        #expect(records("100.6") == [.weight])
        #expect(records("220.5", .lb).isEmpty, "220.5 lb is 100.02 kg: no phantom record (AC 12)")
        #expect(records("225", .lb) == [.weight], "225 lb is 102.06 kg")
    }

    @Test func repRecordsCompareAtTheSameLoadWithinHalfAKilo() {
        let s1 = UUID()
        let summary = PersonalRecords.summary(exercise: "Squat", sets: [
            set(s1, daysIn: 0, load: "80", reps: 8),
            set(UUID(), daysIn: 7, load: "80", reps: 9),
            set(UUID(), daysIn: 14, load: "176.5", reps: 10, unit: .lb), // 80.06 kg
        ])
        #expect(summary.records.map(\.kind) == [.reps, .reps], "newest first")
        #expect(summary.records.last?.previous.reps == 8)
        #expect(summary.records.first?.previous.reps == 9, "AC 5: kg and lb compared after normalizing")
    }

    @Test func weightAndRepRecordsAreIndependent() {
        let summary = PersonalRecords.summary(exercise: "Squat", sets: [
            set(UUID(), daysIn: 0, load: "100", reps: 5),
            set(UUID(), daysIn: 7, load: "110", reps: 3),
        ])
        #expect(summary.records.map(\.kind) == [.weight], "AC 3: heavier with fewer reps is a weight record only")
    }

    @Test func onlyEligibleSetsCount() {
        let s1 = UUID()
        let later = UUID()
        let summary = PersonalRecords.summary(exercise: "Squat", sets: [
            set(s1, daysIn: 0, load: "100", reps: 5),
            set(later, daysIn: 7, load: "150", reps: 5, kind: .warmup),
            set(later, daysIn: 7, load: "150", reps: 5, voided: true),
            set(later, daysIn: 7, load: "150", reps: nil, status: .skipped),
            set(later, daysIn: 7, load: nil, reps: 20),
            set(later, daysIn: 7, load: "150", reps: 5, name: "Front squat"),
        ])
        #expect(summary.records.isEmpty, "AC 1 and 7: warm-ups, voided, skipped, blank weight and other names don't count")
        #expect(summary.bestWeight?.weight.storageString == "100")
    }
}
