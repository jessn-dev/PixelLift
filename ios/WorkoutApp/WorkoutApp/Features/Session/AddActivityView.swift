import SwiftUI

/// Log cardio, recovery or other activity by duration (round 2 amendment A6).
/// Minutes, or hours and minutes; decimal hours round half up to the minute.
struct AddActivityView: View {
    var onSave: (ActivityKind, Int, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind: ActivityKind = .cardio
    @State private var hours = ""
    @State private var minutes = ""
    @State private var note = ""

    /// Total whole minutes, or nil if the entry isn't valid (1-600).
    static func totalMinutes(hours: String, minutes: String) -> Int? {
        let h = Decimal(string: hours.replacingOccurrences(of: ",", with: ".")) ?? 0
        let m = Decimal(string: minutes.replacingOccurrences(of: ",", with: ".")) ?? 0
        guard h >= 0, m >= 0 else { return nil }
        var total = h * 60 + m
        var rounded = Decimal()
        NSDecimalRound(&rounded, &total, 0, .plain)
        let value = NSDecimalNumber(decimal: rounded).intValue
        return (1...600).contains(value) ? value : nil
    }

    private var total: Int? { Self.totalMinutes(hours: hours, minutes: minutes) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Picker("Kind", selection: $kind) {
                        Text("Cardio").tag(ActivityKind.cardio)
                        Text("Recovery").tag(ActivityKind.recovery)
                        Text("Other").tag(ActivityKind.other)
                    }
                    .pickerStyle(.segmented)
                    Section("Duration") {
                        TextField("Hours", text: $hours).keyboardType(.decimalPad)
                        TextField("Minutes", text: $minutes).keyboardType(.numberPad)
                            .accessibilityIdentifier("activityMinutesField")
                        if let total { Text("\(total) min").foregroundStyle(Theme.textSecondary) }
                    }
                    Section("Note") { TextField("Optional", text: $note) }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Log activity")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let total { onSave(kind, total, note.isEmpty ? nil : note) }
                        dismiss()
                    }
                    .disabled(total == nil)
                }
            }
        }
    }
}
