import Foundation
import WorkoutCore

/// One planned set of a day, in guided order (design entry #55).
nonisolated struct PlannedSet: Equatable, Hashable, Sendable, Identifiable {
    var slotRef: SlotRefValue
    var memberIndex: Int
    var roundIndex: Int
    /// Position within this slot's expanded sets (0-based).
    var setIndex: Int
    var setCount: Int
    var setGroupIndex: Int
    var exerciseName: String
    var target: Target
    var isDropSet: Bool
    var note: String?
    /// The program's prescribed RPE for this set's group, if any (Effort-Aware
    /// v0, display only).
    var targetRPE: Qty? = nil
    /// The group's label on a to-failure set ("at least 5", "in 60 sec";
    /// import, 2026-12-02). Other labels aren't shown on the card.
    var failureLabel: String? = nil
    /// The sheet's weight for this set (`@ 100 kg`), if any. Filled in only
    /// the first time the lift is logged (JBN-decision 2026-12-02).
    var programLoad: Load? = nil

    var id: String { "\(slotRef.block)-\(slotRef.slot)-\(setIndex)" }

    var isTimed: Bool {
        if case .seconds = target { return true }
        return false
    }

    var targetText: String {
        var base = PlannedSet.describe(target)
        if case .failure = target, let failureLabel { base += " · \(failureLabel)" }
        return isDropSet ? "Drop set · \(base)" : base
    }

    /// The target headline (glance pass §6). Ranges use an en dash.
    static func describe(_ t: Target) -> String {
        func q(_ q: Qty) -> String { q.lo == q.hi ? "\(q.lo)" : "\(q.lo)\u{2013}\(q.hi)" }
        switch t {
        case .reps(let qty): return "Target \(q(qty)) reps"
        case .totalReps(let qty): return "Exercise target · \(q(qty)) reps total"
        case .seconds(let qty): return "Target \(q(qty)) sec"
        case .failure: return "To failure"
        case .distance(let qty, let unit): return "Target \(q(qty)) \(unitName(unit))"
        case .noTarget: return "No target in your sheet"
        case .unparsed(let text): return "Sheet says: \(text)"
        }
    }

    static func unitName(_ u: DistanceUnit) -> String {
        switch u {
        case .m: "m"
        case .km: "km"
        case .ft: "ft"
        case .yd: "yd"
        case .mi: "mi"
        }
    }
}

enum SetSequence {
    /// Expands a set group's count into a number of sets.
    static func setCount(_ c: Count) -> Int {
        switch c {
        case .exact(let n): Int(n)
        case .range(let lo, _): Int(lo)
        case .open: 1
        }
    }

    /// Straight sets in order; supersets and giant sets alternate member by
    /// member, round by round; drop sets come right after their parent set
    /// (they are the last set group, so they follow the last set).
    static func plan(program: Program, dayIndex: Int, weekTemplate: Int = 0) -> [PlannedSet] {
        guard weekTemplate < program.weeks.count, dayIndex < program.weeks[weekTemplate].days.count else { return [] }
        let day = program.weeks[weekTemplate].days[dayIndex]
        var out: [PlannedSet] = []
        for (blockIndex, block) in day.blocks.enumerated() {
            guard case .exercises(_, let slots, _) = block else { continue }
            // Expand each slot into its list of sets.
            let expanded: [[(group: Int, target: Target, drop: Bool, rpe: Qty?, label: String?, load: Load?)]] = slots.map { slot in
                slot.sets.enumerated().flatMap { gi, g in
                    let drop: Bool = {
                        if case .dropSet = g.technique?.kind { return true }
                        return false
                    }()
                    let rpe: Qty? = if case .rpe(let q) = g.intensity { q } else { nil }
                    let label: String? = if case .failure = g.target { g.label } else { nil }
                    return Array(repeating: (gi, g.target, drop, rpe, label, g.load), count: max(1, setCount(g.count)))
                }
            }
            let rounds = expanded.map(\.count).max() ?? 0
            for round in 0..<rounds {
                for (slotIndex, slot) in slots.enumerated() where round < expanded[slotIndex].count {
                    let e = expanded[slotIndex][round]
                    out.append(PlannedSet(
                        slotRef: SlotRefValue(weekTemplate: weekTemplate, day: dayIndex, block: blockIndex, slot: slotIndex),
                        memberIndex: slotIndex,
                        roundIndex: round,
                        setIndex: round,
                        setCount: expanded[slotIndex].count,
                        setGroupIndex: e.group,
                        exerciseName: slot.options.first ?? "Exercise",
                        target: e.target,
                        isDropSet: e.drop,
                        note: slot.note,
                        targetRPE: e.rpe,
                        failureLabel: e.label,
                        programLoad: e.load))
                }
            }
        }
        return out
    }

