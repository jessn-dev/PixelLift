//! The fallback for layouts no recognizer accepts (Universal Import phase 2,
//! `docs/designs/universal_import_direction.md`).
//!
//! It reads the sheet line by line, seeding the editable review rows from the
//! file's cells: day headings start days, an exercise is a name beside a
//! prescription (`3x12`), beside two whole numbers read as sets and reps
//! (`Squat | 3 | 12`), or a packed cell (`Squats – 3 × 12`), and every other
//! row is kept as a note.
//!
//! Text from web pages and photos is one cell per line, often with single
//! spaces, so a one-cell line is also searched for the exercise inside it
//! (2026-12-01): `Squat 4 x 6-8`, `1. Bench press 3x10`, `Bench Press: 3 sets
//! of 8-12 reps`, `Bench Press - Sets: 3, Reps: 10`, `Bench Press (3 x 10)`,
//! and `Bench Press 3 10` (sets and reps, as text recognition reads a table).
//! A name alone on a line followed by its prescription on the next line, or
//! by sets and then reps on two lines, is one exercise. Nothing is dropped, and nothing is guessed beyond
//! what the grammar reads: the review screen says the layout wasn't
//! recognized, so the lifter checks every row.
//!
//! It isn't in [`super::registry`]: it never competes with a real recognizer,
//! and runs only when none accepts the sheet.

use super::packed_day_rows::{PackedLine, one_bout_prescription, split_line};
use super::{Recognition, RecognizedRow, Recognizer, RowRole};
use crate::grammar::parse_prescription;
use crate::grid::{Cell, CellKind, Sheet};
use crate::model::{Count, Target};
use crate::sheet_score::is_day_heading;

/// Reads any sheet line by line (see the module docs).
pub struct FallbackRecognizer;

/// The day label used until the sheet names one.
const FIRST_DAY: &str = "Day 1";

/// `Week 1`, `week 12: deload`.
fn is_week_heading(text: &str) -> bool {
    let lower = text.trim().to_ascii_lowercase();
    lower
        .strip_prefix("week")
        .map(str::trim_start)
        .is_some_and(|rest| rest.starts_with(|c: char| c.is_ascii_digit()))
}

/// True for text the grammar reads as a prescription with a set count and a
/// real target: `3x12`, `4 × 8-10`, `3 sets 60sec`. A bare `12` doesn't count.
/// A distance or "as many as possible" needs no set count (`120 ft`, `to
/// failure`, 2026-12-02): its words can't be a stray number.
fn is_prescription(text: &str) -> bool {
    let Ok(p) = parse_prescription(text) else {
        return false;
    };
    !p.groups.is_empty()
        && p.groups.iter().all(|g| {
            let counted = g.count != Count::Open
                || matches!(g.target, Target::Distance { .. } | Target::Failure);
            counted && !matches!(g.target, Target::Unparsed { .. } | Target::None)
        })
}

/// A weight after the sets and reps that the grammar doesn't read
/// (`3x5 @ 75%`; kg and lb are loads since 2026-12-02): the prescription
/// without it, and the weight as text (`75%`) for the slot's note
/// (direction decision 7). Before 2026-12-02 such a line wasn't read as an
/// exercise at all.
fn split_weight(text: &str) -> Option<(String, String)> {
    let t = text.trim();
    let lower = t.to_ascii_lowercase();
    let unit = ["kgs", "kg", "lbs", "lb", "%"]
        .into_iter()
        .find(|u| lower.ends_with(u))?;
    let before_unit = t[..t.len() - unit.len()].trim_end();
    let number_len = before_unit
        .chars()
        .rev()
        .take_while(|c| c.is_ascii_digit() || matches!(c, '.' | '-'))
        .count();
    let number = &before_unit[before_unit.len() - number_len..];
    if !number.starts_with(|c: char| c.is_ascii_digit()) {
        return None;
    }
    let rest = before_unit[..before_unit.len() - number_len].trim_end();
    let rest = rest
        .strip_suffix('@')
        .or_else(|| rest.strip_suffix(" at"))
        .unwrap_or(rest)
        .trim_end();
    if rest.is_empty() {
        return None;
    }
    let weight = match unit {
        "%" => format!("{number}%"),
        "kgs" => format!("{number} kg"),
        "lbs" => format!("{number} lb"),
        u => format!("{number} {u}"),
    };
    Some((rest.to_string(), weight))
}

