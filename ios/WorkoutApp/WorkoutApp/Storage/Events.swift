import Foundation

/// Diary event payloads (design entry #48, Technical Plan event table, and
/// review round 2 amendments A5-A9). Keys are snake_case in JSON.

nonisolated enum SetKind: String, Codable, Sendable { case prescribed, warmup, extra }
nonisolated enum WeightUnit: String, Codable, Sendable, CaseIterable { case kg, lb }
nonisolated enum SetStatus: String, Codable, Sendable { case done, skipped }
nonisolated enum ActivityKind: String, Codable, Sendable, CaseIterable { case cardio, recovery, other }
nonisolated enum ActivationMode: String, Codable, Sendable { case now, startOver = "start_over", scheduled }

nonisolated struct SlotRefValue: Codable, Hashable, Sendable {
    var weekTemplate: Int
    var day: Int
    var block: Int
    var slot: Int
}

nonisolated struct Performed: Codable, Equatable, Sendable {
    var reps: Int?
    /// Decimal string with a `.` separator, no exponent, no trailing zeros.
    var load: String?
    var unit: WeightUnit
    /// A9: timed sets.
    var durationSeconds: Int?
    var distance: String?
    var rpe: String?
    var status: SetStatus
    var note: String?
    /// Effort-Aware v1 §6: written only when true. Optional and last, so
    /// older builds ignore it and existing payloads are unchanged.
    var pain: Bool? = nil
    /// How the bar was loaded, when the set was entered with plates (JBN-decision,
    /// 2026-11-30). `load` is the computed total. Optional and last: older
    /// builds ignore it and existing payloads are unchanged.
    var plates: PlateLoad? = nil
}

nonisolated struct ProgramVersionSaved: Codable, Equatable, Sendable {
    var programId: UUID
    var versionId: UUID
    var versionNo: Int
    var programJson: String
    var dayLabels: [String]
    var sourceFileName: String
    var sourceSha256: String
    var parseReportJson: String
}

nonisolated struct VersionActivated: Codable, Equatable, Sendable {
    var programId: UUID
    var versionId: UUID
    var startDayIndex: Int
    var mode: ActivationMode
}

nonisolated struct VersionSwitch: Codable, Equatable, Sendable {
    var programId: UUID
    var versionId: UUID
}

nonisolated struct SessionStarted: Codable, Equatable, Sendable {
    var sessionId: UUID
    /// A7: nil for a free session.
    var versionId: UUID?
    var dayIndex: Int?
    var week: Int?
}

nonisolated struct SetLogged: Codable, Equatable, Sendable {
    var sessionId: UUID
    var versionId: UUID?
    var dayIndex: Int?
    var slotRef: SlotRefValue?
    var memberIndex: Int?
    var roundIndex: Int
    var setIndex: Int
    var setKind: SetKind
    var exerciseName: String
    /// A8: which set group of the slot this set belongs to.
    var setGroupIndex: Int?
    var techniqueKind: String?
    var performed: Performed
    /// The slot JSON from `slot_snapshot_json`; nil for warm-up, extra and
    /// off-program sets.
    var prescriptionSnapshot: String?
    /// Effort-Aware v1 §4: "low", "normal" or "high", on the session's first
    /// logged set only (the form picked 2026-11-29, so the check can be
    /// answered after the session starts). Optional; older builds ignore it.
    var readiness: String? = nil
}

nonisolated struct SetCorrected: Codable, Equatable, Sendable {
    var targetEventId: UUID
    var performed: Performed
}

/// Payload of `SetVoided` and `ActivityVoided`.
nonisolated struct TargetEvent: Codable, Equatable, Sendable {
    var targetEventId: UUID
    /// `VoidReason.undo` for a workout-set Undo; nil for History's Void and
    /// for activities. Optional, so older builds ignore it and older payloads
    /// decode with nil; a nil value writes no key.
    var reason: String? = nil
}

nonisolated enum VoidReason: String, Sendable { case undo }

nonisolated struct DaySkipped: Codable, Equatable, Sendable {
    var versionId: UUID
    var dayIndex: Int
    var week: Int
}

nonisolated struct DayPicked: Codable, Equatable, Sendable {
    var versionId: UUID
    var dayIndex: Int
}

nonisolated struct SessionFinished: Codable, Equatable, Sendable {
    var sessionId: UUID
}

/// A6.
nonisolated struct ActivityLogged: Codable, Equatable, Sendable {
    var activityId: UUID
    var sessionId: UUID
    var kind: ActivityKind
    var durationMinutes: Int
    var note: String?
}

nonisolated struct ActivityCorrected: Codable, Equatable, Sendable {
    var targetEventId: UUID
    var kind: ActivityKind?
    var durationMinutes: Int?
    var note: String?
}

