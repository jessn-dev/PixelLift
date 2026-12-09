import XCTest

extension XCUIApplication {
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
