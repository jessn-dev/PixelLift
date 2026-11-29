import Foundation

/// Personal Records v0 (`docs/designs/personal_records_v0.md`): best-ever
/// weight and rep records for one exercise, computed from the diary's sets on
/// every read. Nothing is stored, so a correction or void changes the result
/// on the next read.
///
/// Rules (author decisions, 2026-11-28):
/// * Comparable means the exact same exercise name.
/// * Eligible: done, not voided, not a warm-up, with a weight and reps.
/// * The first session with an eligible set is the reference, not a record.
/// * Weight record: more than 0.5 kg above the best so far, in exact kg.
/// * Rep record: more reps than any earlier set at a load within 0.5 kg
///   (inclusive) of this set's load, in exact kg.
enum PersonalRecords {
    static let tolerance: Decimal = Decimal(string: "0.5")!

    enum Kind: String, Sendable { case weight, reps }

    struct Entry: Equatable, Sendable {
        var eventId: UUID
        var sessionId: UUID
        var weight: Weight
        var reps: Int
        var date: Date

        var kilograms: Decimal { weight.kilograms }
    }

    struct Record: Equatable, Sendable {
        var kind: Kind
        var entry: Entry
        /// The best it beat: the heaviest set so far (weight), or the most reps
        /// at that load so far (reps).
        var previous: Entry
    }

    struct Summary: Equatable, Sendable {
        /// The heaviest eligible set, record or reference.
        var bestWeight: Entry?
        /// True when `bestWeight` is still from the reference session.
        var bestWeightIsReference: Bool
        /// Every record, newest first.
        var records: [Record]
    }

    /// The sets that can count: done, not voided, not a warm-up, with a weight
    /// and reps.
    static func entry(_ s: SetView) -> Entry? {
        guard !s.voided, s.status == SetStatus.done.rawValue, s.kind != .warmup,
              let reps = s.reps, let load = s.load, let weight = Weight(text: load, unit: s.weightUnit)
        else { return nil }
        return Entry(eventId: s.eventId, sessionId: s.sessionId, weight: weight, reps: reps, date: s.loggedAt)
    }

    /// The records for one exercise. `sets` may hold any sets; only those with
    /// exactly `exercise` as their name are read.
    static func summary(exercise: String, sets: [SetView]) -> Summary {
        let entries = sets.filter { $0.exerciseName == exercise }
            .compactMap(entry)
            .sorted { $0.date < $1.date }
        guard let first = entries.first else {
            return Summary(bestWeight: nil, bestWeightIsReference: false, records: [])
        }
        var records: [Record] = []
        var heaviest: Entry?
        var seen: [Entry] = []
        for e in entries {
            let isReference = e.sessionId == first.sessionId
            if !isReference {
                if let best = heaviest, e.kilograms > best.kilograms + tolerance {
                    records.append(Record(kind: .weight, entry: e, previous: best))
                }
                let sameLoad = seen.filter { abs($0.kilograms - e.kilograms) <= tolerance }
                if let mostReps = sameLoad.max(by: { $0.reps < $1.reps }), e.reps > mostReps.reps {
                    records.append(Record(kind: .reps, entry: e, previous: mostReps))
                }
            }
            if heaviest.map({ e.kilograms > $0.kilograms }) ?? true { heaviest = e }
            seen.append(e)
        }
        return Summary(
            bestWeight: heaviest,
            bestWeightIsReference: heaviest?.sessionId == first.sessionId,
            records: records.reversed())
    }
}
