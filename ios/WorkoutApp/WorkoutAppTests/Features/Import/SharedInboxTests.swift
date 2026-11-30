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

    /// Chrome, Firefox and others may share a page as text: its link, or a
    /// title and its link.
    @Test func aSharedTextThatIsALinkImportsAsALink() {
        let at = Date()
        func resolved(_ text: String) -> SharedInbox.Item {
            SharedInbox.resolve(.init(kind: .text, value: text, sharedAt: at))
        }
        #expect(resolved("https://example.com/plan") == .init(kind: .url, value: "https://example.com/plan", sharedAt: at))
        #expect(resolved("12-Week Plan\nhttps://example.com/plan").kind == .url)
        #expect(resolved("Check this: https://example.com/plan").value == "https://example.com/plan")
        #expect(resolved("Day 1\nSquat 3x5\nBench 3x8\nRow 3x10").kind == .text, "a program stays text")
        #expect(resolved("https://a.com and https://b.com").kind == .text, "two links: keep the text")
        #expect(resolved("ftp://example.com/plan").kind == .text)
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
