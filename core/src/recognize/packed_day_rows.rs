//! `PackedDayRowRecognizer`: one row per day, with all of a day's exercises
//! listed in one cell, one per line (Universal Import phase 1,
//! `docs/designs/import_phase1_packed_day_rows.md`).
//!
//! ```text
//! Day | Focus              | Exercises                         | Estimated Duration
//! 1   | Full Body Strength | Squats – 3 × 12⏎Push-ups – 3 × 10 | 30–45 min
//! ```
//!
//! It never overlaps [`super::header_table::HeaderTableRecognizer`]: that one
//! needs Sets and Reps columns, and this one refuses a sheet that has them.
//! Nothing in the sheet is dropped: lines without numbers and the other
//! columns become program notes, prefixed with their day.

use super::header_table::header_key;
use super::{ColumnInfo, ColumnRole, Recognition, RecognizedRow, Recognizer, RowRole};
use crate::grammar::parse_prescription;
use crate::grid::Sheet;
use crate::model::{Count, Target};
use crate::sheet_score::is_day_heading;

/// Reads one row per day, with the day's exercises listed in one cell, one
/// per line (`Squats – 3 × 12`). Import phase 1,
/// `docs/designs/import_phase1_packed_day_rows.md`.
pub struct PackedDayRowRecognizer;

/// How many non-empty rows from the top are searched for the header.
const HEADER_SEARCH_ROWS: usize = 10;

/// Share of packed lines with a digit that must split into a name and a
/// prescription the grammar reads, for the sheet to be accepted.
const MIN_PARSED_SHARE: f32 = 0.7;

/// Words in an exercise name that mean the duration may not be one bout
/// (`Intervals – 20 min`): such a line stays unsure instead of becoming one set.
const NOT_ONE_BOUT: [&str; 8] = [
    "interval", "round", "circuit", "emom", "amrap", "tabata", "hiit", "repeat",
];

/// Separators between the exercise name and its prescription, with their
/// spaces: a hyphen inside a word (`Push-ups`, `T-bar`) is never one.
const SEPARATORS: [&str; 4] = [" \u{2013} ", " \u{2014} ", " - ", ": "];

fn role_for_header(text: &str) -> ColumnRole {
    match header_key(text).as_str() {
        "day" | "session" | "workout" => ColumnRole::DayKey,
        "exercises" | "exercise list" | "workout plan" => ColumnRole::PackedExercises,
        "focus" | "title" | "theme" => ColumnRole::DayTitle,
        "estimated duration" | "duration" | "time" | "notes" => ColumnRole::Note,
        "exercise" => ColumnRole::Exercise,
        "sets" => ColumnRole::Sets,
        "rep target" | "reps" | "rep range" | "target reps" => ColumnRole::Reps,
        _ => ColumnRole::Ignored,
    }
}

/// The header row and its column roles, if the sheet has a day column and a
/// packed exercises column, and no Sets or Reps column.
pub fn find_header(sheet: &Sheet) -> Option<(u32, Vec<ColumnInfo>)> {
    for row in sheet.row_numbers().into_iter().take(HEADER_SEARCH_ROWS) {
        let columns: Vec<ColumnInfo> = sheet
            .row(row)
            .iter()
            .map(|c| ColumnInfo {
                col: c.col,
                role: role_for_header(&c.text),
                header: c.text.clone(),
            })
            .collect();
        let has = |r: ColumnRole| columns.iter().any(|c| c.role == r);
        if has(ColumnRole::DayKey)
            && has(ColumnRole::PackedExercises)
            && !has(ColumnRole::Sets)
            && !has(ColumnRole::Reps)
        {
            return Some((row, columns));
        }
    }
    None
}

/// One line of a packed cell, after splitting.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PackedLine {
    /// `Squats – 3 × 12`: a name and a prescription the grammar reads.
    Exercise {
        /// The exercise name.
        name: String,
        /// The prescription text, for the grammar.
        prescription: String,
    },
    /// A line with a digit that doesn't split or parse. It is kept as an
    /// exercise row, so the review screen shows it as unsure.
    Unsure {
        /// The text taken as the name.
        name: String,
        /// The rest of the line, possibly empty.
        prescription: String,
    },
    /// A line without any digit (`Rest`, `Light stretching if desired`).
    Note(String),
}

