import SwiftUI

/// An exercise that isn't in the program (design entry #65). "Timed" switches
/// set entry to seconds, for planks and other abs work (A9).
struct AddExerciseView: View {
    var onAdd: (String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var timed = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Exercise name", text: $name)
                    .accessibilityIdentifier("exerciseNameField")
                Toggle("Timed (seconds)", isOn: $timed)
            }
            .navigationTitle("Add exercise")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(name.trimmingCharacters(in: .whitespaces), timed)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
