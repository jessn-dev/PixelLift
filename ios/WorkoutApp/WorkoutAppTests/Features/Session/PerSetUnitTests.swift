import Foundation
import Testing
@testable import WorkoutApp

/// Per-set weight unit (`docs/designs/per_set_weight_unit.md`): a set typed
/// in the other unit is saved as typed, shown in the app's unit with the
/// original, and compared in exact kilograms.
struct PerSetUnitTests {
    @Test func kilogramsAreExact() {
        let lb = Weight(value: Decimal(string: "220.5")!, unit: .lb)
        #expect(lb.kilograms == Decimal(string: "220.5")! * Weight.kgPerLb, "no display rounding")
        let kg = Weight(value: 60, unit: .kg)
        #expect(kg.kilograms == 60)
    }

    @Test func displayShowsTheOriginalWhenUnitsDiffer() {
        let typed = Weight(value: 60, unit: .kg)
        #expect(typed.display(in: .lb) == "132.5 lb (60 kg)")
        #expect(typed.display(in: .kg) == "60 kg")
        let hundred = Weight(value: 100, unit: .kg)
        #expect(hundred.display(in: .lb) == "220.5 lb (100 kg)", "nearest-0.5 display kept (decision 1)")
    }
}
