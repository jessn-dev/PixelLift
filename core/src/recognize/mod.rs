//! The recognizer interface (design entry #15, round 2 amendment A1).
//!
//! A recognizer decides what each row and column of a sheet means. It does not
//! parse prescriptions; the assembler runs the grammar on the texts it returns.

pub mod header_table;
pub mod packed_day_rows;

use serde::{Deserialize, Serialize};

use crate::grid::Sheet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RowRole {
    Blank,
    DayHeading,
    ProgramNote,
    SectionLabel,
    Banner,
    Title,
    Exercise,
    Header,
    Noise,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ColumnRole {
    Exercise,
    Prescription,
    /// Header-table layouts keep sets and reps in separate columns.
    Sets,
    Reps,
    /// The column whose value names the day on every row (A1).
    DayKey,
    /// Free text kept as the slot's note (A1, "Starting guidance").
    Note,
    /// One cell listing a day's exercises, one per line (import phase 1).
    PackedExercises,
    /// The day's title, such as "Full Body Strength" (import phase 1).
    DayTitle,
    Ignored,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ColumnInfo {
    pub col: u32,
    pub role: ColumnRole,
    pub header: String,
}

/// One recognized row, with the texts the assembler needs.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RecognizedRow {
    pub row: u32,
    pub role: RowRole,
    /// Every non-empty cell of the row, joined with ` | `.
    pub raw: String,
    /// For notes, banners, titles, headings and section labels: their text.
    pub text: Option<String>,
    /// For exercise rows in a day-column layout: the day label.
    pub day_label: Option<String>,
    pub exercise_text: Option<String>,
    pub exercise_col: Option<u32>,
    pub prescription_text: Option<String>,
    pub note: Option<String>,
    /// Problems the recognizer saw in this row (for example a date in the
    /// reps column), reported as warnings.
    pub warnings: Vec<String>,
}

impl RecognizedRow {
    pub fn new(row: u32, role: RowRole, raw: String) -> Self {
        RecognizedRow {
            row,
            role,
            raw,
            text: None,
            day_label: None,
            exercise_text: None,
            exercise_col: None,
            prescription_text: None,
            note: None,
            warnings: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Recognition {
    pub recognizer: String,
    pub columns: Vec<ColumnInfo>,
    pub rows: Vec<RecognizedRow>,
    /// Share of non-blank rows that got a role other than `Noise`.
    pub confidence: f32,
}

pub trait Recognizer {
    fn name(&self) -> &str;
    /// True if this recognizer understands the sheet's layout.
    fn accepts(&self, sheet: &Sheet) -> bool;
    fn recognize(&self, sheet: &Sheet) -> Recognition;
}

/// The recognizers, in the order they are tried; the first that accepts a
/// sheet wins. Their accept rules never overlap (a test checks every
/// fixture). More layout families are added per
/// `docs/designs/universal_import_direction.md`.
pub fn registry() -> Vec<Box<dyn Recognizer>> {
    vec![
        Box::new(header_table::HeaderTableRecognizer),
        Box::new(packed_day_rows::PackedDayRowRecognizer),
    ]
}
