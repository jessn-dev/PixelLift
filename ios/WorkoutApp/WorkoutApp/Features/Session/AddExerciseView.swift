import SwiftData
import SwiftUI

/// An exercise that isn't in the program, or any exercise in a free session
/// (design entry #65; JBN-decision, 2026-12-01):
/// * Recent exercises, most recent first, filtered by the name being typed.
///   Tapping one fills the name, its kind and its last set.
/// * The active program's other exercises. Tapping one fills its name and
///   kind. Any name not in either list can be typed.
/// * Weight × reps or Time, chosen upfront (Time is for planks and other abs
///   work, A9).
/// * An optional first set, logged in the same step.
struct AddExerciseView: View {
    /// The first set entered in the sheet: weight as typed (blank for
    /// bodyweight) in `unit`, and reps or seconds.
    struct FirstSet: Equatable {
        var weight: String
        var unit: WeightUnit
        var count: Int
    }

    var defaultUnit: WeightUnit
    /// Name (existing spelling when it matches a recent one), timed, first set.
    var onAdd: (String, Bool, FirstSet?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(EventStore.self) private var store
    /// Read when the sheet appears (a value passed in from the session screen
    /// can be stale inside a sheet).
    @State private var recent: [RecentExercise] = []
    @State private var program: [ProgramExercise] = []
    @State private var name = ""
    @State private var timed = false
    @State private var weight = ""
    @State private var unit: WeightUnit?
    @State private var count = ""
    /// The recent entry last tapped, so the list hides while its name is shown.
    @State private var chosen: String?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var entryUnit: WeightUnit { unit ?? defaultUnit }

    private var matches: [RecentExercise] {
        chosen == trimmedName ? [] : Array(RecentExercises.filter(recent, query: name).prefix(8))
    }

    private var programMatches: [ProgramExercise] {
        chosen == trimmedName ? [] : ProgramExercises.filter(program, query: name)
    }

    /// False while the weight isn't a number; blank (bodyweight) is fine.
    private var weightIsValid: Bool {
        let w = weight.trimmingCharacters(in: .whitespaces)
        return timed || w.isEmpty || Weight(text: w, unit: entryUnit) != nil
    }

    private var countValue: Int? {
        Int(count.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// A first set is logged when reps or seconds are filled in.
    private var firstSet: FirstSet? {
        guard let n = countValue else { return nil }
        return FirstSet(weight: timed ? "" : weight.trimmingCharacters(in: .whitespaces), unit: entryUnit, count: n)
    }

    private var canConfirm: Bool {
        !trimmedName.isEmpty && weightIsValid && (count.trimmingCharacters(in: .whitespaces).isEmpty || countValue != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Exercise name", text: $name)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("exerciseNameField")
                    } footer: {
                        Text("Pick one below, or type any exercise.")
                    }
                    if !matches.isEmpty {
                        Section(trimmedName.isEmpty ? "Recent" : "Logged before") {
                            ForEach(matches) { r in
                                Button { choose(r) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.name).foregroundStyle(Theme.textPrimary)
                                        Text(r.summary).font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                .accessibilityIdentifier("recentExercise-\(r.name)")
                            }
                        }
                    }
                    if !programMatches.isEmpty {
                        Section("In your program") {
                            ForEach(programMatches) { p in
                                Button { choose(p) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.name).foregroundStyle(Theme.textPrimary)
                                        Text(p.summary).font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                .accessibilityIdentifier("programExercise-\(p.name)")
                            }
                        }
                    }
                    Section {
                        Picker("Log as", selection: $timed) {
                            Text("Weight × reps").tag(false)
                            Text("Time").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("exerciseKindPicker")
                    }
                    Section {
                        if timed {
                            LabeledContent("Seconds") {
                                TextField("45", text: $count)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("firstSetSecondsField")
                            }
                        } else {
                            HStack {
                                Text("Weight")
                                TextField("Blank = bodyweight", text: $weight)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("firstSetWeightField")
                                Picker("Unit", selection: Binding(get: { entryUnit }, set: { unit = $0 })) {
                                    Text("lb").tag(WeightUnit.lb)
                                    Text("kg").tag(WeightUnit.kg)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 110)
                                .accessibilityIdentifier("firstSetUnitPicker")
                            }
                            LabeledContent("Reps") {
                                TextField("10", text: $count)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("firstSetRepsField")
                            }
                        }
                    } header: {
                        Text("First set (optional)")
                    } footer: {
                        if !weightIsValid {
                            Text("“\(weight)” isn't a weight. Enter a number like 135 or 52.5, or leave it blank.")
                                .foregroundStyle(Theme.orange)
                        } else {
                            Text(timed ? "Fill in seconds to log the first set now."
                                       : "Fill in reps to log the first set now. Leave weight blank for bodyweight.")
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Add exercise")
            .task {
                let sets = (try? store.context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { !$0.voided }))) ?? []
                recent = RecentExercises.list(sets)
                if let version = try? store.activeVersion(), let parsed = try? CoreBridge.program(json: version.programJson) {
                    program = ProgramExercises.list(program: parsed, dayLabels: version.dayLabels, excluding: recent)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(firstSet == nil ? "Add" : "Log set") {
                        onAdd(RecentExercises.canonicalName(trimmedName, in: recent, program: program), timed, firstSet)
                        dismiss()
                    }
                    .disabled(!canConfirm)
                    .accessibilityIdentifier("addExerciseConfirm")
                }
            }
        }
    }

    /// Fills the sheet from a program exercise: name and kind. The first set
    /// stays empty, so nothing is logged until reps or seconds are typed.
    private func choose(_ p: ProgramExercise) {
        name = p.name
        chosen = p.name
        timed = p.timed
        weight = ""
        count = ""
    }

    /// Fills the sheet from a recent exercise: name, kind, and its last set.
    private func choose(_ r: RecentExercise) {
        name = r.name
        chosen = r.name
        timed = r.timed
        if !r.timed {
            unit = r.lastUnit
            weight = r.lastWeight ?? ""
        }
        count = r.lastCount.map(String.init) ?? ""
    }
}
