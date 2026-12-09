import SwiftData
import SwiftUI
import WorkoutCore

/// The program (design entry #67): versions, the active version's days and
/// blocks, and a pending switch with Cancel.
struct ProgramDetailView: View {
    /// The program to show; the active program when nil.
    var programId: UUID? = nil
    @Environment(EventStore.self) private var store
    @Query(sort: \VersionView.versionNo, order: .reverse) private var versions: [VersionView]
    @State private var rotation = Rotation()
    @State private var program: Program?
    @State private var error: String?
    /// A workout is started and not finished or ended: no reset (follow-up
    /// decision 1, 2026-12-04).
    @State private var workoutOpen = false
    @State private var confirmStartOver = false
    /// Progression rules per exercise name for the shown program (2026-12-04).
    @State private var rules: [String: ProgressionRule] = [:]
    @State private var editing: RuleTarget?
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue

    /// The exercise whose rule is being set.
    struct RuleTarget: Identifiable {
        var name: String
        var top: Int?
        var id: String { name }
    }

    private var active: VersionView? { versions.first { $0.versionId == rotation.activeVersionId } }
    /// The shown program's id: the given one, else the active program's.
    private var shownProgramId: UUID? { programId ?? active?.programId }
    /// The shown program's versions, newest first.
    private var programVersions: [VersionView] { versions.filter { $0.programId == shownProgramId } }
    private var pending: VersionView? { versions.first { $0.versionId == rotation.pendingVersionId } }
    /// The active version, when this screen shows the active program.
    private var activeShown: VersionView? {
        guard let active, active.programId == shownProgramId else { return nil }
        return active
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gutter) {
                if let error { Text(error).foregroundStyle(Theme.red).glassCard() }
                if let pending { pendingCard(pending) }
                if let program, let week = program.weeks.first {
                    ForEach(week.days.indices, id: \.self) { i in dayCard(week.days[i]) }
                } else {
                    Text("No program yet.").foregroundStyle(Theme.textSecondary).glassCard()
                }
                if let activeShown { startOverCard(activeShown) }
                versionsCard
            }
            .padding(Theme.gutter)
        }
        .background(Theme.screenBackground)
        .navigationTitle("Program")
        .task(id: store.revision) { load() }
        .sheet(item: $editing) { target in
            if let pid = shownProgramId {
                let unit = WeightUnit(rawValue: unitRaw) ?? .kg
                ProgressionRuleView(programId: pid, exerciseName: target.name, top: target.top,
                                    rule: rules[target.name] ?? .defaults(unit))
            }
        }
        .alert("Start program over?", isPresented: $confirmStartOver) {
            Button("Cancel", role: .cancel) {}
            Button("Start over", role: .destructive) { if let activeShown { startOver(activeShown) } }
        } message: {
            Text("Your next workout will start at Cycle 1, Day 1. Your workout history will not be deleted.")
        }
    }

    /// "Start over at Day 1" (program reset, JBN-decisions 2026-12-04, R1 to
    /// R4 A): the next workout is Cycle 1, Day 1. History is never changed.
    private func startOverCard(_ v: VersionView) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Start over at Day 1") { confirmStartOver = true }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(workoutOpen)
                .accessibilityIdentifier("startOverButton")
            if workoutOpen {
                Text("Finish or end your current workout before restarting this program.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("startOverNote")
            }
        }
        .glassCard()
    }

    /// The same event as "Make active, start at Day 1", on the active version.
    private func startOver(_ v: VersionView) {
        do {
            try store.append(.versionActivated(VersionActivated(programId: v.programId, versionId: v.versionId,
                                                                startDayIndex: 0, mode: .startOver)))
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func pendingCard(_ v: VersionView) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "Scheduled switch")
            Text("Version \(v.versionNo) starts at Day 1 when this cycle ends.")
                .foregroundStyle(Theme.textSecondary)
            Button("Cancel the switch") {
                do {
                    try store.append(.versionSwitchCancelled(VersionSwitch(programId: v.programId, versionId: v.versionId)))
                } catch {
                    self.error = error.localizedDescription
                }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .glassCard()
    }

    private func dayCard(_ day: Day) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: day.label)
            ForEach(day.blocks.indices, id: \.self) { b in
                if case .exercises(let title, let slots, _) = day.blocks[b] {
                    VStack(alignment: .leading, spacing: 4) {
                        if let title { Text(title.uppercased()).font(.caption.bold()).foregroundStyle(Theme.textSecondary) }
                        ForEach(slots.indices, id: \.self) { s in
                            let slot = slots[s]
                            let name = slot.options.first ?? "Exercise"
                            // Tap an exercise to set its progression rule (2026-12-04).
                            Button {
                                editing = RuleTarget(name: name, top: Self.repTop(slot))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(name).font(.body).foregroundStyle(Theme.textPrimary)
                                    HStack {
                                        ForEach(chips(slot), id: \.self) { Chip(text: $0) }
                                        if let rule = rules[name] { Chip(text: rule.kind.title, color: Theme.green) }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("programExercise-\(name)")
                        }
                    }
                }
            }
        }
        .glassCard()
    }

    /// The top of the first working group's rep target (10 in 8-10, 5 in 5),
    /// or nil when it isn't reps.
    static func repTop(_ slot: Slot) -> Int? {
        guard let g = slot.sets.first(where: { !$0.warmUp }), case .reps(let q) = g.target else { return nil }
        return Int(q.hi)
    }

    private func chips(_ slot: Slot) -> [String] {
        var sets = 0
        var warmUps = 0
        var target = ""
        for g in slot.sets {
            let n = SetSequence.setCount(g.count)
            // Warm-ups (2026-12-07) are their own chip, never in the set count.
            if g.warmUp {
                warmUps += n
                continue
            }
            sets += n
            if target.isEmpty { target = PlannedSet.describe(g.target) }
        }
        let warm = warmUps == 0 ? [] : [warmUps == 1 ? "1 warm-up" : "\(warmUps) warm-ups"]
        return warm + ["\(sets) sets", target]
    }

    private var versionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(title: "Versions")
            ForEach(programVersions) { v in
                HStack {
                    Text("Version \(v.versionNo)")
                    if v.versionId == rotation.activeVersionId { Chip(text: "active", color: Theme.green) }
                    if v.versionId == rotation.pendingVersionId { Chip(text: "next cycle", color: Theme.orange) }
                    Spacer()
                    Text(v.savedAt, format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .glassCard()
    }

    private func load() {
        do {
            rotation = try store.rotation()
            workoutOpen = try store.openSession() != nil
            if let pid = shownProgramId { rules = try store.progressionRules(programId: pid) }
            let shown: VersionView? = if let programId {
                versions.filter { $0.programId == programId }.first { $0.versionId == rotation.activeVersionId }
                    ?? versions.first { $0.programId == programId }
            } else {
                try store.activeVersion()
            }
            if let v = shown {
                program = try CoreBridge.program(json: v.programJson)
            } else {
                program = nil
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
