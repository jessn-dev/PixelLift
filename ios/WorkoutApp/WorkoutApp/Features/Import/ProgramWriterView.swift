import SwiftUI
import WorkoutCore

/// "Write a program" (Programs › New program › Write your own; JBN-decision
/// 2026-12-04, option B): a form with days, exercises and one row per set.
/// "Next" turns the form into program text (`ProgramDraft.text()`) and opens
/// the normal review screen as a new program, where Save works as for any
/// import. The core reads every exercise's sets as the lifter types, so the
/// form shows the same words and problems the review screen would.
struct ProgramWriterView: View {
    @Environment(ImportCoordinator.self) private var importer
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProgramDraft.load()
    @State private var editing: ExerciseRef?
    @State private var confirmStartOver = false

    struct ExerciseRef: Hashable {
        let day: UUID
        let exercise: UUID
    }

    /// Every named exercise reads correctly.
    private var setsRead: Bool {
        draft.days.allSatisfy { day in
            day.exercises.allSatisfy { $0.name.trimmingCharacters(in: .whitespaces).isEmpty || reading($0).error == nil }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Program name", text: $draft.name)
                            .accessibilityIdentifier("writerName")
                        Picker("Weights in", selection: $draft.unit) {
                            ForEach(ProgramDraft.Unit.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .accessibilityIdentifier("writerUnit")
                    } footer: {
                        Text("Add a day, then its exercises. Each exercise has one row per set. You check everything on the next screen before saving.")
                    }

                    ForEach($draft.days) { $day in
                        let index = draft.days.firstIndex { $0.id == day.id } ?? 0
                        Section {
                            TextField("Day name (optional), e.g. Upper A", text: $day.title)
                                .accessibilityIdentifier("writerDayTitle-\(index)")
                            ForEach(day.exercises) { exercise in
                                Button { editing = ExerciseRef(day: day.id, exercise: exercise.id) } label: {
                                    exerciseRow(exercise)
                                }
                            }
                            .onDelete { day.exercises.remove(atOffsets: $0) }
                            Button {
                                let exercise = ProgramDraft.Exercise()
                                day.exercises.append(exercise)
                                editing = ExerciseRef(day: day.id, exercise: exercise.id)
                            } label: {
                                Label("Add exercise", systemImage: "plus")
                            }
                            .accessibilityIdentifier("writerAddExercise-\(index)")
                        } header: {
                            HStack {
                                Text("Day \(index + 1)")
                                Spacer()
                                if draft.days.count > 1 {
                                    Button("Remove day", role: .destructive) { draft.days.removeAll { $0.id == day.id } }
                                        .font(.caption)
                                        .textCase(nil)
                                }
                            }
                        }
                    }

                    Section {
                        Button { draft.days.append(ProgramDraft.Day()) } label: {
                            Label("Add day", systemImage: "plus")
                        }
                        .accessibilityIdentifier("writerAddDay")
                    }

                    if !draft.isEmpty {
                        Section {
                            Button("Start over", role: .destructive) { confirmStartOver = true }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Write a program")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $editing) { ref in
                if let binding = exerciseBinding(ref) {
                    ExerciseWriterView(exercise: binding, unit: draft.unit)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") { next() }
                        .disabled(draft.missing != nil || !setsRead || importer.busy)
                        .accessibilityIdentifier("writerNext")
                }
                ToolbarItem(placement: .status) {
                    if let missing = draft.missing {
                        Text(missing).font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .confirmationDialog("Start over?", isPresented: $confirmStartOver, titleVisibility: .visible) {
                Button("Clear this program", role: .destructive) { draft = ProgramDraft() }
            } message: {
                Text("Clears the name, days and exercises on this screen. Saved programs don't change.")
            }
            .onChange(of: draft) { draft.save() }
        }
    }

    private func exerciseRow(_ exercise: ProgramDraft.Exercise) -> some View {
        let read = reading(exercise)
        let name = exercise.name.trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: 3) {
            Text(name.isEmpty ? "Unnamed exercise" : name)
                .foregroundStyle(name.isEmpty ? Theme.textSecondary : Theme.textPrimary)
            if let error = read.error {
                Text(error).font(.footnote).foregroundStyle(Theme.red)
            } else {
                Text(read.summary).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func reading(_ exercise: ProgramDraft.Exercise) -> ExerciseWriterView.Reading {
        ExerciseWriterView.read(exercise, unit: draft.unit)
    }

    private func exerciseBinding(_ ref: ExerciseRef) -> Binding<ProgramDraft.Exercise>? {
        guard let d = draft.days.firstIndex(where: { $0.id == ref.day }),
              draft.days[d].exercises.contains(where: { $0.id == ref.exercise }) else { return nil }
        return Binding {
            draft.days.first { $0.id == ref.day }?.exercises.first { $0.id == ref.exercise } ?? ProgramDraft.Exercise()
        } set: { new in
            guard let d = draft.days.firstIndex(where: { $0.id == ref.day }),
                  let e = draft.days[d].exercises.firstIndex(where: { $0.id == ref.exercise }) else { return }
            draft.days[d].exercises[e] = new
        }
    }

    /// Opens the review as a new program. The form is cleared only once the
    /// review is open, so a failed import keeps it.
    private func next() {
        let text = draft.text(), fileName = draft.fileName
        dismiss()
        Task {
            await importer.importText(text, fileName: fileName, asNewProgram: true)
            if importer.failure == nil { ProgramDraft.clear() }
        }
    }
}

/// One exercise: its name, one row per set, failure and drop set, and one
/// weight. Shows the program line and how the core reads it.
struct ExerciseWriterView: View {
    @Binding var exercise: ProgramDraft.Exercise
    let unit: ProgramDraft.Unit

    struct Reading: Equatable {
        var summary = ""
        var error: String?
    }

    /// How the core reads the exercise's sets: its summary, or the problem.
    static func read(_ exercise: ProgramDraft.Exercise, unit: ProgramDraft.Unit) -> Reading {
        if !exercise.toFailure, exercise.sets.contains(where: { $0.reps.trimmingCharacters(in: .whitespaces).isEmpty }) {
            return Reading(error: "Add reps or a time to every set.")
        }
        if ProgramDraft.weightsIncomplete(exercise) {
            return Reading(error: "Add a weight to every set, or leave them all empty.")
        }
        do {
            let p = try previewPrescription(text: ProgramDraft.prescription(exercise, unit: unit))
            return Reading(summary: ([p.summary] + p.warnings).joined(separator: " · "))
        } catch {
            if case .InvalidText(_, let message) = error as? FfiError { return Reading(error: message) }
            return Reading(error: UserFacingError(error).message)
        }
    }

    var body: some View {
        let read = Self.read(exercise, unit: unit)
        Form {
            Group {
                Section("Exercise") {
                    TextField("Name, e.g. Back squat", text: $exercise.name)
                        .accessibilityIdentifier("writerExerciseName")
                }

                // Warm-ups (JBN-decision 2026-12-07, W4 A): their own rows,
                // written before the working sets.
                Section {
                    ForEach(Array($exercise.warmUps.enumerated()), id: \.element.id) { index, $set in
                        HStack {
                            Text("Warm-up \(index + 1)")
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 96, alignment: .leading)
                            TextField("Reps", text: $set.reps)
                                .keyboardType(.numbersAndPunctuation)
                                .accessibilityIdentifier("writerWarmUpReps-\(index)")
                            TextField("Weight", text: $set.weight)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                                .accessibilityIdentifier("writerWarmUpWeight-\(index)")
                            Text(unit.rawValue).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .onDelete { exercise.warmUps.remove(atOffsets: $0) }
                    Button {
                        exercise.warmUps.append(ProgramDraft.WorkSet(reps: exercise.warmUps.last?.reps ?? "",
                                                                     weight: exercise.warmUps.last?.weight ?? ""))
                    } label: {
                        Label("Add warm-up set", systemImage: "plus")
                    }
                    .accessibilityIdentifier("writerAddWarmUp")
                } header: {
                    Text("Warm-up sets")
                } footer: {
                    Text("Optional. They come first in the workout and never count as working sets.")
                }

                Section {
                    ForEach(Array($exercise.sets.enumerated()), id: \.element.id) { index, $set in
                        HStack {
                            Text("Set \(index + 1)")
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 64, alignment: .leading)
                            if exercise.toFailure {
                                Text("To failure").foregroundStyle(Theme.textSecondary)
                            } else {
                                TextField("Reps, e.g. 8-10", text: $set.reps)
                                    .keyboardType(.numbersAndPunctuation)
                                    .accessibilityIdentifier("writerSetReps-\(index)")
                            }
                            TextField("Weight", text: $set.weight)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                                .accessibilityIdentifier("writerSetWeight-\(index)")
                            Text(unit.rawValue).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .onDelete { offsets in
                        guard exercise.sets.count > offsets.count else { return }
                        exercise.sets.remove(atOffsets: offsets)
                    }
                    Button {
                        exercise.sets.append(ProgramDraft.WorkSet(reps: exercise.sets.last?.reps ?? "",
                                                                weight: exercise.sets.last?.weight ?? ""))
                    } label: {
                        Label("Add set", systemImage: "plus")
                    }
                    .accessibilityIdentifier("writerAddSet")
                } header: {
                    Text("Sets")
                } footer: {
                    Text("Reps like 5 or 8-10, or a time like 30 sec. Weights are optional: leave them all empty to choose when you train. Swipe a set to remove it.")
                }

                Section {
                    Toggle("Every set to failure", isOn: $exercise.toFailure)
                    Toggle("Drop set after the last set", isOn: $exercise.dropSet)
                    if exercise.dropSet {
                        TextField("Drop set reps (optional)", text: $exercise.dropSetReps)
                            .keyboardType(.numbersAndPunctuation)
                    }
                }

                Section("Reads as") {
                    Text(ProgramDraft.prescription(exercise, unit: unit))
                        .font(.body.monospaced())
                        .accessibilityIdentifier("writerLine")
                    if let error = read.error {
                        Text(error).foregroundStyle(Theme.red)
                    } else {
                        Text(read.summary)
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityIdentifier("writerSummary")
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(exercise.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Exercise" : exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
