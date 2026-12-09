import Foundation

/// Items shared to PixelLift from Safari or another app (Universal Import
/// phase 6). The share extension (`PixelLiftShare`) can't open the app, so it
/// saves each link or text as a small JSON file in the App Group container;
/// the app imports them when it becomes active and deletes each file.
nonisolated struct SharedInbox: Sendable {
    /// Shared by the app and the extension (both targets' entitlements).
    static let appGroup = "group.io.github.jessn-dev.WorkoutApp"

    /// One shared item, as the extension writes it.
    struct Item: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case url, text }
        var kind: Kind
        var value: String
        var sharedAt: Date
    }

    let directory: URL

    /// What to import for a shared item. Some browsers (Chrome, Firefox,
    /// Edge and others) share a page as text: just its link, or a title and
    /// the link. A short text holding exactly one web link is imported as
    /// that link; longer text, such as a pasted program, stays text.
    static func resolve(_ item: Item) -> Item {
        guard item.kind == .text else { return item }
        let lines = item.value.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let links = lines.flatMap { $0.split(separator: " ") }.map(String.init).filter {
            guard let url = URL(string: $0), let scheme = url.scheme?.lowercased() else { return false }
            return ["http", "https"].contains(scheme) && url.host() != nil
        }
        guard links.count == 1, lines.count <= 3, item.value.count <= 500 else { return item }
        return Item(kind: .url, value: links[0], sharedAt: item.sharedAt)
    }

    /// The inbox in the App Group container, or nil when the entitlement is
    /// missing (for example in unit tests).
    static var standard: SharedInbox? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            .map { SharedInbox(directory: $0.appending(path: "SharedInbox")) }
    }

    /// Saves one item (the extension's side; also used by tests).
    func save(_ item: Item) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Named like the extension's files: milliseconds first, for the order.
        let ms = Int(item.sharedAt.timeIntervalSince1970 * 1000)
        try encoder.encode(item).write(to: directory.appending(path: "\(ms)-\(UUID().uuidString).json"), options: .atomic)
    }

    /// Takes every waiting item, oldest first, and deletes their files. An
    /// unreadable file is deleted too, so it can't block the inbox.
    func takeAll() -> [Item] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items = files.filter { $0.pathExtension == "json" }.compactMap { url -> Item? in
            defer { try? FileManager.default.removeItem(at: url) }
            return (try? Data(contentsOf: url)).flatMap { try? decoder.decode(Item.self, from: $0) }
        }
        return items.sorted { $0.sharedAt < $1.sharedAt }
    }

    /// Takes the oldest waiting item and deletes only its file; the others
    /// stay for the next time the app becomes active. An unreadable file is
    /// deleted, so it can't block the inbox.
    func takeOldest() -> Item? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var oldest: (url: URL, item: Item)?
        for url in files where url.pathExtension == "json" {
            guard let item = (try? Data(contentsOf: url)).flatMap({ try? decoder.decode(Item.self, from: $0) }) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            // Same second (`sharedAt` has whole seconds): the file name, which
            // starts with the share's milliseconds, decides.
            if oldest.map({ (item.sharedAt, url.lastPathComponent) < ($0.item.sharedAt, $0.url.lastPathComponent) }) ?? true {
                oldest = (url, item)
            }
        }
        guard let oldest else { return nil }
        try? FileManager.default.removeItem(at: oldest.url)
        return oldest.item
    }
}
