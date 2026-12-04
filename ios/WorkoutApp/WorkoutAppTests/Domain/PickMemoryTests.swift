import Foundation
import Testing
@testable import WorkoutApp

/// Option C (JBN-decision 2026-12-04): the picked set is remembered per
/// session on this iPhone, so NOW carries on from it after a relaunch.
struct PickMemoryTests {
    private func defaults() -> UserDefaults {
        let name = "PickMemoryTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func savesLoadsAndForgetsAPickPerSession() {
        let d = defaults()
        let plan = (0..<3).map { plannedSet(slot: 2, setIndex: $0, name: "Barbell squat") }
        let session = UUID(), other = UUID()
        #expect(PickMemory.load(session: session, plan: plan, defaults: d) == nil)

        PickMemory.save(plan[1], session: session, defaults: d)
        #expect(PickMemory.load(session: session, plan: plan, defaults: d) == plan[1])
        #expect(PickMemory.load(session: other, plan: plan, defaults: d) == nil)

        PickMemory.save(nil, session: session, defaults: d)
        #expect(PickMemory.load(session: session, plan: plan, defaults: d) == nil)
    }

    @Test func aPickNotInThePlanIsIgnored() {
        let d = defaults()
        let session = UUID()
        PickMemory.save(plannedSet(slot: 9, setIndex: 0), session: session, defaults: d)
        let plan = (0..<3).map { plannedSet(slot: 0, setIndex: $0) }
        #expect(PickMemory.load(session: session, plan: plan, defaults: d) == nil)
    }
}
