import SwiftUI
import WorkoutCore

/// Edits one row (design entry #61): exercise and prescription text, a live
/// preview with a 150 ms debounce, canonical examples, and quick buttons.
struct RowEditorView: View {
    enum Result {
        case updated(RowTextDTO)
        case deleted
        case split(RowTextDTO, RowTextDTO)
        case merged(RowTextDTO)
    }

    let row: RowTextDTO
    let nextRow: RowTextDTO?
    var onDone: (Result) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var exercise = ""
    @State private var prescription = ""
    @State private var acknowledged = false
    @State private var exercisePreview = ""
    @State private var prescriptionPreview = ""
    @State private var exerciseError: String?
    @State private var prescriptionError: String?
    @State private var members: [String] = []
    @State private var actionError: String?

    private var current: RowTextDTO {
        RowTextDTO(rowId: row.rowId, kind: row.kind, exerciseText: exercise, prescriptionText: prescription, acknowledged: acknowledged)
    }

    private var status: ReviewStatus { ReviewRows.status(of: current) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Exercise", text: $exercise, axis: .vertical)
                            .accessibilityIdentifier("editorExercise")
                        previewLine(exercisePreview, error: exerciseError)
                    } header: { Text("Exercise") }

                    if row.kind == .exercise {
                        Section {
                            TextField("Sets and reps", text: $prescription)
                                .accessibilityIdentifier("editorPrescription")
                            previewLine(prescriptionPreview, error: prescriptionError)
                        } header: {
                            Text("Sets and reps")
                        } footer: {
                            Text("Examples: 3sets 8-12 reps · 4sets 12,10,8,6 reps + 1 dropset 15 · 2sets 60sec")
                        }

                        Section("Quick changes") {
                            HStack {
                                quick("Sets −") { try quickAction(.setsDecrement) }
                                quick("Sets +") { try quickAction(.setsIncrement) }
                            }
                            quick("Last set → drop set") { try quickAction(.lastSetToDropSet) }
                            if members.count >= 2 {
                                quick("Split superset into two rows") { try split() }
                            }
                            if let nextRow {
                                quick("Merge with next row (\(nextRow.exerciseText))") { try merge(with: nextRow) }
                            }
                            if let actionError { Text(actionError).font(.caption).foregroundStyle(Theme.red) }
                        }

                        if status.isUnreadable || acknowledged {
                            Section {
                                Toggle("Keep as is", isOn: $acknowledged)
                                    .accessibilityIdentifier("keepAsIsToggle")
                            } footer: {
                                Text("The row is saved as written and marked unreadable. Its sets can still be logged.")
                            }
                        }
                    }

                    Section {
                        Button("Delete row", role: .destructive) {
                            onDone(.deleted)
                            dismiss()
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Edit row")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onDone(.updated(current))
                        dismiss()
                    }
                    .accessibilityIdentifier("editorDone")
                }
            }
            .onAppear {
                exercise = row.exerciseText
                prescription = row.prescriptionText
                acknowledged = row.acknowledged
            }
            .task(id: exercise) { await previewExercise() }
            .task(id: prescription) { await previewPrescriptionText() }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func previewLine(_ text: String, error: String?) -> some View {
        if let error {
            Label(error, systemImage: "xmark.octagon").font(.caption).foregroundStyle(Theme.red)
        } else if !text.isEmpty {
            Label(text, systemImage: "checkmark.circle").font(.caption).foregroundStyle(Theme.green)
        }
    }

    private func quick(_ title: String, _ action: @escaping () throws -> Void) -> some View {
        Button(title) {
            do {
                try action()
                actionError = nil
            } catch {
                actionError = UserFacingError(error).message
            }
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Preview (150 ms debounce)

    private func previewExercise() async {
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            let p = try previewExerciseCell(text: exercise)
            exercisePreview = p.summary
            members = p.members
            exerciseError = nil
        } catch {
            exerciseError = describe(error)
            members = []
        }
    }

    private func previewPrescriptionText() async {
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled, row.kind == .exercise else { return }
        if prescription.trimmingCharacters(in: .whitespaces).isEmpty {
            prescriptionPreview = ""
            prescriptionError = "No sets or reps yet."
            return
        }
        do {
            let p = try previewPrescription(text: prescription)
            prescriptionPreview = ([p.summary] + p.warnings).joined(separator: " · ")
            prescriptionError = nil
        } catch {
            prescriptionError = describe(error)
        }
    }

    private func describe(_ error: Error) -> String {
        if case .InvalidText(let position, let message) = error as? FfiError {
            return "\(message) (at character \(position + 1))"
        }
        return UserFacingError(error).message
    }

    // MARK: - Quick actions (Rust rewrites the text)

    private func quickAction(_ action: QuickAction) throws {
        let out = try applyQuickAction(rows: [current.rowText], action: action)
        guard let first = out.first else { return }
        prescription = first.prescriptionText
    }

    private func split() throws {
        let at = UInt32(members.first?.count ?? 0)
        let out = try applyQuickAction(rows: [current.rowText], action: .splitSuperset(atChar: at))
        guard out.count == 2 else { return }
        onDone(.split(RowTextDTO(out[0]), RowTextDTO(out[1])))
        dismiss()
    }

    private func merge(with next: RowTextDTO) throws {
        let out = try applyQuickAction(rows: [current.rowText, next.rowText], action: .mergeWithNext)
        guard let merged = out.first else { return }
        onDone(.merged(RowTextDTO(merged)))
        dismiss()
    }
}