/// The prescription `text` reads as, with a weight after it split off as
/// note text (see [`split_weight`]).
fn reads_with_weight(text: &str) -> Option<(String, Option<String>)> {
    if let Some(p) = reads_as_prescription(text) {
        return Some((p, None));
    }
    let (rest, weight) = split_weight(text)?;
    reads_as_prescription(&rest).map(|p| (p, Some(format!("Weight: {weight}"))))
}

/// True for a prescription with no set count (`400 m`, `amrap`).
fn countless(prescription: &str) -> bool {
    parse_prescription(prescription).is_ok_and(|p| p.groups.iter().any(|g| g.count == Count::Open))
}

/// A name that can stand before a prescription with no set count: it starts
/// with a capital letter and doesn't end in a small joining word, so a piece
/// of a sentence (`you are on the last 400 m`, `Alternate every 400 m`,
/// `6 x 4 Min AMRAP`) isn't read as an exercise (2026-12-02).
fn names_an_exercise(name: &str) -> bool {
    const JOINING: [&str; 14] = [
        "a", "an", "and", "at", "every", "for", "in", "last", "of", "on", "or", "the", "to", "with",
    ];
    name.starts_with(|c: char| c.is_uppercase())
        && name
            .split_whitespace()
            .last()
            .is_some_and(|w| !JOINING.contains(&w.to_ascii_lowercase().as_str()))
}

/// `6 - 12` as `6-12`: PDFs often set a range with spaces around the dash
/// (2026-12-02).
fn tight_ranges(text: &str) -> String {
    let ends_num = |s: &str| {
        s.trim_end_matches('e')
            .ends_with(|c: char| c.is_ascii_digit())
    };
    let starts_num = |s: &str| s.starts_with(|c: char| c.is_ascii_digit());
    let words: Vec<&str> = text.split_whitespace().collect();
    let mut out: Vec<String> = Vec::new();
    let mut i = 0;
    while i < words.len() {
        if words[i] == "-"
            && i + 1 < words.len()
            && starts_num(words[i + 1])
            && let Some(last) = out.last_mut().filter(|l| ends_num(l))
        {
            last.push('-');
            last.push_str(words[i + 1]);
            i += 2;
            continue;
        }
        out.push(words[i].to_string());
        i += 1;
    }
    out.join(" ")
}

/// The prescription for `sets` sets of `reps` (from [`reps_text_str`]):
/// `3sets 8-10 reps`, or `2-3sets 8-10 reps each side` for `8e-10e`.
fn sets_reps(sets: &str, reps: &str) -> String {
    match reps.strip_suffix(" each") {
        Some(r) => format!("{sets}sets {r} reps each side"),
        None => format!("{sets}sets {reps} reps"),
    }
}

/// `3 6-12` in one cell: sets, then reps (or reps, then sets when the header
/// says so).
fn sets_and_reps_in(text: &str, reps_first: bool) -> Option<(String, String)> {
    let tight = tight_ranges(text);
    let [a, b] = tight.split_whitespace().collect::<Vec<_>>()[..] else {
        return None;
    };
    let (sets, reps) = if reps_first { (b, a) } else { (a, b) };
    Some((sets_text_str(sets)?, reps_text_str(reps)?))
}

/// A target without a set count, in a reps column: `20-30 sec`, `40 yd`.
fn target_only(text: &str) -> Option<String> {
    let p = parse_prescription(text).ok()?;
    let [g] = p.groups.as_slice() else {
        return None;
    };
    (g.count == Count::Open
        && !matches!(
            g.target,
            Target::Unparsed { .. } | Target::None | Target::Reps(_)
        ))
    .then(|| text.trim().to_string())
}

/// A table header naming its columns: `Some(true)` when reps come before
/// sets (`Exercise | # of Reps | # of Sets`), `Some(false)` for sets first.
fn column_order(text: &str) -> Option<bool> {
    // A header is a few words with no numbers and no sentence punctuation.
    if text
        .chars()
        .any(|c| c.is_ascii_digit() || matches!(c, ',' | '.' | ';' | '!'))
    {
        return None;
    }
    let lower = text.to_ascii_lowercase();
    let words: Vec<&str> = lower
        .split(|c: char| !c.is_ascii_alphabetic())
        .filter(|w| !w.is_empty())
        .collect();
    if words.len() > 8 {
        return None;
    }
    let reps = words.iter().position(|w| *w == "reps" || *w == "rep")?;
    let sets = words.iter().position(|w| *w == "sets" || *w == "set")?;
    Some(reps < sets)
}

