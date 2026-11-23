//! The ParseReport: everything the importer skipped, could not read, or was
//! unsure about (design entry #19). Nothing is dropped silently.

use serde::{Deserialize, Serialize};

use crate::model::Src;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Severity {
    Info,
    Warning,
    Unreadable,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReportItem {
    pub severity: Severity,
    pub location: Src,
    pub raw: String,
    pub message: String,
    /// The draft row this item belongs to, if any. `build_program` replaces
    /// row items with fresh ones and keeps the others.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub row_id: Option<u32>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct ParseReport {
    pub items: Vec<ReportItem>,
}

impl ParseReport {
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
