//! Prescription cells: `4sets 12,10,8, 6 reps - 1 Dropset (15reps)`,
//! `3sets 5-8 reps`, `2sets 60sec` (design entry #17, round 2 amendment A9).

use winnow::ascii::{digit1, space0};
use winnow::combinator::{alt, delimited, eof, not, opt, peek, preceded, separated, terminated};
use winnow::prelude::*;
use winnow::token::one_of;

use crate::error::{CoreError, CoreResult};
use crate::grid::normalize_text;
use crate::model::{AppliesTo, Count, Intensity, Qty, SetGroup, Target, Technique, TechniqueKind};

/// A problem that doesn't stop parsing, for example a rep list whose length
/// doesn't match the set count. `position` is a byte offset.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub struct Warning {
    /// Byte offset into the parsed text.
    pub position: u32,
    /// What's wrong.
    pub message: String,
}

/// A prescription after parsing: its set groups, and warnings that didn't
/// stop parsing.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
pub struct ParsedPrescription {
    /// The set groups, in order.
    pub groups: Vec<SetGroup>,
    /// Problems that didn't stop parsing.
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
    /// The set count, or `(lo, hi)` for a range such as `2-4sets`.
    sets: Option<(u32, u32)>,
    body: Option<(Body, Option<TargetUnit>)>,
    /// `each leg`, `per side` and similar after the target (import phase 1).
    per_side: bool,
    drop: Option<(u32, Option<u32>)>,
}

fn uint(i: &mut &str) -> ModalResult<u32> {
    digit1.try_map(str::parse::<u32>).parse_next(i)
}

fn sets_part(i: &mut &str) -> ModalResult<(u32, u32)> {
    alt((
        // `3sets`, `3 sets`, and a range `2-4sets` (canonical text writes it).
        terminated(
            (uint, opt(preceded((space0, '-', space0), uint))),
            (space0, alt(("sets", "set"))),
        )
        .map(|(lo, hi)| (lo, hi.unwrap_or(lo))),
        // `3 × 12`, `3 x 12`, `3x12` (import phase 1): a digit must follow, so
        // a name like `Box jump` is never read as a set count.
        terminated(uint, (space0, alt(('\u{00D7}', 'x')), space0, peek(digit1))).map(|n| (n, n)),
    ))
    .parse_next(i)
}

/// `each leg`, `each side`, `each arm`, `per side`, `per leg`, `per arm`.
fn per_side_part(i: &mut &str) -> ModalResult<()> {
    preceded(
        space0,
        (
            alt(("each", "per")),
            space0,
            alt(("side", "leg", "arm")),
            opt('s'),
            not_letter,
        ),
    )
    .void()
    .parse_next(i)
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
    let (_, sets, _, body, per_side, drop, _, _) = (
        space0,
        opt(sets_part),
        space0,
        opt((body, opt(preceded(space0, unit)))),
        opt(per_side_part),
        opt(drop_tail),
        space0,
        eof,
    )
        .parse_next(i)?;
    Ok(Raw {
        sets,
        body,
        per_side: per_side.is_some(),
        drop,
    })
}

/// Parses one prescription cell into set groups.
///
/// # Errors
///
/// [`CoreError::InvalidText`] if the text
/// is empty or the grammar can't read it; `position` points at the problem.
///
/// # Examples
///
/// ```
/// use workout_core::grammar::parse_prescription;
/// use workout_core::model::{Count, Qty, Target};
///
/// let p = parse_prescription("3 × 12 each leg").unwrap();
/// assert_eq!(p.groups[0].count, Count::Exact { n: 3 });
/// assert_eq!(p.groups[0].target, Target::Reps(Qty::exact(12)));
/// assert!(p.groups[0].per_side);
/// ```
pub fn parse_prescription(text: &str) -> CoreResult<ParsedPrescription> {
    let normalized = normalize_text(text);
    let lower = normalized.to_ascii_lowercase();
    if lower.is_empty() {
        return Err(CoreError::invalid(0, "the prescription is empty"));
    }
    let extras = split_extras(&normalized, &lower)?;
    let mut parsed = parse_core(&extras.base)?;
    extras.apply(&mut parsed)?;
    Ok(parsed)
}

