//! Prints Markdown tables for the proposed vitality rule.
//!
//! ```text
//! cargo run --manifest-path tools/rpg-vitality-sim/Cargo.toml -- [N ...]
//! ```
//!
//! `N` is a window length in weeks (default 4 6 8). Every target is printed.

use rpg_vitality_sim::{Target, min_vitality, one_bad_week, state, weeks_until};

const DAYS: [u32; 5] = [2, 3, 4, 5, 6];
const ADHERENCE: [f64; 4] = [1.0, 0.75, 0.5, 0.25];

fn fmt(weeks: Option<usize>) -> String {
    weeks.map_or("never".into(), |w| w.to_string())
}

fn main() {
    let mut windows: Vec<usize> = std::env::args()
        .skip(1)
        .filter_map(|a| a.parse().ok())
        .collect();
    if windows.is_empty() {
        windows = vec![4, 6, 8];
    }
    for target in [Target::Half, Target::HalfExact, Target::Full] {
        for &n in &windows {
            println!(
                "### Target = {} sessions, window N = {n} weeks\n",
                target.label()
            );
            println!("Lowest vitality over 52 weeks at steady adherence:\n");
            let header: Vec<String> = ADHERENCE
                .iter()
                .map(|a| format!("{}%", (a * 100.0) as u32))
                .collect();
            println!("| P | {} |", header.join(" | "));
            println!("| :--- |{}", " :--- |".repeat(ADHERENCE.len()));
            for p in DAYS {
                let cells: Vec<String> = ADHERENCE
                    .iter()
                    .map(|&a| {
                        let v = min_vitality(p, a, n, target, 52);
                        format!("{v} ({})", state(v))
                    })
                    .collect();
                println!("| {p} | {} |", cells.join(" | "));
            }
            println!("\nAfter stopping completely (from full health), and one empty week:\n");
            println!(
                "| P | Weeks to Dying (<= 25) | Weeks to Dead (0) | One empty week: lowest | One empty week: weeks to 100 |"
            );
            println!("| :--- | :--- | :--- | :--- | :--- |");
            for p in DAYS {
                let (low, back) = one_bad_week(p, n, target);
                println!(
                    "| {p} | {} | {} | {low} ({}) | {} |",
                    fmt(weeks_until(p, n, target, 25)),
                    fmt(weeks_until(p, n, target, 0)),
                    state(low),
                    fmt(back)
                );
            }
            println!();
        }
    }
}
