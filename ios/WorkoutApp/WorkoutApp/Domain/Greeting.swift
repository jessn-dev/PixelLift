import Foundation

/// Home's greeting (JBN-decision, 2026-12-01): with the name Apple shared, a
/// message picked at random once per launch plus the first name ("Ready to
/// lift, Jesse?"). Without a name, the time of day ("Good evening").
nonisolated enum Greeting {
    /// `{name}` is replaced by the first name.
    static let messages = [
        "{time}, {name}",
        "Ready to lift, {name}?",
        "Let's get to work, {name}.",
        "Welcome back, {name}.",
        "Time to train, {name}.",
        "One set at a time, {name}.",
        "Let's make today count, {name}.",
        "Good to see you, {name}.",
    ]

    /// Picked once per launch, so the message doesn't change between tabs.
    static let launchSeed = Int.random(in: 0..<Int(UInt16.max))

    static func text(name: String?, hour: Int, seed: Int = launchSeed) -> String {
        let time = timeOfDay(hour: hour)
        guard let first = firstName(name) else { return time }
        let message = messages[abs(seed) % messages.count]
        return message.replacingOccurrences(of: "{time}", with: time).replacingOccurrences(of: "{name}", with: first)
    }

    static func timeOfDay(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    /// "Jesse" from "Jesse Ngolab"; nil for a blank name.
    static func firstName(_ name: String?) -> String? {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        if let given = PersonNameComponentsFormatter().personNameComponents(from: name)?.givenName, !given.isEmpty {
            return given
        }
        return name.split(separator: " ").first.map(String.init)
    }
}
