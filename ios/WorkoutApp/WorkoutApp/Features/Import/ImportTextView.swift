import SwiftUI

/// Import a program from pasted text or a web link (Universal Import phase
/// 6; JBN-decision 2026-11-29: both). Text goes straight to the core's
/// line-by-line reading; a link is fetched once and reduced to its visible
/// text (`TextExtractor.webText`).
struct ImportTextView: View {
    /// "Write your own" from Programs: saves as a new program.
    var newProgram = false
    @Environment(ImportCoordinator.self) private var importer
    @Environment(\.dismiss) private var dismiss
    @State private var mode = Mode.text
    @State private var text = ""
    @State private var link = ""

    enum Mode: String, CaseIterable { case text = "Text", link = "Link" }

    private var url: URL? {
        let t = link.trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: t.contains("://") ? t : "https://\(t)")
    }

    private var canImport: Bool {
        switch mode {
        case .text: text.contains { !$0.isWhitespace }
        case .link: url?.host()?.contains(".") == true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Picker("Import from", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    switch mode {
                    case .text:
                        Section {
                            TextEditor(text: $text)
                                .frame(minHeight: 220)
                                .font(.body.monospaced())
                                .accessibilityIdentifier("importTextEditor")
                        } footer: {
                            Text("Paste the program, one exercise per line, for example \"Squats – 3 × 12\". Day headings like \"Day 1\" or \"Monday\" start each day.")
                        }
                    case .link:
                        Section {
                            TextField("https://…", text: $link)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .accessibilityIdentifier("importLinkField")
                        } footer: {
                            Text("PixelLift downloads the page once and reads its text. Pages behind a login or built by scripts may not work; copy the text and paste it instead.")
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(newProgram ? "Write a program" : "Import text or link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        let pasted = text, link = url, mode = mode
                        dismiss()
                        Task {
                            switch mode {
                            case .text:
                                if newProgram {
                                    await importer.importText(pasted, fileName: "My program.txt", asNewProgram: true)
                                } else {
                                    await importer.importText(pasted)
                                }
                            case .link: if let link { await importer.importWebPage(link) }
                            }
                        }
                    }
                    .disabled(!canImport || importer.busy)
                    .accessibilityIdentifier("importTextConfirm")
                }
            }
        }
    }
}
