//! The recognizer interface (design entry #15, round 2 amendment A1).
//!
//! A recognizer decides what each row and column of a sheet means. It does not
//! parse prescriptions; the assembler runs the grammar on the texts it returns.

pub mod fallback;
pub mod header_table;
pub mod packed_day_rows;
mod table;

use serde::{Deserialize, Serialize};

use crate::grid::Sheet;

/// What a row of a sheet means.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RowRole {
    /// No cells.
    Blank,
    /// Starts a day ("Day 1", "Monday").
    DayHeading,
    /// A note for the whole program.
    ProgramNote,
    /// A label inside a day ("Warm-up").
    SectionLabel,
    /// A banner or decorative heading.
    Banner,
    /// The program's title.
    Title,
    /// An exercise with its prescription.
    Exercise,
    /// A table's header row.
    Header,
    /// Nothing the importer understands; reported, not dropped.
    Noise,
}

/// What a column of a sheet means.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ColumnRole {
    /// Exercise names.
    Exercise,
    /// A full prescription ("3x12").
    Prescription,
    /// Header-table layouts keep sets and reps in separate columns.
    Sets,
    /// Reps per set, beside a Sets column.
    Reps,
    /// The column whose value names the day on every row (A1).
    DayKey,
    /// Free text kept as the slot's note (A1, "Starting guidance").
    Note,
    /// One cell listing a day's exercises, one per line (import phase 1).
    PackedExercises,
    /// The day's title, such as "Full Body Strength" (import phase 1).
    DayTitle,
    /// Not used.
    Ignored,
}

/// One column the recognizer understood.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ColumnInfo {
    /// The 1-based column.
    pub col: u32,
    /// What it holds.
    pub role: ColumnRole,
    /// Its header text.
    pub header: String,
}

/// One recognized row, with the texts the assembler needs.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RecognizedRow {
    /// The 1-based row.
    pub row: u32,
    /// What the row means.
    pub role: RowRole,
    /// Every non-empty cell of the row, joined with ` | `.
    pub raw: String,
    /// For notes, banners, titles, headings and section labels: their text.
    pub text: Option<String>,
    /// For exercise rows in a day-column layout: the day label.
    pub day_label: Option<String>,
    /// For exercise rows: the exercise text.
    pub exercise_text: Option<String>,
    /// For exercise rows: the column the exercise came from.
    pub exercise_col: Option<u32>,
    /// For exercise rows: the prescription text.
    pub prescription_text: Option<String>,
    /// Text kept as the slot's note.
    pub note: Option<String>,
    /// Problems the recognizer saw in this row (for example a date in the
    /// reps column), reported as warnings.
    pub warnings: Vec<String>,
}

impl RecognizedRow {
    /// A row with only its number, role and raw text; the rest is empty.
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

/// What a recognizer made of one sheet.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Recognition {
    /// The recognizer's name.
    pub recognizer: String,
    /// The columns it understood.
    pub columns: Vec<ColumnInfo>,
    /// Every row, with its role.
    pub rows: Vec<RecognizedRow>,
    /// Share of non-blank rows that got a role other than `Noise`.
    pub confidence: f32,
}

/// Decides what each row and column of a sheet means. Recognizers don't
/// parse prescriptions; [`crate::assemble`] does.
pub trait Recognizer {
    /// A short, stable name, stored in the draft (for example "header_table").
    fn name(&self) -> &str;
    /// True if this recognizer understands the sheet's layout.
    fn accepts(&self, sheet: &Sheet) -> bool;
    /// Reads the sheet. Called only after [`Recognizer::accepts`] returned true.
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
