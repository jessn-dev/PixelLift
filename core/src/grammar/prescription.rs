//! Prescription cells: `4sets 12,10,8, 6 reps - 1 Dropset (15reps)`,
//! `3sets 5-8 reps`, `2sets 60sec` (design entry #17, round 2 amendment A9).

use winnow::ascii::{digit1, space0};
use winnow::combinator::{alt, delimited, eof, not, opt, peek, preceded, separated, terminated};
use winnow::prelude::*;
use winnow::token::one_of;

use crate::error::{CoreError, CoreResult};
use crate::grid::normalize_text;
use crate::model::{
    AppliesTo, Count, Intensity, Load, LoadUnit, Qty, SetGroup, Target, Technique, TechniqueKind,
    Unit,
};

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
    /// A distance (`20 m`, `40 yd`, `120 ft`).
    Distance(Unit),
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum Body {
    /// `12,10,8`; `true` when it ends in `+` (`5,3,1+`: the last set goes as
    /// far as it can).
    List(Vec<u32>, bool),
    Range(u32, u32),
    Single(u32),
    /// `5+`: the last set goes as far as it can, at least this many reps.
    AtLeast(u32),
    /// `amrap`, `max reps`, `to failure`, with an optional time window
    /// (`max reps in 60 sec`) kept as the label.
    Failure(Option<String>),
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
        // `3 x amrap` and `3 x max` count too.
        terminated(
            uint,
            (
                space0,
                alt(('\u{00D7}', 'x')),
                space0,
                peek(alt((digit1.void(), failure_lead))),
            ),
        )
        .map(|n| (n, n)),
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
        distance_unit.map(TargetUnit::Distance),
    ))
    .parse_next(i)
}

/// Distance units (import phase 3). Minutes are tried first, so `min` is
/// never miles and a lone `m` is meters.
fn distance_unit(i: &mut &str) -> ModalResult<Unit> {
    // Each group ends at a non-letter, so `mile` falls through `m` to miles.
    alt((
        terminated(
            alt(("kilometers", "kilometres", "kilometer", "kilometre", "km")),
            not_letter,
        )
        .value(Unit::Km),
        terminated(alt(("meters", "metres", "meter", "metre", "m")), not_letter).value(Unit::M),
        terminated(alt(("feet", "foot", "ft")), not_letter).value(Unit::Ft),
        terminated(alt(("yards", "yard", "yds", "yd")), not_letter).value(Unit::Yd),
        terminated(alt(("miles", "mile", "mi")), not_letter).value(Unit::Mi),
    ))
    .parse_next(i)
}

/// The words that mean "as many reps as possible".
fn failure_lead(i: &mut &str) -> ModalResult<()> {
    alt((
        "as many reps as possible",
        "as many as possible",
        "amrap",
        "max reps",
        "max",
        "to failure",
        "failure",
    ))
    .void()
    .parse_next(i)
}

/// `in 60 sec`, `in 2 min`: the time window of a max-reps set, as a label.
fn time_window(i: &mut &str) -> ModalResult<String> {
    preceded(
        (space0, "in", space0),
        (
            uint,
            space0,
            alt((
                terminated(alt(("seconds", "second", "secs", "sec", "s")), not_letter).value("sec"),
                terminated(alt(("minutes", "minute", "mins", "min")), not_letter).value("min"),
            )),
        ),
    )
    .map(|(n, _, u)| format!("in {n} {u}"))
    .parse_next(i)
}

