//! Writes parsed values back as canonical text, the form the quick buttons
//! produce (design entry #17). Canonical text always parses again to the
//! same value.

use crate::error::{CoreError, CoreResult};
use crate::model::{Count, Intensity, Load, LoadUnit, Qty, SetGroup, Target, Unit};

fn qty_text(q: Qty) -> String {
    if q.lo == q.hi {
        q.lo.to_string()
    } else {
        format!("{}-{}", q.lo, q.hi)
    }
}

/// The text after the set count: ` 12-15 reps`, ` 60sec`, ` amrap`,
/// ` 20 m`, or empty.
/// `100 kg`, `102.5 kg`, `40-45 lb`.
fn load_text(l: Load) -> String {
    let n = |v: f64| {
        if v.fract() == 0.0 {
            format!("{v:.0}")
        } else {
            format!("{v}")
        }
    };
    let unit = match l.unit {
        LoadUnit::Kg => "kg",
        LoadUnit::Lb => "lb",
    };
    if l.lo == l.hi {
        format!("{} {unit}", n(l.lo))
    } else {
        format!("{}-{} {unit}", n(l.lo), n(l.hi))
    }
}

fn target_text(t: &Target) -> CoreResult<String> {
    match t {
        Target::Reps(q) => Ok(format!(" {} reps", qty_text(*q))),
        Target::Seconds(q) => Ok(format!(" {}sec", qty_text(*q))),
        // Import phase 3 leftovers (2026-12-02).
        Target::Failure => Ok(" amrap".into()),
        Target::Distance { qty, unit } => {
            let u = match unit {
                Unit::M => "m",
                Unit::Km => "km",
                Unit::Ft => "ft",
                Unit::Yd => "yd",
                Unit::Mi => "mi",
            };
            Ok(format!(" {} {u}", qty_text(*qty)))
        }
        Target::None => Ok(String::new()),
        other => Err(CoreError::internal(format!(
            "no canonical text for target {other:?} yet"
        ))),
    }
}

