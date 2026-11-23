import CryptoKit
import Foundation

/// Incoming file handling (design entry #53). Every picked or opened file is
/// copied to `Caches/ImportInbox/<draft-id>.<ext>` first, because iOS removes
/// its own temporary copy of an "Open in" file soon after handing it over.
nonisolated struct ImportInbox: Sendable {
    let directory: URL
    var maxAge: TimeInterval = 30 * 86_400

    static let standard = ImportInbox(directory: URL.cachesDirectory.appending(path: "ImportInbox"))

    struct Received: Equatable, Sendable {
        var draftId: UUID
        var fileName: String
        var cachedFileName: String
        var bytes: Data
        var sha256: String
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Copies the file in, using security-scoped access for picker URLs.
    func receive(url: URL, draftId: UUID = UUIDv7.make()) throws -> Received {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let bytes = try Data(contentsOf: url)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let ext = url.pathExtension.isEmpty ? "bin" : url.pathExtension.lowercased()
        let cached = "\(draftId.uuidString).\(ext)"
        try bytes.write(to: directory.appending(path: cached), options: .atomic)
        return Received(draftId: draftId, fileName: url.lastPathComponent, cachedFileName: cached,
                        bytes: bytes, sha256: Self.sha256(bytes))
    }

    /// The cached bytes, or nil if iOS cleared the cache.
    func bytes(cachedFileName: String) -> Data? {
        try? Data(contentsOf: directory.appending(path: cachedFileName))
    }

    func delete(cachedFileName: String) {
        try? FileManager.default.removeItem(at: directory.appending(path: cachedFileName))
    }

    /// Removes cached files older than 30 days that no draft refers to.
    func cleanup(keeping liveFileNames: Set<String>, now: Date = Date()) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for file in files where !liveFileNames.contains(file.lastPathComponent) {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            if now.timeIntervalSince(modified) > maxAge {
                try? fm.removeItem(at: file)
            }
        }
    }
}
