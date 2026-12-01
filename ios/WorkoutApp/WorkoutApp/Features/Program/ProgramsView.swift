import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// My Programs (author's decision, 2026-12-01): every saved program, one
/// active at a time. A program comes from a file, from text you write, or
/// from a PixelLift template (an editable copy). Switching never erases
/// history: each session keeps the version it was logged against.
struct ProgramsView: View {
    @Environment(EventStore.self) private var store
    @Environment(ImportCoordinator.self) private var importer
    @Environment(\.floatingBarInset) private var barInset
    @Query(sort: \ProgramView.title) private var programs: [ProgramView]
    @Query(sort: \VersionView.versionNo, order: .reverse) private var versions: [VersionView]
    @State private var rotation = Rotation()
    @State private var showTemplates = false
    @State private var showWrite = false
    @State private var showPicker = false
    @State private var switchTo: ProgramView?
    @State private var error: String?

    /// "Jesse_12_Week.xlsx" → "Jesse 12 Week".
    static func displayName(_ title: String) -> String {
        let base = (title as NSString).deletingPathExtension
        return (base.isEmpty ? title : base).replacingOccurrences(of: "_", with: " ")
    }

    private func latest(_ p: ProgramView) -> VersionView? { versions.first { $0.programId == p.programId } }
    private func isActive(_ p: ProgramView) -> Bool {
        versions.contains { $0.programId == p.programId && $0.versionId == rotation.activeVersionId }
    }

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(Theme.red) }
            if programs.isEmpty {
                Text("No programs yet. Start from a template, write your own, or import a file.")
                    .foregroundStyle(Theme.textSecondary)
                    .listRowBackground(Theme.card)
            }
            ForEach(programs.sorted { isActive($0) && !isActive($1) }) { p in
                NavigationLink {
                    ProgramDetailView(programId: p.programId)
                } label: {
                    row(p)
                }
                .listRowBackground(Theme.card)
                .swipeActions {
                    if !isActive(p) { Button("Make active") { switchTo = p }.tint(Theme.accent) }
                }
                .contextMenu {
                    if !isActive(p) { Button("Make active") { switchTo = p } }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, barInset, for: .scrollContent)
        .background(Theme.screenBackground)
        .navigationTitle("Programs")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showTemplates = true } label: { Label("Start from a template", systemImage: "square.grid.2x2") }
                    Button { showWrite = true } label: { Label("Write your own", systemImage: "square.and.pencil") }
                    Button { showPicker = true } label: { Label("Import a file", systemImage: "doc") }
                } label: {
                    Label("New program", systemImage: "plus")
                }
                .accessibilityIdentifier("newProgramMenu")
            }
        }
        .task(id: store.revision) { rotation = (try? store.rotation()) ?? Rotation() }
        .sheet(isPresented: $showTemplates) { TemplatePicker() }
        .sheet(isPresented: $showWrite) { ImportTextView(newProgram: true) }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: ImportCoordinator.pickerTypes) { result in
            if case .success(let url) = result { Task { await importer.importFile(at: url, asNewProgram: true) } }
        }
        .confirmationDialog("Make \(switchTo.map { Self.displayName($0.title) } ?? "") active?",
                            isPresented: Binding(get: { switchTo != nil }, set: { if !$0 { switchTo = nil } }),
                            titleVisibility: .visible) {
            Button("Make active, start at Day 1") { if let p = switchTo { activate(p) } }
                .accessibilityIdentifier("confirmActivateButton")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your workout history and your other programs stay as they are.")
        }
    }

    private func row(_ p: ProgramView) -> some View {
        let v = latest(p)
        return HStack(spacing: 12) {
            Image(systemName: "dumbbell.fill")
                .foregroundStyle(Theme.onFill)
                .frame(width: 40, height: 40)
                .background(isActive(p) ? Theme.accent : Theme.raised.opacity(0.9),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.displayName(p.title)).font(.headline)
                Text([v.map { "\($0.dayLabels.count) days" }, v.map { "version \($0.versionNo)" }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if isActive(p) { Chip(text: "Active", color: Theme.green) }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// Activates the program's newest version at Day 1. Sessions already
    /// logged keep their own version, so history is untouched.
    private func activate(_ p: ProgramView) {
        guard let v = latest(p) else { return }
        do {
            try store.append(.versionActivated(VersionActivated(programId: p.programId, versionId: v.versionId,
                                                                startDayIndex: 0, mode: .startOver)))
            error = nil
        } catch {
            self.error = "Not switched: \(error.localizedDescription)"
        }
        switchTo = nil
    }
}

/// The PixelLift starter templates: original, generic programs that open in
/// the review screen as an editable new program.
struct TemplatePicker: View {
    @Environment(ImportCoordinator.self) private var importer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(ProgramTemplates.all) { t in
                Button {
                    dismiss()
                    Task { await importer.importTemplate(t) }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.name).font(.headline).foregroundStyle(Theme.textPrimary)
                        Text(t.summary).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                .listRowBackground(Theme.card)
                .accessibilityIdentifier("template-\(t.name)")
            }
            .scrollContentBackground(.hidden)
            .background(Theme.screenBackground)
            .navigationTitle("Templates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