/// What can follow the sets and the target (import phase 3): an RPE after
/// `@`, and a trailing note in brackets.
#[derive(Debug, Default)]
struct Extras {
    /// The text left for the core grammar, lowercased.
    base: String,
    /// `@ rpe 8` or `@ rpe 7-8`: the effort for every group.
    rpe_all: Option<Qty>,
    /// `@ rpe 6, 7, then rpe 8 x 2 sets`: one group per value, with its count.
    rpe_list: Vec<(Qty, u32)>,
    /// `(hold at the top)`: kept as the groups' label.
    label: Option<String>,
    /// `(1 set each)`: each listed RPE is one set.
    each: bool,
}

/// A number or a range: `8`, `7-8`.
fn qty_of(t: &str) -> Option<Qty> {
    let t = t.trim();
    match t.split_once('-') {
        Some((lo, hi)) => {
            let (lo, hi) = (lo.trim().parse().ok()?, hi.trim().parse().ok()?);
            (lo <= hi).then_some(Qty::range(lo, hi))
        }
        None => t.parse().ok().map(Qty::exact),
    }
}

/// `x 2 sets` or `× 2 sets` at the end of `t`: the rest and the count.
fn trailing_sets(t: &str) -> Option<(&str, u32)> {
    let t = t.trim_end();
    let t = t
        .strip_suffix("sets")
        .or_else(|| t.strip_suffix("set"))?
        .trim_end();
    let digits = t.len() - t.trim_end_matches(|c: char| c.is_ascii_digit()).len();
    if digits == 0 {
        return None;
    }
    let n: u32 = t[t.len() - digits..].parse().ok()?;
    let rest = t[..t.len() - digits].trim_end();
    let rest = rest
        .strip_suffix('x')
        .or_else(|| rest.strip_suffix('\u{00D7}'))?;
    Some((rest.trim_end(), n))
}

fn split_extras(normalized: &str, lower: &str) -> CoreResult<Extras> {
    let mut ex = Extras::default();
    let mut s = lower.trim_end();
    // A trailing note in brackets. `lower` is ASCII-lowercased, so byte
    // offsets match `normalized`.
    // `(15reps)` belongs to the drop-set tail, so a bracket holding only a
    // rep count is left for the core grammar.
    let reps_only = |t: &str| {
        let t = t
            .trim()
            .trim_end_matches("reps")
            .trim_end_matches("rep")
            .trim();
        !t.is_empty() && t.chars().all(|c| c.is_ascii_digit())
    };
    if s.ends_with(')')
        && let Some(open) = s.rfind('(')
        && !reps_only(&s[open + 1..s.len() - 1])
    {
        let inner = normalized[open + 1..s.len() - 1].trim();
        if matches!(
            inner.to_ascii_lowercase().as_str(),
            "1 set each" | "one set each"
        ) {
            ex.each = true;
        } else if !inner.is_empty() {
            ex.label = Some(inner.to_string());
        }
        s = s[..open].trim_end();
    }
    // `@ rpe ...`.
    if let Some(at) = s.find('@') {
        let rpe = s[at + 1..].trim();
        s = s[..at].trim_end();
        let Some(rest) = rpe.strip_prefix("rpe") else {
            return Err(CoreError::invalid(at, "only an RPE can follow @"));
        };
        let items: Vec<&str> = rest.split(',').map(str::trim).collect();
        for item in &items {
            let item = item.strip_prefix("then").unwrap_or(item).trim();
            let item = item.strip_prefix("rpe").unwrap_or(item).trim();
            let (value, count) = match trailing_sets(item) {
                Some((v, n)) => (v, Some(n)),
                None => (item, None),
            };
            let q = qty_of(value).ok_or_else(|| CoreError::invalid(at, "couldn't read the RPE"))?;
            if q.hi > 10 {
                return Err(CoreError::invalid(at, "an RPE is at most 10"));
            }
            ex.rpe_list.push((q, count.unwrap_or(1)));
        }
        if ex.rpe_list.len() == 1 && !ex.each && trailing_sets(rest).is_none() {
            ex.rpe_all = ex.rpe_list.pop().map(|(q, _)| q);
        }
    }
    // `20-30 secs x 4 sets`: the set count written after the target. Used
    // only when the rewritten text reads.
    ex.base = match trailing_sets(s) {
        Some((body, n)) if !body.is_empty() && parse_core(&format!("{n} sets {body}")).is_ok() => {
            format!("{n} sets {body}")
        }
        _ => s.to_string(),
    };
    Ok(ex)
}

