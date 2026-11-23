//! A neutral grid of non-empty cells, independent of the file format
//! (design entry #12).

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Workbook {
    pub sheets: Vec<Sheet>,
}

impl Workbook {
    pub fn sheet(&self, name: &str) -> Option<&Sheet> {
        self.sheets.iter().find(|s| s.name == name)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Sheet {
    pub name: String,
    /// Non-empty cells, sorted by row, then column.
    pub cells: Vec<Cell>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CellKind {
    Text,
    Number,
    DateIso,
    DurationIso,
    Bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Cell {
    /// 1-based row number, as shown in a spreadsheet app.
    pub row: u32,
    /// 1-based column number (A = 1).
    pub col: u32,
    /// The cell text as read from the file.
    pub raw: String,
    /// `raw` after [`normalize_text`].
    pub text: String,
    pub kind: CellKind,
}

impl Sheet {
    pub fn new(name: impl Into<String>, mut cells: Vec<Cell>) -> Self {
        cells.sort_by_key(|c| (c.row, c.col));
        Sheet {
            name: name.into(),
            cells,
        }
    }

    pub fn get(&self, row: u32, col: u32) -> Option<&Cell> {
        self.cells
            .binary_search_by_key(&(row, col), |c| (c.row, c.col))
            .ok()
            .map(|i| &self.cells[i])
    }

    /// Row numbers that hold at least one cell, in order.
    pub fn row_numbers(&self) -> Vec<u32> {
        let mut rows: Vec<u32> = self.cells.iter().map(|c| c.row).collect();
        rows.dedup();
        rows
    }

    /// The cells of one row, in column order.
    pub fn row(&self, row: u32) -> &[Cell] {
        let start = self.cells.partition_point(|c| c.row < row);
        let end = self.cells.partition_point(|c| c.row <= row);
        &self.cells[start..end]
    }
}

/// Normalizes cell text so the grammar sees one spelling:
/// non-breaking spaces become spaces; en dashes, em dashes and minus signs
/// become `-`; line breaks become spaces; runs of spaces collapse; trimmed.
pub fn normalize_text(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let mut last_space = true; // also trims leading spaces
    for ch in raw.chars() {
        let mapped = match ch {
            '\u{00A0}' | '\u{2007}' | '\u{202F}' | '\t' | '\r' | '\n' => ' ',
            '\u{2013}' | '\u{2014}' | '\u{2212}' | '\u{2012}' => '-',
            other => other,
        };
        if mapped == ' ' {
            if !last_space {
                out.push(' ');
            }
            last_space = true;
        } else {
            out.push(mapped);
            last_space = false;
        }
    }
    if out.ends_with(' ') {
        out.pop();
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_maps_dashes_spaces_and_breaks() {
        assert_eq!(normalize_text("  5\u{2013}8 "), "5-8");
        assert_eq!(normalize_text("a\u{00A0}\u{00A0}b\nc"), "a b c");
        assert_eq!(normalize_text("x \u{2014} y"), "x - y");
        assert_eq!(normalize_text(""), "");
    }
}
