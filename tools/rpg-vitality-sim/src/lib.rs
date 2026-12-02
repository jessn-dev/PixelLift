//! Simulates the proposed weekly-shortfall vitality rule from
//! `docs/designs/pixellift_rpg_amendment_1.md` (Open question 4).
//!
//! The rule: vitality is `100 ×` the mean of `min(1, sessions / target)` over
//! the last `N` counted weeks, where the target comes from `P`, the planned
//! gym days per week. A new journey starts at full health: weeks that don't
//! exist yet count as full.
//!
//! **Not an app rule.** The app's vitality will live in the Rust scorer
//! (`score_diary` in `core`, Epic 2 E2.1). Once it exists, this tool must call
//! that function instead of [`vitality`], so there is only one copy of the
//! rule. Until then, this is the only copy.
//!
//! # Examples
//!
//! ```
//! use rpg_vitality_sim::{Target, vitality};
//!
//! // A 3-day program, target ceil(3/2) = 2, window of 4 weeks.
//! assert_eq!(vitality(&[2, 2, 0, 2], 3, 4, Target::Half), 75);
//! ```

/// How many sessions fill a week.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Target {
    /// `ceil(P / 2)` sessions fill a week.
    Half,
    /// `P / 2` sessions fill a week, not rounded: with P = 3, one session
    /// scores 2/3 of a week instead of 1/2.
    HalfExact,
    /// All `P` planned sessions are needed to fill a week.
    Full,
}

impl Target {
    /// The number of sessions that fills a week with `p` planned gym days.
    ///
    /// ```
    /// use rpg_vitality_sim::Target;
    /// assert_eq!(Target::Half.sessions(5), 3.0);
    /// assert_eq!(Target::HalfExact.sessions(5), 2.5);
    /// assert_eq!(Target::Full.sessions(5), 5.0);
    /// ```
    pub fn sessions(self, p: u32) -> f64 {
        match self {
            Target::Half => f64::from(p.div_ceil(2)),
            Target::HalfExact => f64::from(p) / 2.0,
            Target::Full => f64::from(p),
        }
    }

    /// The label used in the printed tables.
    pub fn label(self) -> &'static str {
        match self {
            Target::Half => "ceil(P/2)",
            Target::HalfExact => "P/2 (not rounded)",
            Target::Full => "P",
        }
    }
}

/// The vitality state names and their lowest vitality, highest first.
pub const STATES: [(u32, &str); 5] = [
    (76, "Healthy"),
    (51, "Wounded"),
    (26, "Critical"),
    (1, "Dying"),
    (0, "Dead"),
];

/// The state name for a vitality value, from [`STATES`].
///
/// ```
/// assert_eq!(rpg_vitality_sim::state(80), "Healthy");
/// assert_eq!(rpg_vitality_sim::state(0), "Dead");
/// ```
pub fn state(v: u32) -> &'static str {
    STATES
        .iter()
        .find(|(floor, _)| v >= *floor)
        .map_or("Dead", |(_, name)| name)
}

/// Vitality from `history` (sessions per counted week, oldest first), using
/// the last `n` weeks. Missing weeks at the start of a journey count as full.
///
/// Rounds to the nearest whole number, halves away from zero; the tables
/// only need whole numbers.
///
/// # Panics
///
/// Panics if `n` is 0, or if `p` is 0 (a program with no gym days has no
/// target; the scorer will treat such a week as neutral).
pub fn vitality(history: &[u32], p: u32, n: usize, target: Target) -> u32 {
    assert!(n > 0, "the window must hold at least one week");
    assert!(p > 0, "a program needs at least one planned gym day");
    let t = target.sessions(p);
    let window = &history[history.len().saturating_sub(n)..];
    let filled: f64 = window.iter().map(|&s| (f64::from(s) / t).min(1.0)).sum();
    let missing = (n - window.len()) as f64;
    (100.0 * (filled + missing) / n as f64).round() as u32
}

/// Sessions per week for a user who completes `adherence` of `p`, spread
/// evenly with a running remainder (75% of 3 gives 2, 2, 3, 2, …).
pub fn steady(p: u32, adherence: f64, weeks: usize) -> Vec<u32> {
    let mut carry = 0.0;
    (0..weeks)
        .map(|_| {
            carry += adherence * f64::from(p);
            let s = (carry + 1e-9).floor();
            carry -= s;
            s as u32
        })
        .collect()
}

/// The lowest vitality over `weeks` weeks of steady adherence.
pub fn min_vitality(p: u32, adherence: f64, n: usize, target: Target, weeks: usize) -> u32 {
    let sessions = steady(p, adherence, weeks);
    (1..=sessions.len())
        .map(|i| vitality(&sessions[..i], p, n, target))
        .min()
        .unwrap_or(100)
}

/// Weeks until vitality is at or below `threshold` for a user at full
/// adherence who then stops completely. `None` if it never gets there.
pub fn weeks_until(p: u32, n: usize, target: Target, threshold: u32) -> Option<usize> {
    let mut history = vec![p; n];
    (1..200).find(|_| {
        history.push(0);
        vitality(&history, p, n, target) <= threshold
    })
}

/// Full adherence, one empty week, then full adherence again: the lowest
/// vitality and the weeks until it is back to 100.
pub fn one_bad_week(p: u32, n: usize, target: Target) -> (u32, Option<usize>) {
    let mut history = vec![p; n];
    history.push(0);
    let low = vitality(&history, p, n, target);
    let back = (1..50).find(|_| {
        history.push(p);
        vitality(&history, p, n, target) == 100
    });
    (low, back)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_journey_starts_full() {
        assert_eq!(vitality(&[], 3, 4, Target::Half), 100);
        // One empty first week costs one week's share, not everything.
        assert_eq!(vitality(&[0], 3, 4, Target::Half), 75);
    }

    #[test]
    fn death_takes_exactly_n_empty_weeks_on_every_program() {
        for p in 2..=6 {
            for n in [4, 6, 8] {
                assert_eq!(weeks_until(p, n, Target::Half, 0), Some(n), "P={p} N={n}");
            }
        }
    }

    #[test]
    fn steady_users_at_75_percent_stay_healthy_with_a_half_target() {
        for p in 2..=6 {
            let v = min_vitality(p, 0.75, 4, Target::Half, 52);
            assert_eq!(state(v), "Healthy", "P={p} gave {v}");
        }
    }

    #[test]
    fn a_full_target_leaves_75_percent_wounded() {
        assert_eq!(state(min_vitality(3, 0.75, 4, Target::Full, 52)), "Wounded");
    }

    #[test]
    fn one_empty_week_heals_after_the_window() {
        assert_eq!(one_bad_week(3, 6, Target::Half), (83, Some(6)));
    }

    #[test]
    fn an_unrounded_half_target_evens_out_odd_programs() {
        // At 50% adherence, ceil(3/2) leaves P = 3 at 75; P/2 gives 83.
        assert_eq!(min_vitality(3, 0.5, 4, Target::Half, 52), 75);
        assert_eq!(min_vitality(3, 0.5, 4, Target::HalfExact, 52), 83);
    }

    #[test]
    fn steady_spreads_the_remainder() {
        assert_eq!(steady(3, 0.75, 4), vec![2, 2, 2, 3]);
    }
}
