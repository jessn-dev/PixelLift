import Foundation

/// Starter programs written for PixelLift (author's decision, 2026-12-01):
/// original, generic templates, not copies of published programs. Each is
/// plain text that goes through the normal import (line by line), so it opens
/// in the review screen as an editable copy and saves as a new program.
nonisolated enum ProgramTemplates {
    struct Template: Identifiable, Equatable, Sendable {
        var id: String { name }
        let name: String
        let summary: String
        let text: String
    }

    static let all: [Template] = [
        Template(name: "Full Body 3-day", summary: "3 days a week · every major lift each session", text: """
        Day 1 - Full Body A
        Back squat - 3 x 5-8
        Bench press - 3 x 5-8
        Barbell row - 3 x 8-10
        Plank - 3 x 30 sec

        Day 2 - Full Body B
        Romanian deadlift - 3 x 8-10
        Overhead press - 3 x 5-8
        Lat pulldown - 3 x 10-12
        Walking lunge - 3 x 10 each leg

        Day 3 - Full Body C
        Deadlift - 3 x 5
        Incline dumbbell press - 3 x 8-10
        Seated cable row - 3 x 10-12
        Hanging knee raise - 3 x 10-15
        """),
        Template(name: "Upper/Lower 4-day", summary: "4 days a week · upper and lower body twice each", text: """
        Day 1 - Upper A
        Bench press - 4 x 5-8
        Barbell row - 4 x 6-8
        Overhead press - 3 x 8-10
        Lat pulldown - 3 x 10-12
        Dumbbell curl - 3 x 10-12

        Day 2 - Lower A
        Back squat - 4 x 5-8
        Romanian deadlift - 3 x 8-10
        Leg press - 3 x 10-12
        Standing calf raise - 3 x 12-15

        Day 3 - Upper B
        Incline dumbbell press - 4 x 8-10
        Seated cable row - 4 x 8-10
        Dumbbell lateral raise - 3 x 12-15
        Triceps pushdown - 3 x 10-12

        Day 4 - Lower B
        Deadlift - 3 x 5
        Front squat - 3 x 6-8
        Leg curl - 3 x 10-12
        Plank - 3 x 45 sec
        """),
        Template(name: "Push/Pull/Legs 6-day", summary: "6 days a week · push, pull, legs, twice through", text: """
        Day 1 - Push
        Bench press - 4 x 5-8
        Overhead press - 3 x 8-10
        Incline dumbbell press - 3 x 8-10
        Triceps pushdown - 3 x 10-12

        Day 2 - Pull
        Deadlift - 3 x 5
        Pull-up - 3 x 6-10
        Barbell row - 3 x 8-10
        Dumbbell curl - 3 x 10-12

        Day 3 - Legs
        Back squat - 4 x 5-8
        Romanian deadlift - 3 x 8-10
        Leg press - 3 x 10-12
        Standing calf raise - 4 x 12-15

        Day 4 - Push
        Overhead press - 4 x 5-8
        Incline bench press - 3 x 8-10
        Dumbbell lateral raise - 3 x 12-15
        Dips - 3 x 8-12

        Day 5 - Pull
        Barbell row - 4 x 6-8
        Lat pulldown - 3 x 10-12
        Face pull - 3 x 12-15
        Hammer curl - 3 x 10-12

        Day 6 - Legs
        Front squat - 4 x 6-8
        Hip thrust - 3 x 8-10
        Leg curl - 3 x 10-12
        Walking lunge - 3 x 10 each leg
        """),
        Template(name: "5×5 Strength", summary: "3 days a week · alternate A and B · heavy fives", text: """
        Day 1 - Workout A
        Back squat - 5 x 5
        Bench press - 5 x 5
        Barbell row - 5 x 5

        Day 2 - Workout B
        Back squat - 5 x 5
        Overhead press - 5 x 5
        Deadlift - 1 x 5
        """),
    ]
}
