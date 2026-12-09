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
        let app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-weightUnit", "kg"]
        app.launch()

        app.buttons["tab-Programs"].tap()
        let menu = app.buttons["newProgramMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["Write your own"].tap()
        let name = app.textFields["writerName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Warm-up Test")
        app.buttons["writerAddExercise-0"].tap()
        let exercise = app.textFields["writerExerciseName"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 10))
        exercise.tap()
        exercise.typeText("Back squat")

        app.buttons["writerAddWarmUp"].tap()
        let warmReps = app.textFields["writerWarmUpReps-0"]
        warmReps.tap()
        warmReps.typeText("5")
        let warmWeight = app.textFields["writerWarmUpWeight-0"]
        warmWeight.tap()
        warmWeight.typeText("40")
        app.buttons["writerAddWarmUp"].tap()
        XCTAssertEqual(app.textFields["writerWarmUpWeight-1"].value as? String, "40", "a new warm-up copies the last row")
        for index in 0..<3 {
            let reps = app.textFields["writerSetReps-\(index)"]
            reps.tap()
            reps.typeText("5")
        }
        let line = app.staticTexts["writerLine"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertEqual(line.label, "warm-up 2 x 5 @ 40 kg, then 3 x 5")

        app.navigationBars["Back squat"].buttons.element(boundBy: 0).tap()
        app.buttons["writerNext"].tap()
        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        XCTAssertTrue(save.isEnabled, "the warm-up line reads with no problems")
        save.tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))

        app.buttons["startButton"].tap()
        let chip = app.descendants(matching: .any)["setChip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.label.contains("Warm-up 1 of 2"), chip.label)
        XCTAssertEqual(app.textFields["weightField"].value as? String, "40", "the program's warm-up weight")
        XCTAssertTrue(app.staticTexts["0 of 3 sets logged"].exists, "warm-ups never count as sets")

        app.buttons["logSetButton"].tap()
        XCTAssertTrue(chip.waitForLabel(containing: "Warm-up 2 of 2"))
        XCTAssertTrue(app.staticTexts["0 of 3 sets logged"].exists)

        let skip = app.buttons["skipWarmUpsButton"]
        XCTAssertTrue(skip.waitForEnabled())
        skip.tap()
        XCTAssertTrue(chip.waitForLabel(containing: "Set 1 of 3"))
        XCTAssertFalse(app.buttons["skipWarmUpsButton"].exists)

        app.buttons["finishButton"].tap()
        app.buttons["confirmFinishButton"].firstMatch.tap()
        if app.buttons["completeDoneButton"].waitForExistence(timeout: 5) { app.buttons["completeDoneButton"].tap() }
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10), "Finish works with a skipped warm-up")
    }
}
