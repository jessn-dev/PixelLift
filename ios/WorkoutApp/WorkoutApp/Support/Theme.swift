import SwiftUI

/// The app's visual style (Epic 1 design, "Visual design"): dark background,
/// blue gradient header, frosted glass cards, progress rings, stat tiles.
enum Theme {
    static let background = Color(red: 0.04, green: 0.05, blue: 0.07)
    static let headerBlue = Color(red: 0.20, green: 0.38, blue: 0.70)
    static let card = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.10)
    static let textSecondary = Color.white.opacity(0.62)

    static let accent = Color(red: 0.27, green: 0.56, blue: 1.0)
    static let red = Color(red: 1.0, green: 0.25, blue: 0.32)
    static let orange = Color(red: 1.0, green: 0.50, blue: 0.13)
    static let blue = Color(red: 0.30, green: 0.66, blue: 1.0)
    static let green = Color(red: 0.36, green: 0.85, blue: 0.42)

    static let corner: CGFloat = 24
    static let gutter: CGFloat = 16

    /// The screen background: near-black with a blue glow at the top.
    static var screenBackground: some View {
        ZStack(alignment: .top) {
            background
            LinearGradient(colors: [headerBlue.opacity(0.85), headerBlue.opacity(0.25), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 340)
        }
        .ignoresSafeArea()
    }
}

/// A frosted glass card. Native glass on iOS 26 and later; blur material
/// with a light stroke on iOS 17-25.
struct GlassCard: ViewModifier {
    var padding: CGFloat = Theme.gutter

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
        if #available(iOS 26.0, *) {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular.tint(Color.white.opacity(0.03)), in: shape)
        } else {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial.opacity(0.55), in: shape)
                .background(Theme.card, in: shape)
                .overlay(shape.stroke(Theme.cardStroke, lineWidth: 1))
        }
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
            Divider().overlay(Color.white.opacity(0.12))
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(title: String) {
        self.title = title
        self.trailing = EmptyView()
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
                .foregroundStyle(.white.opacity(0.85))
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

/// A large primary button that fills the card width.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(.white)
            .background(color.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A quieter secondary button.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(.white)
            .background(Color.white.opacity(configuration.isPressed ? 0.16 : 0.08),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
