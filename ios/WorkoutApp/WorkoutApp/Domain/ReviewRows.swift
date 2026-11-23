import Foundation
import WorkoutCore

/// The review status of one edited row, worked out with the same grammar the
/// saver uses (previews), so the screen and `build_program` agree.
nonisolated enum ReviewStatus: Equatable, Sendable {
    case ok
    case unsure(String)
    case unreadable(String)

    var symbol: String {
        switch self {
        case .ok: "checkmark.circle.fill"
        case .unsure: "exclamationmark.triangle.fill"
        case .unreadable: "xmark.octagon.fill"
        }
    }

    var message: String? {
        switch self {
        case .ok: nil
        case .unsure(let m), .unreadable(let m): m
        }
    }

    var isUnreadable: Bool {
        if case .unreadable = self { return true }
        return false
    }
}

nonisolated enum ReviewRows {
    static func status(of row: RowTextDTO) -> ReviewStatus {
        guard row.kind == .exercise else { return .ok }
        let exercise: ExercisePreview
        do {
            exercise = try previewExerciseCell(text: row.exerciseText)
        } catch {
            return .unreadable("Exercise name: \(UserFacingError(error).message)")
        }
        if exercise.unparsed {
            return .unreadable("Reps are written inside the name.")
        }
        if row.prescriptionText.trimmingCharacters(in: .whitespaces).isEmpty {
            return .unsure("No sets or reps.")
        }
        do {
            let p = try previewPrescription(text: row.prescriptionText)
            if let w = p.warnings.first { return .unsure(w) }
            if p.setGroups.contains(where: { $0.count == .open }) { return .unsure("Sets missing.") }
            return .ok
        } catch {
            return .unreadable("Sets and reps: \(UserFacingError(error).message)")
        }
    }

    /// Save is allowed when every unreadable row has been acknowledged.
    static func canSave(_ rows: [RowTextDTO]) -> Bool {
        rows.allSatisfy { !status(of: $0).isUnreadable || $0.acknowledged }
            && rows.contains { $0.kind == .exercise }
    }

    /// A fresh id for a row the app adds (Rust gives new rows id 0).
    static func nextId(_ rows: [RowTextDTO]) -> UInt32 {
        (rows.map(\.rowId).max() ?? 0) + 1
    }
}
