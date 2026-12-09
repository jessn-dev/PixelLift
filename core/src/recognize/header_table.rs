//! `HeaderTableRecognizer`: one table with a header row and a day column on
//! every row, like the author's personal `.xlsx` (round 2 amendment A1).
//!
//! LiftVault files differ structurally: each day is a heading row followed by
//! its own table, with no day column. They never match.

use super::table::{
    TableRows, cell_text, col_of, empty_recognition, has_role, header_key, scan_header,
};
use super::{ColumnInfo, ColumnRole, Recognition, RecognizedRow, Recognizer, RowRole};
use crate::grid::{CellKind, Sheet};

/// Reads a table with a header row (Exercise, Sets, Reps, and optionally
/// Day and Note columns) and one exercise per row.
pub struct HeaderTableRecognizer;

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
    let (row, columns) = scan_header(sheet, role_for_header, |columns| {
        [
            ColumnRole::DayKey,
            ColumnRole::Exercise,
            ColumnRole::Sets,
            ColumnRole::Reps,
        ]
        .into_iter()
        .all(|r| has_role(columns, r))
    })?;
    // A sheet with a Date column, or dates in its first data column, is a
    // log of past sessions, not a plan.
    let cells = sheet.row(row);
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
    Some((row, columns))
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
            return empty_recognition(self.name());
        };
        let day_col = col_of(&columns, ColumnRole::DayKey);
        let ex_col = col_of(&columns, ColumnRole::Exercise);
        let sets_col = col_of(&columns, ColumnRole::Sets);
        let reps_col = col_of(&columns, ColumnRole::Reps);
        let note_col = col_of(&columns, ColumnRole::Note);

        let mut table = TableRows::default();
        let mut current_day: Option<String> = None;

        for row in sheet.row_numbers() {
            let Some(raw) = table.begin(row, header_row, sheet.row(row)) else {
                continue;
            };
            let get = |col: Option<u32>| cell_text(sheet, row, col);
            let Some(exercise) = get(ex_col) else {
                table.push(RecognizedRow::new(row, RowRole::Noise, raw));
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
            table.push(r);
            table.understood();
        }

        table.finish(self.name(), columns)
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
