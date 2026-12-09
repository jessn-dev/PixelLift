import Foundation
import os
import SwiftData

nonisolated enum EventStoreError: Error, LocalizedError, Equatable {
    case notEmpty
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .notEmpty: "Restore only works in an empty app."
        case .saveFailed(let m): "Couldn't save: \(m)"
        }
    }
}

/// Owns every write (design entry #51). An event and its projection changes
/// are saved together or not at all. There is no update or delete path for
/// `EventRecord`.
///
/// Runs on the main actor with the container's main context: writes are a few
/// small rows, and one context avoids cross-context merging.
@Observable
final class EventStore {
    let context: ModelContext
    /// Tests only: makes the next save throw, to check the rollback.
    var failNextSave = false
    /// Bumped after every successful write, so views can refresh.
    private(set) var revision = 0

    init(context: ModelContext) {
        self.context = context
        self.context.autosaveEnabled = false
    }

    private func meta() throws -> Meta {
        if let m = try context.fetch(FetchDescriptor<Meta>()).first { return m }
        let m = Meta()
        context.insert(m)
        return m
    }

    /// Appends events in one save. If a finish or skip wraps the rotation while
    /// a switch is pending, `VersionActivated(mode: scheduled)` is appended in
    /// the same batch (review round 1 Item 5).
    func append(_ events: [DiaryEvent], now: Date = Date()) throws {
        var written: [(event: DiaryEvent, id: UUID)] = []
        do {
            let meta = try meta()
            var queue = events
            var i = 0
            while i < queue.count {
                let event = queue[i]
                meta.lastSeq += 1
                let record = EventRecord(seq: meta.lastSeq, id: UUIDv7.make(now: now), type: event.typeName,
                                         schemaVersion: event.schemaVersion, payload: try event.payloadData(),
                                         createdAtUTC: now, tzOffsetMinutes: TimeZone.current.secondsFromGMT(for: now) / 60)
                context.insert(record)
                written.append((event, record.id))
                let outcome = try Projector.apply(event, record: record, in: context)
                if outcome.wrappedWithPendingSwitch {
                    let state = try Projector.rotationState(in: context)
                    if let pending = state.pendingVersionId, let program = state.programId {
                        queue.insert(.versionActivated(VersionActivated(programId: program, versionId: pending,
                                                                        startDayIndex: 0, mode: .scheduled)), at: i + 1)
                    }
                }
                i += 1
            }
            if failNextSave {
                failNextSave = false
                throw EventStoreError.saveFailed("forced failure (test)")
            }
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            logSaveFailed(events, error: error)
            throw error
        }
        logSaved(written)
    }

    func append(_ event: DiaryEvent, now: Date = Date()) throws {
        try append([event], now: now)
    }

    // MARK: - Session log (glance pass §8)

    /// One line per set event, written only after the save succeeded.
    private func logSaved(_ written: [(event: DiaryEvent, id: UUID)]) {
        for (event, id) in written {
            switch event {
            case .setLogged(let p):
                Log.session.notice("""
                    set saved id=\(id, privacy: .public) block=\(p.slotRef?.block ?? -1, privacy: .public) \
                    slot=\(p.slotRef?.slot ?? -1, privacy: .public) set=\(p.setIndex, privacy: .public) \
                    kind=\(p.setKind.rawValue, privacy: .public) status=\(p.performed.status.rawValue, privacy: .public)
                    """)
            case .setVoided(let p):
                let target = try? setView(eventId: p.targetEventId)
                Log.session.notice("""
                    set voided id=\(id, privacy: .public) target=\(p.targetEventId, privacy: .public) \
                    reason=\(p.reason ?? "none", privacy: .public) block=\(target?.slotBlock ?? -1, privacy: .public) \
                    slot=\(target?.slotIndex ?? -1, privacy: .public) set=\(target?.setIndex ?? -1, privacy: .public) \
                    kind=\(target?.setKind ?? "unknown", privacy: .public)
                    """)
            default:
                break
            }
        }
    }

