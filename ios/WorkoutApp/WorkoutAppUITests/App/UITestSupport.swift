import XCTest

/// Steps many UI tests share: launching, the debug program, relaunching,
/// writing a program, and typing into form fields.
extension XCUIApplication {
    /// A launched app, signed out of nothing (`-skip-sign-in`), with an
    /// empty store unless `reset` is false, and `unit` pinned when given.
    static func launched(unit: String? = "lb", reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments(unit: unit, reset: reset)
        app.launch()
        return app
    }

    /// The launch arguments for `launched(unit:reset:)` and `relaunch(unit:)`.
    static func arguments(unit: String?, reset: Bool) -> [String] {
        ["-skip-sign-in"] + (reset ? ["-reset-store"] : []) + (unit.map { ["-weightUnit", $0] } ?? [])
    }

    /// Loads the debug program and waits for Home's next day.
    func loadFixture() {
        buttons["loadFixtureButton"].tap()
        XCTAssertTrue(staticTexts["nextDayLabel"].waitForExistence(timeout: 15))
    }

    /// Quits and launches again on the same store.
    @MainActor
    func relaunch(unit: String? = "lb") {
        terminate()
        // Launching again before the old process is gone can kill the test run.
        XCTAssertTrue(wait(for: .notRunning, timeout: 10))
        launchArguments = Self.arguments(unit: unit, reset: false)
        launch()
    }

    /// Quits, launches again and taps Resume on Home.
    @MainActor
    func relaunchAndResume(unit: String? = "lb") {
        relaunch(unit: unit)
        let resume = buttons["resumeButton"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
    }

    /// Programs › New › Write your own, with the program `name` and its first
    /// exercise `exercise` typed in; the exercise form stays open.
    @MainActor
    func startWrittenProgram(name: String, exercise: String) {
        openProgramWriter()
        nameWrittenProgram(name, exercise: exercise)
    }

    /// Programs › New › Write your own, waiting for the form.
    @MainActor
    func openProgramWriter() {
        buttons["tab-Programs"].tap()
        let menu = buttons["newProgramMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        buttons["Write your own"].tap()
        XCTAssertTrue(textFields["writerName"].waitForExistence(timeout: 10))
    }

    /// In the open program form: types the program `name`, adds its first
    /// exercise and types `exercise`; the exercise form stays open.
    @MainActor
    func nameWrittenProgram(_ name: String, exercise: String) {
        let nameField = textFields["writerName"]
        nameField.tap()
        nameField.typeText(name)
        buttons["writerAddExercise-0"].tap()
        let exerciseField = textFields["writerExerciseName"]
        XCTAssertTrue(exerciseField.waitForExistence(timeout: 10))
        exerciseField.tap()
        exerciseField.typeText(exercise)
    }

    /// From the open exercise form: back, Next, Save, and Home's next day.
    @MainActor
    func saveWrittenProgram(exercise: String) {
        navigationBars[exercise].buttons.element(boundBy: 0).tap()
        buttons["writerNext"].tap()
        let save = buttons["saveProgramButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        XCTAssertTrue(save.isEnabled, "every written line reads with no problems")
        save.tap()
        XCTAssertTrue(staticTexts["nextDayLabel"].waitForExistence(timeout: 10))
    }

    /// Taps Log set once it is enabled (the 700 ms lock after each log), waits
    /// for the set card to move on, then for the lock to clear, so the next
    /// tap isn't dropped. Checking "enabled" right after the tap could pass
    /// before the lock engaged on a slow runner. After the last set the card
    /// and button go away ("all done"), which also counts.
    func logSet() {
        let button = buttons["logSetButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(button.waitForEnabled(timeout: 5))
        let chip = descendants(matching: .any)["setChip"]
        let before = chip.exists ? chip.label : ""
        button.tap()
        let moved = NSPredicate(format: "exists == false OR label != %@", before)
        let advance = XCTNSPredicateExpectation(predicate: moved, object: chip)
        XCTAssertEqual(XCTWaiter().wait(for: [advance], timeout: 5), .completed, "the set card didn't move on")
        let settled = NSPredicate(format: "exists == false OR enabled == true")
        let wait = XCTNSPredicateExpectation(predicate: settled, object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [wait], timeout: 5), .completed)
    }

    /// Finish session › Finish, waiting for the confirmation button, then
    /// closes Workout Complete when it shows.
    func finishWorkout() {
        buttons["finishButton"].tap()
        let confirm = buttons["confirmFinishButton"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        // Workout Complete (redesign 2026-12-01).
        let done = buttons["completeDoneButton"]
        if done.waitForExistence(timeout: 5) { done.tap() }
    }

    /// Drags the first list up in short steps until `field` is on screen
    /// and above the keyboard, so a tap gives it focus. Short steps never
    /// skip past a row the way `swipeUp()` can.
    @MainActor
    func reveal(_ field: XCUIElement, steps: Int = 6) {
        let list = collectionViews.firstMatch
        for _ in 0..<steps {
            let keyboard = keyboards.firstMatch
            let covered = keyboard.exists && field.exists && field.frame.maxY > keyboard.frame.minY - 8
            guard !field.exists || !field.isHittable || covered else { return }
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
    }

    /// Reveals `field`, taps it and types `text`.
    @MainActor
    func enter(_ text: String, in field: XCUIElement) {
        reveal(field)
        field.tap()
        field.typeText(text)
    }
}
