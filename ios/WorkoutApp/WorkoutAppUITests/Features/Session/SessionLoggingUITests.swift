import XCTest

/// Glance pass item 29 (P3 cases): double tap, the D4 acceptance test, and
/// Undo then relaunch. Debug program, Monday: Barbell bench press (3 sets),
/// Lat pulldown (3 sets, 12–15 reps), Barbell squat, … (20 sets).
final class SessionLoggingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-weightUnit", "lb"]
        app.launch()
        app.buttons["loadFixtureButton"].tap()
        XCTAssertTrue(app.staticTexts["nextDayLabel"].waitForExistence(timeout: 15))
        app.buttons["startButton"].tap()
        XCTAssertTrue(logSet.waitForExistence(timeout: 5))
    }

    private var logSet: XCUIElement { app.buttons["logSetButton"] }
    private var setChip: XCUIElement { app.descendants(matching: .any)["setChip"] }
    private var weight: XCUIElement { app.textFields["weightField"] }
    private var reps: XCUIElement { app.textFields["repsField"] }

    // MARK: Helpers

    private func pick(_ rowPrefix: String) {
        for _ in 0..<3 where !app.buttons["allSetsButton"].isHittable { app.swipeUp() }
        app.buttons["allSetsButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", rowPrefix)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), rowPrefix)
        row.tap()
        // Wait for the sheet to finish closing before touching the NOW card.
        XCTAssertTrue(app.buttons["allSetsButton"].waitForHittable())
    }

    /// Focuses the field, selects its current value (whole numbers only) and
    /// types over it.
    private func replace(_ field: XCUIElement, with text: String) {
        field.tap()
        // The keyboard sometimes misses the first tap on a busy simulator.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) { field.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // Clear with delete keys: a double tap doesn't always select the text.
        let current = (field.value as? String) ?? ""
        let clear = current == "–" ? 0 : current.count + 2
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: clear) + text)
        // Close the number pad by tapping outside the fields (no Done bar).
        app.staticTexts["nowExercise"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, text)
    }

    private func tapLogSet() {
        logSet.tap()
        XCTAssertTrue(logSet.waitForEnabled())
    }

    // MARK: Tests

    /// Effort-Aware v0 and per-set unit: the RPE chips and the kg/lb switch
    /// take their taps (the card's tap-to-close-keyboard gesture doesn't eat them).
    @MainActor
    func testRPEChipAndUnitSwitchTakeTaps() {
        let chip = app.buttons["repsLeft2"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.tap()
        XCTAssertTrue(chip.isSelected)
        chip.tap()
        XCTAssertFalse(chip.isSelected, "tapping the chosen chip clears it")

        let kg = app.segmentedControls["unitSwitch"].buttons["kg"]
        XCTAssertTrue(kg.waitForExistence(timeout: 5))
        kg.tap()
        XCTAssertTrue(kg.isSelected)
    }

    /// TestFlight feedback (build 12): the plate "−" took no taps. Its tap area
    /// was the glyph only (under 2 pt tall). A tap near its top edge now works.
    @MainActor
    func testPlateMinusTakesTapsAcrossItsWholeArea() {
        let platesButton = app.buttons["platesButton"]
        XCTAssertTrue(platesButton.waitForExistence(timeout: 5))
        if platesButton.label != "Hide plates" { platesButton.tap() }
        let plus = app.buttons.matching(identifier: "platePlus").firstMatch
        let minus = app.buttons.matching(identifier: "plateMinus").firstMatch
        for _ in 0..<3 where !plus.isHittable { app.swipeUp() }
        XCTAssertTrue(plus.waitForHittable())
        XCTAssertGreaterThanOrEqual(minus.frame.height, 30, "minus tap area is the whole cell")

        plus.tap()
        XCTAssertTrue(minus.waitForEnabled())
        minus.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == false"), object: minus)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed, "a tap near the top edge removed the plate")
    }

    /// One Add button opens a menu with both entry types (JBN-decision, 2026-11-29).
    @MainActor
    func testAddMenuOffersExerciseAndActivity() {
        let add = app.buttons["addMenuButton"]
        for _ in 0..<3 where !add.isHittable { app.swipeUp() }
        add.tap()
        let activity = app.buttons["addActivityMenuItem"]
        XCTAssertTrue(activity.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["addExerciseMenuItem"].exists)
        activity.tap()
        XCTAssertTrue(app.textFields["activityMinutesField"].waitForExistence(timeout: 5))
    }

    /// G1: a double tap saves exactly one set; the next prescribed set is pending.
    @MainActor
    func testDoubleTapSavesOneSet() {
        logSet.doubleTap()
        XCTAssertTrue(app.staticTexts["1 of 20 sets logged"].waitForExistence(timeout: 5))
        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Barbell bench press")
        XCTAssertTrue(logSet.waitForEnabled())
        XCTAssertTrue(app.staticTexts["1 of 20 sets logged"].exists)
    }

    /// D4: Undo during a rest restores set 2; the set 3 draft survives.
    @MainActor
    func testUndoRestoresSetAndKeepsOtherDraft() {
        pick("Lat pulldown · set 2")
        replace(weight, with: "100")
        XCTAssertEqual(reps.value as? String, "12")
        tapLogSet()

        pick("Lat pulldown · set 3")
        replace(weight, with: "105")

        // Stand-in for locking the phone during the rest.
        XCUIDevice.shared.press(.home)
        app.activate()

        let undo = app.buttons["undoButton"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["lastLoggedLine"].label.contains("Lat pulldown, set 2"))
        // Mid-edit, the taller NOW card (unit switch, RPE) can leave Undo under
        // the navigation bar: scroll back up, as a lifter would.
        let navBottom = app.navigationBars.firstMatch.frame.maxY
        for _ in 0..<3 where undo.frame.minY < navBottom { app.scrollViews.firstMatch.swipeDown() }
        undo.tap()

        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Lat pulldown")
        XCTAssertTrue(app.descendants(matching: .any)["restoredBanner"].waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, "100")
        XCTAssertEqual(reps.value as? String, "12")
        XCTAssertTrue(logSet.waitForEnabled())

        replace(reps, with: "11")
        tapLogSet()
        XCTAssertTrue(app.staticTexts["1 of 20 sets logged"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["lastLoggedLine"].label.contains("100 lb × 11"))

        pick("Lat pulldown · set 3")
        XCTAssertEqual(weight.value as? String, "105")

        // History: one active set 2 at 100 × 11 and one voided row.
        openSessionInHistory()
        let corrected = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "set 2 · 100 lb × 11")).firstMatch
        XCTAssertTrue(corrected.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.buttons.matching(NSPredicate(format: "value == %@", "voided")).count, 1)
    }

    // MARK: P4 helpers and tests

    /// Pops pushed screens until Home's root (which has no back button) shows.
    private func backToHome() {
        var tries = 0
        while app.navigationBars.buttons.firstMatch.exists, tries < 4 {
            app.navigationBars.buttons.firstMatch.tap()
            tries += 1
        }
        XCTAssertTrue(app.descendants(matching: .any)["setsTodayRing"].waitForExistence(timeout: 5))
    }

    private func openSessionInHistory() {
        backToHome()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Full Body A")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // Recent sessions is the last card; scroll it above the floating tab bar.
        app.swipeUp()
        row.tap()
        XCTAssertTrue(app.navigationBars["Session"].waitForExistence(timeout: 5))
    }

    private func finish() {
        app.buttons["finishButton"].tap()
        app.buttons["confirmFinishButton"].firstMatch.tap()
        // Workout Complete (redesign 2026-12-01).
        if app.buttons["completeDoneButton"].waitForExistence(timeout: 5) { app.buttons["completeDoneButton"].tap() }
        XCTAssertTrue(app.descendants(matching: .any)["setsTodayRing"].waitForExistence(timeout: 5))
    }

    /// D5 / CUJ 4: a skipped set is passed over after a relaunch and shows on
    /// the completed card.
    @MainActor
    func testSkippedSetIsPassedOverAndCounted() {
        app.buttons["allSetsButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Barbell bench press · set 1")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["skipSetButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Skipped"].waitForExistence(timeout: 5))
        app.navigationBars["All sets"].swipeDown(velocity: .fast)
        // The NOW card is taller (unit switch, RPE): All sets may be below the fold.
        for _ in 0..<3 where !app.buttons["allSetsButton"].waitForHittable(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(app.buttons["allSetsButton"].waitForHittable())

        app.terminate()

        // Launching again before the old process is gone can kill the test run.

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        app.launchArguments = ["-skip-sign-in", "-weightUnit", "lb"]
        app.launch()
        app.buttons["resumeButton"].tap()
        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Barbell bench press")

        finish()
        XCTAssertEqual(app.staticTexts["focusCard"].label, "Full Body A · 0 of 20 sets logged · 1 skipped")
    }

    /// D7 / CUJ 6: correct a finished set from 21 to 12; it survives a relaunch
    /// and the set count does not change.
    @MainActor
    func testCorrectFinishedSetSurvivesRelaunch() {
        pick("Lat pulldown · set 1")
        replace(weight, with: "100")
        replace(reps, with: "21")
        tapLogSet()
        finish()
        let summary = "Full Body A · 1 of 20 sets logged"
        XCTAssertEqual(app.staticTexts["focusCard"].label, summary)

        openSessionInHistory()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "100 lb × 21")).firstMatch.tap()
        let number = app.textFields["correctNumberField"]
        XCTAssertTrue(number.waitForExistence(timeout: 5))
        number.tap()
        // Clear with delete keys: a double tap doesn't always select the text.
        let current = (number.value as? String) ?? ""
        number.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        XCTAssertFalse(app.buttons["correctSaveButton"].isEnabled) // blank reps
        number.typeText("12")
        app.buttons["correctSaveButton"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "100 lb × 12")).firstMatch
            .waitForExistence(timeout: 5))

        // Relaunch without -reset-store (the unit is pinned so values read the same).
        app.terminate()
        // Launching again before the old process is gone can kill the test run.
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        app.launchArguments = ["-skip-sign-in", "-weightUnit", "lb"]
        app.launch()
        XCTAssertTrue(app.staticTexts["focusCard"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["focusCard"].label, summary)
        openSessionInHistory()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "100 lb × 12")).firstMatch
            .waitForExistence(timeout: 5))
    }

    /// Home recomputes once on return from a session (recompute pause).
    @MainActor
    func testHomeShowsUpdatedNumbersAfterSession() {
        tapLogSet()
        tapLogSet()
        backToHome()
        let ring = app.descendants(matching: .any)["setsTodayRing"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5))
        XCTAssertEqual(ring.value as? String, "2")
    }

    /// Option C (JBN-decision 2026-12-04), TestFlight build 9 feedback: after a
    /// picked set is logged and the app relaunches, Resume carries on with the
    /// picked exercise instead of going back to the bench press.
    @MainActor
    func testPickedSetContinuesAfterRelaunch() {
        tapLogSet() // bench set 1
        pick("Barbell squat · set 1")
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Barbell squat")
        replace(weight, with: "135")
        tapLogSet()
        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Barbell squat")

        app.terminate()
        // Launching again before the old process is gone can kill the test run.
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        app.launchArguments = ["-skip-sign-in", "-weightUnit", "lb"]
        app.launch()
        let resume = app.buttons["resumeButton"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Barbell squat")
    }

    /// D5 / CUJ 3: an out-of-order Undo survives a relaunch with its values.
    @MainActor
    func testUndoCorrectionSurvivesRelaunch() {
        pick("Lat pulldown · set 1")
        replace(weight, with: "100")
        tapLogSet()
        pick("Lat pulldown · set 2")
        XCTAssertEqual(weight.value as? String, "100")
        tapLogSet()

        app.buttons["undoButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["restoredBanner"].waitForExistence(timeout: 5))

        app.terminate()

        // Launching again before the old process is gone can kill the test run.

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        app.launchArguments = ["-skip-sign-in", "-weightUnit", "lb"]
        app.launch()
        let resume = app.buttons["resumeButton"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()

        XCTAssertTrue(setChip.waitForLabel(containing: "Set 2 of 3"))
        XCTAssertEqual(app.staticTexts["nowExercise"].label, "Lat pulldown")
        XCTAssertTrue(app.descendants(matching: .any)["restoredBanner"].exists)
        XCTAssertEqual(weight.value as? String, "100")
        XCTAssertEqual(reps.value as? String, "12")
        XCTAssertFalse(app.staticTexts["lastLoggedLine"].exists)
    }
}

extension XCUIElement {
    /// Waits until the element is enabled (the 700 ms lock has passed).
    func waitForEnabled(timeout: TimeInterval = 5) -> Bool {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: self)
        return XCTWaiter.wait(for: [done], timeout: timeout) == .completed
    }

    func waitForHittable(timeout: TimeInterval = 5) -> Bool {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: self)
        return XCTWaiter.wait(for: [done], timeout: timeout) == .completed
    }

    func waitForLabel(containing text: String, timeout: TimeInterval = 5) -> Bool {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: self)
        return XCTWaiter.wait(for: [done], timeout: timeout) == .completed
    }
}

/// Glance pass item 29 (P5): the launch check runs when enabled and Settings
/// shows its result.
final class DiaryCheckUITests: XCTestCase {
    @MainActor
    func testLaunchCheckShowsMatchInSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-skip-sign-in", "-reset-store", "-enable-diary-check"]
        app.launch()
        app.buttons["More"].tap()
        let status = app.staticTexts["diaryCheckStatus"]
        // The Account section pushes the diary check below the fold, and the
        // list only builds rows on screen: scroll until it appears.
        for _ in 0..<6 where !status.waitForExistence(timeout: 2) {
            app.swipeUp()
        }
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.waitForLabel(containing: "Match"), status.label)
    }
}
