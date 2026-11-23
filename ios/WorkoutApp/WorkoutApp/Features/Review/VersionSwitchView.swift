import SwiftData
import SwiftUI
import WorkoutCore

/// When a program already exists, the user must choose when and where the new
/// version starts (design entry #62). Nothing is preselected.
struct VersionSwitchView: View {
    enum Choice: Equatable {
        case continueNow(day: Int)
        case nextWeek
        case startOver
    }

    let built: BuiltProgram
    var onSave: (Choice) -> Void

    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Choice?
    @State private var current: VersionView?
    @State private var nextIndex = 0
    @State private var doneThisWeek: Set<Int> = []
    @State private var firstExercises: [String] = []

    private var reorderWarning: String? {
        guard let current, nextIndex < current.dayLabels.count, nextIndex < built.dayLabels.count else { return nil }
        let old = current.dayLabels[nextIndex], new = built.dayLabels[nextIndex]
        return old == new ? nil : "The new version reorders the days. Day \(nextIndex + 1) is now \(new) (was \(old))."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gutter) {
                    HStack(alignment: .top, spacing: 12) {
                        column(title: "Current version", labels: current?.dayLabels ?? [], done: doneThisWeek, extra: [])
                        column(title: "New version", labels: built.dayLabels, done: [], extra: firstExercises)
                    }
                    if let reorderWarning {
                        Label(reorderWarning, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.orange)
                            .glassCard()
                    }
                    VStack(spacing: 10) {
                        option(.continueNow(day: min(nextIndex, max(built.dayLabels.count - 1, 0))),
                               title: "Switch now, continue at Day \(min(nextIndex, max(built.dayLabels.count - 1, 0)) + 1)",
                               detail: "Keep your place in the week.")
                        option(.nextWeek, title: "Finish this week, start the new version at Day 1 next week",
                               detail: "You can change or cancel this until the week wraps.")
                        option(.startOver, title: "Switch now, start at Day 1", detail: "Begin the new version from the top.")
                    }
                }
                .padding(Theme.gutter)
            }
            .background(Theme.screenBackground)
            .navigationTitle("When should it start?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if let choice { onSave(choice) } }
                        .disabled(choice == nil)
                        .accessibilityIdentifier("switchSaveButton")
                }
            }
            .task { load() }
        }
        .preferredColorScheme(.dark)
    }

    private func column(title: String, labels: [String], done: Set<Int>, extra: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.bold()).foregroundStyle(Theme.textSecondary)
            ForEach(labels.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if done.contains(i) { Image(systemName: "checkmark").foregroundStyle(Theme.green) }
                        Text(labels[i]).font(.footnote.bold()).lineLimit(2)
                    }
                    if i < extra.count { Text(extra[i]).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassCard(padding: 12)
    }

    private func option(_ value: Choice, title: String, detail: String) -> some View {
        Button {
            choice = value
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: choice == value ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(choice == value ? Theme.accent : Theme.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.bold()).multilineTextAlignment(.leading)
                    Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .glassCard()
        }
        .buttonStyle(.plain)
    }

    private func load() {
        current = try? store.activeVersion()
        if let current, let rotation = try? store.rotation() {
            nextIndex = rotation.next(dayCount: current.dayLabels.count) ?? 0
            let week = WeekStats.weekInterval(containing: Date())
            let start = week.start, vid = current.versionId
            let sessions = (try? store.context.fetch(FetchDescriptor<SessionView>(
                predicate: #Predicate { $0.startedAt >= start && $0.finishedAt != nil && $0.versionId == vid }))) ?? []
            doneThisWeek = Set(sessions.compactMap(\.dayIndex))
        }
        if let program = try? CoreBridge.program(json: built.programJson), let week = program.weeks.first {
            firstExercises = week.days.map { day in
                for block in day.blocks {
                    if case .exercises(_, let slots, _) = block, let name = slots.first?.options.first { return name }
                }
                return ""
            }
        }
    }
}