/// A whole number of sets or reps, from a number cell or plain digits.
/// Rewrites common wordings the grammar doesn't read into one it does:
/// `3 sets of 8-12 reps`, `3 sets x 10 reps` and `3 sets, 5 reps` become
/// `3 sets 8-12 reps`; `Sets: 3, Reps: 10` becomes `3 sets 10 reps`;
/// `(3 x 10)` becomes `3 x 10`.
fn plain_prescription(text: &str) -> String {
    let mut t = text.trim().trim_end_matches(['.', ',', ';']).trim();
    for (open, close) in [('(', ')'), ('[', ']')] {
        if let Some(inner) = t.strip_prefix(open).and_then(|r| r.strip_suffix(close)) {
            t = inner.trim();
        }
    }
    let lower = t.to_ascii_lowercase();
    let tokens: Vec<&str> = lower
        .split([' ', ',', ':'])
        .filter(|w| !w.is_empty())
        .collect();
    if let [sets_word, sets, reps_word, reps] = tokens.as_slice()
        && sets_word.starts_with("set")
        && reps_word.starts_with("rep")
        && sets_text_str(sets).is_some()
        && let Some(reps) = reps_text_str(reps)
    {
        return sets_reps(sets, &reps);
    }
    let mut out = lower;
    for (from, to) in [
        (" sets of ", " sets "),
        (" set of ", " set "),
        (" sets x ", " sets "),
        (" sets \u{00D7} ", " sets "),
        (" sets, ", " sets "),
        (" sets / ", " sets "),
    ] {
        out = out.replace(from, to);
    }
    out
}

/// The prescription `text` reads as, as written when the grammar reads it,
/// else in its plain form (see [`plain_prescription`]).
fn reads_as_prescription(text: &str) -> Option<String> {
    let t = text.trim().trim_start_matches(['-', ':', '|']).trim();
    if is_prescription(t) {
        return Some(t.to_string());
    }
    let plain = plain_prescription(&tight_ranges(t));
    is_prescription(&plain).then_some(plain)
}

/// `1.`, `2)`, `\u{2022}`, `-` or `*` before a list item.
fn strip_list_marker(line: &str) -> &str {
    let t = line.trim_start();
    let t = t
        .trim_start_matches(['\u{2022}', '*', '-', '\u{00B7}'])
        .trim_start();
    let digits = t.chars().take_while(char::is_ascii_digit).count();
    if digits > 0 && digits <= 2 {
        let rest = &t[digits..];
        if let Some(after) = rest.strip_prefix(". ").or_else(|| rest.strip_prefix(") ")) {
            return after.trim_start();
        }
    }
    t
}

/// An exercise inside one line of text: the name, then a prescription after
/// a space or a separator (`Squat 4 x 6-8`, `Row: 3 sets of 10`), or two
/// numbers read as sets and reps (`Squat 3 10`). The longest prescription
/// wins, so a word of the name is never taken as part of it.
fn exercise_in_line(text: &str, reps_first: bool) -> Option<(String, String, Option<String>)> {
    let tight = tight_ranges(text);
    let line = strip_list_marker(&tight);
    let clean_name = |name: &str| {
        name.trim()
            .trim_end_matches(['-', ':', ',', '|', '('])
            .trim()
            .to_string()
    };
    for (i, _) in line.match_indices(' ') {
        let name = clean_name(&line[..i]);
        if !name.chars().any(char::is_alphabetic) {
            continue;
        }
        if let Some((p, weight)) = reads_with_weight(&line[i + 1..]) {
            if countless(&p) && !names_an_exercise(&name) {
                return None;
            }
            return Some((name, p, weight));
        }
    }
    let words: Vec<&str> = line.split_whitespace().collect();
    if let [name @ .., a, b] = words.as_slice()
        && !name.is_empty()
        && let Some((sets, reps)) = sets_and_reps_in(&format!("{a} {b}"), reps_first)
    {
        let name = clean_name(&name.join(" "));
        if name.chars().any(char::is_alphabetic) {
            return Some((name, sets_reps(&sets, &reps), None));
        }
    }
    None
}