/// Canonical prescription text, for example
/// `4sets 20,15,12,10 reps + 1 dropset 15` or `2sets 60sec`.
///
/// # Errors
///
/// [`CoreError::Internal`] if a group has a
/// target or count that has no canonical text.
pub fn write_prescription(groups: &[SetGroup]) -> CoreResult<String> {
    // Warm-ups write first: `warm-up 2 x 5, then 3 x 5` (JBN-decision
    // 2026-12-07, W1 A). Each part follows the rules below on its own.
    if groups.iter().any(|g| g.warm_up) {
        let (warm, work): (Vec<SetGroup>, Vec<SetGroup>) =
            groups.iter().cloned().partition(|g| g.warm_up);
        let warm: Vec<SetGroup> = warm
            .into_iter()
            .map(|mut g| {
                g.warm_up = false;
                g
            })
            .collect();
        return Ok(format!(
            "warm-up {}, then {}",
            write_prescription(&warm)?,
            write_prescription(&work)?
        ));
    }
    // A weight shared by every group writes last: `3sets 5 reps @ 100 kg`
    // (JBN-decision 2026-12-02). Different weights keep the original text.
    if let Some(load) = groups.iter().find_map(|g| g.load) {
        if groups.iter().any(|g| g.load != Some(load)) {
            return Err(CoreError::internal(
                "different weights keep the original text",
            ));
        }
        let plain: Vec<SetGroup> = groups
            .iter()
            .cloned()
            .map(|mut g| {
                g.load = None;
                g
            })
            .collect();
        return Ok(format!(
            "{} @ {}",
            write_prescription(&plain)?,
            load_text(load)
        ));
    }
    // Import phase 3: one group with an RPE writes `... @ rpe 8`. Labels and
    // RPE lists have no canonical form; callers keep the original text, which
    // parses again to the same groups.
    if groups.iter().any(|g| g.label.is_some() && !g.is_drop_set()) {
        return Err(CoreError::internal("a label keeps the original text"));
    }
    if groups.iter().any(|g| g.intensity.is_some()) {
        return match groups {
            [g] if matches!(g.intensity, Some(Intensity::Rpe(_))) => {
                let Some(Intensity::Rpe(q)) = g.intensity else {
                    unreachable!("checked by the match guard")
                };
                let mut plain = g.clone();
                plain.intensity = None;
                Ok(format!(
                    "{} @ rpe {}",
                    write_prescription(&[plain])?,
                    qty_text(q)
                ))
            }
            _ => Err(CoreError::internal("an RPE list keeps the original text")),
        };
    }
    let (drops, main): (Vec<&SetGroup>, Vec<&SetGroup>) =
        groups.iter().partition(|g| g.is_drop_set());

    let mut out = String::new();
    let is_list = main.len() >= 2
        && main.iter().all(|g| g.count == Count::Exact { n: 1 })
        && main.iter().all(|g| match (&g.target, &main[0].target) {
            (Target::Reps(q), Target::Reps(_)) | (Target::Seconds(q), Target::Seconds(_)) => {
                q.lo == q.hi
            }
            _ => false,
        });

    if is_list {
        let numbers: Vec<String> = main
            .iter()
            .map(|g| match &g.target {
                Target::Reps(q) | Target::Seconds(q) => q.lo.to_string(),
                // `is_list` checked that every target is reps or seconds.
                _ => unreachable!(),
            })
            .collect();
        let unit = if matches!(main[0].target, Target::Seconds(_)) {
            "sec"
        } else {
            " reps"
        };
        out.push_str(&format!("{}sets {}{}", main.len(), numbers.join(","), unit));
    } else if main.len() == 1 {
        let g = main[0];
        let body = target_text(&g.target)?;
        match g.count {
            Count::Exact { n } => out.push_str(&format!("{n}sets{body}")),
            Count::Open => out.push_str(body.trim_start()),
            Count::Range { lo, hi } => out.push_str(&format!("{lo}-{hi}sets{body}")),
        }
    } else if !main.is_empty() {
        return Err(CoreError::internal(
            "these set groups have no single-cell canonical form",
        ));
    }
    // `3sets 10 reps per side` (import phase 1).
    if !main.is_empty() && main.iter().all(|g| g.per_side) {
        out.push_str(" per side");
    }

    for d in drops {
        let n = match d.count {
            Count::Exact { n } => n,
            _ => 1,
        };
        let reps = match &d.target {
            Target::Reps(q) => format!(" {}", q.lo),
            _ => String::new(),
        };
        if !out.is_empty() {
            out.push(' ');
        }
        out.push_str(&format!("+ {n} dropset{reps}"));
    }
    Ok(out)
}

