import XCTest

/// Warm-up sets (JBN-decisions 2026-12-07, W3 A and W4 A): written in the
/// program form, shown first on the set card, logged with Log set, and
/// skipped with Skip warm-ups; Finish works with a skipped warm-up.
final class WarmUpUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPlannedWarmUpsComeFirst() throws {
        let app = XCUIApplication.launched(unit: "kg")
        app.startWrittenProgram(name: "Warm-up Test", exercise: "Back squat")

        app.buttons["writerAddWarmUp"].tap()
        app.enter("5", in: app.textFields["writerWarmUpReps-0"])
        app.enter("40", in: app.textFields["writerWarmUpWeight-0"])
        let addWarmUp = app.buttons["writerAddWarmUp"]
        app.reveal(addWarmUp)
        addWarmUp.tap()
        XCTAssertTrue(app.textFields["writerWarmUpWeight-1"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["writerWarmUpWeight-1"].value as? String, "40", "a new warm-up copies the last row")
        for index in 0..<3 {
            app.enter("5", in: app.textFields["writerSetReps-\(index)"])
        }
        let line = app.staticTexts["writerLine"]
        app.reveal(line)
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertEqual(line.label, "warm-up 2 x 5 @ 40 kg, then 3 x 5")

        app.saveWrittenProgram(exercise: "Back squat")

        app.buttons["startButton"].tap()
        let chip = app.descendants(matching: .any)["setChip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.label.contains("Warm-up 1 of 2"), chip.label)
        XCTAssertEqual(app.textFields["weightField"].value as? String, "40", "the program's warm-up weight")
        XCTAssertTrue(app.staticTexts["0 of 3 sets logged"].exists, "warm-ups never count as sets")

        app.logSet()
        XCTAssertTrue(chip.waitForLabel(containing: "Warm-up 2 of 2"))
        XCTAssertTrue(app.staticTexts["0 of 3 sets logged"].exists)

        let skip = app.buttons["skipWarmUpsButton"]
        XCTAssertTrue(skip.waitForEnabled())
        skip.tap()
        XCTAssertTrue(chip.waitForLabel(containing: "Set 1 of 3"))
        XCTAssertFalse(app.buttons["skipWarmUpsButton"].exists)

        app.finishWorkout()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10), "Finish works with a skipped warm-up")
    }
}
