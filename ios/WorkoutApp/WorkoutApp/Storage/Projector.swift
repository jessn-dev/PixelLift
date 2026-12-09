import Foundation
import SwiftData

/// Applies events to the projections (design entry #50). The projector never
/// creates events; a scheduled switch at a wrap is appended by `EventStore`
/// (review round 1 Item 5).
enum Projector {
    struct Outcome {
        /// The event made the rotation wrap while a switch was pending.
        var wrappedWithPendingSwitch = false
    }

    static func rotationState(in context: ModelContext) throws -> RotationState {
        if let r = try context.fetch(FetchDescriptor<RotationState>()).first { return r }
        let r = RotationState()
        context.insert(r)
        return r
    }

    static func load(_ s: RotationState) -> Rotation {
        Rotation(activeVersionId: s.activeVersionId, programId: s.programId, lastPosition: s.lastPosition,
                 week: s.week, pendingVersionId: s.pendingVersionId, pickedDayIndex: s.pickedDayIndex)
    }

    static func store(_ r: Rotation, into s: RotationState) {
        s.activeVersionId = r.activeVersionId
        s.programId = r.programId
        s.lastPosition = r.lastPosition
        s.week = r.week
        s.pendingVersionId = r.pendingVersionId
        s.pickedDayIndex = r.pickedDayIndex
    }

    static func version(_ id: UUID, in context: ModelContext) throws -> VersionView? {
        try context.fetch(FetchDescriptor<VersionView>(predicate: #Predicate { $0.versionId == id })).first
    }

    static func session(_ id: UUID, in context: ModelContext) throws -> SessionView? {
        try context.fetch(FetchDescriptor<SessionView>(predicate: #Predicate { $0.sessionId == id })).first
    }

    @discardableResult
    static func apply(_ event: DiaryEvent, record: EventRecord, in context: ModelContext) throws -> Outcome {
        var outcome = Outcome()
        let at = record.createdAtUTC
        switch event {
        case .programVersionSaved(let p):
            context.insert(VersionView(versionId: p.versionId, programId: p.programId, versionNo: p.versionNo,
                                       programJson: p.programJson, dayLabels: p.dayLabels, savedAt: at))
            let pid = p.programId
            if try context.fetch(FetchDescriptor<ProgramView>(predicate: #Predicate { $0.programId == pid })).isEmpty {
                context.insert(ProgramView(programId: p.programId, title: p.sourceFileName))
            }

        case .versionActivated(let p):
            let state = try rotationState(in: context)
            var r = load(state)
            r.activate(versionId: p.versionId, programId: p.programId, startDayIndex: p.startDayIndex, mode: p.mode)
            store(r, into: state)
            let pid = p.programId
            if let program = try context.fetch(FetchDescriptor<ProgramView>(predicate: #Predicate { $0.programId == pid })).first {
                program.activeVersionId = p.versionId
            }

        case .versionSwitchScheduled(let p):
            try rotationState(in: context).pendingVersionId = p.versionId

        case .versionSwitchCancelled(let p):
            let state = try rotationState(in: context)
            if state.pendingVersionId == p.versionId { state.pendingVersionId = nil }

        case .sessionStarted(let p):
            var label: String?
            if let vid = p.versionId, let day = p.dayIndex, let v = try version(vid, in: context), day < v.dayLabels.count {
                label = v.dayLabels[day]
            }
            context.insert(SessionView(sessionId: p.sessionId, versionId: p.versionId, dayIndex: p.dayIndex,
                                       week: p.week, dayLabel: label, startedAt: at))

        case .setLogged(let p):
            context.insert(SetView(eventId: record.id, logged: p, at: at))

        case .setCorrected(let p):
            let id = p.targetEventId
            try context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.eventId == id })).first?.apply(p.performed)

        case .setVoided(let p):
            let id = p.targetEventId
            try context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.eventId == id })).first?.voided = true

        case .daySkipped(let p):
            outcome.wrappedWithPendingSwitch = try advance(after: p.dayIndex, versionId: p.versionId, in: context)

        case .dayPicked(let p):
            let state = try rotationState(in: context)
            var r = load(state)
            r.pick(p.dayIndex)
            store(r, into: state)

        case .sessionFinished(let p):
            guard let session = try session(p.sessionId, in: context) else { break }
            session.finishedAt = at
            // A7: free sessions never move the rotation.
            if let day = session.dayIndex, let vid = session.versionId {
                outcome.wrappedWithPendingSwitch = try advance(after: day, versionId: vid, in: context)
            }

        case .activityLogged(let p):
            context.insert(ActivityView(eventId: record.id, logged: p, at: at))

        case .activityCorrected(let p):
            let id = p.targetEventId
            if let a = try context.fetch(FetchDescriptor<ActivityView>(predicate: #Predicate { $0.eventId == id })).first {
                if let k = p.kind { a.kind = k.rawValue }
                if let m = p.durationMinutes { a.durationMinutes = m }
                if p.note != nil { a.note = p.note }
            }

        case .activityVoided(let p):
            let id = p.targetEventId
            try context.fetch(FetchDescriptor<ActivityView>(predicate: #Predicate { $0.eventId == id })).first?.voided = true

        case .progressionRuleSet:
            break // Read from the diary by `EventStore.progressionRules` (no projection).

        case .unknown:
            break // A5: kept in the diary, skipped here.
        }
        return outcome
    }

    private static func advance(after day: Int, versionId: UUID, in context: ModelContext) throws -> Bool {
        let state = try rotationState(in: context)
        guard state.activeVersionId == versionId else { return false }
        let dayCount = try version(versionId, in: context)?.dayLabels.count ?? 0
        var r = load(state)
        let wrapped = r.advance(after: day, dayCount: dayCount)
        store(r, into: state)
        return wrapped && r.hasPendingSwitch
    }
}
