import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Effort-Aware v0 (`docs/designs/effort_aware_set_suggestions.md`): optional
/// RPE is held in the draft, saved with the set, read back from the diary, and
/// kept through a correction.
struct EffortDraftTests {
    @Test func rpeIsOptionalAndTogglesOff() {
        var book = DraftBook()
        #expect(book.rpe(for: "set1") == nil, "skipping RPE costs no tap")
        book.toggleRPE(key: "set1", value: 8)
        #expect(book.rpe(for: "set1") == 8)
        book.toggleRPE(key: "set1", value: 9)
        #expect(book.rpe(for: "set1") == 9)
        book.toggleRPE(key: "set1", value: 9)
        #expect(book.rpe(for: "set1") == nil, "tapping the chosen chip clears it")
    }

    @Test func commitClearsRPEForPrescribedSetsOnly() {
        var book = DraftBook()
        book.toggleRPE(key: "set1", value: 8)
        book.commit(key: "set1", kind: .warmup)
        #expect(book.rpe(for: "set1") == 8, "the planned set is still to come")
        book.commit(key: "set1", kind: .prescribed)
        #expect(book.rpe(for: "set1") == nil)
    }

    /// v1 §6: Pain is a per-set toggle, cleared when the set is logged.
    @Test func painTogglesAndClearsOnCommit() {
        var book = DraftBook()
        book.togglePain(key: "set1")
        #expect(book.hasPain("set1") && book.hasDraft(key: "set1"))
        book.commit(key: "set1", kind: .prescribed)
        #expect(!book.hasPain("set1"))
        book.restore(key: "set2", weight: "100", reps: "8", rpe: 8, pain: true)
        #expect(book.hasPain("set2"))
    }

    /// v1 §7: the new fields are optional and left out when empty, so
    /// existing payloads (and older builds) are unaffected.
    @Test func emptyV1FieldsAreNotEncoded() throws {
        let p = Performed(reps: 8, load: "135", unit: .lb, durationSeconds: nil, distance: nil, rpe: "8",
                          status: .done, note: nil)
        let json = String(decoding: try JSONEncoder().encode(p), as: UTF8.self)
        #expect(!json.contains("pain"))
        var flagged = p
        flagged.pain = true
        #expect(String(decoding: try JSONEncoder().encode(flagged), as: UTF8.self).contains("\"pain\":true"))
        let old = try JSONDecoder().decode(Performed.self, from: Data(json.utf8))
        #expect(old.pain == nil, "an older payload decodes with no pain flag")
    }

    @Test func undoRestoresTheRPE() {
        var book = DraftBook()
        book.restore(key: "set2", weight: "100", reps: "12", rpe: 9)
        #expect(book.rpe(for: "set2") == 9)
        #expect(book.hasDraft(key: "set2"))
    }

    /// Reps-left wording (JBN-decision, 2026-11-29): the lifter sees reps left, the
    /// diary keeps RPE = 10 - reps left.
    @Test func repsLeftWording() {
        #expect(RepsLeft.choices.map(\.label) == ["0", "1", "2", "3", "4+"])
        #expect(RepsLeft.choices.map(\.rpe) == [10, 9, 8, 7, 6])
        #expect(RepsLeft.text(rpe: 10) == "0 reps left")
        #expect(RepsLeft.text(rpe: 9) == "1 rep left")
        #expect(RepsLeft.text(rpe: 8) == "2 reps left")
        #expect(RepsLeft.text(rpe: 6) == "4+ reps left")
        #expect(RepsLeft.identifier("4+") == "repsLeft4plus")
    }

    @Test func targetText() {
        #expect(RepsLeft.target(Qty(lo: 8, hi: 8)) == "Aim: about 2 reps left")
        #expect(RepsLeft.target(Qty(lo: 7, hi: 8)) == "Aim: 2–3 reps left")
        #expect(RepsLeft.target(Qty(lo: 9, hi: 10)) == "Aim: 0–1 rep left")
    }
}

@MainActor
struct EffortDiaryTests {
    private func logged(_ store: EventStore, session: UUID, rpe: String?) throws -> UUID {
        try store.append(.setLogged(SetLogged(
            sessionId: session, versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil, roundIndex: 0,
            setIndex: 0, setKind: .prescribed, exerciseName: "Squat", setGroupIndex: nil, techniqueKind: nil,
            performed: Performed(reps: 5, load: "100", unit: .kg, durationSeconds: nil, distance: nil, rpe: rpe,
                                 status: .done, note: nil),
            prescriptionSnapshot: nil)))
        return try #require(store.sets(in: session).last?.eventId)
    }

    @Test func rpeIsReadFromTheDiary() throws {
        let store = try makeStore()
        let session = UUID()
        let withRPE = try logged(store, session: session, rpe: "8")
        let without = try logged(store, session: session, rpe: nil)
        let rpe = try store.rpe(for: [withRPE, without])
        #expect(rpe == [withRPE: 8])
    }

    @Test func theLatestCorrectionWins() throws {
        let store = try makeStore()
        let id = try logged(store, session: UUID(), rpe: "8")
        try store.append(.setCorrected(SetCorrected(targetEventId: id, performed: Performed(
            reps: 6, load: "100", unit: .kg, durationSeconds: nil, distance: nil, rpe: "9", status: .done, note: nil))))
        #expect(try store.rpe(for: [id]) == [id: 9])
        try store.append(.setCorrected(SetCorrected(targetEventId: id, performed: Performed(
            reps: 6, load: "100", unit: .kg, durationSeconds: nil, distance: nil, rpe: nil, status: .done, note: nil))))
        #expect(try store.rpe(for: [id]).isEmpty, "a correction can clear it")
    }
}