/// A short line that could be an exercise name on its own (`Bench Press`):
/// letters, no digits, at most 6 words.
fn could_be_name(text: &str) -> bool {
    let t = strip_list_marker(text);
    t.chars().any(char::is_alphabetic)
        && !t.chars().any(|c| c.is_ascii_digit())
        && t.split_whitespace().count() <= 6
}

fn whole_number(cell: &Cell) -> Option<u32> {
    let t = cell.text.trim();
    let t = t.strip_suffix(".0").unwrap_or(t);
    (matches!(cell.kind, CellKind::Number | CellKind::Text) && !t.is_empty())
        .then(|| t.parse::<u32>().ok())
        .flatten()
        .filter(|&n| n > 0 && n <= 100)
}

/// A rep count or range, as text: `12`, `8-10`.
fn reps_text(cell: &Cell) -> Option<String> {
    if let Some(n) = whole_number(cell) {
        return Some(n.to_string());
    }
    reps_text_str(&cell.text)
}

/// `12` or `8-12` (1 to 100), as text.
fn reps_text_str(text: &str) -> Option<String> {
    let t = text.trim();
    // `8e`, `8e-10e`: reps on each side (2026-12-02).
    if t.ends_with('e') && t.starts_with(|c: char| c.is_ascii_digit()) {
        let plain = t.replace('e', "");
        return reps_text_str(&plain).map(|r| format!("{r} each"));
    }
    if let Ok(n) = t.parse::<u32>() {
        return (n > 0 && n <= 100).then(|| n.to_string());
    }
    let (lo, hi) = t.split_once('-')?;
    let (lo, hi) = (
        lo.trim().parse::<u32>().ok()?,
        hi.trim().parse::<u32>().ok()?,
    );
    (lo > 0 && hi >= lo && hi <= 100).then(|| format!("{lo}-{hi}"))
}

/// True for a cell that can be an exercise name: it has letters and isn't a
/// prescription.
fn is_name(cell: &Cell) -> bool {
    cell.text.chars().any(char::is_alphabetic) && !is_prescription(&cell.text)
}

/// An exercise read from a row: its name, prescription, and any text cells
/// between them (kept as the slot's note, for example a set type "Power").
struct Found {
    name: String,
    prescription: String,
    note: Option<String>,
}

/// The exercise in a row of cells, if one reads.
fn exercise_in(cells: &[&Cell], reps_first: bool) -> Option<Found> {
    for (i, cell) in cells.iter().enumerate() {
        if !is_name(cell) {
            continue;
        }
        let rest = &cells[i + 1..];
        let between = |j: usize| {
            let texts: Vec<&str> = rest[..j].iter().map(|c| c.text.as_str()).collect();
            (!texts.is_empty()).then(|| texts.join(" \u{00B7} "))
        };
        // A name beside a prescription cell.
        if let Some(j) = rest.iter().position(|c| is_prescription(&c.text))
            && (!countless(&rest[j].text) || names_an_exercise(&cell.text))
        {
            return Some(Found {
                name: cell.text.clone(),
                prescription: rest[j].text.clone(),
                note: between(j),
            });
        }
        // A name, then sets and reps: `Squat | 3 | 12`, `Squat | Power | 2-4 | 3-5`;
        // reps first when the header says so; a reps column may hold a
        // target such as `20-30 sec`.
        for j in 0..rest.len().saturating_sub(1) {
            let (s, r) = if reps_first {
                (rest[j + 1], rest[j])
            } else {
                (rest[j], rest[j + 1])
            };
            let Some(sets) = sets_text(s) else { continue };
            if let Some(reps) = reps_text(r) {
                return Some(Found {
                    name: cell.text.clone(),
                    prescription: sets_reps(&sets, &reps),
                    note: between(j),
                });
            }
            if let Some(target) = target_only(&r.text) {
                return Some(Found {
                    name: cell.text.clone(),
                    prescription: format!("{sets}sets {target}"),
                    note: between(j),
                });
            }
        }
        // A prescription with a weight after it: `Squat | 3x5 @ 100 kg`.
        if let Some((j, (prescription, weight))) = rest.iter().enumerate().find_map(|(j, c)| {
            split_weight(&c.text)
                .and(reads_with_weight(&c.text))
                .map(|f| (j, f))
        }) {
            let note = [between(j), weight]
                .into_iter()
                .flatten()
                .collect::<Vec<_>>();
            return Some(Found {
                name: cell.text.clone(),
                prescription,
                note: (!note.is_empty()).then(|| note.join(" \u{00B7} ")),
            });
        }
        // Sets and reps in one cell: `Bench Press | 3 6 - 12`.
        if let Some(j) = rest
            .iter()
            .position(|c| sets_and_reps_in(&c.text, reps_first).is_some())
        {
            let (sets, reps) = sets_and_reps_in(&rest[j].text, reps_first).expect("checked");
            return Some(Found {
                name: cell.text.clone(),
                prescription: sets_reps(&sets, &reps),
                note: between(j),
            });
        }
    }
    None
}

