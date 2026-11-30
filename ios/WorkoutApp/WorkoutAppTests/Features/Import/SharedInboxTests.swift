import Foundation
import Testing
@testable import WorkoutApp

/// Import phase 6: items shared from Safari wait in the App Group inbox.
struct SharedInboxTests {
    private func inbox() -> SharedInbox {
        SharedInbox(directory: FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)"))
    }

    /// Both targets carry the App Group, so the app can reach the folder
    /// the share extension writes to.
    @Test func theAppGroupFolderIsAvailable() {
        #expect(SharedInbox.standard != nil)
    }

    @Test func itemsComeOutOldestFirstAndOnce() throws {
        let box = inbox()
        try box.save(.init(kind: .text, value: "Squat 3x5", sharedAt: Date(timeIntervalSince1970: 200)))
        try box.save(.init(kind: .url, value: "https://example.com/plan", sharedAt: Date(timeIntervalSince1970: 100)))
        #expect(box.takeAll().map(\.kind) == [.url, .text])
        #expect(box.takeAll().isEmpty, "taken items are deleted")
    }

    /// The extension writes this exact JSON shape.
    @Test func theExtensionsFormatReads() throws {
        let box = inbox()
        try FileManager.default.createDirectory(at: box.directory, withIntermediateDirectories: true)
        let json = #"{"kind":"url","value":"https://example.com/plan","sharedAt":"2026-11-29T10:00:00Z"}"#
        try Data(json.utf8).write(to: box.directory.appending(path: "a.json"))
        try Data("not json".utf8).write(to: box.directory.appending(path: "b.json"))
        #expect(box.takeAll() == [.init(kind: .url, value: "https://example.com/plan",
                                         sharedAt: ISO8601DateFormatter().date(from: "2026-11-29T10:00:00Z")!)])
        #expect((try FileManager.default.contentsOfDirectory(atPath: box.directory.path())).isEmpty,
                "an unreadable file is removed too")
    }
}
