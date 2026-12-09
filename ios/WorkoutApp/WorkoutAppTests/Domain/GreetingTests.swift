import Foundation
import Testing
@testable import WorkoutApp

/// Home's greeting (JBN-decision, 2026-12-01).
struct GreetingTests {
    @Test func withANameEveryMessageUsesTheFirstName() {
        for seed in Greeting.messages.indices {
            let text = Greeting.text(name: "Jesse Ngolab", hour: 9, seed: seed)
            #expect(text.contains("Jesse"), "\(text)")
            #expect(!text.contains("Ngolab"), "first name only")
            #expect(!text.contains("{"), "placeholders filled")
        }
        #expect(Greeting.text(name: "Jesse Ngolab", hour: 9, seed: 0) == "Good morning, Jesse")
        #expect(Greeting.text(name: "Jesse", hour: 20, seed: 1) == "Ready to lift, Jesse?")
    }

    @Test func theFitnessMessageStaysAllDayAndChangesAtMidnight() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
        let morning = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 0, minute: 1)))
        let night = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 23, minute: 59)))
        let tomorrow = try #require(cal.date(byAdding: .day, value: 1, to: morning))
        #expect(Greeting.dailyMessage(on: morning, calendar: cal) == Greeting.dailyMessage(on: night, calendar: cal))
        #expect(Greeting.dailyMessage(on: morning, calendar: cal) != Greeting.dailyMessage(on: tomorrow, calendar: cal))
        #expect(Greeting.daySeed(morning, calendar: cal) == Greeting.daySeed(night, calendar: cal))
        // 2026-12-02 is day 20,789 since 1970-01-01.
        #expect(Greeting.daySeed(morning, calendar: cal) == 20_789)
    }

    /// A Japanese or Islamic phone calendar gave a negative seed and a
    /// negative index (a crash on Home).
    @Test func otherCalendarsGiveTheSameDay() throws {
        let zone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = zone
        let day = try #require(gregorian.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 9)))
        for id in [Calendar.Identifier.japanese, .islamicUmmAlQura, .buddhist, .hebrew] {
            var cal = Calendar(identifier: id)
            cal.timeZone = zone
            #expect(Greeting.daySeed(day, calendar: cal) == 20_789, "\(id)")
            #expect(Greeting.dailyMessage(on: day, calendar: cal) == Greeting.dailyMessage(on: day, calendar: gregorian))
        }
    }

    @Test func everyFitnessMessageShowsOnceBeforeAnyRepeats() throws {
        let cal = Calendar(identifier: .gregorian)
        let start = try #require(cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 12)))
        let count = Greeting.fitnessMessages.count
        let shown = try (0..<count).map { offset in
            Greeting.dailyMessage(on: try #require(cal.date(byAdding: .day, value: offset, to: start)), calendar: cal)
        }
        #expect(Set(shown).count == count)
        #expect(Set(Greeting.fitnessMessages).count == count, "no duplicate messages")
    }

    @Test func withoutANameTheTimeOfDay() {
        #expect(Greeting.text(name: nil, hour: 9, seed: 3) == "Good morning")
        #expect(Greeting.text(name: "  ", hour: 13, seed: 3) == "Good afternoon")
        #expect(Greeting.text(name: nil, hour: 2, seed: 3) == "Good evening")
    }
}