    /// Ties a failed write to its session and set, with a safe error code
    /// (domain and number, never the message text).
    private func logSaveFailed(_ events: [DiaryEvent], error: Error) {
        let ns = error as NSError
        var sessionId: UUID?
        var position = "none"
        for event in events {
            switch event {
            case .setLogged(let p):
                sessionId = p.sessionId
                position = "block=\(p.slotRef?.block ?? -1) slot=\(p.slotRef?.slot ?? -1) set=\(p.setIndex) kind=\(p.setKind.rawValue)"
            case .setVoided(let p):
                if let t = try? setView(eventId: p.targetEventId) {
                    sessionId = t.sessionId
                    position = "block=\(t.slotBlock ?? -1) slot=\(t.slotIndex ?? -1) set=\(t.setIndex) kind=\(t.setKind)"
                }
            case .sessionStarted(let p): sessionId = sessionId ?? p.sessionId
            case .sessionFinished(let p): sessionId = sessionId ?? p.sessionId
            case .activityLogged(let p): sessionId = sessionId ?? p.sessionId
            default: break
            }
            if position != "none" { break }
        }
        Log.session.error("""
            save failed session=\(sessionId?.uuidString ?? "none", privacy: .public) \
            \(position, privacy: .public) error=\(ns.domain, privacy: .public) \(ns.code, privacy: .public)
            """)
    }

    // MARK: - Undo hold queries (glance pass §3)

    func setView(eventId: UUID) throws -> SetView? {
        var d = FetchDescriptor<SetView>(predicate: #Predicate { $0.eventId == eventId })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    /// The session's recent `SetVoided` records, newest first. `EventRecord`
    /// has no session id, so the newest `scanLimit` voids of any session are
    /// read and kept when their target set belongs to this session.
    func sessionVoids(sessionId: UUID, scanLimit: Int = 50) throws -> [(seq: Int, id: UUID, reason: String?, target: UUID)] {
        let type = "SetVoided"
        var d = FetchDescriptor<EventRecord>(predicate: #Predicate { $0.type == type },
                                             sortBy: [SortDescriptor(\.seq, order: .reverse)])
        d.fetchLimit = scanLimit
        var voids: [(seq: Int, id: UUID, reason: String?, target: UUID)] = []
        for record in try context.fetch(d) {
            guard case .setVoided(let p) = try DiaryEvent.decode(type: record.type, schemaVersion: record.schemaVersion,
                                                                 payload: record.payload) else { continue }
            voids.append((record.seq, record.id, p.reason, p.targetEventId))
        }
        let targets = voids.map(\.target)
        let inSession = Set(try context.fetch(FetchDescriptor<SetView>(
            predicate: #Predicate { targets.contains($0.eventId) && $0.sessionId == sessionId })).map(\.eventId))
        return voids.filter { inSession.contains($0.target) }
    }

    /// The highest `seq` among the session's `SetLogged` records, voided ones
    /// included.
    func newestSetLoggedSeq(sessionId: UUID) throws -> Int? {
        let ids = try sets(in: sessionId).map(\.eventId)
        guard !ids.isEmpty else { return nil }
        var d = FetchDescriptor<EventRecord>(predicate: #Predicate { ids.contains($0.id) },
                                             sortBy: [SortDescriptor(\.seq, order: .reverse)])
        d.fetchLimit = 1
        return try context.fetch(d).first?.seq
    }

    /// The current `Performed` of each set: from its `SetLogged` event,
    /// replaced by its latest `SetCorrected`. Read from the diary, so the
    /// `SetView` projection (and the SwiftData schema) don't change.
    func currentPerformed(for eventIds: [UUID]) throws -> [UUID: Performed] {
        guard !eventIds.isEmpty else { return [:] }
        var current: [UUID: Performed] = [:]
        for (id, logged) in try setLogged(for: eventIds) { current[id] = logged.performed }
        let type = "SetCorrected"
        let wanted = Set(eventIds)
        let corrections = try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.type == type },
                                                                          sortBy: [SortDescriptor(\.seq)]))
        for record in corrections {
            if case .setCorrected(let p) = try DiaryEvent.decode(type: record.type, schemaVersion: record.schemaVersion,
                                                                  payload: record.payload),
               wanted.contains(p.targetEventId) {
                current[p.targetEventId] = p.performed
            }
        }
        return current
    }

    /// The `SetLogged` events with these ids, as first written.
    func setLogged(for eventIds: [UUID]) throws -> [UUID: SetLogged] {
        guard !eventIds.isEmpty else { return [:] }
        var out: [UUID: SetLogged] = [:]
        let records = try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { eventIds.contains($0.id) }))
        for record in records {
            if case .setLogged(let p) = try DiaryEvent.decode(type: record.type, schemaVersion: record.schemaVersion,
                                                               payload: record.payload) {
                out[record.id] = p
            }
        }
        return out
    }

