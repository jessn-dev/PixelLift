import Foundation
import Testing
@testable import WorkoutApp

struct ReviewRowsTests {
    private func row(_ ex: String, _ rx: String, ack: Bool = false) -> RowTextDTO {
        RowTextDTO(rowId: 1, kind: .exercise, exerciseText: ex, prescriptionText: rx, acknowledged: ack)
    }

    @Test func statuses() {
        #expect(ReviewRows.status(of: row("Bench", "3sets 5-8 reps")) == .ok)
        #expect(ReviewRows.status(of: row("Plank", "2sets 60sec")) == .ok)
        if case .unsure = ReviewRows.status(of: row("Squat", "10-12 reps")) {} else { Issue.record("sets missing should be unsure") }
        if case .unsure = ReviewRows.status(of: row("Squat", "")) {} else { Issue.record("empty should be unsure") }
        #expect(ReviewRows.status(of: row("Row", "3sets twelve")).isUnreadable)
        #expect(ReviewRows.status(of: row("Fly (15 reps high)", "3sets 15 reps")).isUnreadable)
        #expect(ReviewRows.status(of: row("", "3sets 5 reps")).isUnreadable)
    }

    @Test func saveNeedsUnreadableRowsAcknowledged() {
        let bad = row("Row", "3sets twelve")
        #expect(!ReviewRows.canSave([row("Bench", "3sets 5 reps"), bad]))
        #expect(ReviewRows.canSave([row("Bench", "3sets 5 reps"), row("Row", "3sets twelve", ack: true)]))
        #expect(ReviewRows.nextId([row("A", ""), RowTextDTO(rowId: 9, kind: .note, exerciseText: "n", prescriptionText: "")]) == 10)
    }

    @Test func brokenFixtureStatusesMatchTheParser() async throws {
        let url = try #require(Bundle.main.url(forResource: "broken_program", withExtension: "xlsx"))
        let draft = try await CoreBridge.parse(try Data(contentsOf: url), fileName: "broken.xlsx")
        let rows = CoreBridge.rowTexts(draft).map(RowTextDTO.init)
        func st(_ name: String) -> ReviewStatus? { rows.first { $0.exerciseText == name }.map(ReviewRows.status) }
        #expect(st("Bench press") == .ok)
        #expect(st("Barbell row")?.isUnreadable == true)
        #expect(st("Walking lunge")?.isUnreadable == true)
        #expect(st("Cable fly (15 reps high)")?.isUnreadable == true)
        if case .unsure = st("Squat") {} else { Issue.record("Squat should be unsure") }
        #expect(!ReviewRows.canSave(rows))
    }
}
