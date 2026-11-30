//! The fallback for layouts no recognizer accepts (Universal Import phase 2,
//! `docs/designs/universal_import_direction.md`).
//!
//! It reads the sheet line by line, seeding the editable review rows from the
//! file's cells: day headings start days, an exercise is a name beside a
//! prescription (`3x12`), beside two whole numbers read as sets and reps
//! (`Squat | 3 | 12`), or a packed cell (`Squats – 3 × 12`), and every other
//! row is kept as a note. Nothing is dropped, and nothing is guessed beyond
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
fn is_prescription(text: &str) -> bool {
    let Ok(p) = parse_prescription(text) else {
        return false;
    };
    !p.groups.is_empty()
        && p.groups.iter().all(|g| {
            g.count != Count::Open && !matches!(g.target, Target::Unparsed { .. } | Target::None)
        })
}

/// A whole number of sets or reps, from a number cell or plain digits.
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
    let t = cell.text.trim();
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
fn exercise_in(cells: &[&Cell]) -> Option<Found> {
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
        if let Some(j) = rest.iter().position(|c| is_prescription(&c.text)) {
            return Some(Found {
                name: cell.text.clone(),
                prescription: rest[j].text.clone(),
                note: between(j),
            });
        }
        // A name, then sets and reps: `Squat | 3 | 12`, `Squat | Power | 2-4 | 3-5`.
        for j in 0..rest.len().saturating_sub(1) {
            if let (Some(sets), Some(reps)) = (sets_text(rest[j]), reps_text(rest[j + 1])) {
                return Some(Found {
                    name: cell.text.clone(),
                    prescription: format!("{sets}sets {reps} reps"),
                    note: between(j),
                });
            }
        }
    }
    None
}

/// A set count or range, as text: `3`, `2-4` (at most 20 sets).
fn sets_text(cell: &Cell) -> Option<String> {
    reps_text(cell).filter(|t| {
        t.split('-')
            .all(|n| n.parse::<u32>().is_ok_and(|n| n <= 20))
    })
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
                    || matches!(split_line(&only.text), PackedLine::Exercise { .. }))
            {
                let mut any = false;
                for line in only.raw.lines().map(str::trim).filter(|l| !l.is_empty()) {
                    match split_line(line) {
                        PackedLine::Exercise { name, prescription } => {
                            rows.push(exercise_row(
                                row,
                                line.to_string(),
                                &day,
                                name,
                                prescription,
                            ));
                            unused_heading = None;
                            any = true;
                        }
                        PackedLine::Unsure { .. } | PackedLine::Note(_) => rows.push(note_row(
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

            if let Some(found) = exercise_in(body) {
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
