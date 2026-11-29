import Foundation

/// What the lifter changed on each set, field by field (glance pass §2).
/// `nil` means untouched (show the suggestion), `""` means cleared (stay
/// blank until they type). Suggestions are never stored here.
nonisolated struct DraftBook: Equatable, Sendable {
    enum Field: Sendable { case weight, reps }

    struct FieldDraft: Equatable, Sendable {
        var weight: String?
        var reps: String?

        subscript(field: Field) -> String? {
            get { field == .weight ? weight : reps }
            set { if field == .weight { weight = newValue } else { reps = newValue } }
        }
    }

    private(set) var drafts: [String: FieldDraft] = [:]
    /// The RPE chip chosen for each set (Effort-Aware v0), 6-10. Absent means
    /// none chosen: the set is logged without an RPE.
    private(set) var rpe: [String: Int] = [:]

    func rpe(for key: String) -> Int? { rpe[key] }

    /// The Pain toggle for each set (Effort-Aware v1 §6), off by default.
    private(set) var pain: Set<String> = []

    func hasPain(_ key: String) -> Bool { pain.contains(key) }

    mutating func togglePain(key: String) {
        if pain.contains(key) { pain.remove(key) } else { pain.insert(key) }
    }

    /// Tapping the chosen chip again clears it.
    mutating func toggleRPE(key: String, value: Int) {
        rpe[key] = rpe[key] == value ? nil : value
    }

    /// The draft value when the field was touched (including a deliberate
    /// blank), otherwise the suggestion.
    func value(for key: String, field: Field, suggestion: String) -> String {
        drafts[key]?[field] ?? suggestion
    }

    func isTouched(key: String, field: Field) -> Bool {
        drafts[key]?[field] != nil
    }

    func hasDraft(key: String) -> Bool { drafts[key] != nil || rpe[key] != nil || pain.contains(key) }

    mutating func edit(key: String, field: Field, text: String) {
        drafts[key, default: FieldDraft()][field] = text
    }

    mutating func clear(key: String, field: Field) {
        edit(key: key, field: field, text: "")
    }

    /// Undo's restored values for a set.
    mutating func restore(key: String, weight: String?, reps: String?, rpe: Int? = nil, pain: Bool = false) {
        drafts[key] = FieldDraft(weight: weight, reps: reps)
        self.rpe[key] = rpe
        if pain { self.pain.insert(key) } else { self.pain.remove(key) }
    }

    /// After a write commits: a prescribed or ad-hoc log removes the draft; a
    /// warm-up or extra log keeps it, because the planned set is still to come.
    mutating func commit(key: String, kind: SetKind) {
        if kind == .prescribed {
            drafts[key] = nil
            rpe[key] = nil
            pain.remove(key)
        }
    }
}
