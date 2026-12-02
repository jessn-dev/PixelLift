import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

/// Log out backs up, then erases; sign-in restores (JBN-decision, 2026-12-01).
@MainActor
struct AccountSwitchTests {
    /// Only a confirmed backup of every entry allows erasing this iPhone.
    @Test func onlyAFullBackupAllowsErasing() {
        #expect(AccountSwitch.mayErase(after: .backedUp(at: Date())))
        let refused: [BackupStatus] = [
            .off, .waitingForNetwork(entries: 2), .pausedByOwner, .signInAgain,
            .notOnFamilyList(code: "not_invited"), .dailyLimitReached, .problem(code: "client_error"),
            .entriesNotBackedUp(count: 1, at: Date()),
        ]
        for status in refused {
            #expect(!AccountSwitch.mayErase(after: status), "\(status.title)")
        }
    }

    /// Erasing removes every entry, the seq counter and every projection, so a
    /// restore can follow.
    @Test func eraseAllLeavesAnEmptyStore() throws {
        let store = try makeStore()
        try store.append(programEvents())
        let session = UUID()
        try store.append(.sessionStarted(SessionStarted(sessionId: session, versionId: nil, dayIndex: nil, week: nil)))
        try store.append(setEvent(session: session))
        #expect(try !store.isEmpty())
        let revision = store.revision

        try store.eraseAll()

        #expect(try store.isEmpty())
        #expect(try store.activeVersion() == nil)
        #expect(try store.context.fetchCount(FetchDescriptor<SetView>()) == 0)
        #expect(try store.context.fetchCount(FetchDescriptor<SessionView>()) == 0)
        #expect(store.revision > revision, "screens reload")
        try store.append(setEvent(session: UUID()))
        #expect(try store.allEvents().first?.seq == 1, "a new diary starts at seq 1")
    }
}
