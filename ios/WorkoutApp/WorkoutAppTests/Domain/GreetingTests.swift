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

    @Test func withoutANameTheTimeOfDay() {
        #expect(Greeting.text(name: nil, hour: 9, seed: 3) == "Good morning")
        #expect(Greeting.text(name: "  ", hour: 13, seed: 3) == "Good afternoon")
        #expect(Greeting.text(name: nil, hour: 2, seed: 3) == "Good evening")
    }
}
