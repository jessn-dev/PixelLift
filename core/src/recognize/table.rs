//! Shared parts of the recognizers that read a table with a header row:
//! [`super::header_table::HeaderTableRecognizer`] and
//! [`super::packed_day_rows::PackedDayRowRecognizer`].
//!
//! Both search the first rows for a header, keep the rows above it as a
//! banner and program notes, and report the share of rows they understood.

use super::{ColumnInfo, ColumnRole, Recognition, RecognizedRow, RowRole};
use crate::grid::{Cell, Sheet};

/// How many non-empty rows from the top are searched for the header.
const HEADER_SEARCH_ROWS: usize = 10;

/// A header cell's text as a lookup key: trimmed, without a trailing `:`,
/// in lower case (`" Reps: "` becomes `"reps"`).
pub(crate) fn header_key(text: &str) -> String {
    text.trim()
        .trim_end_matches(':')
        .trim()
        .to_ascii_lowercase()
}

/// The first of the top [`HEADER_SEARCH_ROWS`] rows whose columns, named by
/// `role_for`, satisfy `accept`, with those columns.
pub(crate) fn scan_header(
    sheet: &Sheet,
    role_for: fn(&str) -> ColumnRole,
    accept: impl Fn(&[ColumnInfo]) -> bool,
) -> Option<(u32, Vec<ColumnInfo>)> {
    sheet
        .row_numbers()
        .into_iter()
        .take(HEADER_SEARCH_ROWS)
        .find_map(|row| {
            let columns: Vec<ColumnInfo> = sheet
                .row(row)
                .iter()
                .map(|c| ColumnInfo {
                    col: c.col,
                    role: role_for(&c.text),
                    header: c.text.clone(),
                })
                .collect();
            accept(&columns).then_some((row, columns))
        })
}

/// True if `columns` has a column with `role`.
pub(crate) fn has_role(columns: &[ColumnInfo], role: ColumnRole) -> bool {
    columns.iter().any(|c| c.role == role)
}

/// The first column with `role`.
pub(crate) fn col_of(columns: &[ColumnInfo], role: ColumnRole) -> Option<u32> {
    columns.iter().find(|c| c.role == role).map(|c| c.col)
}

/// The normalized text of the cell at `row` and `col`, if it isn't empty.
pub(crate) fn cell_text(sheet: &Sheet, row: u32, col: Option<u32>) -> Option<String> {
    col.and_then(|c| sheet.get(row, c))
        .map(|c| c.text.clone())
        .filter(|t| !t.is_empty())
}

/// The texts of `cells` joined with `sep`.
pub(crate) fn join_text(cells: &[Cell], sep: &str) -> String {
    cells
        .iter()
        .map(|c| c.text.as_str())
        .collect::<Vec<_>>()
        .join(sep)
}

/// What a recognizer returns when the sheet has no header it reads.
pub(crate) fn empty_recognition(recognizer: &str) -> Recognition {
    Recognition {
        recognizer: recognizer.into(),
        columns: Vec::new(),
        rows: Vec::new(),
        confidence: 0.0,
    }
}

/// The rows of a table recognition as they are read, with the counts for
/// [`Recognition::confidence`].
#[derive(Default)]
pub(crate) struct TableRows {
    rows: Vec<RecognizedRow>,
    understood: usize,
    total: usize,
    seen_banner: bool,
}

impl TableRows {
    /// Counts `row` and returns its raw text (cells joined with `" | "`)
    /// when it is below the header. A row above the header becomes the
    /// banner (the first) or a program note; the header row becomes
    /// [`RowRole::Header`]. Both count as understood, and `None` is returned.
    pub(crate) fn begin(&mut self, row: u32, header_row: u32, cells: &[Cell]) -> Option<String> {
        let raw = cells
            .iter()
            .map(|c| c.raw.as_str())
            .collect::<Vec<_>>()
            .join(" | ");
        self.total += 1;
        if row < header_row {
            let role = if self.seen_banner {
                RowRole::ProgramNote
            } else {
                RowRole::Banner
            };
            self.seen_banner = true;
            let mut r = RecognizedRow::new(row, role, raw);
            r.text = Some(join_text(cells, " "));
            self.push(r);
            self.understood();
            return None;
        }
        if row == header_row {
            self.push(RecognizedRow::new(row, RowRole::Header, raw));
            self.understood();
            return None;
        }
        Some(raw)
    }

    /// Adds a recognized row.
    pub(crate) fn push(&mut self, row: RecognizedRow) {
        self.rows.push(row);
    }

    /// Counts the current sheet row as understood.
    pub(crate) fn understood(&mut self) {
        self.understood += 1;
    }

    /// The recognition, with the share of understood rows as its confidence.
    pub(crate) fn finish(self, recognizer: &str, columns: Vec<ColumnInfo>) -> Recognition {
        Recognition {
            recognizer: recognizer.into(),
            columns,
            rows: self.rows,
            confidence: if self.total == 0 {
                0.0
            } else {
                self.understood as f32 / self.total as f32
            },
        }
    }
}
