//! Prescription cells: `4sets 12,10,8, 6 reps - 1 Dropset (15reps)`,
//! `3sets 5-8 reps`, `2sets 60sec` (design entry #17, round 2 amendment A9).

use winnow::ascii::{digit1, space0};
use winnow::combinator::{alt, delimited, eof, not, opt, preceded, separated, terminated};
use winnow::prelude::*;
use winnow::token::one_of;

use crate::error::{CoreError, CoreResult};
use crate::grid::normalize_text;
use crate::model::{AppliesTo, Count, Qty, SetGroup, Target, Technique, TechniqueKind};

/// A problem that doesn't stop parsing, for example a rep list whose length
/// doesn't match the set count. `position` is a byte offset.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub struct Warning {
    pub position: u32,
    pub message: String,
}

#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
pub struct ParsedPrescription {
    pub groups: Vec<SetGroup>,
    pub warnings: Vec<Warning>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum TargetUnit {
    Reps,
    /// Seconds, with a multiplier (1 for seconds, 60 for minutes).
    Seconds(u32),
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum Body {
    List(Vec<u32>),
    Range(u32, u32),
    Single(u32),
}

struct Raw {
    sets: Option<u32>,
    body: Option<(Body, Option<TargetUnit>)>,
    drop: Option<(u32, Option<u32>)>,
}

fn uint(i: &mut &str) -> ModalResult<u32> {
    digit1.try_map(str::parse::<u32>).parse_next(i)
}

fn sets_part(i: &mut &str) -> ModalResult<u32> {
    terminated(uint, (space0, alt(("sets", "set")))).parse_next(i)
}

fn not_letter(i: &mut &str) -> ModalResult<()> {
    not(one_of(|c: char| c.is_ascii_alphabetic())).parse_next(i)
}

fn unit(i: &mut &str) -> ModalResult<TargetUnit> {
    alt((
        alt(("reps", "rep")).value(TargetUnit::Reps),
        terminated(alt(("seconds", "second", "secs", "sec")), not_letter)
            .value(TargetUnit::Seconds(1)),
        terminated(alt(("minutes", "minute", "mins", "min")), not_letter)
            .value(TargetUnit::Seconds(60)),
        terminated("s", not_letter).value(TargetUnit::Seconds(1)),
    ))
    .parse_next(i)
}

fn drop_word(i: &mut &str) -> ModalResult<()> {
    alt(("dropsets", "dropset", "drop sets", "drop set"))
        .void()
        .parse_next(i)
}

fn body(i: &mut &str) -> ModalResult<Body> {
    alt((
        separated(2.., uint, (space0, ',', space0)).map(Body::List),
        // `15 - 1 dropset` is a single 15 followed by a drop tail, not a range.
        terminated(
            (uint, space0, '-', space0, uint),
            not((space0, alt(("drop", "set")))),
        )
        .map(|(lo, _, _, _, hi)| Body::Range(lo, hi)),
        uint.map(Body::Single),
    ))
    .parse_next(i)
}

fn reps_suffix(i: &mut &str) -> ModalResult<()> {
    opt((space0, alt(("reps", "rep")))).void().parse_next(i)
}

fn drop_tail(i: &mut &str) -> ModalResult<(u32, Option<u32>)> {
    preceded(
        (space0, alt(('-', '+')), space0),
        (
            terminated(uint, (space0, drop_word, space0)),
            opt(alt((
                delimited(('(', space0), terminated(uint, reps_suffix), (space0, ')')),
                terminated(uint, reps_suffix),
            ))),
        ),
    )
    .parse_next(i)
}

fn whole(i: &mut &str) -> ModalResult<Raw> {
    let (_, sets, _, body, drop, _, _) = (
        space0,
        opt(sets_part),
        space0,
        opt((body, opt(preceded(space0, unit)))),
        opt(drop_tail),
        space0,
        eof,
    )
        .parse_next(i)?;
    Ok(Raw { sets, body, drop })
}

/// Parses one prescription cell into set groups.
pub fn parse_prescription(text: &str) -> CoreResult<ParsedPrescription> {
    let normalized = normalize_text(text);
    let lower = normalized.to_ascii_lowercase();
    if lower.is_empty() {
        return Err(CoreError::invalid(0, "the prescription is empty"));
    }
    let raw = whole
        .parse(lower.as_str())
        .map_err(|e| CoreError::invalid(e.offset(), "could not read the prescription here"))?;
    if raw.sets.is_none() && raw.body.is_none() {
        return Err(CoreError::invalid(0, "no set count or reps found"));
    }

    let count = match raw.sets {
        Some(0) => return Err(CoreError::invalid(0, "the set count can't be 0")),
        Some(n) => Count::Exact { n },
        None => Count::Open,
    };
    let mut warnings = Vec::new();
    let mut groups = Vec::new();

    match raw.body {
        None => groups.push(SetGroup::new(count, Target::None)),
        Some((body, unit)) => {
            let unit = unit.unwrap_or(TargetUnit::Reps);
            let target = |lo: u32, hi: u32| match unit {
                TargetUnit::Reps => Target::Reps(Qty::range(lo, hi)),
                TargetUnit::Seconds(m) => {
                    Target::Seconds(Qty::range(lo.saturating_mul(m), hi.saturating_mul(m)))
                }
            };
            match body {
                Body::Single(n) => groups.push(SetGroup::new(count, target(n, n))),
                Body::Range(lo, hi) => {
                    if lo > hi {
                        return Err(CoreError::invalid(
                            lower.find('-').unwrap_or(0),
                            format!("the range {lo}-{hi} goes down"),
                        ));
                    }
                    groups.push(SetGroup::new(count, target(lo, hi)));
                }
                Body::List(list) => {
                    if let Some(n) = raw.sets
                        && n as usize != list.len()
                    {
                        warnings.push(Warning {
                            position: 0,
                            message: format!(
                                "{n} sets, but {} numbers are listed; using the list",
                                list.len()
                            ),
                        });
                    }
                    for v in list {
                        groups.push(SetGroup::new(Count::Exact { n: 1 }, target(v, v)));
                    }
                }
            }
        }
    }

    if let Some((n, reps)) = raw.drop {
        if n == 0 {
            return Err(CoreError::invalid(0, "a drop set count can't be 0"));
        }
        let mut g = SetGroup::new(
            Count::Exact { n },
            reps.map_or(Target::None, |m| Target::Reps(Qty::exact(m))),
        );
        g.label = Some("drop set".into());
        g.technique = Some(Technique {
            applies_to: AppliesTo::LastSet,
            kind: TechniqueKind::DropSet,
        });
        groups.push(g);
    }

    Ok(ParsedPrescription { groups, warnings })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn reps(lo: u32, hi: u32) -> Target {
        Target::Reps(Qty::range(lo, hi))
    }

    #[test]
    fn range_with_en_dash() {
        let p = parse_prescription("3sets 5\u{2013}8reps").unwrap();
        assert_eq!(p.groups.len(), 1);
        assert_eq!(p.groups[0].count, Count::Exact { n: 3 });
        assert_eq!(p.groups[0].target, reps(5, 8));
        assert!(p.warnings.is_empty());
    }

    #[test]
    fn rep_list_gives_one_group_per_number() {
        let p = parse_prescription("4sets 12,10,8, 6 reps").unwrap();
        let t: Vec<_> = p.groups.iter().map(|g| g.target.clone()).collect();
        assert_eq!(t, vec![reps(12, 12), reps(10, 10), reps(8, 8), reps(6, 6)]);
        assert!(p.groups.iter().all(|g| g.count == Count::Exact { n: 1 }));
    }

    #[test]
    fn list_length_mismatch_is_a_warning() {
        let p = parse_prescription("4sets 15,12,10, 8, 6").unwrap();
        assert_eq!(p.groups.len(), 5);
        assert_eq!(p.warnings.len(), 1);
    }

    #[test]
    fn coach_drop_tail() {
        let p = parse_prescription("4sets 12,10,8, 6 reps - 1 Dropset (15reps)").unwrap();
        assert_eq!(p.groups.len(), 5);
        let d = &p.groups[4];
        assert!(d.is_drop_set());
        assert_eq!(d.count, Count::Exact { n: 1 });
        assert_eq!(d.target, reps(15, 15));
    }

    #[test]
    fn single_then_drop_tail_is_not_a_range() {
        let p = parse_prescription("4sets 15 - 1 dropset (15)").unwrap();
        assert_eq!(p.groups[0].target, reps(15, 15));
        assert!(p.groups[1].is_drop_set());
    }

    #[test]
    fn canonical_drop_tail() {
        let p = parse_prescription("4sets 20,15,12,10 reps + 1 dropset 15").unwrap();
        assert_eq!(p.groups.len(), 5);
        assert!(p.groups[4].is_drop_set());
    }

    #[test]
    fn seconds_targets() {
        for text in [
            "2sets 60sec",
            "2sets 60 sec",
            "2 sets 60 seconds",
            "2sets 60s",
        ] {
            let p = parse_prescription(text).unwrap();
            assert_eq!(
                p.groups[0].target,
                Target::Seconds(Qty::exact(60)),
                "{text}"
            );
        }
        let p = parse_prescription("3sets 30-60 sec").unwrap();
        assert_eq!(p.groups[0].target, Target::Seconds(Qty::range(30, 60)));
        let p = parse_prescription("1set 2 min").unwrap();
        assert_eq!(p.groups[0].target, Target::Seconds(Qty::exact(120)));
    }

    #[test]
    fn sets_only_and_reps_only() {
        let p = parse_prescription("4sets").unwrap();
        assert_eq!(p.groups[0].target, Target::None);
        let p = parse_prescription("10-12reps").unwrap();
        assert_eq!(p.groups[0].count, Count::Open);
    }

    #[test]
    fn errors_have_positions() {
        let e = parse_prescription("4sets twelve").unwrap_err();
        assert!(matches!(e, CoreError::InvalidText { .. }));
        assert!(parse_prescription("").is_err());
        assert!(parse_prescription("3sets 8-5").is_err());
    }
}