/// A set count or range, as text: `3`, `2-4` (at most 20 sets).
fn sets_text(cell: &Cell) -> Option<String> {
    reps_text(cell).filter(|t| at_most_20(t))
}

/// `3` or `2-4` (1 to 20), as text.
fn sets_text_str(text: &str) -> Option<String> {
    reps_text_str(text).filter(|t| at_most_20(t))
}

fn at_most_20(t: &str) -> bool {
    t.split('-')
        .all(|n| n.parse::<u32>().is_ok_and(|n| n <= 20))
}

/// A name line waiting for its prescription on the next line(s).
struct Pending {
    /// Index in `rows` of the name's note row; rows after it belong to it.
    index: usize,
    row: u32,
    raw: String,
    name: String,
    sets: Option<String>,
}

fn note_row(row: u32, raw: String, text: String) -> RecognizedRow {
    let mut r = RecognizedRow::new(row, RowRole::ProgramNote, raw);
    r.text = Some(text);
    r
}

fn exercise_row(
    row: u32,
    raw: String,
    day: &str,
    name: String,
    prescription: String,
) -> RecognizedRow {
    let mut r = RecognizedRow::new(row, RowRole::Exercise, raw);
    r.day_label = Some(day.to_string());
    r.prescription_text = Some(one_bout_prescription(&name, &prescription).unwrap_or(prescription));
    r.exercise_text = Some(name);
    r
}

impl Recognizer for FallbackRecognizer {
    fn name(&self) -> &str {
        "fallback"
    }

    /// Accepts a sheet with at least one exercise it can read.
    fn accepts(&self, sheet: &Sheet) -> bool {
        self.recognize(sheet)
            .rows
            .iter()
            .any(|r| r.role == RowRole::Exercise)
    }