    /// The weight to fill in from the program: the sheet's `load` (its low
    /// end), in `unit`, only when the lift has never been logged. After the
    /// first time the lifter's own history leads (JBN-decision 2026-12-02).
    static func programWeight(_ load: Load?, everLogged: Bool, unit: WeightUnit) -> Weight? {
        guard let load, !everLogged, let value = Decimal(string: String(load.lo), locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        return Weight(value: value, unit: load.unit == .kg ? .kg : .lb).converted(to: unit)
    }

    /// True if a logged prescribed set covers this planned set.
    static func isLogged(_ p: PlannedSet, in logged: [SetView]) -> Bool {
        logged.contains { s in
            !s.voided && s.kind == .prescribed && s.slotRef == p.slotRef && s.setIndex == p.setIndex
        }
    }

    /// The NOW set (first unlogged) and the one after it.
    static func nowAndNext(_ plan: [PlannedSet], logged: [SetView]) -> (now: PlannedSet?, next: PlannedSet?) {
        let remaining = plan.filter { !isLogged($0, in: logged) }
        return (remaining.first, remaining.dropFirst().first)
    }

    /// The NOW set (glance pass §3): a picked set that is still pending, then
    /// the Undo hold, then the first pending set in plan order. An added
    /// exercise in progress is checked by the caller before this.
    static func now(plan: [PlannedSet], logged: [SetView], picked: PlannedSet?, hold: PlannedSet?) -> PlannedSet? {
        if let picked, !isLogged(picked, in: logged) { return picked }
        if let hold { return hold }
        return plan.first { !isLogged($0, in: logged) }
    }

    /// The Next line: the first pending set after NOW in plan order, else the
    /// first pending set before it. For a set picked out of order this is the
    /// continuation (its next set), not the skipped-over sets.
    static func next(plan: [PlannedSet], logged: [SetView], now: PlannedSet?) -> PlannedSet? {
        if let now, let after = pendingAfter(now, plan: plan, logged: logged) { return after }
        return plan.first { $0 != now && !isLogged($0, in: logged) }
    }

    /// The first pending set after `p` in plan order. After a picked set is
    /// logged, NOW continues here instead of jumping back to a set the lifter
    /// passed over (TestFlight feedback: logged incline dumbbell press, NOW
    /// went back to barbell squat).
    static func pendingAfter(_ p: PlannedSet, plan: [PlannedSet], logged: [SetView]) -> PlannedSet? {
        guard let i = plan.firstIndex(of: p) else { return nil }
        return plan[(i + 1)...].first { !isLogged($0, in: logged) }
    }

    /// The set logged for a planned set (not voided), if any.
    static func loggedSet(_ p: PlannedSet, in logged: [SetView]) -> SetView? {
        logged.last { s in
            !s.voided && s.kind == .prescribed && s.slotRef == p.slotRef && s.setIndex == p.setIndex
        }
    }

    /// "135 lb × 5", "45 sec", "8 reps" or "Skipped", in `unit` with the
    /// original unit in brackets when it differs.
    static func valuesText(_ s: SetView, unit: WeightUnit) -> String {
        if s.status == SetStatus.skipped.rawValue { return "Skipped" }
        if let d = s.durationSeconds { return "\(d) sec" }
        let weight = s.load.flatMap { Weight(text: $0, unit: s.weightUnit) }?.display(in: unit)
        switch (weight, s.reps) {
        case let (w?, r?): return "\(w) × \(r)"
        case let (w?, nil): return w
        case let (nil, r?): return "\(r) reps"
        case (nil, nil): return "—"
        }
    }

    /// True when the reps suggestion is a reps target's low end (12 from
    /// 12-15), which shows "Suggested · low end of target". A seconds target
    /// shows plain "Suggested".
    static func repsSuggestionIsTargetLow(_ p: PlannedSet) -> Bool {
        if case .reps = p.target { return true }
        return false
    }
}