/// Splits one line at the last separator whose right side parses as a
/// prescription.
pub fn split_line(line: &str) -> PackedLine {
    let line = line.trim();
    if !line.chars().any(|c| c.is_ascii_digit()) {
        return PackedLine::Note(line.to_string());
    }
    let mut cuts: Vec<(usize, usize)> = SEPARATORS
        .iter()
        .flat_map(|sep| line.match_indices(sep).map(|(i, s)| (i, s.len())))
        .collect();
    cuts.sort_by_key(|a| std::cmp::Reverse(a.0));
    for &(at, len) in &cuts {
        let name = line[..at].trim();
        let prescription = line[at + len..].trim();
        if !name.is_empty() && parse_prescription(prescription).is_ok() {
            return PackedLine::Exercise {
                name: name.to_string(),
                prescription: prescription.to_string(),
            };
        }
    }
    match cuts.first() {
        Some(&(at, len)) if !line[..at].trim().is_empty() => PackedLine::Unsure {
            name: line[..at].trim().to_string(),
            prescription: line[at + len..].trim().to_string(),
        },
        _ => PackedLine::Unsure {
            name: line.to_string(),
            prescription: String::new(),
        },
    }
}

/// `Brisk walking – 20 min` is one continuous bout: the author's rule
/// (2026-11-28) imports it as 1 set. It applies only when the prescription is
/// a single duration (or duration range) with no set count, reps, per-side or
/// technique, and the name doesn't suggest intervals or rounds. Anything
/// else is left as written, and an open count stays unsure for review.
/// Returns the prescription text to use, `1 set ...`, when the rule applies.
pub fn one_bout_prescription(name: &str, prescription: &str) -> Option<String> {
    let parsed = parse_prescription(prescription).ok()?;
    let [group] = parsed.groups.as_slice() else {
        return None;
    };
    let plain_duration = group.count == Count::Open
        && matches!(group.target, Target::Seconds(_))
        && !group.per_side
        && group.technique.is_none()
        && group.intensity.is_none();
    let lower = name.to_lowercase();
    if !plain_duration || NOT_ONE_BOUT.iter().any(|w| lower.contains(w)) {
        return None;
    }
    Some(format!("1 set {prescription}"))
}

/// The lines of a packed cell, from its raw text (normalization would have
/// joined them).
fn lines_of(raw: &str) -> Vec<&str> {
    raw.split(['\n', '\r'])
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .collect()
}

/// `1` + `Full Body Strength` -> `Day 1 · Full Body Strength`.
fn day_label(key: &str, title: Option<&str>) -> String {
    // A bare number becomes `Day N`; `Monday` or `Day 3` is kept as written.
    let base = if !key.is_empty() && key.chars().all(|c| c.is_ascii_digit()) && !is_day_heading(key)
    {
        format!("Day {key}")
    } else {
        key.to_string()
    };
    match title {
        Some(t) if !t.is_empty() => format!("{base} \u{00B7} {t}"),
        _ => base,
    }
}

fn note_row(row: u32, text: String) -> RecognizedRow {
    let mut r = RecognizedRow::new(row, RowRole::ProgramNote, text.clone());
    r.text = Some(text);
    r
}

impl Recognizer for PackedDayRowRecognizer {
    fn name(&self) -> &str {
        "packed_day_rows"
    }

    fn accepts(&self, sheet: &Sheet) -> bool {
        let Some((header_row, columns)) = find_header(sheet) else {
            return false;
        };
        let packed: Vec<u32> = columns
            .iter()
            .filter(|c| c.role == ColumnRole::PackedExercises)
            .map(|c| c.col)
            .collect();
        let mut with_digit = 0usize;
        let mut parsed = 0usize;
        for row in sheet.row_numbers().into_iter().filter(|&r| r > header_row) {
            for &col in &packed {
                let Some(cell) = sheet.get(row, col) else {
                    continue;
                };
                for line in lines_of(&cell.raw) {
                    match split_line(line) {
                        PackedLine::Note(_) => {}
                        PackedLine::Exercise { .. } => {
                            with_digit += 1;
                            parsed += 1;
                        }
                        PackedLine::Unsure { .. } => with_digit += 1,
                    }
                }
            }
        }
        with_digit > 0 && parsed as f32 / with_digit as f32 >= MIN_PARSED_SHARE
    }

