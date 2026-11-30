//! Text as a one-sheet workbook (import phases 4-6): text from a PDF, a
//! photo, a web page or pasted by the lifter. The app extracts the text on
//! the device; this turns it into the same cell grid a spreadsheet gives.

use crate::error::{CoreError, CoreResult};
use crate::grid::{Cell, CellKind, Sheet, Workbook, normalize_text};

/// The most text accepted, in bytes: far more than any program.
pub const MAX_TEXT_BYTES: usize = 1024 * 1024;

/// Splits one line into columns: on tabs, on ` | `, or on gaps of two or
/// more spaces (how PDF and recognized text show table columns).
pub fn columns(line: &str) -> Vec<String> {
    let parts: Vec<String> = if line.contains('\t') {
        line.split('\t').map(str::to_string).collect()
    } else if line.contains(" | ") {
        line.split(" | ").map(str::to_string).collect()
    } else {
        let mut out = Vec::new();
        let mut current = String::new();
        let mut spaces = 0;
        for c in line.chars() {
            if c == ' ' {
                spaces += 1;
                continue;
            }
            if spaces >= 2 && !current.is_empty() {
                out.push(std::mem::take(&mut current));
            } else if spaces == 1 && !current.is_empty() {
                current.push(' ');
            }
            spaces = 0;
            current.push(c);
        }
        out.push(current);
        out
    };
    parts
        .into_iter()
        .map(|p| p.trim().to_string())
        .filter(|p| !p.is_empty())
        .collect()
}

/// The text as a workbook with one sheet named "Text": one row per line.
///
/// # Errors
///
/// [`CoreError::TooLarge`] over [`MAX_TEXT_BYTES`], or
/// [`CoreError::NoProgramFound`] for text with no visible characters.
///
/// # Examples
///
/// ```
/// use workout_core::reader::text::workbook;
///
/// let book = workbook("Day 1\nSquat    3x5\n").unwrap();
/// let sheet = &book.sheets[0];
/// assert_eq!(sheet.get(2, 1).unwrap().text, "Squat");
/// assert_eq!(sheet.get(2, 2).unwrap().text, "3x5");
/// ```
pub fn workbook(text: &str) -> CoreResult<Workbook> {
    if text.len() > MAX_TEXT_BYTES {
        return Err(CoreError::TooLarge {
            limit_bytes: MAX_TEXT_BYTES as u64,
        });
    }
    let mut cells = Vec::new();
    for (i, line) in text.lines().enumerate() {
        let row = u32::try_from(i + 1).unwrap_or(u32::MAX);
        for (j, raw) in columns(line).into_iter().enumerate() {
            let kind = if raw.parse::<f64>().is_ok() {
                CellKind::Number
            } else {
                CellKind::Text
            };
            cells.push(Cell {
                row,
                col: u32::try_from(j + 1).unwrap_or(u32::MAX),
                text: normalize_text(&raw),
                raw,
                kind,
            });
        }
    }
    if cells.is_empty() {
        return Err(CoreError::NoProgramFound);
    }
    Ok(Workbook {
        sheets: vec![Sheet::new("Text", cells)],
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn columns_split_on_tabs_bars_and_wide_gaps() {
        assert_eq!(columns("Squat\t3\t5"), ["Squat", "3", "5"]);
        assert_eq!(columns("Squat | 3x5"), ["Squat", "3x5"]);
        assert_eq!(
            columns("Back squat   3 x 5   heavy"),
            ["Back squat", "3 x 5", "heavy"]
        );
        assert_eq!(columns("  Push-ups – 3 × 15  "), ["Push-ups – 3 × 15"]);
    }

    #[test]
    fn empty_and_huge_text_are_refused() {
        assert!(matches!(workbook(" \n\n"), Err(CoreError::NoProgramFound)));
        let big = "a".repeat(MAX_TEXT_BYTES + 1);
        assert!(matches!(workbook(&big), Err(CoreError::TooLarge { .. })));
    }
}
