import Foundation
import Testing
import WorkoutCore
@testable import WorkoutApp

struct CoreBridgeTests {
    private func fixtureBytes() throws -> Data {
        let url = try #require(Bundle.main.url(forResource: "personal_program", withExtension: "xlsx"))
        return try Data(contentsOf: url)
    }

    @Test func personalXlsxParsesThroughTheFFI() async throws {
        let draft = try await CoreBridge.parse(try fixtureBytes(), fileName: "p.xlsx")
        #expect(draft.selectedSheets == ["Training_#1"])
        let built = try await CoreBridge.build(draftJson: draft.draftJson, rows: CoreBridge.rowTexts(draft))
        #expect(built.dayLabels == ["Monday · Full Body A", "Wednesday · Full Body B", "Friday · Full Body C"])
        let program = try CoreBridge.program(json: built.programJson)
        #expect(program.weeks.first?.days.count == 3)
    }

    @Test func pdfIsRefusedWithAReadableMessage() async {
        await #expect(throws: UserFacingError.self) {
            _ = try await CoreBridge.parse(Data("%PDF-1.7".utf8), fileName: "p.pdf")
        }
    }

    @Test func unsupportedLayoutExplainsTheSupportedTable() {
        let e = UserFacingError(FfiError.UnsupportedLayout(detected: "xlsx"))
        #expect(e.message == UserFacingError.unsupportedLayoutMessage)
        #expect(e.message.contains("(Day, Exercise, Sets, Reps)"))
        #expect(e.message.contains("one row per day"), "both supported layouts are explained")
        #expect(e.message.contains("one exercise per row"))
        #expect(e.message.contains("couldn't find any exercises"), "import phase 2: refused only when nothing reads")
        #expect(!e.offerDiagnostics)
    }

    @MainActor @Test func setSequenceForMonday() async throws {
        let draft = try await CoreBridge.parse(try fixtureBytes(), fileName: "p.xlsx")
        let built = try await CoreBridge.build(draftJson: draft.draftJson, rows: CoreBridge.rowTexts(draft))
        let plan = SetSequence.plan(program: try CoreBridge.program(json: built.programJson), dayIndex: 0)
        #expect(plan.count == 20) // 3+3+3+2+2+3+2+2
        #expect(plan.first?.exerciseName == "Barbell bench press")
        #expect(plan.last?.exerciseName == "Plank")
        #expect(plan.last?.isTimed == true)
        #expect(CoreBridge.snapshot(programJson: built.programJson, slot: plan[0].slotRef)?.contains("Barbell bench press") == true)
    }

    @MainActor @Test func supersetsAlternateAndDropSetsFollow() {
        func g(_ n: UInt32, _ reps: UInt32, drop: Bool = false) -> SetGroup {
            SetGroup(count: .exact(n: n), target: .reps(qty: Qty(lo: reps, hi: reps)), perSide: false, intensity: nil,
                     label: drop ? "drop set" : nil,
                     technique: drop ? Technique(appliesTo: .lastSet, kind: .dropSet) : nil, load: nil, warmUp: false)
        }
        let src = Src(sheet: "T", row: 1, col: 1, raw: "")
        let a = Slot(options: ["A"], sets: [g(2, 10)], note: nil, src: src)
        let b = Slot(options: ["B"], sets: [g(2, 12)], note: nil, src: src)
        let c = Slot(options: ["C"], sets: [g(2, 8), g(1, 15, drop: true)], note: nil, src: src)
        let day = Day(label: "D", restDay: false, blocks: [
            .exercises(title: nil, slots: [a, b], rest: nil),
            .exercises(title: nil, slots: [c], rest: nil),
        ], src: src)
        let program = Program(schemaVersion: 1, title: nil, notes: [], defaultRest: nil,
                              weeks: [WeekTemplate(appliesTo: .open, days: [day])])
        let plan = SetSequence.plan(program: program, dayIndex: 0)
        #expect(plan.map(\.exerciseName) == ["A", "B", "A", "B", "C", "C", "C"])
        #expect(plan.last?.isDropSet == true)
        #expect(plan.last?.setGroupIndex == 1)
    }
}
