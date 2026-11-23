import Foundation
import SwiftData

/// The diary: every state change, never updated or deleted (design entry #46).
@Model
final class EventRecord {
    @Attribute(.unique) var seq: Int
    @Attribute(.unique) var id: UUID
    var type: String
    var schemaVersion: Int
    var payload: Data
    var createdAtUTC: Date
    var tzOffsetMinutes: Int

    init(seq: Int, id: UUID, type: String, schemaVersion: Int, payload: Data, createdAtUTC: Date, tzOffsetMinutes: Int) {
        self.seq = seq
        self.id = id
        self.type = type
        self.schemaVersion = schemaVersion
        self.payload = payload
        self.createdAtUTC = createdAtUTC
        self.tzOffsetMinutes = tzOffsetMinutes
    }
}

/// One row holding the last assigned `seq` (design entry #47).
@Model
final class Meta {
    var lastSeq: Int
    var createdAt: Date

    init(lastSeq: Int = 0, createdAt: Date = Date()) {
        self.lastSeq = lastSeq
        self.createdAt = createdAt
    }
}

// MARK: - Projections (design entry #49). All can be rebuilt from the diary.

@Model
final class ProgramView {
    @Attribute(.unique) var programId: UUID
    var title: String
    var activeVersionId: UUID?

    init(programId: UUID, title: String, activeVersionId: UUID? = nil) {
        self.programId = programId
        self.title = title
        self.activeVersionId = activeVersionId
    }
}

@Model
final class VersionView {
    @Attribute(.unique) var versionId: UUID
    var programId: UUID
    var versionNo: Int
    var programJson: String
    var dayLabels: [String]
    var savedAt: Date

    init(versionId: UUID, programId: UUID, versionNo: Int, programJson: String, dayLabels: [String], savedAt: Date) {
        self.versionId = versionId
        self.programId = programId
        self.versionNo = versionNo
        self.programJson = programJson
        self.dayLabels = dayLabels
        self.savedAt = savedAt
    }
}

@Model
final class SessionView {
    @Attribute(.unique) var sessionId: UUID
    var versionId: UUID?
    var dayIndex: Int?
    var week: Int?
    var dayLabel: String?
    var startedAt: Date
    var finishedAt: Date?

    init(sessionId: UUID, versionId: UUID?, dayIndex: Int?, week: Int?, dayLabel: String?, startedAt: Date) {
        self.sessionId = sessionId
        self.versionId = versionId
        self.dayIndex = dayIndex
        self.week = week
        self.dayLabel = dayLabel
        self.startedAt = startedAt
    }

    var isFree: Bool { dayIndex == nil }
}

@Model
final class SetView {
    @Attribute(.unique) var eventId: UUID
    var sessionId: UUID
    var slotWeek: Int?
    var slotDay: Int?
    var slotBlock: Int?
    var slotIndex: Int?
    var memberIndex: Int?
    var roundIndex: Int
    var setIndex: Int
    var setKind: String
    var exerciseName: String
    var setGroupIndex: Int?
    var techniqueKind: String?
    var reps: Int?
    var load: String?
    var unit: String
    var durationSeconds: Int?
    var status: String
    var note: String?
    var voided: Bool
    var loggedAt: Date

    init(eventId: UUID, logged: SetLogged, at date: Date) {
        self.eventId = eventId
        self.sessionId = logged.sessionId
        self.slotWeek = logged.slotRef?.weekTemplate
        self.slotDay = logged.slotRef?.day
        self.slotBlock = logged.slotRef?.block
        self.slotIndex = logged.slotRef?.slot
        self.memberIndex = logged.memberIndex
        self.roundIndex = logged.roundIndex
        self.setIndex = logged.setIndex
        self.setKind = logged.setKind.rawValue
        self.exerciseName = logged.exerciseName
        self.setGroupIndex = logged.setGroupIndex
        self.techniqueKind = logged.techniqueKind
        self.reps = logged.performed.reps
        self.load = logged.performed.load
        self.unit = logged.performed.unit.rawValue
        self.durationSeconds = logged.performed.durationSeconds
        self.status = logged.performed.status.rawValue
        self.note = logged.performed.note
        self.voided = false
        self.loggedAt = date
    }

    func apply(_ p: Performed) {
        reps = p.reps
        load = p.load
        unit = p.unit.rawValue
        durationSeconds = p.durationSeconds
        status = p.status.rawValue
        note = p.note
    }

    var slotRef: SlotRefValue? {
        guard let w = slotWeek, let d = slotDay, let b = slotBlock, let s = slotIndex else { return nil }
        return SlotRefValue(weekTemplate: w, day: d, block: b, slot: s)
    }

    var kind: SetKind { SetKind(rawValue: setKind) ?? .prescribed }
    var weightUnit: WeightUnit { WeightUnit(rawValue: unit) ?? .kg }
}

@Model
final class ActivityView {
    @Attribute(.unique) var eventId: UUID
    var activityId: UUID
    var sessionId: UUID
    var kind: String
    var durationMinutes: Int
    var note: String?
    var voided: Bool
    var loggedAt: Date

    init(eventId: UUID, logged: ActivityLogged, at date: Date) {
        self.eventId = eventId
        self.activityId = logged.activityId
        self.sessionId = logged.sessionId
        self.kind = logged.kind.rawValue
        self.durationMinutes = logged.durationMinutes
        self.note = logged.note
        self.voided = false
        self.loggedAt = date
    }
}

/// The rotation, one row (Technical Plan "Rotation").
@Model
final class RotationState {
    var activeVersionId: UUID?
    var programId: UUID?
    /// Index of the last finished or skipped day; -1 when none yet.
    var lastPosition: Int
    var week: Int
    var pendingVersionId: UUID?
    var pickedDayIndex: Int?

    init() {
        self.lastPosition = -1
        self.week = 1
    }
}
