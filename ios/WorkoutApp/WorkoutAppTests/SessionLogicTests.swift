import Foundation
import Testing
@testable import WorkoutApp

/// Glance pass item 27: the freshness check and per-field drafts.
@MainActor
struct SessionLogicTests {
    @Test func shouldWriteBlocksOnlyACoveredPrescribedSet() {
        let p = plannedSet(setIndex: 0)
        let done = [setView(for: p)]
        #expect(!SetProgress.shouldWrite(p, kind: .prescribed, logged: done))
        #expect(!SetProgress.shouldWrite(p, kind: .prescribed, logged: [setView(for: p, status: .skipped)]))
        #expect(SetProgress.shouldWrite(p, kind: .prescribed, logged: []))
        #expect(SetProgress.shouldWrite(p, kind: .prescribed, logged: [setView(for: p, voided: true)]))
        #expect(SetProgress.shouldWrite(p, kind: .warmup, logged: done))
        #expect(SetProgress.shouldWrite(p, kind: .extra, logged: done))
    }

    @Test func clearedFieldStaysBlankAndUntouchedFieldShowsSuggestion() {
        var book = DraftBook()
        book.clear(key: "0-1-2", field: .reps)
        #expect(book.value(for: "0-1-2", field: .reps, suggestion: "12") == "")
        #expect(book.isTouched(key: "0-1-2", field: .reps))
        #expect(book.value(for: "0-1-2", field: .weight, suggestion: "100") == "100")
        #expect(!book.isTouched(key: "0-1-2", field: .weight))
    }

    /// A reload after an unrelated write recomputes the suggestion; the draft
    /// still wins field by field.
    @Test func draftSurvivesUnrelatedWrites() {
        var book = DraftBook()
        book.edit(key: "set3", field: .weight, text: "105")
        // Suggestion changed after an activity write and a reload.
        #expect(book.value(for: "set3", field: .weight, suggestion: "100") == "105")
        #expect(book.value(for: "set3", field: .reps, suggestion: "13") == "13")
    }

    @Test func restoringOneSetKeepsAnotherSetsDraft() {
        var book = DraftBook()
        book.edit(key: "set3", field: .weight, text: "105")
        book.restore(key: "set2", weight: "100", reps: "12")
        #expect(book.value(for: "set2", field: .reps, suggestion: "") == "12")
        #expect(book.value(for: "set3", field: .weight, suggestion: "") == "105")
    }

    @Test func commitRemovesPrescribedDraftButKeepsItForWarmups() {
        var book = DraftBook()
        book.edit(key: "set1", field: .weight, text: "135")
        book.commit(key: "set1", kind: .warmup)
        #expect(book.hasDraft(key: "set1"))
        book.commit(key: "set1", kind: .extra)
        #expect(book.hasDraft(key: "set1"))
        book.commit(key: "set1", kind: .prescribed)
        #expect(!book.hasDraft(key: "set1"))
    }
}
