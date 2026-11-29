//! The ParseReport: everything the importer skipped, could not read, or was
//! unsure about (design entry #19). Nothing is dropped silently.

use serde::{Deserialize, Serialize};

use crate::model::Src;

/// How serious a [`ReportItem`] is.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Severity {
    /// For information only.
    Info,
    /// Read, but worth a look.
    Warning,
    /// Couldn't be read.
    Unreadable,
}

/// One thing the importer skipped, couldn't read or was unsure about.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReportItem {
    /// How serious it is.
    pub severity: Severity,
    /// Where in the file it is.
    pub location: Src,
    /// The text involved.
    pub raw: String,
    /// A message for the lifter.
    pub message: String,
    /// The draft row this item belongs to, if any. `build_program` replaces
    /// row items with fresh ones and keeps the others.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub row_id: Option<u32>,
}

/// Everything the importer skipped, couldn't read or was unsure about.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct ParseReport {
    /// The items, in the order they were found.
    pub items: Vec<ReportItem>,
}

impl ParseReport {
    /// Adds an item.
    pub fn push(
        &mut self,
        severity: Severity,
        location: Src,
        raw: impl Into<String>,
        message: impl Into<String>,
        row_id: Option<u32>,
    ) {
        self.items.push(ReportItem {
            severity,
            location,
            raw: raw.into(),
            message: message.into(),
            row_id,
        });
    }

    /// How many items have `severity`.
    pub fn count(&self, severity: Severity) -> usize {
        self.items.iter().filter(|i| i.severity == severity).count()
    }
}

/// "Row 10" or "Column F", for message templates.
pub fn where_text(src: &Src) -> String {
    match (src.row, src.col) {
        (Some(r), _) => format!("Row {r}"),
        (None, Some(c)) => format!("Column {}", column_letter(c)),
        (None, None) => "Added row".to_string(),
    }
}

/// 1 -> "A", 27 -> "AA".
pub fn column_letter(mut col: u32) -> String {
    let mut s = Vec::new();
    while col > 0 {
        let rem = ((col - 1) % 26) as u8;
        s.push(b'A' + rem);
        col = (col - 1) / 26;
    }
    s.reverse();
    String::from_utf8(s).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn column_letters() {
        assert_eq!(column_letter(1), "A");
        assert_eq!(column_letter(6), "F");
        assert_eq!(column_letter(27), "AA");
    }
}
