import XCTest

/// M4 gate (Epic 1 round 3): the personal .xlsx imports, reviews and saves with
/// 0 edits; the broken .xlsx blocks Save until its unreadable rows are fixed or
/// kept as is. Files are imported through the real flow via `-debug-import`.
final class ImportReviewUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(importing name: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-debug-import", name]
        app.launch()
        return app
    }

    private func row(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    func testPersonalProgramSavesWithZeroEdits() throws {
        let app = launch(importing: "personal_program")
        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let next = app.staticTexts["nextDayLabel"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.label.contains("Monday"), next.label)
    }

    @MainActor
    func testBrokenProgramNeedsFixesBeforeSaving() throws {
        let app = launch(importing: "broken_program")
        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        XCTAssertFalse(save.isEnabled)

        // Fix one row with new text.
        row(app, containing: "Barbell row").tap()
        let rx = app.textFields["editorPrescription"]
        XCTAssertTrue(rx.waitForExistence(timeout: 5))
        rx.tap()
        rx.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        rx.typeText("3sets 12 reps")
        app.buttons["editorDone"].tap()

        // Keep the other two as written.
        for name in ["Walking lunge", "Cable fly"] {
            let r = row(app, containing: name)
            XCTAssertTrue(r.waitForExistence(timeout: 5))
            for _ in 0..<3 where !r.isHittable { app.swipeUp() }
            r.tap()
            let keep = app.switches["keepAsIsToggle"]
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            keep.switches.firstMatch.tap()
            app.buttons["editorDone"].tap()
        }

        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let next = app.staticTexts["nextDayLabel"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.label.contains("Day A"), next.label)
    }

    @MainActor
    func testSecondImportAsksWhenTheNewVersionStarts() throws {
        var app = launch(importing: "personal_program")
        XCTAssertTrue(app.buttons["saveProgramButton"].waitForExistence(timeout: 15))
        app.buttons["saveProgramButton"].tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))
        app.terminate()
        // Launching again before the old process is gone can kill the test run.
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))

        app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-debug-import", "personal_program"]
        app.launch()
        let save = app.buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        save.tap()
        // My Programs (2026-12-01): first choose a new version or a new program.
        let newVersion = app.buttons["saveAsNewVersionButton"].firstMatch
        XCTAssertTrue(newVersion.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["saveAsNewProgramButton"].firstMatch.exists)
        newVersion.tap()
        let switchSave = app.buttons["switchSaveButton"]
        XCTAssertTrue(switchSave.waitForExistence(timeout: 5))
        XCTAssertFalse(switchSave.isEnabled) // nothing preselected
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "start at Day 1")).firstMatch.tap()
        XCTAssertTrue(switchSave.isEnabled)
        switchSave.tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 10))
    }
}
