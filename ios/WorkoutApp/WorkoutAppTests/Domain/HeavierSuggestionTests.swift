import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

/// Effort-Aware v1 §5 and CUJs 3-5 (`docs/designs/effort_aware_set_suggestions.md`).
struct HeavierSuggestionTests {
    private let range = Target.reps(qty: Qty(lo: 6, hi: 8))

    private func sets(_ rpes: [Int?], weight: Decimal = 135, unit: WeightUnit = .lb, reps: Int = 8,
                      pain: Bool = false) -> [HeavierSuggestion.LastSet] {
        rpes.map { .init(weight: Weight(value: weight, unit: unit), reps: reps, rpe: $0, pain: pain) }
    }

    @Test func cuj3AllSetsAtTheTopWithRepsLeftGoesOneStepUp() throws {
        let r = try #require(HeavierSuggestion.suggest(target: range, targetRPE: nil, lastTime: sets([7, 8, 8]),
                                                       readiness: nil, painToday: false))
        #expect(r.weight == Weight(value: 140, unit: .lb))
        #expect(r.lastWeight == Weight(value: 135, unit: .lb))
        #expect(r.reason == "Heavier: every set last time reached 8 reps with 2+ reps left")
    }

    @Test func kilogramsStepByTwoAndAHalf() throws {
        let r = try #require(HeavierSuggestion.suggest(target: range, targetRPE: nil,
                                                       lastTime: sets([8, 8], weight: 60, unit: .kg),
                                                       readiness: .high, painToday: false))
        #expect(r.weight.storageString == "62.5")
    }

    @Test func fixedTimedAndAMRAPTargetsNeverFire() {
        for t in [Target.reps(qty: Qty(lo: 8, hi: 8)), .seconds(qty: Qty(lo: 30, hi: 45)), .failure] {
            #expect(HeavierSuggestion.suggest(target: t, targetRPE: nil, lastTime: sets([7, 7]),
                                              readiness: nil, painToday: false) == nil)
        }
    }

    @Test func everyConditionMustHold() {
        func fires(_ last: [HeavierSuggestion.LastSet], readiness: Readiness? = nil, pain: Bool = false,
                   targetRPE: Qty? = nil) -> Bool {
            HeavierSuggestion.suggest(target: range, targetRPE: targetRPE, lastTime: last,
                                      readiness: readiness, painToday: pain) != nil
        }
        #expect(!fires(sets([7, 8], reps: 7)), "a set below the top of the range")
        #expect(!fires(sets([7, nil])), "a missing RPE means no suggestion")
        #expect(!fires(sets([7, 9])), "RPE 9 is over the default limit of 8")
        #expect(fires(sets([9, 9]), targetRPE: Qty(lo: 8, hi: 9)), "the program's target raises the limit")
        #expect(!fires(sets([7, 7]), readiness: .low), "CUJ 4: Low readiness holds it back")
        #expect(fires(sets([7, 7]), readiness: .high), "High never adds one, but doesn't block")
        #expect(!fires(sets([7, 7]), pain: true), "CUJ 5: pain today")
        #expect(!fires(sets([7, 7], pain: true)), "CUJ 5: pain in the previous session")
        let mixed = sets([7]) + sets([7], weight: 140)
        #expect(!fires(mixed), "different weights last time")
        #expect(!fires([]), "no last time")
    }
}
