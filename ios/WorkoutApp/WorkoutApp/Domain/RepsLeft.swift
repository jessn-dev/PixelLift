import Foundation
import WorkoutCore

/// Effort as lifters see it: reps left in the tank (reps in reserve), not the
/// RPE scale (author's decision, 2026-11-29). The diary still stores RPE 6-10
/// in `Performed.rpe`: RPE = 10 - reps left, and "4+" is RPE 6.
nonisolated enum RepsLeft {
    /// The choices, left to right, with the RPE each one saves.
    static let choices: [(label: String, rpe: Int)] = [("0", 10), ("1", 9), ("2", 8), ("3", 7), ("4+", 6)]

    /// "0 reps left", "1 rep left", "2 reps left", "4+ reps left".
    static func text(rpe: Int) -> String {
        switch 10 - rpe {
        case ...0: "0 reps left"
        case 1: "1 rep left"
        case 4...: "4+ reps left"
        case let left: "\(left) reps left"
        }
    }

    /// The program's target: "Aim: about 2 reps left", or "Aim: 2–3 reps left"
    /// for a range.
    static func target(_ q: Qty) -> String {
        if q.lo == q.hi { return "Aim: about " + text(rpe: Int(q.lo)) }
        let fewest = String(text(rpe: Int(q.hi)).prefix { $0 != " " })
        return "Aim: \(fewest)–" + text(rpe: Int(q.lo))
    }

    /// What a choice means, shown under the buttons once one is chosen
    /// (redesign 2026-12-01): "2 = Challenging, could have done 2 more reps".
    static func meaning(rpe: Int) -> String {
        switch 10 - rpe {
        case ...0: "0 = Max effort, no more reps left"
        case 1: "1 = Very hard, could have done 1 more rep"
        case 2: "2 = Challenging, could have done 2 more reps"
        case 3: "3 = Moderate, could have done 3 more reps"
        default: "4+ = Easy, 4 or more reps left"
        }
    }

    /// The accessibility identifier of a choice: "repsLeft2", "repsLeft4plus".
    static func identifier(_ label: String) -> String {
        "repsLeft" + label.replacingOccurrences(of: "+", with: "plus")
    }
}
