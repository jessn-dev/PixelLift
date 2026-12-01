import XCTest

/// Free-session Add exercise (JBN-decision, 2026-12-01): weight or time
/// upfront, the first set logged from the sheet, and recent exercises.
final class AddExerciseUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-weightUnit", "lb"]
        app.launch()
    }

    private func startFreeSession() {
        let plus = app.buttons["plusButton"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.tap()
        let free = app.buttons["Start free session"]
        XCTAssertTrue(free.waitForExistence(timeout: 5))
        free.tap()
    }

    private func openAddExercise() {
        let add = app.buttons["addMenuButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        for _ in 0..<3 where !add.isHittable { app.swipeUp() }
        add.tap()
        let item = app.buttons["addExerciseMenuItem"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        XCTAssertTrue(app.textFields["exerciseNameField"].waitForExistence(timeout: 5))
    }

    private func type(_ text: String, into id: String) {
        let field = app.textFields[id]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    private func finish() {
        let fin = app.buttons["finishButton"].firstMatch
        for _ in 0..<4 where !fin.isHittable { app.swipeUp() }
        fin.tap()
        app.buttons["confirmFinishButton"].firstMatch.tap()
        let done = app.buttons["completeDoneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
    }

    @MainActor
    func testFirstSetFromTheSheetThenRecentExercises() {
        startFreeSession()
        openAddExercise()
        type("Dumbbell curl", into: "exerciseNameField")
        let confirm = app.buttons["addExerciseConfirm"]
        XCTAssertEqual(confirm.label, "Add", "no first set yet")
        type("30", into: "firstSetWeightField")
        type("12", into: "firstSetRepsField")
        XCTAssertEqual(confirm.label, "Log set")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["nowExercise"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Dumbbell curl")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "30 lb × 12")).firstMatch
            .waitForExistence(timeout: 5), "the first set was logged")

        // Time, chosen upfront: a plank in seconds.
        openAddExercise()
        type("Plank", into: "exerciseNameField")
        app.segmentedControls["exerciseKindPicker"].buttons["Time"].tap()
        type("45", into: "firstSetSecondsField")
        app.buttons["addExerciseConfirm"].tap()
        XCTAssertTrue(app.staticTexts["nowExercise"].waitForLabel(containing: "Plank"))
        finish()

        // Next session: both are offered, most recent first, with their last set.
        startFreeSession()
        openAddExercise()
        let curl = app.buttons["recentExercise-Dumbbell curl"]
        XCTAssertTrue(curl.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recentExercise-Plank"].exists)
        XCTAssertTrue(curl.label.contains("Last: 30 lb × 12"), curl.label)
        curl.tap()
        XCTAssertEqual(app.textFields["exerciseNameField"].value as? String, "Dumbbell curl")
        XCTAssertEqual(app.textFields["firstSetWeightField"].value as? String, "30")
        XCTAssertEqual(app.buttons["addExerciseConfirm"].label, "Log set")
    }
}
