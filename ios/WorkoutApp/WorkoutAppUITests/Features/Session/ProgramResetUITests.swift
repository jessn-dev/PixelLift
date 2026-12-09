import XCTest

/// Program reset (JBN-decisions 2026-12-04, R1 to R4 A, and the two
/// follow-ups): "Start over at Day 1" is greyed out during a workout, Cancel
/// changes nothing, and Start over makes the next workout Cycle 1, Day 1.
final class ProgramResetUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-weightUnit", "lb"]
        app.launch()
        app.buttons["loadFixtureButton"].tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 15))
    }

    private var startOver: XCUIElement { app.buttons["startOverButton"] }

    private func openProgram() {
        app.buttons["programLink"].tap()
        for _ in 0..<4 where !startOver.isHittable { app.swipeUp() }
        XCTAssertTrue(startOver.waitForExistence(timeout: 5))
    }

    private func back() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testStartOverAfterAWorkout() {
        XCTAssertTrue(app.staticTexts["Cycle 1 · Day 1"].exists)
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.buttons["logSetButton"].waitForExistence(timeout: 5))
        app.buttons["logSetButton"].tap()

        app.buttons["finishButton"].tap()
        app.buttons["confirmFinishButton"].firstMatch.tap()
        if app.buttons["completeDoneButton"].waitForExistence(timeout: 5) { app.buttons["completeDoneButton"].tap() }
        XCTAssertTrue(app.staticTexts["Cycle 1 · Day 2"].waitForExistence(timeout: 5))

        // Cancel changes nothing.
        openProgram()
        XCTAssertTrue(startOver.isEnabled)
        XCTAssertFalse(app.staticTexts["startOverNote"].exists)
        startOver.tap()
        XCTAssertTrue(app.alerts["Start program over?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        back()
        XCTAssertTrue(app.staticTexts["Cycle 1 · Day 2"].exists)

        openProgram()
        startOver.tap()
        app.alerts.buttons["Start over"].tap()
        back()
        XCTAssertTrue(app.staticTexts["Cycle 1 · Day 1"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testGreyedOutWhileAWorkoutIsOpen() {
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.buttons["logSetButton"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["resumeButton"].waitForExistence(timeout: 5))
        // The active program is the first row in Programs.
        app.buttons["tab-Programs"].tap()
        let row = app.collectionViews.cells.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        for _ in 0..<4 where !startOver.exists { app.swipeUp() }
        XCTAssertTrue(startOver.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(startOver.isEnabled)
        XCTAssertTrue(app.staticTexts["startOverNote"].exists)
    }
}

/// Automated Progression (JBN-decisions 2026-12-04): tap an exercise on the
/// program screen, choose Linear, save; the exercise shows its rule.
final class ProgressionRuleUITests: XCTestCase {
    @MainActor
    func testSetALinearRule() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-weightUnit", "lb"]
        app.launch()
        app.buttons["loadFixtureButton"].tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 15))
        app.buttons["programLink"].tap()

        let exercise = app.buttons["programExercise-Lat pulldown"].firstMatch
        XCTAssertTrue(exercise.waitForExistence(timeout: 5), app.debugDescription)
        exercise.tap()
        let kind = app.buttons["progressionKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.tap()
        app.buttons["Linear"].firstMatch.tap()
        let sentence = app.staticTexts["progressionSentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 5))
        XCTAssertEqual(sentence.label, "Adds 5 lb when every set reaches 15 reps.")
        app.buttons["progressionSave"].tap()

        XCTAssertTrue(exercise.waitForExistence(timeout: 5))
        XCTAssertTrue(exercise.label.contains("Linear"), exercise.label)
    }
}

/// Automated Progression end to end (design "Testing"): set a rule, log a
/// workout that meets it, start the next one, see the suggestion and its
/// reason, tap "Use" to restore last time's weight.
final class ProgressionSuggestionUITests: XCTestCase {
    @MainActor
    func testLinearRuleSuggestsAndUseRestores() {
        continueAfterFailure = false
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
        name.typeText("Rule Test")
        app.buttons["writerAddExercise-0"].tap()
        let exercise = app.textFields["writerExerciseName"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 10))
        exercise.tap()
        exercise.typeText("Back squat")
        // The form starts with three set rows; every row gets reps and a weight.
        for index in 0..<3 {
            app.enter("10", in: app.textFields["writerSetReps-\(index)"])
            app.enter("100", in: app.textFields["writerSetWeight-\(index)"])
        }
        app.navigationBars["Back squat"].buttons.element(boundBy: 0).tap()
        app.buttons["writerNext"].tap()
        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        save.tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))

        app.buttons["programLink"].tap()
        let row = app.buttons["programExercise-Back squat"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        app.buttons["progressionKind"].firstMatch.tap()
        app.buttons["Linear"].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["progressionPreview"].exists, "no history yet")
        app.buttons["progressionSave"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        for _ in 0..<2 {
            app.buttons["startButton"].tap()
            let weight = app.textFields["weightField"]
            XCTAssertTrue(weight.waitForExistence(timeout: 5))
            if weight.value as? String == "102.5" { break }
            for _ in 0..<3 {
                XCTAssertEqual(app.textFields["repsField"].value as? String, "10")
                app.buttons["repsLeft2"].tap()
                app.buttons["logSetButton"].tap()
            }
            app.buttons["finishButton"].tap()
            app.buttons["confirmFinishButton"].firstMatch.tap()
            if app.buttons["completeDoneButton"].waitForExistence(timeout: 5) { app.buttons["completeDoneButton"].tap() }
            XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))
        }

        let weight = app.textFields["weightField"]
        XCTAssertEqual(weight.value as? String, "102.5")
        XCTAssertTrue(app.staticTexts["Linear: every set reached 10 reps last time"].exists)
        let use = app.buttons["useLastWeightButton"]
        XCTAssertTrue(use.exists)
        XCTAssertEqual(use.label, "Use 100")
        use.tap()
        XCTAssertEqual(weight.value as? String, "100")
    }
}