impl Extras {
    fn apply(self, parsed: &mut ParsedPrescription) -> CoreResult<()> {
        if let Some(q) = self.rpe_all {
            for g in &mut parsed.groups {
                g.intensity = Some(Intensity::Rpe(q));
            }
        }
        if !self.rpe_list.is_empty() {
            let [base] = parsed.groups.as_slice() else {
                return Err(CoreError::invalid(
                    0,
                    "an RPE list needs one set group before it",
                ));
            };
            let total: u32 = self.rpe_list.iter().map(|(_, n)| n).sum();
            if let Count::Exact { n } = base.count
                && n != total
            {
                parsed.warnings.push(Warning {
                    position: 0,
                    message: format!("{n} sets, but the RPE list makes {total}; using the list"),
                });
            }
            let base = base.clone();
            parsed.groups = self
                .rpe_list
                .iter()
                .map(|&(q, n)| {
                    let mut g = base.clone();
                    g.count = Count::Exact { n };
                    g.intensity = Some(Intensity::Rpe(q));
                    g
                })
                .collect();
        }
        if let Some(label) = self.label {
            for g in parsed.groups.iter_mut().filter(|g| !g.is_drop_set()) {
                g.label = Some(label.clone());
            }
        }
        Ok(())
    }
}

/// The core grammar on text without extras.
fn parse_core(lower: &str) -> CoreResult<ParsedPrescription> {
    let raw = whole
        .parse(lower)
        .map_err(|e| CoreError::invalid(e.offset(), "could not read the prescription here"))?;
    if raw.sets.is_none() && raw.body.is_none() {
        return Err(CoreError::invalid(0, "no set count or reps found"));
    }

    let count = match raw.sets {
        Some((0, _)) => return Err(CoreError::invalid(0, "the set count can't be 0")),
        Some((lo, hi)) if hi < lo => {
            return Err(CoreError::invalid(
                0,
                format!("the set range {lo}-{hi} goes down"),
            ));
        }
        Some((n, hi)) if n == hi => Count::Exact { n },
        Some((lo, hi)) => Count::Range { lo, hi },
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
                    if let Some((n, _)) = raw.sets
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

    if raw.per_side {
        for g in &mut groups {
            g.per_side = true;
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
    #[test]
    fn rpe_lists_one_set_each() {
        let p = parse_prescription("6 reps @ RPE 6, 7, 8 (1 set each)").unwrap();
        let rpes: Vec<_> = p.groups.iter().map(|g| (g.count, g.intensity)).collect();
        assert_eq!(
            rpes,
            [6, 7, 8].map(|r| (Count::Exact { n: 1 }, Some(Intensity::Rpe(Qty::exact(r)))))
        );
        assert!(
            p.groups
                .iter()
                .all(|g| g.target == Target::Reps(Qty::exact(6)))
        );
    }

    #[test]
    fn rpe_list_then_several_sets() {
        let p = parse_prescription("10 reps @ RPE 6, 7, then RPE 8 x 2 sets").unwrap();
        let counts: Vec<_> = p.groups.iter().map(|g| g.count).collect();
        assert_eq!(counts, [1, 1, 2].map(|n| Count::Exact { n }));
        assert_eq!(p.groups[2].intensity, Some(Intensity::Rpe(Qty::exact(8))));
    }

    #[test]
    fn one_rpe_applies_to_every_set() {
        let p = parse_prescription("3x5 @ RPE 7-8").unwrap();
        assert_eq!(p.groups[0].count, Count::Exact { n: 3 });
        assert_eq!(
            p.groups[0].intensity,
            Some(Intensity::Rpe(Qty::range(7, 8)))
        );
        assert!(
            parse_prescription("3x5 @ 80%").is_err(),
            "only an RPE follows @"
        );
        assert!(parse_prescription("3x5 @ RPE 12").is_err());
    }

    #[test]
    fn sets_after_the_target_and_a_bracket_note() {
        let p = parse_prescription("20-30 secs x 4 sets (hold at the top)").unwrap();
        assert_eq!(p.groups[0].count, Count::Exact { n: 4 });
        assert_eq!(p.groups[0].target, Target::Seconds(Qty::range(20, 30)));
        assert_eq!(p.groups[0].label.as_deref(), Some("hold at the top"));
        assert!(
            parse_prescription("120 ft x 4 sets (light weight)").is_err(),
            "distances aren't read yet"
        );
    }

    #[test]
    fn a_set_range_reads_and_round_trips() {
        let p = parse_prescription("2-4sets 3-5 reps").unwrap();
        assert_eq!(p.groups[0].count, Count::Range { lo: 2, hi: 4 });
        assert_eq!(p.groups[0].target, Target::Reps(Qty::range(3, 5)));
        assert_eq!(
            parse_prescription("2-4 sets 6-12").unwrap().groups[0].count,
            Count::Range { lo: 2, hi: 4 }
        );
        assert!(
            parse_prescription("4-2sets 5").is_err(),
            "a range that goes down"
        );
        // A rep range alone still isn't a set count.
        assert_eq!(
            parse_prescription("12-15 reps").unwrap().groups[0].count,
            Count::Open
        );
    }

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

    /// Import phase 1: the `N × M` form, in every spelling the packed-cell
    /// layout uses.
    #[test]
    fn times_form_reads_sets_and_target() {
        for text in ["3 \u{00D7} 12", "3 x 12", "3x12", "3 X 12", "3\u{00D7}12"] {
            let p = parse_prescription(text).unwrap();
            assert_eq!(p.groups.len(), 1, "{text}");
            assert_eq!(p.groups[0].count, Count::Exact { n: 3 }, "{text}");
            assert_eq!(p.groups[0].target, Target::Reps(Qty::exact(12)), "{text}");
            assert!(!p.groups[0].per_side, "{text}");
        }
        let p = parse_prescription("3 \u{00D7} 30 sec").unwrap();
        assert_eq!(p.groups[0].target, Target::Seconds(Qty::exact(30)));
        let p = parse_prescription("4 \u{00D7} 6\u{2013}8").unwrap();
        assert_eq!(p.groups[0].count, Count::Exact { n: 4 });
        assert_eq!(p.groups[0].target, Target::Reps(Qty::range(6, 8)));
    }

    #[test]
    fn times_form_needs_a_number_after_the_x() {
        assert!(parse_prescription("3 x").is_err());
        assert!(parse_prescription("3x").is_err());
        assert!(parse_prescription("3 \u{00D7} sec").is_err());
    }

    #[test]
    fn per_side_phrases_set_the_flag() {
        for text in [
            "3 \u{00D7} 10 each leg",
            "3 \u{00D7} 8 each side",
            "3sets 10 per side",
            "3 x 12 each arm",
            "3 x 12 per leg",
            "3 x 30 sec each side",
        ] {
            let p = parse_prescription(text).unwrap();
            assert!(p.groups.iter().all(|g| g.per_side), "{text}");
        }
        assert!(parse_prescription("3 x 10 each").is_err());
        assert!(parse_prescription("3 x 10 per sidewalk").is_err());
    }

    #[test]
    fn minutes_are_an_open_timed_target() {
        let p = parse_prescription("20 min").unwrap();
        assert_eq!(p.groups[0].count, Count::Open);
        assert_eq!(p.groups[0].target, Target::Seconds(Qty::exact(1200)));
    }
}
