import SwiftUI
import WorkoutCore

/// Sets the progression rule for one exercise of a program (Automated
/// Progression, JBN-decisions 2026-12-04): None, Linear, Top set or Rep
/// total, the step, and an optional deload. Saving writes one
/// `ProgressionRuleSet` diary entry; the program itself never changes (Q2 A).
struct ProgressionRuleView: View {
    let programId: UUID
    let exerciseName: String
    /// The top of the exercise's rep target, for the sentence; nil when the
    /// target isn't reps (a rule then never suggests anything).
    let top: Int?
    @State var rule: ProgressionRule
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    /// Last time's weight for set 1 of this exercise, for the preview.
    private var lastWeight: Weight? {
        (try? store.progressionHistory(exercise: exerciseName, excluding: UUID(), limit: 1))?.first?.sets.first?.weight
    }

    private var problem: String? {
        guard rule.kind != .none else { return nil }
        if rule.stepWeight == nil { return "The step is a number above 0 in steps of 0.5, like 2.5." }
        if rule.kind == .repTotal, (rule.repTotal ?? 0) <= 0 { return "Enter the rep total." }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Progression", selection: $rule.kind) {
                        ForEach(ProgressionRule.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("progressionKind")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rule.sentence(top: top)).accessibilityIdentifier("progressionSentence")
                        if let preview = rule.preview(lastWeight: lastWeight, top: top) {
                            Text(preview).accessibilityIdentifier("progressionPreview")
                        }
                    }
                }

                if rule.kind != .none {
                    Section("Step") {
                        HStack {
                            TextField("Step", text: $rule.step)
                                .keyboardType(.decimalPad)
                                .accessibilityIdentifier("progressionStep")
                            Picker("Unit", selection: $rule.unit) {
                                Text("kg").tag(WeightUnit.kg)
                                Text("lb").tag(WeightUnit.lb)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 110)
                        }
                    }
                    if rule.kind == .repTotal {
                        Section("Rep total") {
                            TextField("Reps, e.g. 28", value: $rule.repTotal, format: .number)
                                .keyboardType(.numberPad)
                                .accessibilityIdentifier("progressionRepTotal")
                        }
                    }
                    Section {
                        Toggle("Deload after missed workouts", isOn: $rule.deload)
                            .accessibilityIdentifier("progressionDeload")
                        if rule.deload {
                            Stepper("After \(rule.deloadAfter) in a row", value: $rule.deloadAfter, in: 2...6)
                            Stepper("\(rule.deloadPercent)% lighter", value: $rule.deloadPercent, in: 5...30, step: 5)
                        }
                    } footer: {
                        Text("A rule only suggests set 1's weight. It needs an RPE on every set, and pain or a Low readiness day holds it back.")
                    }
                    if top == nil {
                        Section {
                            Text("This exercise has no rep target, so the rule won't suggest anything.")
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if let message = problem ?? error {
                    Section { Text(message).foregroundStyle(Theme.red) }
                }
            }
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(problem != nil)
                        .accessibilityIdentifier("progressionSave")
                }
            }
        }
    }

    private func save() {
        do {
            try store.append(.progressionRuleSet(ProgressionRuleSet(programId: programId, exerciseName: exerciseName,
                                                                    rule: rule)))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
