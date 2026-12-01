import SwiftUI

/// The Athletic Blue palette (gecdesigns.com "Athletic Blue"), turned around
/// for PixelLift's dark-only interface (JBN-decision, 2026-12-01). Every
/// text-on-background pair is checked by `ThemeTests` against WCAG AA:
/// 4.5:1 for normal text, 3:1 for large text and controls.
nonisolated enum Palette {
    /// A color as 0xRRGGBB, so tests can compute contrast.
    struct Hex: Equatable, Sendable {
        let value: UInt32
        init(_ value: UInt32) { self.value = value }
        var color: Color {
            Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
        }
        /// WCAG relative luminance.
        var luminance: Double {
            func channel(_ shift: UInt32) -> Double {
                let c = Double((value >> shift) & 0xFF) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        }
        /// WCAG contrast ratio with another color.
        func contrast(with other: Hex) -> Double {
            let (a, b) = (luminance, other.luminance)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
    }

    static let deepBlue = Hex(0x061826)     // screen background; text on bright fills
    static let card = Hex(0x083449)         // card surface (halfway to Dark Cyan): cyan text 5.8:1
    static let darkCyan = Hex(0x0B4F6C)     // borders, selected and raised elements
    static let vibrantCyan = Hex(0x01BAEF)  // actions, selection, progress
    static let softCyan = Hex(0xA7E8F2)     // secondary text
    static let paleCyan = Hex(0xF0FDFF)     // main text
    static let green = Hex(0x30D158)        // done
    static let orange = Hex(0xFF9F0A)       // warnings: pain, uneven plates, rows to check
    static let red = Hex(0xFF6961)          // errors, Finish session
}

/// The app's visual style: Athletic Blue on a dark background, solid cards
/// with a thin cyan border, cyan actions with dark text.
enum Theme {
    static let background = Palette.deepBlue.color
    static let headerBlue = Palette.darkCyan.color
    static let card = Palette.card.color
    static let cardStroke = Palette.darkCyan.color
    /// Selected and raised elements (chips, steppers, secondary buttons).
    /// Text on it is `textPrimary` or `textSecondary`, never `accent`.
    static let raised = Palette.darkCyan.color
    static let textPrimary = Palette.paleCyan.color
    static let textSecondary = Palette.softCyan.color
    /// Text and icons on accent, green, orange or red fills.
    static let onFill = Palette.deepBlue.color

    static let accent = Palette.vibrantCyan.color
    static let red = Palette.red.color
    static let orange = Palette.orange.color
    static let blue = Palette.vibrantCyan.color
    static let green = Palette.green.color

    static let corner: CGFloat = 24
    static let gutter: CGFloat = 16

    /// The screen background: Deep Blue with a Dark Cyan glow at the top.
    static var screenBackground: some View {
        ZStack(alignment: .top) {
            background
            LinearGradient(colors: [headerBlue.opacity(0.9), headerBlue.opacity(0.3), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 340)
        }
        .ignoresSafeArea()
    }
}

extension Theme {
    /// Segmented pickers (Cardio/Recovery, lb/kg, Text/Link): a Deep Blue
    /// track with Soft Cyan labels, and a Dark Cyan selected segment with
    /// Pale Cyan text (pairs checked in `ThemeTests`). SwiftUI has no style for
    /// these, so the UIKit appearance is set once at launch.
    static func applySegmentedControlAppearance() {
        let control = UISegmentedControl.appearance()
        control.backgroundColor = UIColor(background)
        control.selectedSegmentTintColor = UIColor(raised)
        control.setTitleTextAttributes([.foregroundColor: UIColor(textSecondary)], for: .normal)
        control.setTitleTextAttributes([.foregroundColor: UIColor(textPrimary)], for: .selected)
    }
}

/// A card: a solid surface with a thin Dark Cyan border. Solid rather than
/// frosted, so text contrast is the same everywhere (`ThemeTests`).
struct GlassCard: ViewModifier {
    var padding: CGFloat = Theme.gutter

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: shape)
            .overlay(shape.stroke(Theme.cardStroke, lineWidth: 1))
    }
}

extension View {
    func glassCard(padding: CGFloat = Theme.gutter) -> some View {
        modifier(GlassCard(padding: padding))
    }
}

/// A card title row: "Recent sessions ........ All".
struct CardHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                trailing
            }
            Divider().overlay(Theme.cardStroke)
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(title: String) {
        self.title = title
        self.trailing = EmptyView()
    }
}

/// A small progress ring with the count inside (History rows, redesign
/// 2026-12-01). Green when complete, cyan while partial.
struct ProgressRing: View {
    let fraction: Double
    var lineWidth: CGFloat = 5

    var body: some View {
        let done = fraction >= 1
        ZStack {
            Circle().stroke(Theme.raised, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(done ? Theme.green : Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if done {
                Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.green)
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

/// One progress value for the rings card.
struct RingValue: Identifiable {
    let id: String
    let label: String
    let symbol: String
    let color: Color
    let value: Int
    let goal: Int
    var unit: String = ""

    var fraction: Double { goal > 0 ? min(1, Double(value) / Double(goal)) : 0 }
}

/// Concentric progress rings, outermost first.
struct RingsView: View {
    let rings: [RingValue]
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            ForEach(Array(rings.enumerated()), id: \.element.id) { index, ring in
                let inset = CGFloat(index) * (lineWidth + 6)
                ZStack {
                    Circle().stroke(ring.color.opacity(0.18), lineWidth: lineWidth)
                    Circle()
                        .trim(from: 0, to: ring.fraction)
                        .stroke(ring.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: ring.color.opacity(0.6), radius: 6)
                }
                .padding(inset)
            }
            Image(systemName: "dumbbell.fill")
                .font(.title2)
                .foregroundStyle(Theme.textPrimary)
        }
        .animation(.easeOut(duration: 0.6), value: rings.map(\.fraction))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rings.map { "\($0.label) \($0.value) of \($0.goal)" }.joined(separator: ", "))
    }
}

/// "4 /05 Workouts" stat line beside the rings.
struct RingLegend: View {
    let ring: RingValue

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(ring.label, systemImage: ring.symbol)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .labelStyle(TintedIconLabel(color: ring.color))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(ring.value)").font(.title2.bold().monospacedDigit())
                Text("/\(ring.goal)\(ring.unit.isEmpty ? "" : " \(ring.unit)")")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

struct TintedIconLabel: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(color)
            configuration.title
        }
    }
}

/// A small rounded tag, for example "3 sets" or "5-8 reps".
struct Chip: View {
    let text: String
    var symbol: String?
    var color: Color = Theme.accent

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).foregroundStyle(color) }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.16), in: Capsule())
    }
}

/// A large primary button that fills the card width: a bright fill with
/// Deep Blue text (white on Vibrant Cyan would be 2.3:1). Disabled: Dark Cyan
/// with Soft Cyan text.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, color: color)
    }

    private struct PrimaryButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let color: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(isEnabled ? Theme.onFill : Theme.textSecondary)
                .background((isEnabled ? color : Theme.raised).opacity(configuration.isPressed ? 0.75 : 1),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// A quieter secondary button: Dark Cyan with Pale Cyan text (8.6:1).
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(Theme.textPrimary)
            .background(Theme.raised.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
