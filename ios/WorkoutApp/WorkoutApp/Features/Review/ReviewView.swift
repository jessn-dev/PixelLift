import SwiftData
import SwiftUI
import WorkoutCore

/// The review screen (design entry #60): sheet picker, days with ✅ ⚠️ 🟥 rows
/// and their source cells, the ParseReport, add and delete rows, and Save.
struct ReviewView: View {
    let draftId: UUID
    var onFinished: () -> Void

    @Environment(EventStore.self) private var store
    @Environment(ImportCoordinator.self) private var importer
    @State private var file: ImportDraftFile?
    @State private var draft: ImportDraft?
    @State private var rows: [RowTextDTO] = []
    @State private var editing: RowTextDTO?
    @State private var error: String?
    /// Counts sheet changes, so a slower earlier reparse can't replace a newer one.
    @State private var sheetRequest = 0
    @State private var showReport = false
    @State private var built: BuiltProgram?
    @State private var showSwitch = false
    /// An active program exists: save as its new version, or a new program?
    @State private var askTarget = false
    @State private var activeTitle = ""
    @State private var saving = false
    @State private var showDiagnostics = false

    private var canSave: Bool { ReviewRows.canSave(rows) }
    private var unreadableCount: Int { rows.filter { ReviewRows.status(of: $0).isUnreadable && !$0.acknowledged }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gutter) {
                if let error { Text(error).foregroundStyle(Theme.red).glassCard() }
                // Not for typed text or templates: line by line is the normal
                // way to read those.
                if let draft, draft.recognizer == "fallback", draft.fileKind != "text" {
                    // Import phase 2: a layout no recognizer knows, read line by line.
                    Label("This layout wasn't recognized, so PixelLift read it line by line. Check every row before saving: exercises, sets and reps, and the day each one is in.",
                          systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.orange)
                        .glassCard()
                        .accessibilityIdentifier("fallbackNotice")
                }
                if let draft, let file { summaryCard(draft, file) }
                ForEach(dayGroups, id: \.headingIndex) { group in dayCard(group) }
                if let draft { reportCard(draft) }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        .background(Theme.screenBackground)
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { saveBar }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Export diagnostics") { showDiagnostics = true }
                    Button("Discard draft", role: .destructive) { discard() }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task { load() }
        .onChange(of: rows) { autosave() }
        .sheet(item: $editing) { row in
            RowEditorView(row: row, nextRow: next(after: row)) { result in apply(result, replacing: row) }
        }
        .confirmationDialog("Save as", isPresented: $askTarget, titleVisibility: .visible) {
            Button("New version of \(activeTitle)") { showSwitch = true }
                .accessibilityIdentifier("saveAsNewVersionButton")
            Button("New program") { if let built { save(built, choice: nil, asNewProgram: true) } }
                .accessibilityIdentifier("saveAsNewProgramButton")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A new program becomes the active one; your history and other programs stay.")
        }
        .sheet(isPresented: $showSwitch) {
            if let built { VersionSwitchView(built: built) { choice in save(built, choice: choice) } }
        }
        .sheet(isPresented: $showDiagnostics) {
            if let file { DiagnosticsExportView(fileName: file.fileName, bytes: importer.inbox.bytes(cachedFileName: file.cachedFileName), sheets: file.selectedSheets) }
        }
    }

    // MARK: - Sections