/// `amrap`, `max reps`, `reps to failure`, `max reps in 60 sec`, and
/// `reps in 60 secs` (a max-reps set in a time window).
fn failure_body(i: &mut &str) -> ModalResult<Option<String>> {
    alt((
        (
            opt((alt(("reps", "rep")), space0)),
            failure_lead,
            opt((space0, alt(("reps", "rep")))),
            not_letter,
            opt(time_window),
        )
            .map(|(_, _, _, _, w)| w),
        preceded(alt(("reps", "rep")), time_window).map(Some),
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
        (
            separated(2.., uint, (space0, ',', space0)),
            opt(('+', not((space0, digit1)))),
        )
            .map(|(list, plus): (Vec<u32>, Option<_>)| Body::List(list, plus.is_some())),
        // `15 - 1 dropset` is a single 15 followed by a drop tail, not a range.
        terminated(
            (uint, space0, '-', space0, uint),
            not((space0, alt(("drop", "set")))),
        )
        .map(|(lo, _, _, _, hi)| Body::Range(lo, hi)),
        // `5+`, but not `15 + 1 dropset` or `15+1 dropset` (a drop tail).
        terminated(uint, ('+', not((space0, digit1)))).map(Body::AtLeast),
        uint.map(Body::Single),
        failure_body.map(Body::Failure),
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
    if let Some(split) = warm_up_split(&lower)? {
        return parse_with_warm_up(&normalized, &lower, split);
    }
    parse_part(&normalized, &lower)
}

/// One part of a prescription: the core grammar plus its extras.
fn parse_part(normalized: &str, lower: &str) -> CoreResult<ParsedPrescription> {
    let extras = split_extras(normalized, lower)?;
    let mut parsed = parse_core(&extras.base)?;
    extras.apply(&mut parsed)?;
    Ok(parsed)
}

/// Where a leading warm-up part ends and the working sets start, in
/// `warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg` (JBN-decision 2026-12-07,
/// W1 A): the warm-up text and the byte offset of the working text.
struct WarmUpSplit {
    warm: std::ops::Range<usize>,
    work: usize,
}

/// Finds a leading `warm-up` (or `warm up`, `warmup`, with an optional `s`
/// or `:`) and the first `, then` after it. `lower` is lowercased.
///
/// # Errors
///
/// [`CoreError::InvalidText`] when the line starts with a warm-up but has no
/// `, then` before working sets.
fn warm_up_split(lower: &str) -> CoreResult<Option<WarmUpSplit>> {
    let lead = lower.len() - lower.trim_start().len();
    let rest = &lower[lead..];
    let Some(word) = [
        "warm-ups", "warm-up", "warm ups", "warm up", "warmups", "warmup",
    ]
    .into_iter()
    .find(|w| rest.starts_with(w)) else {
        return Ok(None);
    };
    let mut start = lead + word.len();
    if lower[start..].starts_with(':') {
        start += 1;
    }
    let Some(then) = lower[start..]
        .find(", then ")
        .or_else(|| lower[start..].find(" then "))
    else {
        return Err(CoreError::invalid(
            start,
            "write the working sets after the warm-up, as \"warm-up 2 x 5, then 3 x 5\"",
        ));
    };
    let end = start + then;
    let work = end + lower[end..].find("then").map_or(0, |t| t + "then".len());
    Ok(Some(WarmUpSplit {
        warm: start..end,
        work,
    }))
}

/// Parses the warm-up part and the working part and puts the warm-up groups
/// first, marked `warm_up`. A warm-up has reps or a time and an optional
/// weight: no failure, drop set, RPE or label.
fn parse_with_warm_up(
    normalized: &str,
    lower: &str,
    split: WarmUpSplit,
) -> CoreResult<ParsedPrescription> {
    let warm_text = lower[split.warm.clone()].trim();
    if warm_text.is_empty() {
        return Err(CoreError::invalid(
            split.warm.start,
            "the warm-up has no sets",
        ));
    }
    let warm = parse_part(normalized[split.warm.clone()].trim(), warm_text)?;
    let plain = |g: &SetGroup| {
        g.technique.is_none()
            && g.intensity.is_none()
            && g.label.is_none()
            && !matches!(g.target, Target::Failure | Target::None)
    };
    if !warm.groups.iter().all(plain) {
        return Err(CoreError::invalid(
            split.warm.start,
            "a warm-up has reps or a time and an optional weight only",
        ));
    }
    let mut work = parse_part(normalized[split.work..].trim(), lower[split.work..].trim())?;
    if work.groups.iter().all(|g| matches!(g.target, Target::None)) {
        return Err(CoreError::invalid(
            split.work,
            "the working sets are missing",
        ));
    }
    let mut groups: Vec<SetGroup> = warm
        .groups
        .into_iter()
        .map(|mut g| {
            g.warm_up = true;
            g
        })
        .collect();
    groups.append(&mut work.groups);
    work.groups = groups;
    work.warnings.extend(warm.warnings);
    Ok(work)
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
    /// `@ 100 kg`, `at 225 lbs`, `60kg`: the weight for every group.
    load: Option<Load>,
    /// `@ 100, 105, 110 kg`: one weight per set, in order (JBN-decision
    /// 2026-12-06, option A). Like an RPE list, it needs `@` or `at`.
    load_list: Vec<Load>,
}

/// A weight at the end of `s` (`@ 100 kg`, `at 225 lbs`, `60kg`, `@ 40-45
/// kg`): the text before it and the load. `s` is lowercased. Percentages
/// aren't loads (JBN-decision 2026-12-02).
fn trailing_load(s: &str) -> Option<(&str, Load)> {
    let (before_unit, unit) = strip_load_unit(s)?;
    let (rest, number) = split_trailing_number(before_unit);
    let load = load_value(number, unit)?;
    (!rest.is_empty()).then_some((rest, load))
}

/// `text` split at a trailing number (`100`, `2.5`, `40-45`): the text before
/// it, without a trailing `@` or ` at`, and the number (possibly empty).
/// Shared by [`trailing_load`] and the fallback recognizer's weight split.
pub(crate) fn split_trailing_number(text: &str) -> (&str, &str) {
    let number_len = text
        .chars()
        .rev()
        .take_while(|c| c.is_ascii_digit() || matches!(c, '.' | '-'))
        .count();
    let (rest, number) = text.split_at(text.len() - number_len);
    let rest = rest.trim_end();
    let rest = rest
        .strip_suffix('@')
        .or_else(|| rest.strip_suffix(" at"))
        .unwrap_or(rest)
        .trim_end();
    (rest, number)
}

/// One weight per set at the end of `s` (`@ 100, 105, 110 kg`, `at 40-45, 50
/// lb`): the text before it and the weights in order (JBN-decision
/// 2026-12-06, option A). At least two weights, and `@` or `at` before them,
/// so a reps list (`4sets 12,10,8`) is never read as weights. `s` is
/// lowercased.
fn trailing_load_list(s: &str) -> Option<(&str, Vec<Load>)> {
    let (before_unit, unit) = strip_load_unit(s)?;
    let list_len = before_unit
        .chars()
        .rev()
        .take_while(|c| c.is_ascii_digit() || matches!(c, '.' | '-' | ',' | ' '))
        .count();
    let list = &before_unit[before_unit.len() - list_len..];
    if !list.contains(',') {
        return None;
    }
    let loads = list
        .split(',')
        .map(|item| load_value(item.trim(), unit))
        .collect::<Option<Vec<_>>>()?;
    let rest = before_unit[..before_unit.len() - list_len].trim_end();
    let rest = rest
        .strip_suffix('@')
        .or_else(|| rest.strip_suffix(" at"))?
        .trim_end();
    (loads.len() >= 2 && !rest.is_empty()).then_some((rest, loads))
}

/// `s` without its weight unit at the end (`kg`, `kgs`, `lb`, `lbs`), and
/// the unit.
fn strip_load_unit(s: &str) -> Option<(&str, LoadUnit)> {
    [
        ("kgs", LoadUnit::Kg),
        ("kg", LoadUnit::Kg),
        ("lbs", LoadUnit::Lb),
        ("lb", LoadUnit::Lb),
    ]
    .into_iter()
    .find_map(|(word, unit)| s.strip_suffix(word).map(|b| (b.trim_end(), unit)))
}

/// One weight or range (`100`, `40-45`) in `unit`, if it is above 0 and at
/// most 2000.
fn load_value(number: &str, unit: LoadUnit) -> Option<Load> {
    let (lo, hi) = match number.split_once('-') {
        Some((lo, hi)) => (lo.parse::<f64>().ok()?, hi.parse::<f64>().ok()?),
        None => {
            let n = number.parse::<f64>().ok()?;
            (n, n)
        }
    };
    (lo > 0.0 && hi >= lo && hi <= 2000.0).then_some(Load { lo, hi, unit })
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
    // `x 0 sets` is no set count.
    if n == 0 {
        return None;
    }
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
    // A weight at the end (JBN-decision 2026-12-02), or one weight per set
    // (JBN-decision 2026-12-06).
    if let Some((rest, loads)) = trailing_load_list(s) {
        ex.load_list = loads;
        s = rest;
    } else if let Some((rest, load)) = trailing_load(s) {
        ex.load = Some(load);
        s = rest;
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
        if let Some(load) = self.load {
            for g in &mut parsed.groups {
                g.load = Some(load);
            }
        }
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
            // Saturating: counts come from the lifter's text, and a sum past
            // `u32::MAX` panicked in debug builds and wrapped in release.
            let total = self
                .rpe_list
                .iter()
                .fold(0u32, |sum, (_, n)| sum.saturating_add(*n));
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
        if !self.load_list.is_empty() {
            apply_load_list(parsed, &self.load_list)?;
        }
        if let Some(label) = self.label {
            for g in parsed.groups.iter_mut().filter(|g| !g.is_drop_set()) {
                g.label = Some(label.clone());
            }
        }
        Ok(())
    }
}

/// Gives each working set its own weight from `@ 100, 105, 110 kg`
/// (JBN-decision 2026-12-06). Drop sets get none.
///
/// * One working group (`3 x 5`): it becomes one group of 1 set per weight.
///   A different set count is a warning, and the list wins, as for an RPE
///   list.
/// * One working group per set already (`3sets 8,6,4`, or an RPE list): the
///   weights go to the groups in order, and the counts must match.
///
/// # Errors
///
/// [`CoreError::InvalidText`] when there are several working groups and
/// their number differs from the number of weights.
fn apply_load_list(parsed: &mut ParsedPrescription, loads: &[Load]) -> CoreResult<()> {
    let working: Vec<usize> = (0..parsed.groups.len())
        .filter(|&i| !parsed.groups[i].is_drop_set())
        .collect();
    match working.as_slice() {
        &[only] if loads.len() > 1 => {
            let base = parsed.groups[only].clone();
            if let Count::Exact { n } = base.count
                && n as usize != loads.len()
            {
                parsed.warnings.push(Warning {
                    position: 0,
                    message: format!(
                        "{n} sets, but the weight list makes {}; using the list",
                        loads.len()
                    ),
                });
            }
            let expanded = loads.iter().map(|&load| {
                let mut g = base.clone();
                g.count = Count::Exact { n: 1 };
                g.load = Some(load);
                g
            });
            parsed.groups.splice(only..=only, expanded);
        }
        indices if indices.len() == loads.len() => {
            for (&i, &load) in indices.iter().zip(loads) {
                parsed.groups[i].load = Some(load);
            }
        }
        indices => {
            return Err(CoreError::invalid(
                0,
                format!(
                    "{} weights for {} set groups; write one weight per set",
                    loads.len(),
                    indices.len()
                ),
            ));
        }
    }
    Ok(())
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
                TargetUnit::Distance(u) => Target::Distance {
                    qty: Qty::range(lo, hi),
                    unit: u,
                },
            };
            match body {
                Body::Single(n) => groups.push(SetGroup::new(count, target(n, n))),
                Body::Failure(window) => {
                    let mut g = SetGroup::new(count, Target::Failure);
                    g.label = window;
                    groups.push(g);
                }
                Body::AtLeast(n) => {
                    if unit != TargetUnit::Reps {
                        return Err(CoreError::invalid(
                            lower.find('+').unwrap_or(0),
                            "only reps can end in +",
                        ));
                    }
                    // `3 x 5+`: two sets of 5, then one as far as it goes
                    // (JBN-decision 2026-12-02).
                    let mut last = SetGroup::new(Count::Exact { n: 1 }, Target::Failure);
                    last.label = Some(format!("at least {n}"));
                    match count {
                        Count::Exact { n: sets } if sets >= 2 => {
                            groups.push(SetGroup::new(
                                Count::Exact { n: sets - 1 },
                                Target::Reps(Qty::exact(n)),
                            ));
                            groups.push(last);
                        }
                        Count::Exact { .. } | Count::Open => {
                            last.count = count;
                            groups.push(last);
                        }
                        Count::Range { .. } => {
                            return Err(CoreError::invalid(0, "a set range can't end in +"));
                        }
                    }
                }
                Body::Range(lo, hi) => {
                    if lo > hi {
                        return Err(CoreError::invalid(
                            lower.find('-').unwrap_or(0),
                            format!("the range {lo}-{hi} goes down"),
                        ));
                    }
                    groups.push(SetGroup::new(count, target(lo, hi)));
                }
                Body::List(list, plus) => {
                    if plus && unit != TargetUnit::Reps {
                        return Err(CoreError::invalid(
                            lower.find('+').unwrap_or(0),
                            "only reps can end in +",
                        ));
                    }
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
                    let last = list.len() - 1;
                    for (i, v) in list.into_iter().enumerate() {
                        if plus && i == last {
                            // `5,3,1+` (JBN-decision 2026-12-02, as `3 x 5+`).
                            let mut g = SetGroup::new(Count::Exact { n: 1 }, Target::Failure);
                            g.label = Some(format!("at least {v}"));
                            groups.push(g);
                        } else {
                            groups.push(SetGroup::new(Count::Exact { n: 1 }, target(v, v)));
                        }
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

    /// Import phase 3 leftovers (JBN-decisions 2026-12-02).
    #[test]
    fn as_many_reps_as_possible() {
        for text in [
            "3 x AMRAP",
            "3x amrap",
            "3 sets to failure",
            "3 sets AMRAP",
            "3 x max reps",
            "3 x max",
            "3 sets reps to failure",
            "3 x as many reps as possible",
        ] {
            let p = parse_prescription(text).unwrap_or_else(|e| panic!("{text}: {e:?}"));
            assert_eq!(p.groups.len(), 1, "{text}");
            assert_eq!(p.groups[0].count, Count::Exact { n: 3 }, "{text}");
            assert_eq!(p.groups[0].target, Target::Failure, "{text}");
            assert_eq!(p.groups[0].label, None, "{text}");
        }
        let alone = parse_prescription("AMRAP").unwrap();
        assert_eq!(alone.groups[0].count, Count::Open);
        assert_eq!(alone.groups[0].target, Target::Failure);
    }

    #[test]
    fn a_time_capped_amrap_is_not_a_set_target() {
        assert!(parse_prescription("AMRAP 20 min").is_err());
        assert!(parse_prescription("maximum").is_err());
    }

    #[test]
    fn max_reps_in_a_time_window() {
        for (text, count, label) in [
            ("max reps in 60 sec", Count::Open, "in 60 sec"),
            ("reps in 60 secs", Count::Open, "in 60 sec"),
            ("3 x max reps in 30s", Count::Exact { n: 3 }, "in 30 sec"),
            ("2 sets AMRAP in 2 min", Count::Exact { n: 2 }, "in 2 min"),
        ] {
            let p = parse_prescription(text).unwrap_or_else(|e| panic!("{text}: {e:?}"));
            assert_eq!(p.groups[0].count, count, "{text}");
            assert_eq!(p.groups[0].target, Target::Failure, "{text}");
            assert_eq!(p.groups[0].label.as_deref(), Some(label), "{text}");
        }
    }

    #[test]
    fn plus_means_the_last_set_goes_as_far_as_it_can() {
        let p = parse_prescription("3 x 5+").unwrap();
        assert_eq!(p.groups.len(), 2);
        assert_eq!(p.groups[0].count, Count::Exact { n: 2 });
        assert_eq!(p.groups[0].target, Target::Reps(Qty::exact(5)));
        assert_eq!(p.groups[1].count, Count::Exact { n: 1 });
        assert_eq!(p.groups[1].target, Target::Failure);
        assert_eq!(p.groups[1].label.as_deref(), Some("at least 5"));

        let one = parse_prescription("1 x 8+ reps").unwrap();
        assert_eq!(one.groups.len(), 1);
        assert_eq!(one.groups[0].label.as_deref(), Some("at least 8"));

        // A drop tail written with + is unchanged.
        let drop = parse_prescription("3sets 15+1 dropset").unwrap();
        assert!(drop.groups.iter().any(SetGroup::is_drop_set));
        assert!(parse_prescription("3 x 30+ sec").is_err());
    }

    #[test]
    fn a_list_ending_in_plus() {
        let p = parse_prescription("3 sets 5,3,1+").unwrap();
        let targets: Vec<_> = p
            .groups
            .iter()
            .map(|g| (g.count, g.target.clone()))
            .collect();
        assert_eq!(
            targets,
            [
                (Count::Exact { n: 1 }, Target::Reps(Qty::exact(5))),
                (Count::Exact { n: 1 }, Target::Reps(Qty::exact(3))),
                (Count::Exact { n: 1 }, Target::Failure),
            ]
        );
        assert_eq!(p.groups[2].label.as_deref(), Some("at least 1"));
        assert!(p.warnings.is_empty());
        // A drop tail after a list is unchanged.
        let d = parse_prescription("4sets 12,10,8,6 reps + 1 dropset 15").unwrap();
        assert!(d.groups.iter().any(SetGroup::is_drop_set));
        assert!(parse_prescription("30,20,10+ sec").is_err());
    }

    #[test]
    fn distances() {
        for (text, count, qty, unit) in [
            ("4 x 20 m", Count::Exact { n: 4 }, Qty::exact(20), Unit::M),
            ("3 x 40 yd", Count::Exact { n: 3 }, Qty::exact(40), Unit::Yd),
            ("120 ft", Count::Open, Qty::exact(120), Unit::Ft),
            (
                "3 sets 30-40 meters",
                Count::Exact { n: 3 },
                Qty::range(30, 40),
                Unit::M,
            ),
            ("5 km", Count::Open, Qty::exact(5), Unit::Km),
            ("1 mile", Count::Open, Qty::exact(1), Unit::Mi),
            ("4x20m", Count::Exact { n: 4 }, Qty::exact(20), Unit::M),
        ] {
            let p = parse_prescription(text).unwrap_or_else(|e| panic!("{text}: {e:?}"));
            assert_eq!(p.groups[0].count, count, "{text}");
            assert_eq!(p.groups[0].target, Target::Distance { qty, unit }, "{text}");
        }
        // Minutes stay minutes.
        let t = parse_prescription("3 x 2 min").unwrap();
        assert_eq!(t.groups[0].target, Target::Seconds(Qty::exact(120)));
        let t = parse_prescription("2 mins").unwrap();
        assert_eq!(t.groups[0].target, Target::Seconds(Qty::exact(120)));
    }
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

    /// Huge or zero set counts in the lifter's text never panic.
    #[test]
    fn set_counts_from_text_never_overflow() {
        let huge = "10 reps @ RPE 6, then RPE 7 x 4294967295 sets, then RPE 8 x 4294967295 sets";
        let _ = parse_prescription(huge);
        let p = parse_prescription("10 reps @ RPE 6, then RPE 8 x 0 sets");
        assert!(p.map_or(true, |p| {
            p.groups.iter().all(|g| g.count != Count::Exact { n: 0 })
        }));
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
        // Distances are read since 2026-12-02.
        let d = parse_prescription("120 ft x 4 sets (light weight)").unwrap();
        assert_eq!(d.groups[0].count, Count::Exact { n: 4 });
        assert_eq!(
            d.groups[0].target,
            Target::Distance {
                qty: Qty::exact(120),
                unit: Unit::Ft
            }
        );
        assert_eq!(d.groups[0].label.as_deref(), Some("light weight"));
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

    fn kg(lo: f64, hi: f64) -> Option<Load> {
        Some(Load {
            lo,
            hi,
            unit: LoadUnit::Kg,
        })
    }

    /// One weight per set (JBN-decision 2026-12-06, option A).
    #[test]
    fn a_weight_list_gives_each_set_its_weight() {
        let p = parse_prescription("3 x 5 @ 100, 105, 110 kg").unwrap();
        assert_eq!(p.groups.len(), 3);
        assert!(
            p.groups
                .iter()
                .all(|g| g.count == Count::Exact { n: 1 } && g.target == reps(5, 5))
        );
        let loads: Vec<_> = p.groups.iter().map(|g| g.load).collect();
        assert_eq!(
            loads,
            vec![kg(100.0, 100.0), kg(105.0, 105.0), kg(110.0, 110.0)]
        );
        assert!(p.warnings.is_empty());

        let p = parse_prescription("3sets 8,6,4 @ 60, 70, 80 kg").unwrap();
        let t: Vec<_> = p
            .groups
            .iter()
            .map(|g| (g.target.clone(), g.load))
            .collect();
        assert_eq!(
            t,
            vec![
                (reps(8, 8), kg(60.0, 60.0)),
                (reps(6, 6), kg(70.0, 70.0)),
                (reps(4, 4), kg(80.0, 80.0))
            ]
        );

        let p = parse_prescription("3 x 8 at 40-45, 50 lb").unwrap();
        assert_eq!(
            p.groups[0].load,
            Some(Load {
                lo: 40.0,
                hi: 45.0,
                unit: LoadUnit::Lb
            })
        );
        assert_eq!(
            p.groups[1].load,
            Some(Load {
                lo: 50.0,
                hi: 50.0,
                unit: LoadUnit::Lb
            })
        );
    }

    #[test]
    fn a_weight_list_count_mismatch() {
        let p = parse_prescription("3 x 5 @ 100, 105 kg").unwrap();
        assert_eq!(p.groups.len(), 2, "the list wins");
        assert_eq!(p.warnings.len(), 1);
        assert!(
            parse_prescription("3sets 8,6,4 @ 60, 70 kg").is_err(),
            "one weight per set"
        );
    }

    #[test]
    fn a_weight_list_skips_drop_sets_and_keeps_the_rpe() {
        let p = parse_prescription("3sets 12,10,8 reps + 1 dropset 15 @ 50, 45, 40 kg").unwrap();
        assert_eq!(p.groups.len(), 4);
        assert!(p.groups[3].is_drop_set());
        assert_eq!(p.groups[3].load, None);
        assert_eq!(p.groups[2].load, kg(40.0, 40.0));

        let p = parse_prescription("3x5 @ rpe 8 @ 100, 105, 110 kg").unwrap();
        assert_eq!(p.groups.len(), 3);
        assert!(
            p.groups
                .iter()
                .all(|g| matches!(g.intensity, Some(Intensity::Rpe(_))))
        );
    }

    /// A reps list and a single weight keep their meaning.
    #[test]
    fn lists_without_at_are_not_weights() {
        let p = parse_prescription("4sets 12,10,8,6").unwrap();
        assert!(p.groups.iter().all(|g| g.load.is_none()));
        let p = parse_prescription("3 x 5 @ 100 kg").unwrap();
        assert_eq!(p.groups.len(), 1);
        assert_eq!(p.groups[0].load, kg(100.0, 100.0));
    }

    /// Warm-ups (JBN-decision 2026-12-07, W1 A).
    #[test]
    fn a_warm_up_part_comes_first() {
        let p = parse_prescription("warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg").unwrap();
        let g: Vec<_> = p
            .groups
            .iter()
            .map(|g| (g.warm_up, g.count, g.load))
            .collect();
        assert_eq!(
            g,
            vec![
                (true, Count::Exact { n: 2 }, kg(60.0, 60.0)),
                (false, Count::Exact { n: 3 }, kg(100.0, 100.0))
            ]
        );

        let p = parse_prescription("Warm up: 2 x 5 @ 40, 60 kg, then 3sets 8,6,4 @ 60, 70, 80 kg")
            .unwrap();
        let warm: Vec<_> = p
            .groups
            .iter()
            .filter(|g| g.warm_up)
            .map(|g| g.load)
            .collect();
        assert_eq!(warm, vec![kg(40.0, 40.0), kg(60.0, 60.0)]);
        assert_eq!(p.groups.iter().filter(|g| !g.warm_up).count(), 3);

        let p = parse_prescription("warmup 1 x 10, then 3 x 8-10 @ rpe 8").unwrap();
        assert!(p.groups[0].warm_up && p.groups[0].load.is_none());
        assert!(matches!(p.groups[1].intensity, Some(Intensity::Rpe(_))));
    }

    #[test]
    fn a_warm_up_is_plain_sets_only() {
        for text in [
            "warm-up 2 sets to failure, then 3 x 5",
            "warm-up 2 x 5 @ rpe 5, then 3 x 5",
            "warm-up 2 x 5 + 1 dropset 10, then 3 x 5",
            "warm-up 2 x 5",
            "warm-up 2 x 5, then",
        ] {
            assert!(parse_prescription(text).is_err(), "{text}");
        }
    }

    #[test]
    fn lines_without_a_warm_up_are_unchanged() {
        let p = parse_prescription("3 x 5 @ rpe 6, then rpe 8").unwrap();
        assert!(p.groups.iter().all(|g| !g.warm_up));
    }
}