    /// The current RPE of each set (Effort-Aware v0). Sets without an RPE are
    /// absent from the result.
    func rpe(for eventIds: [UUID]) throws -> [UUID: Int] {
        try currentPerformed(for: eventIds).compactMapValues { $0.rpe.flatMap { Int($0) } }
    }

    /// The sets flagged with pain (Effort-Aware v1 §6), after corrections.
    func painful(_ eventIds: [UUID]) throws -> Set<UUID> {
        Set(try currentPerformed(for: eventIds).filter { $0.value.pain == true }.keys)
    }

    func allEvents() throws -> [EventRecord] {
        try context.fetch(FetchDescriptor<EventRecord>(sortBy: [SortDescriptor(\.seq)]))
    }

    func isEmpty() throws -> Bool {
        try context.fetchCount(FetchDescriptor<EventRecord>()) == 0
    }

    func hasUnknownEvents() throws -> Bool {
        try allEvents().contains { !DiaryEvent.knownTypes.contains($0.type) || $0.schemaVersion > DiaryEvent.currentSchemaVersion }
    }

    /// Deletes every projection row and replays the diary in `seq` order.
    func rebuild() throws {
        do {
            try deleteProjections()
            for record in try allEvents() {
                let event = try DiaryEvent.decode(type: record.type, schemaVersion: record.schemaVersion, payload: record.payload)
                try Projector.apply(event, record: record, in: context)
            }
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw error
        }
    }

    private func deleteProjections() throws {
        try context.delete(model: ProgramView.self)
        try context.delete(model: VersionView.self)
        try context.delete(model: SessionView.self)
        try context.delete(model: SetView.self)
        try context.delete(model: ActivityView.self)
        try context.delete(model: RotationState.self)
    }

