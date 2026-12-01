import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Estimated 1RM, featured lifts, templates and program switching
/// (author's decisions, 2026-12-01).
@MainActor
struct StrengthTests {
    private func set(_ session: UUID, _ name: String, load: String, reps: Int, days: Double,
                     kind: SetKind = .prescribed, status: SetStatus = .done) -> SetView {
        let logged = SetLogged(
            sessionId: session, versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil, roundIndex: 0,
            setIndex: 0, setKind: kind, exerciseName: name, setGroupIndex: nil, techniqueKind: nil,
            performed: Performed(reps: reps, load: load, unit: .lb, durationSeconds: nil, distance: nil, rpe: nil,
                                 status: status, note: nil),
            prescriptionSnapshot: nil)
        return SetView(eventId: UUID(), logged: logged, at: Date(timeIntervalSince1970: 1_790_000_000 + days * 86_400))
    }

    @Test func epleyMatchesTheFormula() {
        #expect(Strength.epley(kilograms: 100, reps: 1) == 100, "one rep is the weight")
        #expect(Strength.epley(kilograms: 100, reps: 5) == Decimal(string: "116.6666666666666666666666666666666666")! ||
                abs(NSDecimalNumber(decimal: Strength.epley(kilograms: 100, reps: 5)).doubleValue - 116.667) < 0.001)
    }

    @Test func onlyQualifyingSetsCount() {
        let s = UUID()
        #expect(Strength.qualifies(set(s, "Bench", load: "135", reps: 5, days: 0)) != nil)
        #expect(Strength.qualifies(set(s, "Bench", load: "95", reps: 5, days: 0, kind: .warmup)) == nil)
        #expect(Strength.qualifies(set(s, "Bench", load: "135", reps: 15, days: 0)) == nil, "over 12 reps")
        #expect(Strength.qualifies(set(s, "Bench", load: "0", reps: 5, days: 0)) == nil)
        #expect(Strength.qualifies(set(s, "Bench", load: "135", reps: 5, days: 0, status: .skipped)) == nil)
    }

    @Test func historyKeepsEachSessionsBestAndTheChange() {
        let a = UUID(), b = UUID()
        let sets = [
            set(a, "Bench", load: "135", reps: 8, days: 0), set(a, "Bench", load: "145", reps: 5, days: 0),
            set(b, "Bench", load: "155", reps: 5, days: 30), set(b, "Squat", load: "225", reps: 5, days: 30),
        ]
        let h = Strength.history(exercise: "Bench", sets: sets)
        #expect(h.count == 2)
        #expect(h[0].weight.value == 135, "135 × 8 (~171 lb) beats 145 × 5 (~169 lb)")
        #expect(Strength.best(h)?.sessionId == b)
        let change = try! #require(Strength.change(h, since: Date(timeIntervalSince1970: 0)))
        #expect(change > 0)
        #expect(Strength.change(Array(h.prefix(1)), since: .distantPast) == nil, "needs two sessions")
    }

    @Test func featuredLiftsDefaultToTheMostUsedAndCanBeChosen() {
        let sets = [set(UUID(), "Bench", load: "135", reps: 5, days: 0), set(UUID(), "Bench", load: "135", reps: 5, days: 7),
                    set(UUID(), "Squat", load: "185", reps: 5, days: 0)]
        let name = "featured-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let featured = FeaturedLifts(defaults: defaults)
        #expect(featured.names(sets: sets) == ["Bench", "Squat"])
        featured.set(["Squat", "Deadlift", "Row", "Extra"])
        #expect(featured.names(sets: sets) == ["Squat", "Deadlift", "Row"], "at most three")
    }

    /// Every template imports cleanly as an editable program.
    @Test func everyTemplateImportsCleanly() async throws {
        for t in ProgramTemplates.all {
            let draft = try await CoreBridge.parseText(t.text, sourceBytes: Data(t.text.utf8), fileName: "\(t.name).txt",
                                                       source: .text)
            #expect(draft.rows.allSatisfy { $0.status == .ok }, "\(t.name)")
            #expect(!draft.program.weeks[0].days.isEmpty, "\(t.name)")
        }
    }

    /// Switching programs never erases history: sessions keep their version.
    @Test func switchingProgramsKeepsHistory() throws {
        let store = try makeStore()
        let p1 = UUID(), v1 = UUID(), p2 = UUID(), v2 = UUID()
        try store.append(programEvents(programId: p1, versionId: v1))
        let session = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: v1, dayIndex: 0, week: 1)))
        try store.append(setEvent(session: session))
        try store.append(programEvents(programId: p2, versionId: v2, labels: ["X", "Y"]))
        #expect(try store.activeVersion()?.versionId == v2)
        try store.append(.versionActivated(VersionActivated(programId: p1, versionId: v1, startDayIndex: 0, mode: .startOver)))
        #expect(try store.activeVersion()?.versionId == v1)
        #expect(try store.sets(in: session).count == 1)
        #expect(try Projector.session(session, in: store.context)?.versionId == v1)
    }
}
