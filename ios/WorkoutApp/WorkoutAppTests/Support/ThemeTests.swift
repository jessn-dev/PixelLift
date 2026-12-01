import Testing
@testable import WorkoutApp

/// Athletic Blue (2026-12-01): every text-on-background pair the app uses
/// meets WCAG AA. Normal text needs 4.5:1; large text and controls 3:1.
struct ThemeTests {
    private typealias P = Palette

    /// (text, background, minimum, where it's used)
    private let pairs: [(P.Hex, P.Hex, Double, String)] = [
        (P.paleCyan, P.deepBlue, 4.5, "main text on the screen background"),
        (P.softCyan, P.deepBlue, 4.5, "secondary text on the screen background"),
        (P.vibrantCyan, P.deepBlue, 4.5, "cyan labels and links on the screen background"),
        (P.paleCyan, P.card, 4.5, "main text on cards"),
        (P.softCyan, P.card, 4.5, "secondary text on cards"),
        (P.vibrantCyan, P.card, 4.5, "cyan labels on cards (risk 1 fix: darker cards)"),
        (P.paleCyan, P.darkCyan, 4.5, "text on raised and selected elements"),
        (P.softCyan, P.darkCyan, 4.5, "disabled button text"),
        (P.deepBlue, P.vibrantCyan, 4.5, "text on cyan buttons (risk 2 fix: dark text)"),
        (P.deepBlue, P.green, 4.5, "text on green"),
        (P.deepBlue, P.orange, 4.5, "text on orange"),
        (P.deepBlue, P.red, 4.5, "text on red (Finish session)"),
        (P.green, P.card, 3, "green icons and progress on cards"),
        (P.orange, P.card, 4.5, "orange warnings on cards"),
        (P.red, P.card, 4.5, "red errors on cards"),
        (P.darkCyan, P.deepBlue, 1.5, "card border against the background (visible edge)"),
        (P.softCyan, P.deepBlue, 4.5, "segmented picker: unselected label on the track"),
        (P.paleCyan, P.darkCyan, 4.5, "segmented picker: selected label"),
        (P.darkCyan, P.card, 1.2, "segmented picker: selected segment against a card row"),
    ]

    @Test func everyPairMeetsItsMinimum() {
        for (text, background, minimum, use) in pairs {
            let ratio = text.contrast(with: background)
            #expect(ratio >= minimum, "\(use): \(ratio) < \(minimum)")
        }
    }

    /// The two risks found in review stay fixed.
    @Test func theKnownFailuresAreNotUsed() {
        #expect(P.vibrantCyan.contrast(with: P.darkCyan) < 4.5, "why cards aren't Dark Cyan")
        #expect(P.Hex(0xFFFFFF).contrast(with: P.vibrantCyan) < 3, "why cyan buttons use dark text")
    }

    @Test func contrastMatchesTheWCAGFormula() {
        #expect(abs(P.Hex(0x000000).contrast(with: P.Hex(0xFFFFFF)) - 21) < 0.01)
        #expect(abs(P.deepBlue.contrast(with: P.vibrantCyan) - 7.95) < 0.05)
    }
}
