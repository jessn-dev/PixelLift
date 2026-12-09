import XCTest

/// "Write a program" (JBN-decision 2026-12-04, option B): Programs › New
/// program › Write your own opens a form, not the text-or-link importer, and
/// a written program opens in review and saves as a new program.
final class ProgramWriterUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWrittenProgramOpensInReviewAndSaves() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store"]
        app.launch()

        app.buttons["tab-Programs"].tap()
        let menu = app.buttons["newProgramMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["Write your own"].tap()

        let name = app.textFields["writerName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Link"].exists, "no Link tab in the program form")
        XCTAssertFalse(app.buttons["writerNext"].isEnabled)
        name.tap()
        name.typeText("Writer Test")

        app.buttons["writerAddExercise-0"].tap()
        let exercise = app.textFields["writerExerciseName"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 10))
        exercise.tap()
        exercise.typeText("Back squat")
        // The Warm-up sets section (2026-12-07) sits above Sets: `enter`
        // keeps each set row clear of the keyboard.
        for (index, kg) in ["100", "105", "110"].enumerated() {
            app.enter("5", in: app.textFields["writerSetReps-\(index)"])
            app.enter(kg, in: app.textFields["writerSetWeight-\(index)"])
        }
        app.buttons["writerAddSet"].tap()
        XCTAssertEqual(app.textFields["writerSetReps-3"].value as? String, "5", "a new set copies the last reps")
        XCTAssertEqual(app.textFields["writerSetWeight-3"].value as? String, "110", "and the last weight")
        let line = app.staticTexts["writerLine"]
        app.reveal(line)
        XCTAssertTrue(line.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(line.label, "4 x 5 @ 100, 105, 110, 110 kg")
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.staticTexts["writerSummary"].waitForExistence(timeout: 5), "the core reads the sets")

        let back = app.navigationBars["Back squat"].buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.navigationBars.debugDescription)
        back.tap()
        let next = app.buttons["writerNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(next.isEnabled)
        next.tap()

        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        XCTAssertTrue(save.isEnabled, "every written line reads with no problems")
        save.tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))
    }
}