    /// Deletes every diary entry, the `seq` counter and every projection
    /// (Log out, JBN-decision 2026-12-01). `AccountSwitch` calls it only after
    /// a backup confirmed every entry.
    func eraseAll() throws {
        do {
            try deleteProjections()
            try context.delete(model: EventRecord.self)
            try context.delete(model: Meta.self)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        revision += 1
    }

    /// Inserts a validated export file into an empty store, keeping each
    /// event's `seq` and `id`, then rebuilds the projections.
    func restore(from file: DiaryFile) throws {
        guard try isEmpty() else { throw EventStoreError.notEmpty }
        try file.validate()
        do {
            for e in file.events {
                context.insert(EventRecord(seq: e.seq, id: e.id, type: e.type, schemaVersion: e.schemaVersion,
                                           payload: try e.payload.data(), createdAtUTC: e.createdAtUtc,
                                           tzOffsetMinutes: e.tzOffsetMinutes))
            }
            try meta().lastSeq = file.events.last?.seq ?? 0
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        do {
            try rebuild()
        } catch {
            // Back to empty, as before the restore: a diary with entries but no
            // screens would refuse the next restore attempt (`notEmpty`).
            try? eraseAll()
            throw error
        }
    }

    // MARK: - Reads used by the screens

    func rotation() throws -> Rotation {
        Projector.load(try Projector.rotationState(in: context))
    }

    func activeVersion() throws -> VersionView? {
        guard let id = try rotation().activeVersionId else { return nil }
        return try Projector.version(id, in: context)
    }

    func openSession() throws -> SessionView? {
        var d = FetchDescriptor<SessionView>(predicate: #Predicate { $0.finishedAt == nil },
                                             sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func sets(in sessionId: UUID) throws -> [SetView] {
        try context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.sessionId == sessionId },
                                                   sortBy: [SortDescriptor(\.loggedAt)]))
    }

    func activities(in sessionId: UUID) throws -> [ActivityView] {
        try context.fetch(FetchDescriptor<ActivityView>(predicate: #Predicate { $0.sessionId == sessionId },
                                                        sortBy: [SortDescriptor(\.loggedAt)]))
    }

    /// The most recent working set for an exercise and set position, from an
    /// earlier session ("Last time"; warm-ups and voided sets excluded).
    /// Every set ever logged under exactly this exercise name, oldest first
    /// (Personal Records v0).
    func sets(exercise: String) throws -> [SetView] {
        try context.fetch(FetchDescriptor<SetView>(predicate: #Predicate { $0.exerciseName == exercise },
                                                   sortBy: [SortDescriptor(\.loggedAt)]))
    }

    /// The newest done working set at this index in another session. A
    /// skipped set has no weight: counting it blanked the next suggestion.
    func lastTime(exercise: String, setIndex: Int, excluding sessionId: UUID) throws -> SetView? {
        let warmup = SetKind.warmup.rawValue
        let done = SetStatus.done.rawValue
        var d = FetchDescriptor<SetView>(
            predicate: #Predicate {
                $0.exerciseName == exercise && $0.setIndex == setIndex && $0.sessionId != sessionId
                    && $0.voided == false && $0.setKind != warmup && $0.status == done
            },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    /// The progression rule per exercise name for a program: the newest
    /// `ProgressionRuleSet` wins; a rule of kind `.none` is left out
    /// (Automated Progression, Q3 A). Read from the diary itself, with no
    /// projection.
    func progressionRules(programId: UUID) throws -> [String: ProgressionRule] {
        let type = "ProgressionRuleSet"
        let records = try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.type == type },
                                                                     sortBy: [SortDescriptor(\.seq)]))
        var rules: [String: ProgressionRule] = [:]
        for r in records {
            guard case .progressionRuleSet(let set) = try DiaryEvent.decode(type: r.type, schemaVersion: r.schemaVersion,
                                                                            payload: r.payload),
                  set.programId == programId else { continue }
            rules[set.exerciseName] = set.rule.kind == .none ? nil : set.rule
        }
        return rules
    }

    /// Earlier workouts with `exercise`, newest first, at most `limit`: each
    /// one's working sets in order with RPE and pain, and whether it started
    /// with Low readiness. A workout with a set lacking a weight or reps is
    /// left out, as nothing can be read from it.
    func progressionHistory(exercise: String, excluding sessionId: UUID, limit: Int = 20) throws -> [Progression.Workout] {
        let working = try sets(exercise: exercise).filter { $0.sessionId != sessionId && SetProgress.isWorking($0) }
        var order: [UUID] = []
        for s in working.reversed() where !order.contains(s.sessionId) {
            order.append(s.sessionId)
            if order.count == limit { break }
        }
        var out: [Progression.Workout] = []
        for session in order {
            let sets = working.filter { $0.sessionId == session }
            let performed = try currentPerformed(for: sets.map(\.eventId))
            let last: [HeavierSuggestion.LastSet] = sets.compactMap { s in
                guard let reps = s.reps, let load = s.load, let w = Weight(text: load, unit: s.weightUnit) else { return nil }
                let p = performed[s.eventId]
                return HeavierSuggestion.LastSet(weight: w, reps: reps, rpe: p?.rpe.flatMap { Int($0) }, pain: p?.pain == true)
            }
            guard last.count == sets.count, !last.isEmpty else { continue }
            let readiness = try sessionReadiness(try self.sets(in: session))
            out.append(Progression.Workout(sets: last, lowReadiness: readiness == Readiness.low.rawValue))
        }
        return out
    }

    /// The readiness answer of a session (Effort-Aware v1): saved on its first
    /// set, so the earliest of `sets` that carries one. A voided set counts:
    /// the answer was still given. Not `values.first` of a dictionary, whose
    /// order is random.
    func sessionReadiness(_ sets: [SetView]) throws -> String? {
        let logged = try setLogged(for: sets.map(\.eventId))
        return sets.sorted { $0.loggedAt < $1.loggedAt }.lazy.compactMap { logged[$0.eventId]?.readiness }.first
    }

    /// The latest planned warm-up of `exercise` at warm-up position
    /// `position` in an earlier session, done and not voided (JBN,
    /// 2026-12-07, requirement 2: matched by exercise and position, never a
    /// working set or a warm-up logged from the menu).
    func lastPlannedWarmUp(exercise: String, position: Int, excluding sessionId: UUID) throws -> SetView? {
        let warmup = SetKind.warmup.rawValue
        let done = SetStatus.done.rawValue
        var d = FetchDescriptor<SetView>(
            predicate: #Predicate {
                $0.exerciseName == exercise && $0.setIndex == position && $0.sessionId != sessionId
                    && $0.voided == false && $0.setKind == warmup && $0.setGroupIndex != nil && $0.status == done
            },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        d.fetchLimit = 1
        return try context.fetch(d).first
    }
}