/// Canonical exercise text: members joined with ` - `, plus ` - N reps each`.
pub fn write_exercise(members: &[String], each_target: Option<&Target>) -> String {
    let mut out = members.join(" - ");
    if let Some(Target::Reps(q)) = each_target {
        out.push_str(&format!(" - {} reps each", q.lo));
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn one_rpe_round_trips() {
        let groups = parse_prescription("3x5 @ RPE 7-8").unwrap().groups;
        let text = write_prescription(&groups).unwrap();
        assert_eq!(text, "3sets 5 reps @ rpe 7-8");
        assert_eq!(parse_prescription(&text).unwrap().groups, groups);
        assert!(
            write_prescription(
                &parse_prescription("6 reps @ RPE 6, 7, 8 (1 set each)")
                    .unwrap()
                    .groups
            )
            .is_err()
        );
    }

    use super::*;
    use crate::grammar::prescription::parse_prescription;

    fn round_trip(text: &str) -> String {
        let parsed = parse_prescription(text).unwrap();
        let canon = write_prescription(&parsed.groups).unwrap();
        let again = parse_prescription(&canon).unwrap();
        assert_eq!(again.groups, parsed.groups, "{text} -> {canon}");
        canon
    }

    #[test]
    fn canonical_round_trips() {
        assert_eq!(round_trip("3sets 5\u{2013}8reps"), "3sets 5-8 reps");
        assert_eq!(round_trip("2sets 60 sec"), "2sets 60sec");
        assert_eq!(
            round_trip("4sets 12,10,8, 6 reps - 1 Dropset (15reps)"),
            "4sets 12,10,8,6 reps + 1 dropset 15"
        );
        assert_eq!(round_trip("4sets"), "4sets");
        assert_eq!(round_trip("10-12reps"), "10-12 reps");
        assert_eq!(round_trip("2sets 12"), "2sets 12 reps");
        // Import phase 1: `N × M` and per-side phrases.
        assert_eq!(round_trip("3 \u{00D7} 12"), "3sets 12 reps");
        assert_eq!(round_trip("3x12"), "3sets 12 reps");
        assert_eq!(round_trip("3 \u{00D7} 30 sec"), "3sets 30sec");
        assert_eq!(
            round_trip("3 \u{00D7} 10 each leg"),
            "3sets 10 reps per side"
        );
        assert_eq!(round_trip("3 x 8 per side"), "3sets 8 reps per side");
        assert_eq!(round_trip("15\u{2013}20 min"), "900-1200sec");
        // As many reps as possible, and distances (2026-12-02).
        assert_eq!(round_trip("3 sets to failure"), "3sets amrap");
        assert_eq!(round_trip("AMRAP"), "amrap");
        assert_eq!(round_trip("4 x 20 meters"), "4sets 20 m");
        assert_eq!(round_trip("120 feet"), "120 ft");
        assert_eq!(round_trip("3 x 1 mile"), "3sets 1 mi");
    }

    /// JBN-decision 2026-12-02: a weight reads as the groups' load and
    /// writes last.
    #[test]
    fn weights_round_trip() {
        assert_eq!(round_trip("3 x 5 @ 100 kg"), "3sets 5 reps @ 100 kg");
        assert_eq!(round_trip("5 x 5 225lbs"), "5sets 5 reps @ 225 lb");
        assert_eq!(round_trip("1 x 5 at 102.5 kg"), "1sets 5 reps @ 102.5 kg");
        assert_eq!(round_trip("3 x 8 @ 40-45 lb"), "3sets 8 reps @ 40-45 lb");
        assert_eq!(
            round_trip("3x5 @ rpe 8 @ 100 kg"),
            "3sets 5 reps @ rpe 8 @ 100 kg"
        );
        let p = crate::grammar::parse_prescription("3 x 5 @ 100 kg").unwrap();
        assert_eq!(
            p.groups[0].load,
            Some(Load {
                lo: 100.0,
                hi: 100.0,
                unit: LoadUnit::Kg
            })
        );
        assert!(
            crate::grammar::parse_prescription("3x5 @ 75%").is_err(),
            "a percentage isn't a load; the fallback keeps it as a note"
        );
    }

    /// JBN-decision 2026-12-07: warm-ups write first and read back.
    #[test]
    fn warm_ups_round_trip() {
        assert_eq!(
            round_trip("warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg"),
            "warm-up 2sets 5 reps @ 60 kg, then 3sets 5 reps @ 100 kg"
        );
        let groups = crate::grammar::parse_prescription("warm-up 2 x 5 @ 40, 60 kg, then 3 x 5")
            .unwrap()
            .groups;
        assert!(
            write_prescription(&groups).is_err(),
            "different warm-up weights keep the text"
        );
    }

    #[test]
    fn labeled_forms_keep_their_text() {
        for text in ["3 x 5+", "max reps in 60 sec"] {
            let parsed = parse_prescription(text).unwrap();
            assert!(write_prescription(&parsed.groups).is_err(), "{text}");
        }
    }
}