    fn recognize(&self, sheet: &Sheet) -> Recognition {
        let Some((header_row, columns)) = find_header(sheet) else {
            return Recognition {
                recognizer: self.name().into(),
                columns: Vec::new(),
                rows: Vec::new(),
                confidence: 0.0,
            };
        };
        let col_of = |role: ColumnRole| columns.iter().find(|c| c.role == role).map(|c| c.col);
        let day_col = col_of(ColumnRole::DayKey);
        let title_col = col_of(ColumnRole::DayTitle);
        let packed_col = col_of(ColumnRole::PackedExercises);
        // Every other column with a header keeps its text as a day note.
        let extra_cols: Vec<&ColumnInfo> = columns
            .iter()
            .filter(|c| {
                Some(c.col) != day_col && Some(c.col) != title_col && Some(c.col) != packed_col
            })
            .collect();

        let mut rows = Vec::new();
        let mut understood = 0usize;
        let mut total = 0usize;
        let mut seen_banner = false;

        for row in sheet.row_numbers() {
            let cells = sheet.row(row);
            let raw = cells
                .iter()
                .map(|c| c.raw.as_str())
                .collect::<Vec<_>>()
                .join(" | ");
            total += 1;

            if row < header_row {
                let role = if seen_banner {
                    RowRole::ProgramNote
                } else {
                    RowRole::Banner
                };
                seen_banner = true;
                let mut r = RecognizedRow::new(row, role, raw);
                r.text = Some(
                    cells
                        .iter()
                        .map(|c| c.text.as_str())
                        .collect::<Vec<_>>()
                        .join(" "),
                );
                rows.push(r);
                understood += 1;
                continue;
            }
            if row == header_row {
                rows.push(RecognizedRow::new(row, RowRole::Header, raw));
                understood += 1;
                continue;
            }

            let text_of = |col: Option<u32>| {
                col.and_then(|c| sheet.get(row, c))
                    .map(|c| c.text.clone())
                    .filter(|t| !t.is_empty())
            };
            let packed_raw = packed_col
                .and_then(|c| sheet.get(row, c))
                .map(|c| c.raw.clone())
                .unwrap_or_default();
            let lines = lines_of(&packed_raw);
            let Some(key) = text_of(day_col) else {
                // No day on this row: keep whatever it holds as a note.
                if !raw.trim().is_empty() {
                    rows.push(note_row(
                        row,
                        cells
                            .iter()
                            .map(|c| c.text.as_str())
                            .collect::<Vec<_>>()
                            .join(" \u{00B7} "),
                    ));
                    understood += 1;
                }
                continue;
            };
            let label = day_label(&key, text_of(title_col).as_deref());
            let split: Vec<PackedLine> = lines.iter().map(|l| split_line(l)).collect();
            let has_exercise = split.iter().any(|l| !matches!(l, PackedLine::Note(_)));
            let extras: Vec<String> = extra_cols
                .iter()
                .filter_map(|c| text_of(Some(c.col)).map(|t| format!("{}: {t}", c.header)))
                .collect();

            if !has_exercise {
                // A rest day: no exercise lines. It is kept as one note, not as
                // an empty day the rotation would offer as a workout.
                let mut parts: Vec<String> = split
                    .iter()
                    .filter_map(|l| match l {
                        PackedLine::Note(t) => Some(t.clone()),
                        _ => None,
                    })
                    .collect();
                parts.extend(extras);
                let text = if parts.is_empty() {
                    label
                } else {
                    format!("{label}: {}", parts.join("; "))
                };
                rows.push(note_row(row, text));
                understood += 1;
                continue;
            }

            for line in &split {
                match line {
                    PackedLine::Exercise { name, prescription }
                    | PackedLine::Unsure { name, prescription } => {
                        let line_raw = if prescription.is_empty() {
                            name.clone()
                        } else {
                            format!("{name} \u{2013} {prescription}")
                        };
                        let mut r = RecognizedRow::new(row, RowRole::Exercise, line_raw);
                        r.day_label = Some(label.clone());
                        r.exercise_text = Some(name.clone());
                        r.exercise_col = packed_col;
                        if !prescription.is_empty() {
                            r.prescription_text = Some(
                                one_bout_prescription(name, prescription)
                                    .unwrap_or_else(|| prescription.clone()),
                            );
                        }
                        if matches!(line, PackedLine::Unsure { .. }) {
                            r.warnings.push(format!(
                                "couldn't split '{name}' into an exercise and a prescription; check it"
                            ));
                        }
                        rows.push(r);
                    }
                    PackedLine::Note(t) => {
                        rows.push(note_row(row, format!("{label} \u{00B7} {t}")))
                    }
                }
            }
            for extra in extras {
                rows.push(note_row(row, format!("{label} \u{00B7} {extra}")));
            }
            understood += 1;
        }

        Recognition {
            recognizer: self.name().into(),
            columns,
            rows,
            confidence: if total == 0 {
                0.0
            } else {
                understood as f32 / total as f32
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ex(name: &str, prescription: &str) -> PackedLine {
        PackedLine::Exercise {
            name: name.into(),
            prescription: prescription.into(),
        }
    }

    #[test]
    fn splits_at_the_last_spaced_separator_that_parses() {
        assert_eq!(
            split_line("Squats \u{2013} 3 \u{00D7} 12"),
            ex("Squats", "3 \u{00D7} 12")
        );
        assert_eq!(
            split_line("Push-ups \u{2013} 3 \u{00D7} 10"),
            ex("Push-ups", "3 \u{00D7} 10")
        );
        assert_eq!(
            split_line("Plank \u{2013} 3 \u{00D7} 30 sec"),
            ex("Plank", "3 \u{00D7} 30 sec")
        );
        assert_eq!(
            split_line("Brisk walking \u{2013} 20 min"),
            ex("Brisk walking", "20 min")
        );
        assert_eq!(
            split_line("Walking \u{2013} 15\u{2013}20 min"),
            ex("Walking", "15\u{2013}20 min")
        );
        assert_eq!(
            split_line("Lunges \u{2013} 3 \u{00D7} 10 each leg"),
            ex("Lunges", "3 \u{00D7} 10 each leg")
        );
        assert_eq!(split_line("T-bar row - 3 x 8"), ex("T-bar row", "3 x 8"));
        assert_eq!(split_line("Leg press: 3 x 12"), ex("Leg press", "3 x 12"));
    }

    #[test]
    fn names_with_numbers_or_dashes_stay_whole() {
        assert_eq!(
            split_line("21s \u{2013} 3 \u{00D7} 21"),
            ex("21s", "3 \u{00D7} 21")
        );
        assert_eq!(
            split_line("3-way raise \u{2013} 2 \u{00D7} 12"),
            ex("3-way raise", "2 \u{00D7} 12")
        );
        // The name's own spaced dash isn't taken, because its right side
        // doesn't parse; the last one does.
        assert_eq!(
            split_line("Leg press - wide stance \u{2013} 3 \u{00D7} 10"),
            ex("Leg press - wide stance", "3 \u{00D7} 10")
        );
    }

    #[test]
    fn lines_without_digits_are_notes() {
        assert_eq!(split_line("Rest"), PackedLine::Note("Rest".into()));
        assert_eq!(
            split_line("Light stretching if desired"),
            PackedLine::Note("Light stretching if desired".into())
        );
    }

    #[test]
    fn unreadable_lines_are_kept_as_unsure() {
        assert_eq!(
            split_line("Burpees \u{2013} as many as you can in 5"),
            PackedLine::Unsure {
                name: "Burpees".into(),
                prescription: "as many as you can in 5".into()
            }
        );
        assert_eq!(
            split_line("Do 50 burpees"),
            PackedLine::Unsure {
                name: "Do 50 burpees".into(),
                prescription: String::new()
            }
        );
    }

    #[test]
    fn one_continuous_bout_becomes_one_set() {
        let one = |n: &str, p: &str| one_bout_prescription(n, p);
        assert_eq!(
            one("Brisk walking", "20 min").as_deref(),
            Some("1 set 20 min")
        );
        assert_eq!(
            one("Walking", "15\u{2013}20 min").as_deref(),
            Some("1 set 15\u{2013}20 min")
        );
        assert_eq!(one("Wall sit", "45 sec").as_deref(), Some("1 set 45 sec"));
        // Explicit sets or rounds are kept as written.
        assert_eq!(one("Plank", "3 \u{00D7} 30 sec"), None);
        assert_eq!(one("Rowing", "4 x 5 min"), None);
        // Not a pure duration.
        assert_eq!(one("Squats", "3 \u{00D7} 12"), None);
        assert_eq!(one("Push-ups", "10-12 reps"), None);
        // Ambiguous wording stays unsure.
        assert_eq!(one("Intervals", "20 min"), None);
        assert_eq!(one("HIIT circuit", "15 min"), None);
        assert_eq!(one("EMOM burpees", "10 min"), None);
    }

    #[test]
    fn day_labels() {
        assert_eq!(
            day_label("1", Some("Full Body Strength")),
            "Day 1 \u{00B7} Full Body Strength"
        );
        assert_eq!(day_label("Monday", None), "Monday");
        assert_eq!(day_label("Day 3", Some("Legs")), "Day 3 \u{00B7} Legs");
    }
}