    fn recognize(&self, sheet: &Sheet) -> Recognition {
        let mut rows = Vec::new();
        let mut day = FIRST_DAY.to_string();
        // The heading row that named `day`, until an exercise uses it. A
        // heading with no exercise under it (a rest day such as "Day 4 - OFF")
        // is kept as a note, as in phase 1, instead of disappearing.
        let mut unused_heading: Option<(u32, String)> = None;
        // `Week 2`: names the days that follow ("Week 2 · Day 1"), so a
        // multi-week program keeps its weeks in order (import phase 3).
        let mut week: Option<String> = None;
        let mut understood = 0usize;
        let rows_in_sheet = sheet.row_numbers();
        let mut pending: Option<Pending> = None;
        // Set by a header naming the columns (`# of Reps | # of Sets`).
        let mut reps_first = false;

        for row in rows_in_sheet.iter().copied() {
            let cells: Vec<&Cell> = sheet
                .row(row)
                .iter()
                .filter(|c| !c.text.is_empty())
                .collect();
            if cells.is_empty() {
                continue;
            }
            let raw = cells
                .iter()
                .map(|c| c.raw.as_str())
                .collect::<Vec<_>>()
                .join(" | ");
            let mut body: &[&Cell] = &cells;

            // The next line of a name alone on its line: its prescription,
            // or sets and then reps.
            if let (Some(p), [only]) = (pending.as_mut(), body)
                && !only.raw.contains('\n')
            {
                let text = only.text.as_str();
                let done = match (&p.sets, reads_as_prescription(text)) {
                    (None, Some(prescription)) => Some(prescription),
                    (Some(sets), _) => reps_text_str(text).map(|reps| sets_reps(sets, &reps)),
                    (None, None) => None,
                };
                if let Some(prescription) = done {
                    let p = pending.take().expect("pending");
                    rows.truncate(p.index);
                    rows.push(exercise_row(
                        p.row,
                        format!("{} | {raw}", p.raw),
                        &day,
                        p.name,
                        prescription,
                    ));
                    unused_heading = None;
                    understood += 1;
                    continue;
                }
                if p.sets.is_none()
                    && let Some(sets) = sets_text_str(text)
                {
                    p.sets = Some(sets);
                    p.raw = format!("{} | {raw}", p.raw);
                    rows.push(note_row(row, raw, text.to_string()));
                    continue;
                }
            }
            pending = None;

            let joined = cells
                .iter()
                .map(|c| c.text.as_str())
                .collect::<Vec<_>>()
                .join(" ");
            if let Some(order) = column_order(&joined) {
                reps_first = order;
            }

            // A row that starts with a day heading starts a new day; the rest
            // of the row is read as usual (`Day 1 | Squat | 3 | 12`).
            if is_week_heading(&cells[0].text) && cells.len() == 1 {
                if let Some((r, raw)) = unused_heading.take() {
                    rows.push(note_row(r, raw, day.clone()));
                }
                week = Some(cells[0].text.clone());
                day = cells[0].text.clone();
                understood += 1;
                continue;
            }
            if is_day_heading(&cells[0].text) {
                if let Some((r, raw)) = unused_heading.take() {
                    rows.push(note_row(r, raw, day.clone()));
                }
                day = match &week {
                    Some(w) => format!("{w} \u{00B7} {}", cells[0].text),
                    None => cells[0].text.clone(),
                };
                unused_heading = Some((row, raw.clone()));
                body = &cells[1..];
                if body.is_empty() {
                    understood += 1;
                    continue;
                }
            }

            // A packed cell: one exercise per line, as in phase 1.
            if let [only] = body
                && (only.raw.contains('\n')
                    || matches!(split_line(&only.text), PackedLine::Exercise { .. })
                    || exercise_in_line(&only.text, reps_first).is_some())
            {
                let mut any = false;
                for line in only.raw.lines().map(str::trim).filter(|l| !l.is_empty()) {
                    // A full prescription after a separator first; then one
                    // found inside the line; then the separator split as
                    // before (`Brisk walking – 20 min`).
                    let split = match split_line(line) {
                        PackedLine::Exercise { name, prescription } => {
                            Some((name, prescription, None))
                        }
                        _ => None,
                    };
                    let found = match split {
                        Some((name, prescription, _)) if is_prescription(&prescription) => {
                            Some((name, prescription, None))
                        }
                        other => exercise_in_line(&crate::grid::normalize_text(line), reps_first)
                            .or(other),
                    };
                    match found {
                        Some((name, prescription, weight)) => {
                            let mut r =
                                exercise_row(row, line.to_string(), &day, name, prescription);
                            r.note = weight;
                            rows.push(r);
                            unused_heading = None;
                            any = true;
                        }
                        None => rows.push(note_row(
                            row,
                            line.to_string(),
                            format!("{day} \u{00B7} {line}"),
                        )),
                    }
                }
                if any {
                    understood += 1;
                }
                continue;
            }

            if let Some(found) = exercise_in(body, reps_first) {
                let mut r = exercise_row(row, raw, &day, found.name, found.prescription);
                r.note = found.note;
                rows.push(r);
                unused_heading = None;
                understood += 1;
            } else {
                let text = body
                    .iter()
                    .map(|c| c.text.as_str())
                    .collect::<Vec<_>>()
                    .join(" \u{00B7} ");
                if let [only] = body
                    && body.len() == cells.len()
                    && could_be_name(&only.text)
                {
                    pending = Some(Pending {
                        index: rows.len(),
                        row,
                        raw: raw.clone(),
                        name: strip_list_marker(&only.text).to_string(),
                        sets: None,
                    });
                }
                rows.push(note_row(row, raw, text));
            }
        }

        if let Some((r, raw)) = unused_heading {
            rows.push(note_row(r, raw, day));
        }

        Recognition {
            recognizer: self.name().into(),
            columns: Vec::new(),
            rows,
            confidence: if rows_in_sheet.is_empty() {
                0.0
            } else {
                understood as f32 / rows_in_sheet.len() as f32
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cell(row: u32, col: u32, text: &str) -> Cell {
        let number = text.parse::<f64>().is_ok();
        Cell {
            row,
            col,
            raw: text.into(),
            text: crate::grid::normalize_text(text),
            kind: if number {
                CellKind::Number
            } else {
                CellKind::Text
            },
        }
    }

    fn sheet(rows: &[&[&str]]) -> Sheet {
        let cells = rows
            .iter()
            .enumerate()
            .flat_map(|(r, cols)| {
                cols.iter()
                    .enumerate()
                    .filter(|(_, t)| !t.is_empty())
                    .map(move |(c, t)| cell(r as u32 + 1, c as u32 + 1, t))
            })
            .collect();
        Sheet::new("Plan", cells)
    }

    fn summary(rec: &Recognition) -> Vec<String> {
        rec.rows
            .iter()
            .map(|r| match r.role {
                RowRole::Exercise => format!(
                    "{} | {} | {}",
                    r.day_label.as_deref().unwrap_or(""),
                    r.exercise_text.as_deref().unwrap_or(""),
                    r.prescription_text.as_deref().unwrap_or("")
                ),
                _ => format!("note: {}", r.text.as_deref().unwrap_or("")),
            })
            .collect()
    }

    /// PDF tables (2026-12-02): ranges with spaced dashes, sets and reps in
    /// one cell, `8e-10e` for each side, a reps-before-sets header, and a
    /// timed target in the reps column.
    #[test]
    fn reads_pdf_tables() {
        let s = sheet(&[
            &["Day 1", "", ""],
            &["Exercise Sets Reps", "", ""],
            &["Bench Press", "3 6 - 12", ""],
            &["Day 2", "", ""],
            &["Exercise # of Reps # of Sets", "", ""],
            &["Goblet Squats", "10-12", "3-4"],
            &["Split Squats", "8e-10e", "2-3"],
            &["Front Plank", "20-30 sec", "2-3"],
        ]);
        let rec = FallbackRecognizer.recognize(&s);
        let exercises: Vec<String> = summary(&rec)
            .into_iter()
            .filter(|r| !r.starts_with("note"))
            .collect();
        assert_eq!(
            exercises,
            [
                "Day 1 | Bench Press | 3sets 6-12 reps",
                "Day 2 | Goblet Squats | 3-4sets 10-12 reps",
                "Day 2 | Split Squats | 2-3sets 8-10 reps each side",
                "Day 2 | Front Plank | 2-3sets 20-30 sec",
            ]
        );
        assert_eq!(
            column_order("Do your reps slowly, then rest between sets"),
            None
        );
        for sentence in [
            "you are on the last 400 m",
            "Alternate every 400 m",
            "6 x 4 Min AMRAP",
        ] {
            assert_eq!(exercise_in_line(sentence, false), None, "{sentence}");
        }
        assert!(exercise_in_line("Yoke walk 120 ft", false).is_some());
    }

    /// A weight in kg or lb is part of the prescription (the groups' load,
    /// JBN-decision 2026-12-02); a percentage is kept as the slot's note
    /// (direction decision 7). Before, the whole line was a note.
    #[test]
    fn weights_after_the_prescription() {
        for (line, prescription, note) in [
            ("Squat 3 x 5 @ 100 kg", "3 x 5 @ 100 kg", None),
            ("Deadlift 1 x 5 at 225 lbs", "1 x 5 at 225 lbs", None),
            ("Row 5 x 5 60kg", "5 x 5 60kg", None),
            ("Bench 3x5 @ 75%", "3x5", Some("Weight: 75%")),
        ] {
            assert_eq!(
                exercise_in_line(line, false),
                Some((
                    line.split(' ').next().unwrap().to_string(),
                    prescription.to_string(),
                    note.map(str::to_string)
                )),
                "{line}"
            );
        }
        assert_eq!(
            split_weight("100 kg"),
            None,
            "a weight alone isn't a prescription"
        );
        let s = sheet(&[&["Day 1", ""], &["Bench", "3x5 @ 75%"]]);
        let rec = FallbackRecognizer.recognize(&s);
        let bench = rec
            .rows
            .iter()
            .find(|r| r.role == RowRole::Exercise)
            .unwrap();
        assert_eq!(bench.prescription_text.as_deref(), Some("3x5"));
        assert_eq!(bench.note.as_deref(), Some("Weight: 75%"));
        assert_eq!(
            column_order("Rest 90 sec between sets"),
            None,
            "a digit: not a header"
        );
        assert_eq!(
            exercise_in_line("Bench Press 3 6 - 12", false),
            Some(("Bench Press".into(), "3sets 6-12 reps".into(), None))
        );
    }

    #[test]
    fn reads_names_beside_prescriptions_sets_and_reps() {
        let s = sheet(&[
            &["My plan", "", ""],
            &["Monday", "", ""],
            &["Back squat", "3x5", ""],
            &["Bench press", "4", "8-10"],
            &["Tuesday", "", ""],
            &["Deadlift", "Top set", "1x5"],
            &["Stretch well", "", ""],
        ]);
        let rec = FallbackRecognizer.recognize(&s);
        assert_eq!(
            summary(&rec),
            [
                "note: My plan",
                "Monday | Back squat | 3x5",
                "Monday | Bench press | 4sets 8-10 reps",
                "Tuesday | Deadlift | 1x5",
                "note: Stretch well",
            ]
        );
        assert!(FallbackRecognizer.accepts(&s));
    }

    #[test]
    fn a_day_column_without_a_header_still_reads() {
        let s = sheet(&[&["Day 1", "Squat", "3", "12"], &["Day 2", "Row", "3", "10"]]);
        let rec = FallbackRecognizer.recognize(&s);
        assert_eq!(
            summary(&rec),
            [
                "Day 1 | Squat | 3sets 12 reps",
                "Day 2 | Row | 3sets 10 reps"
            ]
        );
    }

    #[test]
    fn set_ranges_and_text_between_are_kept() {
        let s = sheet(&[&["Bench Press", "Power", "2-4", "3-5"]]);
        let rec = FallbackRecognizer.recognize(&s);
        assert_eq!(summary(&rec), ["Day 1 | Bench Press | 2-4sets 3-5 reps"]);
        assert_eq!(rec.rows[0].note.as_deref(), Some("Power"));
    }

    #[test]
    fn a_sheet_without_exercises_is_not_accepted() {
        let s = sheet(&[&["Notes", "Drink water"], &["Week", "1"]]);
        assert!(!FallbackRecognizer.accepts(&s));
        assert_eq!(
            FallbackRecognizer.recognize(&s).rows.len(),
            2,
            "every row is still kept"
        );
    }

    #[test]
    fn a_heading_without_exercises_is_kept_as_a_note() {
        let s = sheet(&[
            &["Day 1"],
            &["Squat", "3x5"],
            &["Day 2 - OFF"],
            &["Day 3"],
            &["Row", "3x8"],
            &["Day 4"],
        ]);
        assert_eq!(
            summary(&FallbackRecognizer.recognize(&s)),
            [
                "Day 1 | Squat | 3x5",
                "note: Day 2 - OFF",
                "Day 3 | Row | 3x8",
                "note: Day 4"
            ]
        );
    }

    #[test]
    fn week_headings_name_the_days() {
        let s = sheet(&[
            &["Week 1"],
            &["Day 1"],
            &["Squat", "3x5"],
            &["Week 2"],
            &["Day 1"],
            &["Squat", "5x5"],
        ]);
        assert_eq!(
            summary(&FallbackRecognizer.recognize(&s)),
            [
                "Week 1 \u{00B7} Day 1 | Squat | 3x5",
                "Week 2 \u{00B7} Day 1 | Squat | 5x5"
            ]
        );
    }

    #[test]
    fn exercises_before_any_heading_go_in_day_1() {
        let s = sheet(&[&["Push-ups", "3 x 15"]]);
        assert_eq!(
            summary(&FallbackRecognizer.recognize(&s)),
            ["Day 1 | Push-ups | 3 x 15"]
        );
    }
}
