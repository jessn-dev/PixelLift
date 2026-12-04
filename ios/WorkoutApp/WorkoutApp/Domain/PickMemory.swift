import Foundation

/// Remembers the set picked in All sets (and its continuation) for each
/// session, so "carry on from the picked set" survives the session screen
/// being rebuilt or the app being relaunched.
///
/// JBN-decision 2026-12-04 (option C), TestFlight feedback on build 9: after
/// squat set 1 was picked and logged, NOW went back to bench press set 3,
/// because the pick lived only in the screen's memory. This is screen state
/// on this iPhone, not a diary entry: plan order stays the default
/// (glance pass D5), and nothing is backed up or restored.
nonisolated enum PickMemory {
    static func key(_ sessionId: UUID) -> String { "session.picked.\(sessionId.uuidString)" }

    /// Saves `picked` for the session, or forgets it when nil.
    static func save(_ picked: PlannedSet?, session sessionId: UUID, defaults: UserDefaults = .standard) {
        if let picked {
            defaults.set(picked.id, forKey: key(sessionId))
        } else {
            defaults.removeObject(forKey: key(sessionId))
        }
    }

    /// The remembered pick, if it is still a set of this session's plan.
    static func load(session sessionId: UUID, plan: [PlannedSet], defaults: UserDefaults = .standard) -> PlannedSet? {
        guard let id = defaults.string(forKey: key(sessionId)) else { return nil }
        return plan.first { $0.id == id }
    }
}
