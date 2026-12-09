import SwiftUI

/// Every planned set for the day, grouped by exercise block (design entry #64).
/// Tapping a pending set makes it the NOW set; Skip set drops it on purpose
/// (glance pass §4).
struct SessionListView: View {
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue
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
                        SetRow(set: p, state: s, values: SetSequence.loggedSet(p, in: logged).map {
                            SetSequence.valuesText($0, unit: WeightUnit(rawValue: unitRaw) ?? .kg)
                        }) { onSelect(p) }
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
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("All sets")
        }
    }
}

private struct SetRow: View {
    enum State { case pending, done, skipped }

    let set: PlannedSet
    let state: State
    /// What was logged ("135 lb × 5"), shown in place of the target for a
    /// done set (TestFlight feedback: the weight should be shown here).
    var values: String?
    var onTap: () -> Void

    var body: some View {
        Button {
            if state == .pending { onTap() }
        } label: {
            HStack {
                Text("\(set.exerciseName) · \(set.isWarmUp ? "warm-up" : "set") \(set.setIndex + 1) · \(state == .done ? (values ?? set.targetText) : set.targetText)")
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
