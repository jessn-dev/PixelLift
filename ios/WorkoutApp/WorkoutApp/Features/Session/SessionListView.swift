import SwiftUI

/// Every planned set for the day, grouped by exercise block (design entry #64).
/// Tapping a pending set makes it the NOW set; Skip set drops it on purpose
/// (glance pass §4).
struct SessionListView: View {
    let plan: [PlannedSet]
    let logged: [SetView]
    let locked: Bool
    var onSelect: (PlannedSet) -> Void
    var onSkip: (PlannedSet) -> Void

    private struct BlockGroup: Identifiable {
        let id: Int
        let title: String
        let sets: [PlannedSet]
    }

    private var groups: [BlockGroup] {
        let byBlock = Dictionary(grouping: plan) { $0.slotRef.block }
        return byBlock.keys.sorted().map { key in
            let sets = byBlock[key] ?? []
            var names: [String] = []
            for p in sets where !names.contains(p.exerciseName) { names.append(p.exerciseName) }
            return BlockGroup(id: key, title: names.joined(separator: " + "), sets: sets)
        }
    }

    private func state(_ p: PlannedSet) -> SetRow.State {
        if SetProgress.isDone(p, in: logged) { return .done }
        if SetSequence.isLogged(p, in: logged) { return .skipped }
        return .pending
    }

    var body: some View {
        NavigationStack {
            List(groups) { group in
                Section(group.title) {
                    ForEach(group.sets) { p in
                        let s = state(p)
                        SetRow(set: p, state: s) { onSelect(p) }
                            .swipeActions {
                                if s == .pending {
                                    Button("Skip set") { onSkip(p) }
                                        .tint(Theme.orange)
                                        .disabled(locked)
                                        .accessibilityIdentifier("skipSetButton")
                                }
                            }
                            .contextMenu {
                                if s == .pending {
                                    Button("Skip set") { onSkip(p) }.disabled(locked)
                                }
                            }
                    }
                }
            }
            .navigationTitle("All sets")
        }
    }
}

private struct SetRow: View {
    enum State { case pending, done, skipped }

    let set: PlannedSet
    let state: State
    var onTap: () -> Void

    var body: some View {
        Button {
            if state == .pending { onTap() }
        } label: {
            HStack {
                Text("\(set.exerciseName) · set \(set.setIndex + 1) · \(set.targetText)")
                Spacer()
                switch state {
                case .done: Image(systemName: "checkmark").foregroundStyle(.green)
                case .skipped: Text("Skipped").font(.caption).foregroundStyle(Theme.orange)
                case .pending: EmptyView()
                }
            }
        }
        .foregroundStyle(state == .pending ? Color.primary : Color.secondary)
    }
}
