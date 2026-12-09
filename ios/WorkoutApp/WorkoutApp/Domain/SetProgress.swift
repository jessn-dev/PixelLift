import Foundation
import SwiftData
import WorkoutCore

/// Status-aware counting rules shared by the session screen, Home and the
/// rings (glance pass §4). A skipped set is covered for Resume but never
/// counts as a logged or working set.
enum SetProgress {
    /// The freshness check: false only for a prescribed set that is already
    /// covered (done or skipped). Warm-up and extra sets have no planned slot
    /// to repeat, so they are guarded by the lock alone. A planned warm-up
    /// (2026-12-07) is checked like a prescribed set. Call it on freshly
    /// read sets in the same main-actor step as the `append`.
    static func shouldWrite(_ p: PlannedSet, kind: SetKind, logged: [SetView]) -> Bool {
        let planned: SetKind = p.isWarmUp ? .warmup : .prescribed
        return kind != planned || !SetSequence.isLogged(p, in: logged)
    }

    /// The logged set for this planned set (prescribed, or a planned warm-up),
    /// not voided, with status done.
    static func isDone(_ p: PlannedSet, in logged: [SetView]) -> Bool {
        logged.contains { SetSequence.matches($0, p) && $0.status == SetStatus.done.rawValue }
    }

    /// The plan's working sets: the "of N" in History and the week rings.
    /// Planned warm-ups never count (JBN-decision 2026-12-07); they used to
    /// count here while the logged side left them out ("3 of 5").
    static func workingCount(_ plan: [PlannedSet]) -> Int { plan.filter { !$0.isWarmUp }.count }

    /// Working sets only: planned warm-ups never count toward sets left
    /// (JBN-decision 2026-12-07).
    static func progress(plan: [PlannedSet], logged: [SetView]) -> (done: Int, skipped: Int, total: Int) {
        var done = 0, skipped = 0
        for p in plan where !p.isWarmUp {
            if isDone(p, in: logged) {
                done += 1
            } else if SetSequence.isLogged(p, in: logged) {
                skipped += 1
            }
        }
        return (done, skipped, workingCount(plan))
    }

    /// A working set: done, not voided, not a warm-up. This is the app's one
    /// definition (PixelLift brief glossary). It counts toward a session's 3
    /// working sets (Workouts ring, XP), records, estimated 1RM, recent
    /// exercises and the workout summary.
    static func isWorking(_ s: SetView) -> Bool {
        !s.voided && s.kind != .warmup && s.status == SetStatus.done.rawValue
    }

    /// The planned sets for a version and day. `cache` holds decoded programs
    /// per version for the duration of one computation.
    static func plan(versionId: UUID?, dayIndex: Int?, cache: inout [UUID: Program], in ctx: ModelContext) throws -> [PlannedSet] {
        guard let vid = versionId, let dayIndex else { return [] }
        if cache[vid] == nil {
            guard let v = try Projector.version(vid, in: ctx) else { return [] }
            cache[vid] = try CoreBridge.program(json: v.programJson)
        }
        return cache[vid].map { SetSequence.plan(program: $0, dayIndex: dayIndex) } ?? []
    }

    /// The planned set a logged set belongs to (same slot and set index), or
    /// nil when the plan no longer has it. Used for "timed" on skipped sets (E3).
    /// `warmUp` picks a planned warm-up, whose set indexes repeat the working
    /// sets' (a skipped warm-up read the working set's target, or none).
    nonisolated static func planned(for slotRef: SlotRefValue?, setIndex: Int, warmUp: Bool = false, in plan: [PlannedSet]) -> PlannedSet? {
        guard let slotRef else { return nil }
        return plan.first { $0.isWarmUp == warmUp && $0.slotRef == slotRef && $0.setIndex == setIndex }
    }
}
