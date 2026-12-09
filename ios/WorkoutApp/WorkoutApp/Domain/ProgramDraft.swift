import Foundation

/// The program the lifter builds in "Write a program" (Programs › New program
/// › Write your own; JBN-decision 2026-12-04, option B): days, exercises and
/// one row per set, like a form rather than a text box.
///
/// The form writes the program text the core already reads (the same lines
/// as `ProgramTemplates`, for example `Back squat - 3 x 5 @ 100 kg`) and
/// hands it to the normal import, so the review screen and Save are
/// unchanged. The core decides whether a line is valid; this type only puts
/// the lifter's rows into words. It holds what the program text can say:
/// reps or time per set, a weight per set (one weight when they are all the
/// same, else a list: `@ 100, 105, 110 kg`, JBN-decision 2026-12-06), all
/// sets to failure, and one drop set after the last set.
///
/// The draft is screen state on this iPhone, kept until "Next" opens the
/// review, so closing the sheet by accident loses nothing. It is not a diary
/// entry and is never backed up.
nonisolated struct ProgramDraft: Codable, Equatable, Sendable {
    enum Unit: String, Codable, CaseIterable, Sendable {
        case kg, lb
    }

    struct Day: Codable, Equatable, Identifiable, Sendable {
        var id = UUID()
        /// Optional: "Upper A" makes the heading `Day 1 - Upper A`.
        var title = ""
        var exercises: [Exercise] = []
    }

    struct Exercise: Codable, Equatable, Identifiable, Sendable {
        var id = UUID()
        var name = ""
        /// Warm-up sets before the working sets (JBN-decision 2026-12-07,
        /// W4 A). Rows with no reps write nothing.
        var warmUps: [WorkSet] = []
        var sets: [WorkSet] = [WorkSet(), WorkSet(), WorkSet()]
        /// Every set as many reps as possible; the set rows' reps are ignored.
        var toFailure = false
        /// One drop set after the last set.
        var dropSet = false
        /// The drop set's reps; empty for none.
        var dropSetReps = ""
    }

    struct WorkSet: Codable, Equatable, Identifiable, Sendable {
        var id = UUID()
        /// Reps (`5`, `8-10`) or a time (`30 sec`).
        var reps = ""
        /// The weight in the program's unit; empty for none.
        var weight = ""
    }

    var name = ""
    var unit = Unit.kg
    var days: [Day] = [Day()]

    // MARK: - Program text

    /// The whole program as text for the core's line-by-line reading: a
    /// `Day N` heading per day, then one `Exercise - sets` line per named
    /// exercise. Days with no named exercise are left out.
    func text() -> String {
        days.filter { $0.exercises.contains { !Self.clean($0.name).isEmpty } }
            .enumerated()
            .map { index, day in
                let title = Self.clean(day.title)
                let heading = title.isEmpty ? "Day \(index + 1)" : "Day \(index + 1) - \(title)"
                return ([heading] + day.exercises.compactMap(line)).joined(separator: "\n")
            }
            .joined(separator: "\n\n")
    }

    /// `Back squat - 3 x 5 @ 100 kg`, or nil for an exercise with no name.
    func line(_ exercise: Exercise) -> String? {
        let name = Self.clean(exercise.name).replacingOccurrences(of: " - ", with: " ")
        guard !name.isEmpty else { return nil }
        return "\(name) - \(Self.prescription(exercise, unit: unit))"
    }

    /// The sets as program text: `3 x 5`, `4sets 12,10,8,6`, `3 sets to
    /// failure`, then `+ 1 dropset 15` and `@ 100 kg` (or `@ 100, 105, 110 kg`
    /// when the sets differ) when set.
    static func prescription(_ exercise: Exercise, unit: Unit) -> String {
        let count = exercise.sets.count
        let reps = exercise.sets.map { clean($0.reps) }
        var text: String
        if exercise.toFailure {
            text = "\(count) sets to failure"
        } else if let first = reps.first, reps.allSatisfy({ $0 == first }), !exercise.dropSet {
            text = "\(count) x \(first)"
        } else {
            text = "\(count)sets \(reps.joined(separator: ","))"
        }
        if exercise.dropSet {
            let dropReps = clean(exercise.dropSetReps)
            text += dropReps.isEmpty ? " + 1 dropset" : " + 1 dropset \(dropReps)"
        }
        text += weightText(exercise.sets, unit: unit)
        let warm = exercise.warmUps.filter { !clean($0.reps).isEmpty }
        guard !warm.isEmpty else { return text }
        // `warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg` (W1 A).
        let warmReps = warm.map { clean($0.reps) }
        let warmSets = warmReps.allSatisfy { $0 == warmReps[0] }
            ? "\(warm.count) x \(warmReps[0])" : "\(warm.count)sets \(warmReps.joined(separator: ","))"
        return "warm-up \(warmSets)\(weightText(warm, unit: unit)), then \(text)"
    }

    /// ` @ 100 kg`, or ` @ 100, 105, 110 kg` when the rows differ, or empty.
    private static func weightText(_ rows: [WorkSet], unit: Unit) -> String {
        let weights = rows.map { clean($0.weight).replacingOccurrences(of: ",", with: ".") }
        guard let first = weights.first else { return "" }
        if weights.allSatisfy({ $0 == first }) {
            return first.isEmpty ? "" : " @ \(first) \(unit.rawValue)"
        }
        return " @ \(weights.joined(separator: ", ")) \(unit.rawValue)"
    }

    /// Some sets (or warm-ups) have a weight and others don't: the program
    /// text can't say that, so the form asks for all or none.
    static func weightsIncomplete(_ exercise: Exercise) -> Bool {
        let warm = exercise.warmUps.filter { !clean($0.reps).isEmpty }
        return [exercise.sets, warm].contains { rows in
            let filled = rows.filter { !clean($0.weight).isEmpty }.count
            return filled > 0 && filled < rows.count
        }
    }

    /// What still stops "Next": a program name and at least one exercise.
    /// Whether each exercise's sets read correctly is the core's check.
    var missing: String? {
        if Self.clean(name).isEmpty { return "Name the program." }
        if !days.contains(where: { $0.exercises.contains { !Self.clean($0.name).isEmpty } }) {
            return "Add an exercise."
        }
        return nil
    }

    /// Nothing typed yet: no name, no day title and no exercise.
    var isEmpty: Bool {
        Self.clean(name).isEmpty && days.allSatisfy { Self.clean($0.title).isEmpty && $0.exercises.isEmpty }
    }

    /// The file name the import shows as the program's title.
    var fileName: String { "\(Self.clean(name)).txt" }

    private static func clean(_ s: String) -> String {
        s.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Kept between visits

    static let key = "programWriter.draft"

    static func load(defaults: UserDefaults = .standard) -> ProgramDraft {
        guard let data = defaults.data(forKey: key),
              let draft = try? JSONDecoder().decode(ProgramDraft.self, from: data) else { return ProgramDraft() }
        return draft
    }

    func save(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}

// MARK: - Drafts saved by build 17

nonisolated extension ProgramDraft.Exercise {
    private enum Keys: String, CodingKey {
        case id, name, warmUps, sets, weight, toFailure, dropSet, dropSetReps
    }

    /// Reads drafts saved before 2026-12-06, which kept one `weight` for the
    /// whole exercise: it moves to every set that has none.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        warmUps = try c.decodeIfPresent([ProgramDraft.WorkSet].self, forKey: .warmUps) ?? []
        sets = try c.decode([ProgramDraft.WorkSet].self, forKey: .sets)
        toFailure = try c.decode(Bool.self, forKey: .toFailure)
        dropSet = try c.decode(Bool.self, forKey: .dropSet)
        dropSetReps = try c.decode(String.self, forKey: .dropSetReps)
        if let old = try c.decodeIfPresent(String.self, forKey: .weight), !old.isEmpty {
            for i in sets.indices where sets[i].weight.isEmpty { sets[i].weight = old }
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(warmUps, forKey: .warmUps)
        try c.encode(sets, forKey: .sets)
        try c.encode(toFailure, forKey: .toFailure)
        try c.encode(dropSet, forKey: .dropSet)
        try c.encode(dropSetReps, forKey: .dropSetReps)
    }
}

nonisolated extension ProgramDraft.WorkSet {
    private enum Keys: String, CodingKey { case id, reps, weight }

    /// Sets saved before 2026-12-06 have no `weight`.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(UUID.self, forKey: .id)
        reps = try c.decode(String.self, forKey: .reps)
        weight = try c.decodeIfPresent(String.self, forKey: .weight) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(id, forKey: .id)
        try c.encode(reps, forKey: .reps)
        try c.encode(weight, forKey: .weight)
    }
}