/// One diary event. `unknown` keeps an event this build doesn't understand,
/// byte for byte (A5).
nonisolated enum DiaryEvent: Equatable, Sendable {
    case programVersionSaved(ProgramVersionSaved)
    case versionActivated(VersionActivated)
    case versionSwitchScheduled(VersionSwitch)
    case versionSwitchCancelled(VersionSwitch)
    case sessionStarted(SessionStarted)
    case setLogged(SetLogged)
    case setCorrected(SetCorrected)
    case setVoided(TargetEvent)
    case daySkipped(DaySkipped)
    case dayPicked(DayPicked)
    case sessionFinished(SessionFinished)
    case activityLogged(ActivityLogged)
    case activityCorrected(ActivityCorrected)
    case activityVoided(TargetEvent)
    /// Automated Progression (2026-12-04, Q3 A).
    case progressionRuleSet(ProgressionRuleSet)
    case unknown(type: String, schemaVersion: Int, payload: Data)

    /// The schema version this build writes for every known type.
    static let currentSchemaVersion = 1

    static let knownTypes: Set<String> = [
        "ProgramVersionSaved", "VersionActivated", "VersionSwitchScheduled", "VersionSwitchCancelled",
        "SessionStarted", "SetLogged", "SetCorrected", "SetVoided", "DaySkipped", "DayPicked",
        "SessionFinished", "ActivityLogged", "ActivityCorrected", "ActivityVoided", "ProgressionRuleSet",
    ]

    var typeName: String {
        switch self {
        case .programVersionSaved: "ProgramVersionSaved"
        case .versionActivated: "VersionActivated"
        case .versionSwitchScheduled: "VersionSwitchScheduled"
        case .versionSwitchCancelled: "VersionSwitchCancelled"
        case .sessionStarted: "SessionStarted"
        case .setLogged: "SetLogged"
        case .setCorrected: "SetCorrected"
        case .setVoided: "SetVoided"
        case .daySkipped: "DaySkipped"
        case .dayPicked: "DayPicked"
        case .sessionFinished: "SessionFinished"
        case .activityLogged: "ActivityLogged"
        case .activityCorrected: "ActivityCorrected"
        case .activityVoided: "ActivityVoided"
        case .progressionRuleSet: "ProgressionRuleSet"
        case .unknown(let type, _, _): type
        }
    }

    var schemaVersion: Int {
        if case .unknown(_, let v, _) = self { return v }
        return Self.currentSchemaVersion
    }

    func payloadData() throws -> Data {
        let e = DiaryJSON.encoder()
        switch self {
        case .programVersionSaved(let p): return try e.encode(p)
        case .versionActivated(let p): return try e.encode(p)
        case .versionSwitchScheduled(let p), .versionSwitchCancelled(let p): return try e.encode(p)
        case .sessionStarted(let p): return try e.encode(p)
        case .setLogged(let p): return try e.encode(p)
        case .setCorrected(let p): return try e.encode(p)
        case .setVoided(let p), .activityVoided(let p): return try e.encode(p)
        case .daySkipped(let p): return try e.encode(p)
        case .dayPicked(let p): return try e.encode(p)
        case .sessionFinished(let p): return try e.encode(p)
        case .activityLogged(let p): return try e.encode(p)
        case .activityCorrected(let p): return try e.encode(p)
        case .progressionRuleSet(let p): return try e.encode(p)
        case .unknown(_, _, let data): return data
        }
    }

    /// Decodes a stored event. Unknown types, and known types with a newer
    /// schema version, become `.unknown` instead of failing (A5).
    static func decode(type: String, schemaVersion: Int, payload: Data) throws -> DiaryEvent {
        guard knownTypes.contains(type), schemaVersion <= currentSchemaVersion else {
            return .unknown(type: type, schemaVersion: schemaVersion, payload: payload)
        }
        let d = DiaryJSON.decoder()
        switch type {
        case "ProgramVersionSaved": return .programVersionSaved(try d.decode(ProgramVersionSaved.self, from: payload))
        case "VersionActivated": return .versionActivated(try d.decode(VersionActivated.self, from: payload))
        case "VersionSwitchScheduled": return .versionSwitchScheduled(try d.decode(VersionSwitch.self, from: payload))
        case "VersionSwitchCancelled": return .versionSwitchCancelled(try d.decode(VersionSwitch.self, from: payload))
        case "SessionStarted": return .sessionStarted(try d.decode(SessionStarted.self, from: payload))
        case "SetLogged": return .setLogged(try d.decode(SetLogged.self, from: payload))
        case "SetCorrected": return .setCorrected(try d.decode(SetCorrected.self, from: payload))
        case "SetVoided": return .setVoided(try d.decode(TargetEvent.self, from: payload))
        case "DaySkipped": return .daySkipped(try d.decode(DaySkipped.self, from: payload))
        case "DayPicked": return .dayPicked(try d.decode(DayPicked.self, from: payload))
        case "SessionFinished": return .sessionFinished(try d.decode(SessionFinished.self, from: payload))
        case "ActivityLogged": return .activityLogged(try d.decode(ActivityLogged.self, from: payload))
        case "ActivityCorrected": return .activityCorrected(try d.decode(ActivityCorrected.self, from: payload))
        case "ActivityVoided": return .activityVoided(try d.decode(TargetEvent.self, from: payload))
        case "ProgressionRuleSet": return .progressionRuleSet(try d.decode(ProgressionRuleSet.self, from: payload))
        default: return .unknown(type: type, schemaVersion: schemaVersion, payload: payload)
        }
    }
}
