import Foundation
import WorkoutCore

/// DEBUG-only "Load fixture program" (review round 1 Item 7, round 2 A2): parses
/// the bundled personal `.xlsx` and saves it without the review screen, so
/// logging can be used before M4 builds the import flow.
enum DebugFixtureLoader {
    static let resourceName = "personal_program"

    static func load(into store: EventStore) async throws {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "xlsx") else {
            throw UserFacingError(message: "The debug fixture isn't in the app bundle.")
        }
        let bytes = try Data(contentsOf: url)
        let draft = try await CoreBridge.parse(bytes, fileName: "\(resourceName).xlsx")
        let built = try await CoreBridge.build(draftJson: draft.draftJson, rows: CoreBridge.rowTexts(draft))
        let programId = UUIDv7.make()
        let versionId = UUIDv7.make()
        let existing = try store.activeVersion()
        try store.append([
            .programVersionSaved(ProgramVersionSaved(
                programId: existing?.programId ?? programId, versionId: versionId,
                versionNo: (existing?.versionNo ?? 0) + 1, programJson: built.programJson,
                dayLabels: built.dayLabels, sourceFileName: draft.sourceFileName,
                sourceSha256: draft.sourceSha256, parseReportJson: built.reportJson)),
            .versionActivated(VersionActivated(programId: existing?.programId ?? programId, versionId: versionId,
                                               startDayIndex: 0, mode: .startOver)),
        ])
    }
}
