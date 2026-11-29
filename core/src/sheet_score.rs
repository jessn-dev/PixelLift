//! Chooses the training sheet (design entry #14, round 2 amendment A1).

use serde::{Deserialize, Serialize};

use crate::grammar::parse_prescription;
use crate::grid::{Sheet, Workbook};
use crate::recognize::registry;

/// How likely a sheet is to hold the program.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SheetScore {
    /// The sheet's name.
    pub name: String,
    /// Higher is more likely.
    pub score: u32,
}

const WEEKDAYS: [&str; 7] = [
    "monday",
    "tuesday",
    "wednesday",
    "thursday",
    "friday",
    "saturday",
    "sunday",
];

/// A weekday name or `Day <n>`, optionally followed by `:` or ` - ` and a title.
pub fn is_day_heading(text: &str) -> bool {
    let lower = text.trim().to_ascii_lowercase();
    let rest = if let Some(w) = WEEKDAYS.iter().find(|w| lower.starts_with(*w)) {
        &lower[w.len()..]
    } else if let Some(after) = lower.strip_prefix("day") {
        let after = after.trim_start();
        let digits = after.chars().take_while(|c| c.is_ascii_digit()).count();
        if digits == 0 {
            return false;
        }
        &after[digits..]
    } else {
        return false;
    };
    let rest = rest.trim_start();
    rest.is_empty() || rest.starts_with(':') || rest.starts_with("- ") || rest.starts_with('-')
}

/// Scores one sheet. A sheet that a recognizer accepts (the personal table
/// header of A1, or the packed day rows of import phase 1) gets +1000, so it
/// always ranks first. Otherwise: day-heading rows × 10, plus the
/// percentage of cells that read as a prescription with a set count.
pub fn score_sheet(sheet: &Sheet) -> u32 {
    if registry().iter().any(|r| r.accepts(sheet)) {
        return 1000 + sheet.row_numbers().len() as u32;
    }
    let day_rows = sheet
        .row_numbers()
        .into_iter()
        .filter(|&r| {
            sheet
                .row(r)
                .first()
                .is_some_and(|c| is_day_heading(&c.text))
        })
        .count() as u32;
    let cells = sheet.cells.len() as u32;
    let prescriptions = sheet
        .cells
        .iter()
        .filter(|c| c.text.to_ascii_lowercase().contains("set"))
        .filter(|c| parse_prescription(&c.text).is_ok())
        .count() as u32;
    let pct = (prescriptions * 100).checked_div(cells).unwrap_or(0);
    day_rows * 10 + pct
}

/// All sheets, best first. Ties keep workbook order.
pub fn rank_sheets(workbook: &Workbook) -> Vec<SheetScore> {
    let mut scores: Vec<SheetScore> = workbook
        .sheets
        .iter()
        .map(|s| SheetScore {
            name: s.name.clone(),
            score: score_sheet(s),
        })
        .collect();
    scores.sort_by_key(|s| std::cmp::Reverse(s.score));
    scores
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn day_headings() {
        assert!(is_day_heading("Monday:Chest Day"));
        assert!(is_day_heading("Thursday: Shoulder"));
        assert!(is_day_heading("Day 1 - Chest and Side Delts"));
        assert!(!is_day_heading("Dayton press"));
        assert!(!is_day_heading("Barbell bench press"));
    }
}
