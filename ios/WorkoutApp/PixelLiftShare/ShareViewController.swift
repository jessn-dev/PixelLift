import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The "PixelLift" share extension (Universal Import phase 6). It appears in
/// the share sheet of any app that shares a link or text: Safari, Chrome,
/// Firefox, Edge, Messages, Notes. It takes the page's link, or the text, and saves it to the App
/// Group inbox the app reads (`SharedInbox` in the app). An extension can't
/// open its app, so it says to open PixelLift; the app imports the item when
/// it becomes active.
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(model: model) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        Task { await model.save(from: providers) }
    }
}

@MainActor
@Observable
final class ShareModel {
    enum State: Equatable { case saving, saved(String), failed(String) }
    var state = State.saving

    /// The App Group shared with the app (both targets' entitlements).
    static let appGroup = "group.io.github.jessn-dev.WorkoutApp"

    func save(from providers: [NSItemProvider]) async {
        do {
            let item = try await Self.firstItem(in: providers)
            guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup) else {
                state = .failed("PixelLift's shared folder isn't available.")
                return
            }
            // The same JSON shape as the app's `SharedInbox.Item`.
            let dir = base.appending(path: "SharedInbox")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let json: [String: String] = [
                "kind": item.kind, "value": item.value,
                "sharedAt": ISO8601DateFormatter().string(from: Date()),
            ]
            let data = try JSONSerialization.data(withJSONObject: json)
            // Milliseconds first: `sharedAt` has whole seconds, so the app orders
            // two shares in one second by this name.
            let ms = Int(Date().timeIntervalSince1970 * 1000)
            try data.write(to: dir.appending(path: "\(ms)-\(UUID().uuidString).json"), options: .atomic)
            state = .saved(item.kind == "url" ? "the link" : "the text")
        } catch {
            state = .failed("There was nothing to import here. Share a page link or selected text.")
        }
    }

    private struct Shared { var kind: String; var value: String }

    /// The page link if there is one, else plain text. Every provider is
    /// tried, and one that fails to load is skipped: only the first was, and
    /// a link that failed to load stopped the text from being tried at all.
    private static func firstItem(in providers: [NSItemProvider]) async throws -> Shared {
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
               ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                return Shared(kind: "url", value: url.absoluteString)
            }
        }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
               text.contains(where: { !$0.isWhitespace }) {
                return Shared(kind: "text", value: text)
            }
        }
        throw CocoaError(.fileReadUnknown)
    }
}

struct ShareView: View {
    let model: ShareModel
    var done: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            switch model.state {
            case .saving:
                ProgressView("Saving…")
            case .saved(let what):
                Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(.green)
                Text("Sent \(what) to PixelLift").font(.headline)
                Text("Open PixelLift to review the import.").foregroundStyle(.secondary)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 44)).foregroundStyle(.orange)
                Text(message).multilineTextAlignment(.center)
            }
            Button("Done", action: done)
                .buttonStyle(.borderedProminent)
                .disabled(model.state == .saving)
        }
        .padding(32)
    }
}
