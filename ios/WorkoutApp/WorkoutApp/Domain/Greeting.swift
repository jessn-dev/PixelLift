import Foundation

/// Home's greeting (JBN-decision, 2026-12-01): with the name Apple shared, a
/// greeting plus the first name ("Ready to lift, Jesse?"). Without a name, the
/// time of day ("Good evening").
///
/// 2026-12-02: the greeting is picked once per local day instead of once per
/// launch, and a daily fitness message (`dailyMessage(on:)`) is added. Both
/// stay the same all day and change at local midnight.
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

    /// The daily fitness message under the greeting. Encouraging, never
    /// shaming (brief wording rule), and never medical advice.
    static let fitnessMessages = [
        "Showing up is the hardest rep. You've got this.",
        "Small sessions add up to big years.",
        "Consistency beats intensity. Just start.",
        "Warm up well. Your joints will thank you.",
        "Leave a rep in the tank on hard days.",
        "Sleep is where the gains are made.",
        "Drink some water before you train.",
        "A short workout still counts.",
        "Good form first. Heavier weight follows.",
        "Progress isn't always heavier. Cleaner reps count too.",
        "Rest days are part of the plan.",
        "Write it down. What gets logged gets better.",
        "Walk a little today. Every minute helps.",
        "Breathe out on the hard part of the lift.",
        "Strong today, stronger next month.",
        "Beat last time by one rep. That's progress.",
        "Stretch for five minutes after you train.",
        "Missed a day? The next session is what matters.",
        "Protein with every meal helps you recover.",
        "Train for the person you'll be in a year.",
        "Slow the lowering part. Control builds strength.",
        "Your only competition is last week's you.",
        "Deload weeks make the next block stronger.",
        "Pain is a signal. Stop and adjust, don't push through.",
        "Ten minutes of movement beats zero.",
        "Celebrate a PR, then log it.",
        "Pick one thing to improve today.",
        "Recovery is training too.",
        "Brace your core before every heavy rep.",
        "Done is better than perfect.",
    ]

    /// The day's number in the local calendar. The greeting and the fitness
    /// message both use it, so they stay the same all day and change at
    /// local midnight.
    ///
    /// Built from the local year, month and day (days since 1970-01-01 in
    /// the proleptic Gregorian calendar), because
    /// `Calendar.ordinality(of: .day, in: .era, for:)` doesn't follow the
    /// calendar's time zone. The date is always read in the Gregorian
    /// calendar (in `calendar`'s time zone): a Japanese or Islamic year in
    /// this formula gave a negative number.
    static func daySeed(_ date: Date = Date(), calendar: Calendar = .current) -> Int {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        guard let y0 = c.year, let m = c.month, let d = c.day else { return 0 }
        // Howard Hinnant's days_from_civil.
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The fitness message for `date`. A step of 7 is coprime with the list
    /// length, so the order looks random and no message repeats until all of
    /// them have been shown.
    static func dailyMessage(on date: Date = Date(), calendar: Calendar = .current) -> String {
        let n = fitnessMessages.count
        // Never a negative index, whatever the seed.
        return fitnessMessages[((daySeed(date, calendar: calendar) * 7) % n + n) % n]
    }

    static func text(name: String?, hour: Int, seed: Int = daySeed()) -> String {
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
