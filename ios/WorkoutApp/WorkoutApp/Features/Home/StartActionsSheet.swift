import SwiftUI

/// The **+** menu: a bottom sheet with two groups of actions (redesign,
/// JBN-decision, 2026-12-01). It replaces the system confirmation dialog.
/// Resume and Start next day aren't here, because Home's Today and Next cards
/// already have those buttons.
///
/// The sheet only reports the chosen action. `RootView` runs it after the
/// sheet has closed, so the action's own sheet or picker can open.
struct StartActionsSheet: View {
    var onChoose: (HomeAction) -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Item: Identifiable {
        let action: HomeAction
        let title: String
        let symbol: String
        var id: String { title }
    }

    private static let workout = [
        Item(action: .startFree, title: "Start free session", symbol: "figure.strengthtraining.traditional"),
        Item(action: .logActivity, title: "Log activity", symbol: "figure.run"),
    ]
    private static let importWorkout = [
        Item(action: .importProgram, title: "Import program", symbol: "doc.badge.plus"),
        Item(action: .importText, title: "Import text or link", symbol: "link"),
        Item(action: .importPhoto, title: "Import from photo", symbol: "photo"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("Workout", Self.workout)
            group("Import workout", Self.importWorkout)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    private func group(_ title: String, _ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider().overlay(Theme.cardStroke).padding(.leading, 64)
                    }
                    row(item)
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardStroke, lineWidth: 1))
        }
    }

    private func row(_ item: Item) -> some View {
        Button {
            onChoose(item.action)
            dismiss()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: item.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 34, height: 34)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityIdentifier(item.title)
    }
}
