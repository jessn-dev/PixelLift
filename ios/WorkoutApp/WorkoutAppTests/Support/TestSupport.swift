import Foundation
import SwiftData
import WorkoutCore
@testable import WorkoutApp

@MainActor
func makeStore() throws -> EventStore {
    let container = try StoreFactory.makeContainer(inMemory: true)
    containers.append(container) // keep the container alive for the test
    return EventStore(context: ModelContext(container))
}

@MainActor private var containers: [ModelContainer] = []

/// A comparable dump of every projection, for "rebuild equals step by step".
@MainActor
func projectionDump(_ store: EventStore) throws -> [String] {
    let c = store.context
    var out: [String] = []
    out += try c.fetch(FetchDescriptor<ProgramView>()).map { "P \($0.programId) \($0.title) \(String(describing: $0.activeVersionId))" }
    out += try c.fetch(FetchDescriptor<VersionView>()).map { "V \($0.versionId) \($0.versionNo) \($0.dayLabels)" }
    out += try c.fetch(FetchDescriptor<SessionView>()).map {
        "S \($0.sessionId) \(String(describing: $0.dayIndex)) \(String(describing: $0.week)) \($0.finishedAt != nil)"
    }
    out += try c.fetch(FetchDescriptor<SetView>()).map {
        "T \($0.eventId) \($0.exerciseName) \($0.setIndex) \($0.setKind) \(String(describing: $0.reps)) \(String(describing: $0.load)) \($0.voided)"
    }
    out += try c.fetch(FetchDescriptor<ActivityView>()).map { "A \($0.eventId) \($0.kind) \($0.durationMinutes) \($0.voided)" }
    out += try c.fetch(FetchDescriptor<RotationState>()).map {
        "R \(String(describing: $0.activeVersionId)) \($0.lastPosition) \($0.week) \(String(describing: $0.pendingVersionId)) \(String(describing: $0.pickedDayIndex))"
    }
    return out.sorted()
}

/// Events for a program with `labels` days, activated at Day 1.
func programEvents(programId: UUID = UUID(), versionId: UUID = UUID(), labels: [String] = ["A", "B", "C"], versionNo: Int = 1,
                   activate: Bool = true) -> [DiaryEvent] {
    var e: [DiaryEvent] = [.programVersionSaved(ProgramVersionSaved(
        programId: programId, versionId: versionId, versionNo: versionNo, programJson: "{}", dayLabels: labels,
        sourceFileName: "p.xlsx", sourceSha256: "x", parseReportJson: "{}"))]
    if activate {
        e.append(.versionActivated(VersionActivated(programId: programId, versionId: versionId, startDayIndex: 0, mode: .startOver)))
    }
    return e
}

func performed(_ reps: Int, _ load: String?, _ unit: WeightUnit = .kg) -> Performed {
    Performed(reps: reps, load: load, unit: unit, durationSeconds: nil, distance: nil, rpe: nil, status: .done, note: nil)
}

func setEvent(session: UUID, name: String = "Squat", index: Int = 0, kind: SetKind = .prescribed, reps: Int = 5, load: String? = "100") -> DiaryEvent {
    .setLogged(SetLogged(sessionId: session, versionId: nil, dayIndex: nil, slotRef: nil, memberIndex: nil,
                         roundIndex: index, setIndex: index, setKind: kind, exerciseName: name, setGroupIndex: nil,
                         techniqueKind: nil, performed: performed(reps, load), prescriptionSnapshot: nil))
}

// MARK: - Glance pass helpers

/// A planned set in block 0; `slot` picks the exercise line.
func plannedSet(slot: Int = 0, setIndex: Int, setCount: Int = 3, name: String = "Lat pulldown",
                target: Target = .reps(qty: Qty(lo: 12, hi: 15))) -> PlannedSet {
    PlannedSet(slotRef: SlotRefValue(weekTemplate: 0, day: 0, block: 0, slot: slot), memberIndex: slot,
               roundIndex: setIndex, setIndex: setIndex, setCount: setCount, setGroupIndex: 0, exerciseName: name,
               target: target, isDropSet: false, note: nil)
}

/// An unattached `SetView` for a planned set, as the Projector would build it.
@MainActor
func setView(for p: PlannedSet, kind: SetKind = .prescribed, status: SetStatus = .done, voided: Bool = false,
             session: UUID = UUID(), at date: Date = Date()) -> SetView {
    let v = SetView(eventId: UUID(), logged: SetLogged(
        sessionId: session, versionId: nil, dayIndex: 0, slotRef: p.slotRef, memberIndex: p.memberIndex,
        roundIndex: p.roundIndex, setIndex: p.setIndex, setKind: kind, exerciseName: p.exerciseName,
        setGroupIndex: p.setGroupIndex, techniqueKind: nil,
        performed: Performed(reps: status == .done ? 12 : nil, load: status == .done ? "100" : nil, unit: .lb,
                             durationSeconds: nil, distance: nil, rpe: nil, status: status, note: nil),
        prescriptionSnapshot: nil), at: date)
    v.voided = voided
    return v
}

/// The personal fixture program, built through the FFI (Monday = day 0, 20 sets).
func fixtureProgramJson() async throws -> (json: String, labels: [String]) {
    guard let url = Bundle.main.url(forResource: "personal_program", withExtension: "xlsx") else {
        throw CocoaError(.fileNoSuchFile)
    }
    let draft = try await CoreBridge.parse(try Data(contentsOf: url), fileName: "p.xlsx")
    let built = try await CoreBridge.build(draftJson: draft.draftJson, rows: CoreBridge.rowTexts(draft))
    return (built.programJson, built.dayLabels)
}

/// A fresh, empty temporary directory.
func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "t-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
