import SwiftUI
import WorkoutCore

/// Consent-only diagnostics export (design entry #69, round 2 A11). Only the
/// selected sheets' cells are included; other sheets are named only.
struct DiagnosticsExportView: View {
    let fileName: String
    let bytes: Data?
    let sheets: [String]?

    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("What's shared") {
                        Label("The cell text of: \(sheets?.joined(separator: ", ") ?? "the chosen sheet")", systemImage: "tablecells")
                        Label("How the app read it, and the problems it found", systemImage: "list.bullet.clipboard")
                        Label("The app and core versions", systemImage: "info.circle")
                    }
                    Section {
                        Text("This includes the program text from your file. Other sheets are listed by name only. Nothing is sent automatically: you choose where to share the file.")
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if let error { Section { Text(error).foregroundStyle(Theme.red) } }
                    Section {
                        if let exportURL {
                            ShareLink("Share diagnostics file", item: exportURL)
                        } else if bytes == nil {
                            Text("The original file is no longer cached. Pick the file again to export diagnostics.")
                        } else {
                            Button("I agree, create the file") { create() }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Export diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }

    private func create() {
        guard let bytes else { return }
        do {
            let json = try diagnosticsBundle(bytes: bytes, fileName: fileName, sheetNames: sheets)
            let url = FileManager.default.temporaryDirectory.appending(path: "diagnostics-\(UUIDv7.make().uuidString.prefix(8)).json")
            try Data(json.utf8).write(to: url, options: .atomic)
            exportURL = url
        } catch {
            self.error = UserFacingError(error).message
        }
    }
}
