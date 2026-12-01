import Foundation
import Testing
@testable import WorkoutApp

/// Plate entry (author's design, 2026-11-30).
struct PlatesTests {
    @Test func oneFortyFivePerSideOnAnOlympicBarIs135() {
        var load = PlateLoad.empty(bar: 45, unit: .lb)
        load.set(45, count: 1)
        #expect(load.total == 135)
        #expect(!load.isUneven)
        #expect(load.summary == "45 lb bar · 45 per side")
    }

    @Test func independentSidesAddUpAndWarnWhenUneven() {
        var load = PlateLoad.empty(bar: 45, unit: .lb)
        load.set(45, count: 1)
        load.set(25, count: 1)
        load.setIndependent(true)
        load.set(25, count: 0, right: true)
        load.set(10, count: 1, right: true)
        #expect(load.leftTotal == 70)
        #expect(load.rightTotal == 55)
        #expect(load.total == 170)
        #expect(load.isUneven, "shown as a warning; the selection isn't changed")
        #expect(load.summary == "45 lb bar · left 45 + 25 · right 45 + 10")
    }

    @Test func turningIndependentOffCopiesTheChosenSide() {
        var load = PlateLoad.empty(bar: 20, unit: .kg)
        load.set(20, count: 1)
        load.setIndependent(true)
        load.set(10, count: 1, right: true)
        var keepLeft = load
        keepLeft.setIndependent(false, keepRight: false)
        #expect(keepLeft.total == 60)
        load.setIndependent(false, keepRight: true)
        #expect(load.total == 80, "20 bar + (20 + 10) on each side")
    }

    @Test func barbellExercisesAreGuessedByName() {
        for name in ["Barbell bench press", "Back squat", "Deadlift", "Overhead press", "Barbell row", "RDL", "Hip thrust"] {
            #expect(Plates.isLikelyBarbell(name), "\(name)")
        }
        for name in ["Dumbbell bench press", "Seated cable row", "Leg press machine", "Smith machine squat",
                     "Lat pulldown", "Goblet squat", "Push-ups"] {
            #expect(!Plates.isLikelyBarbell(name), "\(name)")
        }
    }

    @Test func settingsAreRememberedPerExercise() {
        let name = "plates-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = PlateSettings(defaults: defaults)
        #expect(settings.isShown(for: "Bench press"), "guessed")
        settings.setShown(false, for: "Bench press")
        #expect(!settings.isShown(for: "bench press "), "the lifter's choice wins, name matched loosely")
        #expect(settings.bar(for: "EZ curl", unit: .lb) == 45)
        settings.setBar(25, for: "EZ curl", unit: .lb)
        #expect(settings.bar(for: "EZ curl", unit: .lb) == 25)
        #expect(settings.bar(for: "EZ curl", unit: .kg) == 20, "each unit has its own bar")
    }

    @Test func platesAreSavedWithTheSetAndLeftOutOtherwise() throws {
        var load = PlateLoad.empty(bar: 45, unit: .lb)
        load.set(45, count: 2)
        var p = Performed(reps: 5, load: "225", unit: .lb, durationSeconds: nil, distance: nil, rpe: nil,
                          status: .done, note: nil)
        #expect(!String(decoding: try JSONEncoder().encode(p), as: UTF8.self).contains("plates"))
        p.plates = load
        let decoded = try JSONDecoder().decode(Performed.self, from: try JSONEncoder().encode(p))
        #expect(decoded.plates == load)
        #expect(decoded.plates?.total == 225)
    }
}
