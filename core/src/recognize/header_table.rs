//! `HeaderTableRecognizer`: one table with a header row and a day column on
//! every row, like the author's personal `.xlsx` (round 2 amendment A1).
//!
//! LiftVault files differ structurally: each day is a heading row followed by
//! its own table, with no day column. They never match.

use super::{ColumnInfo, ColumnRole, Recognition, RecognizedRow, Recognizer, RowRole};
use crate::grid::{CellKind, Sheet};

/// Reads a table with a header row (Exercise, Sets, Reps, and optionally
/// Day and Note columns) and one exercise per row.
pub struct HeaderTableRecognizer;

/// How many non-empty rows from the top are searched for the header.
const HEADER_SEARCH_ROWS: usize = 10;

pub(crate) fn header_key(text: &str) -> String {
    text.trim()
        .trim_end_matches(':')
        .trim()
        .to_ascii_lowercase()
}

fn role_for_header(text: &str) -> ColumnRole {
    match header_key(text).as_str() {
        "session" | "day" | "workout" => ColumnRole::DayKey,
        "exercise" => ColumnRole::Exercise,
        "sets" => ColumnRole::Sets,
        "rep target" | "reps" | "rep range" | "target reps" => ColumnRole::Reps,
        "starting guidance" | "guidance" | "notes" | "cue" => ColumnRole::Note,
        _ => ColumnRole::Ignored,
    }
}

/// The header row and its column roles, if the sheet has a personal table
/// header and is not a log.
pub fn find_header(sheet: &Sheet) -> Option<(u32, Vec<ColumnInfo>)> {
    for row in sheet.row_numbers().into_iter().take(HEADER_SEARCH_ROWS) {
        let cells = sheet.row(row);
        let columns: Vec<ColumnInfo> = cells
            .iter()
            .map(|c| ColumnInfo {
                col: c.col,
                role: role_for_header(&c.text),
                header: c.text.clone(),
            })
            .collect();
        let has = |r: ColumnRole| columns.iter().any(|c| c.role == r);
        if !(has(ColumnRole::DayKey)
            && has(ColumnRole::Exercise)
            && has(ColumnRole::Sets)
            && has(ColumnRole::Reps))
        {
            continue;
        }
        // A sheet with a Date column, or dates in its first data column, is a
        // log of past sessions, not a plan.
        if cells.iter().any(|c| header_key(&c.text) == "date") {
            return None;
        }
        let first_col = cells.first().map(|c| c.col)?;
        let dated = sheet
            .cells
            .iter()
            .filter(|c| c.row > row && c.col == first_col)
            .take(5)
            .any(|c| c.kind == CellKind::DateIso);
        if dated {
            return None;
        }
        return Some((row, columns));
    }
    None
}

/// True if the reps text already names its unit (`60 sec`, `12 reps`).
fn has_unit_word(reps: &str) -> bool {
    reps.chars().any(|c| c.is_ascii_alphabetic())
}

/// Joins the Sets and Reps cells into text the grammar reads:
/// `3` + `5-8` -> `3sets 5-8 reps`, `2` + `60 sec` -> `2sets 60 sec`.
pub fn compose_prescription(sets: Option<&str>, reps: Option<&str>) -> Option<String> {
    let reps = reps.map(|r| {
        if has_unit_word(r) {
            r.to_string()
        } else {
            format!("{r} reps")
        }
    });
    match (sets, reps) {
        (Some(s), Some(r)) => Some(format!("{s}sets {r}")),
        (Some(s), None) => Some(format!("{s}sets")),
        (None, Some(r)) => Some(r),
        (None, None) => None,
    }
}

impl Recognizer for HeaderTableRecognizer {
    fn name(&self) -> &str {
        "header_table"
    }

    fn accepts(&self, sheet: &Sheet) -> bool {
        find_header(sheet).is_some()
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
        let ex_col = col_of(ColumnRole::Exercise);
        let sets_col = col_of(ColumnRole::Sets);
        let reps_col = col_of(ColumnRole::Reps);
        let note_col = col_of(ColumnRole::Note);

        let mut rows = Vec::new();
        let mut seen_banner = false;
        let mut current_day: Option<String> = None;
        let mut understood = 0usize;
        let mut total = 0usize;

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
                let mut r = RecognizedRow::new(row, role, raw.clone());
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

            let get = |col: Option<u32>| {
                col.and_then(|c| sheet.get(row, c))
                    .map(|c| c.text.clone())
                    .filter(|t| !t.is_empty())
            };
            let Some(exercise) = get(ex_col) else {
                rows.push(RecognizedRow::new(row, RowRole::Noise, raw));
                continue;
            };
            if let Some(day) = get(day_col) {
                current_day = Some(day);
            }
            let mut r = RecognizedRow::new(row, RowRole::Exercise, raw);
            r.day_label = current_day.clone();
            r.exercise_text = Some(exercise);
            r.exercise_col = ex_col;
            if let Some(rc) = reps_col.and_then(|c| sheet.get(row, c))
                && rc.kind == CellKind::DateIso
            {
                r.warnings.push(format!(
                    "the reps cell holds a date ('{}'); check the range",
                    rc.raw
                ));
            }
            r.prescription_text =
                compose_prescription(get(sets_col).as_deref(), get(reps_col).as_deref());
            r.note = get(note_col);
            rows.push(r);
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

    #[test]
    fn compose_examples() {
        assert_eq!(
            compose_prescription(Some("3"), Some("5-8")).unwrap(),
            "3sets 5-8 reps"
        );
        assert_eq!(
            compose_prescription(Some("2"), Some("60 sec")).unwrap(),
            "2sets 60 sec"
        );
        assert_eq!(
            compose_prescription(None, Some("10-12")).unwrap(),
            "10-12 reps"
        );
        assert_eq!(compose_prescription(Some("3"), None).unwrap(), "3sets");
        assert_eq!(compose_prescription(None, None), None);
    }
}
