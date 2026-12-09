import XCTest

/// M3 gate (design entry #72, adapted): load the personal program through the
/// debug loader (import arrives in M4), log 3 sets, force-quit, relaunch, check
/// the sets survived, finish, and check the next suggestion.
final class GuidedSessionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLoggedSetsSurviveAForceQuit() throws {
        let app = XCUIApplication.launched(unit: nil)
        app.loadFixture()
        let next = app.staticTexts["nextDayLabel"]
        XCTAssertTrue(next.label.contains("Monday"), next.label)

        app.buttons["startButton"].tap()
        let logSet = app.buttons["logSetButton"]
        XCTAssertTrue(logSet.waitForExistence(timeout: 5))
        // The 700 ms lock disables Log set after each save: wait for the set
        // chip to move on and the button to come back before the next tap.
        // On the slower hosted runner (2026-12-04) the chip didn't move within
        // 5 s of the first tap (a fresh store's first save): tap only once Log
        // set is enabled, and allow 15 s. The tap scrolls Log set into view.
        for n in 1...3 {
            XCTAssertTrue(logSet.waitForEnabled())
            logSet.tap()
            if n < 3 {
                XCTAssertTrue(app.descendants(matching: .any)["setChip"].waitForLabel(containing: "Set \(n + 1) of 3", timeout: 15))
            }
            XCTAssertTrue(logSet.waitForEnabled())
        }
        XCTAssertTrue(app.staticTexts["3 of 20 sets logged"].waitForExistence(timeout: 5))

        app.relaunch(unit: nil)

        let resume = app.buttons["resumeButton"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["focusCard"].label, "Full Body A · Cycle 1 · Day 1 · 3 of 20 sets logged")
        resume.tap()
        XCTAssertTrue(app.staticTexts["3 of 20 sets logged"].waitForExistence(timeout: 5))
        // Bench press is done; Resume opens the second exercise's first set.
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Lat pulldown")
        XCTAssertTrue(app.descendants(matching: .any)["setChip"].waitForLabel(containing: "Set 1 of 3"))

        app.finishWorkout()
        let after = app.staticTexts["nextDayLabel"]
        XCTAssertTrue(after.waitForExistence(timeout: 5))
        XCTAssertTrue(after.label.contains("Wednesday"), after.label)
    }
}