    private func summaryCard(_ draft: ImportDraft, _ file: ImportDraftFile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(file.fileName).font(.headline).lineLimit(1)
            Menu {
                ForEach(draft.sheetRanking, id: \.name) { s in
                    Button(s.name) { changeSheet(to: s.name) }
                }
            } label: {
                HStack {
                    Label(file.selectedSheets.joined(separator: ", "), systemImage: "tablecells")
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .padding(12)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityIdentifier("sheetPicker")
            HStack(spacing: 8) {
                let counts = statusCounts
                Chip(text: "\(counts.ok) ok", symbol: "checkmark.circle.fill", color: Theme.green)
                Chip(text: "\(counts.unsure) unsure", symbol: "exclamationmark.triangle.fill", color: Theme.orange)
                Chip(text: "\(counts.unreadable) unreadable", symbol: "xmark.octagon.fill", color: Theme.red)
            }
        }
        .glassCard()
    }

    private struct DayGroup {
        var headingIndex: Int
        var label: String
        var indices: [Int]
    }

    /// Rows grouped under their day heading, in row order.
    private var dayGroups: [DayGroup] {
        var groups: [DayGroup] = []
        for (i, row) in rows.enumerated() {
            switch row.kind {
            case .dayHeading:
                groups.append(DayGroup(headingIndex: i, label: row.exerciseText, indices: []))
            case .exercise, .sectionLabel:
                if groups.isEmpty { groups.append(DayGroup(headingIndex: -1, label: "Day 1", indices: [])) }
                groups[groups.count - 1].indices.append(i)
            case .note:
                break
            }
        }
        return groups
    }

    private func dayCard(_ group: DayGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: group.label) {
                Button {
                    addRow(after: group.indices.last ?? group.headingIndex)
                } label: { Image(systemName: "plus.circle") }
                .accessibilityLabel("Add row to \(group.label)")
            }
            ForEach(group.indices, id: \.self) { i in
                if i < rows.count { rowView(rows[i]) }
            }
        }
        .glassCard()
    }

    private func rowView(_ row: RowTextDTO) -> some View {
        let status = ReviewRows.status(of: row)
        let color: Color = switch status {
        case .ok: Theme.green
        case .unsure: Theme.orange
        case .unreadable: row.acknowledged ? Theme.orange : Theme.red
        }
        return Button {
            editing = row
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: status.symbol).foregroundStyle(color).font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.kind == .sectionLabel ? row.exerciseText.uppercased() : row.exerciseText)
                        .font(row.kind == .sectionLabel ? .caption.bold() : .body)
                        .multilineTextAlignment(.leading)
                    if !row.prescriptionText.isEmpty {
                        Text(row.prescriptionText).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                    if let message = status.message {
                        Text(row.acknowledged ? "Kept as is: \(message)" : message)
                            .font(.caption).foregroundStyle(color)
                    }
                    if let src = source(of: row) {
                        Text(src).font(.caption2).foregroundStyle(Theme.textSecondary.opacity(0.8))
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reviewRow-\(row.rowId)")
        .contextMenu {
            Button("Edit") { editing = row }
            Button("Delete row", role: .destructive) { rows.removeAll { $0.rowId == row.rowId } }
        }
    }

    private func reportCard(_ draft: ImportDraft) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation { showReport.toggle() }
            } label: {
                HStack {
                    Text("Parse report (\(draft.report.items.count))").font(.headline)
                    Spacer()
                    Image(systemName: showReport ? "chevron.up" : "chevron.down")
                }
            }
            .buttonStyle(.plain)
            if showReport {
                ForEach(Array(draft.report.items.enumerated()), id: \.offset) { _, item in
                    Label(item.message, systemImage: icon(item.severity))
                        .font(.footnote)
                        .foregroundStyle(item.severity == .info ? Theme.textSecondary : (item.severity == .warning ? Theme.orange : Theme.red))
                }
            }
        }
        .glassCard()
    }

    private var saveBar: some View {
        VStack(spacing: 6) {
            if unreadableCount > 0 {
                Text("\(unreadableCount) row(s) can't be read. Fix them, or open them and choose \"Keep as is\".")
                    .font(.caption).foregroundStyle(Theme.orange)
            }
            Button(saving ? "Saving…" : "Save program") { startSave() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave || saving)
                .opacity(canSave ? 1 : 0.4)
                .accessibilityIdentifier("saveProgramButton")
        }
        .padding(Theme.gutter)
        .background(.ultraThinMaterial)
    }

    // MARK: - Data

    private var statusCounts: (ok: Int, unsure: Int, unreadable: Int) {
        var c = (ok: 0, unsure: 0, unreadable: 0)
        for r in rows where r.kind == .exercise {
            switch ReviewRows.status(of: r) {
            case .ok: c.ok += 1
            case .unsure: c.unsure += 1
            case .unreadable: c.unreadable += 1
            }
        }
        return c
    }

    private func source(of row: RowTextDTO) -> String? {
        guard let d = draft?.rows.first(where: { $0.rowId == row.rowId }), let r = d.src.row else {
            return row.kind == .exercise ? "Added row" : nil
        }
        return "\(d.src.sheet) · row \(r)"
    }

    private func icon(_ s: Severity) -> String {
        switch s {
        case .info: "info.circle"
        case .warning: "exclamationmark.triangle"
        case .unreadable: "xmark.octagon"
        }
    }

    private func load() {
        do {
            let f = try importer.drafts.load(draftId)
            let d = try importDraftFromJson(json: f.draftJson)
            file = f
            draft = d
            rows = f.editedRows ?? CoreBridge.rowTexts(d).map(RowTextDTO.init)
        } catch {
            self.error = "This draft couldn't be opened: \(error.localizedDescription)"
        }
    }

    private func autosave() {
        guard var f = file else { return }
        f.editedRows = rows
        try? importer.drafts.save(f)
        file = f
    }

    private func next(after row: RowTextDTO) -> RowTextDTO? {
        guard let i = rows.firstIndex(where: { $0.rowId == row.rowId }), i + 1 < rows.count,
              rows[i + 1].kind == .exercise else { return nil }
        return rows[i + 1]
    }

    private func apply(_ result: RowEditorView.Result, replacing row: RowTextDTO) {
        guard let i = rows.firstIndex(where: { $0.rowId == row.rowId }) else { return }
        switch result {
        case .updated(let r):
            rows[i] = r
        case .deleted:
            rows.remove(at: i)
        case .split(let first, let second):
            var s = second
            s.rowId = ReviewRows.nextId(rows)
            rows[i] = first
            rows.insert(s, at: i + 1)
        case .merged(let merged):
            rows[i] = merged
            if i + 1 < rows.count { rows.remove(at: i + 1) }
        }
    }

    private func addRow(after index: Int) {
        let new = RowTextDTO(rowId: ReviewRows.nextId(rows), kind: .exercise, exerciseText: "", prescriptionText: "")
        let at = min(max(index + 1, 0), rows.count)
        rows.insert(new, at: at)
        editing = new
    }

    private func changeSheet(to name: String) {
        guard let f = file else { return }
        sheetRequest += 1
        let request = sheetRequest
        // Back to the sheet already shown: nothing to parse, but the bump above
        // drops a change to another sheet that is still running.
        guard f.selectedSheets != [name] else { return }
        Task {
            do {
                let updated = try await importer.reparse(f, sheets: [name])
                guard request == sheetRequest else { return }
                try importer.drafts.save(updated)
                file = updated
                draft = try importDraftFromJson(json: updated.draftJson)
                rows = CoreBridge.rowTexts(draft!).map(RowTextDTO.init)
                error = nil
            } catch {
                guard request == sheetRequest else { return }
                self.error = (error as? UserFacingError)?.message ?? error.localizedDescription
            }
        }
    }

    private func discard() {
        // Drops a sheet change still running: it would save the draft again
        // after this deletes it.
        sheetRequest += 1
        if let file { importer.discard(file) }
        onFinished()
    }

    private func startSave() {
        guard let f = file else { return }
        // A sheet change still running would swap the rows under this save,
        // or save the draft again after the save deletes it.
        sheetRequest += 1
        saving = true
        Task {
            defer { saving = false }
            do {
                let b = try await CoreBridge.build(draftJson: f.draftJson, rows: rows.map(\.rowText))
                if f.asNewProgram == true {
                    save(b, choice: nil, asNewProgram: true)
                } else if let active = try store.activeVersion() {
                    built = b
                    activeTitle = (try? store.context.fetch(FetchDescriptor<ProgramView>()))?
                        .first { $0.programId == active.programId }.map { ProgramsView.displayName($0.title) } ?? "your program"
                    askTarget = true
                } else {
                    save(b, choice: nil, asNewProgram: true)
                }
            } catch {
                self.error = (error as? UserFacingError)?.message ?? error.localizedDescription
            }
        }
    }

    /// Appends `ProgramVersionSaved` plus the activation or scheduled switch in
    /// one batch, then deletes the draft and the cached file.
    /// Saves as a new version of the active program (with its start choice),
    /// or as a new program that becomes active at Day 1. Switching programs
    /// never touches history: sessions keep their own version.
    private func save(_ b: BuiltProgram, choice: VersionSwitchView.Choice?, asNewProgram: Bool = false) {
        guard let f = file, let d = draft else { return }
        do {
            let existing = asNewProgram ? nil : try store.activeVersion()
            let programId = existing?.programId ?? UUIDv7.make()
            let versionId = UUIDv7.make()
            var events: [DiaryEvent] = [.programVersionSaved(ProgramVersionSaved(
                programId: programId, versionId: versionId, versionNo: (existing?.versionNo ?? 0) + 1,
                programJson: b.programJson, dayLabels: b.dayLabels, sourceFileName: f.fileName,
                sourceSha256: d.sourceSha256, parseReportJson: b.reportJson))]
            switch choice {
            case nil, .startOver:
                events.append(.versionActivated(VersionActivated(programId: programId, versionId: versionId, startDayIndex: 0, mode: .startOver)))
            case .continueNow(let day):
                events.append(.versionActivated(VersionActivated(programId: programId, versionId: versionId,
                                                                 startDayIndex: min(day, max(b.dayLabels.count - 1, 0)), mode: .now)))
            case .nextWeek:
                events.append(.versionSwitchScheduled(VersionSwitch(programId: programId, versionId: versionId)))
            }
            try store.append(events)
            importer.discard(f)
            showSwitch = false
            onFinished()
        } catch {
            self.error = "Not saved: \(error.localizedDescription)"
        }
    }
}
