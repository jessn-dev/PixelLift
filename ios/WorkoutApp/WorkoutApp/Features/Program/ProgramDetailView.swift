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

    private var active: VersionView? { versions.first { $0.versionId == rotation.activeVersionId } }
    /// The shown program's id: the given one, else the active program's.
    private var shownProgramId: UUID? { programId ?? active?.programId }
    /// The shown program's versions, newest first.
    private var programVersions: [VersionView] { versions.filter { $0.programId == shownProgramId } }
    private var pending: VersionView? { versions.first { $0.versionId == rotation.pendingVersionId } }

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
                versionsCard
            }
            .padding(Theme.gutter)
        }
        .background(Theme.screenBackground)
        .navigationTitle("Program")
        .task(id: store.revision) { load() }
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
                            Text(slot.options.first ?? "Exercise").font(.body)
                            HStack {
                                ForEach(chips(slot), id: \.self) { Chip(text: $0) }
                            }
                        }
                    }
                }
            }
        }
        .glassCard()
    }

    private func chips(_ slot: Slot) -> [String] {
        var sets = 0
        var target = ""
        for g in slot.sets {
            let n = SetSequence.setCount(g.count)
            sets += n
            if target.isEmpty { target = PlannedSet.describe(g.target) }
        }
        return ["\(sets) sets", target]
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
