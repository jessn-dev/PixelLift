//! File reading: type detection, size limits, and conversion to a [`Workbook`]
//! (design entry #13, round 2 amendment A1).

pub mod ocr;
pub mod text;
use std::io::Cursor;

use calamine::{Data, Reader};
use serde::{Deserialize, Serialize};

use crate::error::{CoreError, CoreResult};
use crate::grid::{Cell, CellKind, Sheet, Workbook, normalize_text};

/// Files larger than this are refused before anything is unpacked.
pub const MAX_FILE_BYTES: u64 = 25 * 1024 * 1024;
/// Most zip entries a spreadsheet may have.
pub const MAX_ZIP_ENTRIES: usize = 500;
/// Most total uncompressed bytes, as declared in the zip directory.
pub const MAX_UNCOMPRESSED_BYTES: u64 = 100 * 1024 * 1024;

/// A spreadsheet format the reader opens.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum FileKind {
    /// OpenDocument (`.ods`).
    Ods,
    /// Office Open XML (`.xlsx`).
    Xlsx,
    /// Legacy Excel (`.xls`, OLE2), read by `calamine` (import phase 3).
    Xls,
    /// Comma-, semicolon- or tab-separated text (import phase 3).
    Csv,
    /// Text from a PDF (import phase 4, extracted by the app).
    Pdf,
    /// Text recognized in a photo or scanned PDF (import phase 5).
    Photo,
    /// Text pasted or shared by the lifter (import phase 6).
    Text,
    /// Visible text of a fetched web page (import phase 6).
    Web,
}

impl FileKind {
    /// The file extension, without the dot.
    ///
    /// # Examples
    ///
    /// ```
    /// use workout_core::reader::FileKind;
    ///
    /// assert_eq!(FileKind::Xlsx.as_str(), "xlsx");
    /// ```
    pub fn as_str(self) -> &'static str {
        match self {
            FileKind::Ods => "ods",
            FileKind::Xlsx => "xlsx",
            FileKind::Xls => "xls",
            FileKind::Csv => "csv",
            FileKind::Pdf => "pdf",
            FileKind::Photo => "photo",
            FileKind::Text => "text",
            FileKind::Web => "web",
        }
    }
}

const ODS_MIMETYPE: &[u8] = b"application/vnd.oasis.opendocument.spreadsheet";
/// The OLE2 compound-file signature of a legacy `.xls`.
const OLE2_MAGIC: &[u8] = &[0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

/// UTF-8 text (a byte-order mark allowed) with no NUL bytes and at least one
/// separator: what a CSV export looks like.
fn looks_like_csv(bytes: &[u8]) -> bool {
    let bytes = bytes.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(bytes);
    !bytes.is_empty()
        && !bytes.contains(&0)
        && std::str::from_utf8(bytes).is_ok()
        && bytes.iter().any(|b| matches!(b, b',' | b';' | b'\t'))
}

/// The separator of a CSV: whichever of `,` `;` and tab appears most in the
/// first 50 lines. Ties (including none) go to `,`.
fn separator(text: &str) -> char {
    let head: String = text.lines().take(50).collect::<Vec<_>>().join("\n");
    let mut best = (',', head.matches(',').count());
    for c in [';', '\t'] {
        let n = head.matches(c).count();
        if n > best.1 {
            best = (c, n);
        }
    }
    best.0
}

/// Reads a CSV into one sheet named "CSV": quoted fields, `""` for a quote,
/// and line breaks inside quotes are kept.
fn read_csv(bytes: &[u8]) -> Workbook {
    let bytes = bytes.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(bytes);
    let text = String::from_utf8_lossy(bytes);
    let sep = separator(&text);
    let mut cells = Vec::new();
    let (mut row, mut col) = (1u32, 1u32);
    let mut field = String::new();
    let mut quoted = false;
    let mut chars = text.chars().peekable();
    let mut push = |field: &mut String, row: u32, col: u32| {
        let raw = std::mem::take(field);
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            return;
        }
        let kind = if trimmed.parse::<f64>().is_ok() {
            CellKind::Number
        } else {
            CellKind::Text
        };
        cells.push(Cell {
            row,
            col,
            text: normalize_text(trimmed),
            raw: trimmed.to_string(),
            kind,
        });
    };
    while let Some(c) = chars.next() {
        match c {
            '"' if quoted && chars.peek() == Some(&'"') => {
                chars.next();
                field.push('"');
            }
            // Closes a quoted field.
            '"' if quoted => quoted = false,
            // Opens one only at the start of a field (RFC 4180). Elsewhere it is
            // text: `24" box jump` used to swallow every row after it.
            '"' if field.trim().is_empty() => quoted = true,
            '"' => field.push('"'),
            c if c == sep && !quoted => {
                push(&mut field, row, col);
                col += 1;
            }
            '\r' if !quoted => {}
            '\n' if !quoted => {
                push(&mut field, row, col);
                row += 1;
                col = 1;
            }
            c => field.push(c),
        }
    }
    push(&mut field, row, col);
    Workbook {
        sheets: vec![Sheet::new("CSV", cells)],
    }
}

/// Detects the file type from its content (never the extension), enforces the
/// size limits, and reads every non-empty cell.
///
/// # Errors
///
/// As [`detect`], plus [`CoreError::NotASpreadsheet`] if the cells can't be
/// read.
pub fn read(bytes: &[u8]) -> CoreResult<(FileKind, Workbook)> {
    let kind = detect(bytes)?;
    let workbook = match kind {
        FileKind::Csv => read_csv(bytes),
        _ => read_cells(bytes)?,
    };
    Ok((kind, workbook))
}

/// Type detection plus the size and zip checks, without reading cells.
///
/// # Errors
///
/// * [`CoreError::TooLarge`] if the file, its zip entry count or its
///   uncompressed size is over a limit.
/// * [`CoreError::UnsupportedFileType`] for a known non-spreadsheet type, such
///   as a PDF.
/// * [`CoreError::NotASpreadsheet`] if it isn't a readable `.xlsx`, `.ods`,
///   `.xls` or CSV.
pub fn detect(bytes: &[u8]) -> CoreResult<FileKind> {
    if bytes.len() as u64 > MAX_FILE_BYTES {
        return Err(CoreError::TooLarge {
            limit_bytes: MAX_FILE_BYTES,
        });
    }
    if bytes.starts_with(b"%PDF") {
        return Err(CoreError::UnsupportedFileType {
            detected: "pdf".into(),
        });
    }
    if bytes.starts_with(OLE2_MAGIC) {
        return Ok(FileKind::Xls);
    }
    if !bytes.starts_with(b"PK\x03\x04") {
        return if looks_like_csv(bytes) {
            Ok(FileKind::Csv)
        } else {
            Err(CoreError::NotASpreadsheet)
        };
    }
    let mut archive =
        zip::ZipArchive::new(Cursor::new(bytes)).map_err(|_| CoreError::NotASpreadsheet)?;
    if archive.len() > MAX_ZIP_ENTRIES {
        return Err(CoreError::TooLarge {
            limit_bytes: MAX_UNCOMPRESSED_BYTES,
        });
    }
    let mut total: u64 = 0;
    let mut has_mimetype_ods = false;
    let mut has_content_types = false;
    let mut has_xl_workbook = false;
    for i in 0..archive.len() {
        let mut entry = archive
            .by_index(i)
            .map_err(|_| CoreError::NotASpreadsheet)?;
        total = total.saturating_add(entry.size());
        if total > MAX_UNCOMPRESSED_BYTES {
            return Err(CoreError::TooLarge {
                limit_bytes: MAX_UNCOMPRESSED_BYTES,
            });
        }
        let name = entry.name().map(|n| n.into_owned()).unwrap_or_default();
        match name.as_str() {
            "mimetype" => {
                // The ODS mimetype entry is tiny; read at most 128 bytes.
                let mut buf = Vec::new();
                use std::io::Read;
                let _ = (&mut entry).take(128).read_to_end(&mut buf);
                has_mimetype_ods = buf.trim_ascii() == ODS_MIMETYPE;
            }
            "[Content_Types].xml" => has_content_types = true,
            "xl/workbook.xml" => has_xl_workbook = true,
            _ => {}
        }
    }
    if has_mimetype_ods {
        Ok(FileKind::Ods)
    } else if has_content_types && has_xl_workbook {
        Ok(FileKind::Xlsx)
    } else {
        Err(CoreError::NotASpreadsheet)
    }
}

fn read_cells(bytes: &[u8]) -> CoreResult<Workbook> {
    let mut book = calamine::open_workbook_auto_from_rs(Cursor::new(bytes))
        .map_err(|_| CoreError::NotASpreadsheet)?;
    let mut sheets = Vec::new();
    for name in book.sheet_names() {
        let range = match book.worksheet_range(&name) {
            Ok(r) => r,
            // A sheet calamine can't read becomes an empty sheet, so the
            // rest of the workbook is still usable.
            Err(_) => {
                sheets.push(Sheet::new(name, Vec::new()));
                continue;
            }
        };
        let (row0, col0) = range.start().unwrap_or((0, 0));
        let mut cells = Vec::new();
        for (r, c, data) in range.used_cells() {
            let Some((raw, kind)) = cell_text(data) else {
                continue;
            };
            let text = normalize_text(&raw);
            if text.is_empty() {
                continue;
            }
            cells.push(Cell {
                row: row0 + r as u32 + 1,
                col: col0 + c as u32 + 1,
                raw,
                text,
                kind,
            });
        }
        sheets.push(Sheet::new(name, cells));
    }
    Ok(Workbook { sheets })
}

fn cell_text(data: &Data) -> Option<(String, CellKind)> {
    match data {
        Data::Empty => None,
        Data::String(s) => Some((s.clone(), CellKind::Text)),
        Data::Int(i) => Some((i.to_string(), CellKind::Number)),
        Data::Float(f) => Some((format_float(*f), CellKind::Number)),
        Data::Bool(b) => Some((if *b { "TRUE" } else { "FALSE" }.into(), CellKind::Bool)),
        Data::DateTime(dt) => {
            let text = match dt.as_datetime() {
                Some(ndt) if ndt.time().to_string() == "00:00:00" => ndt.date().to_string(),
                Some(ndt) => ndt.to_string(),
                None => dt.as_f64().to_string(),
            };
            Some((text, CellKind::DateIso))
        }
        Data::DateTimeIso(s) => Some((s.clone(), CellKind::DateIso)),
        Data::DurationIso(s) => Some((s.clone(), CellKind::DurationIso)),
        // Kept, so an error cell is reported instead of silently dropped.
        Data::Error(e) => Some((format!("#{e:?}"), CellKind::Text)),
    }
}

/// 3.0 -> "3", 2.5 -> "2.5".
fn format_float(f: f64) -> String {
    if f.is_finite() && f.fract() == 0.0 && f.abs() < 1e15 {
        format!("{}", f as i64)
    } else {
        format!("{f}")
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn csv_files_read_into_one_sheet() {
        let csv = "\u{FEFF}Day,Exercise,Sets,Reps\nDay 1,\"Squat, back\",3,12\n\nDay 1,\"Row \"\"heavy\"\"\",3,10\r\n";
        let (kind, book) = read(csv.as_bytes()).unwrap();
        assert_eq!(kind, FileKind::Csv);
        let sheet = &book.sheets[0];
        assert_eq!(sheet.name, "CSV");
        assert_eq!(sheet.get(2, 2).unwrap().text, "Squat, back");
        assert_eq!(sheet.get(4, 2).unwrap().text, "Row \"heavy\"");
        assert_eq!(sheet.get(2, 3).unwrap().kind, CellKind::Number);
    }

    /// An inch mark inside a field is text, not the start of a quoted field
    /// that swallows the rest of the file.
    #[test]
    fn a_quote_inside_a_field_is_text() {
        let csv = "Day,Exercise,Sets,Reps\nDay 1,24\" box jump,3,10\nDay 1,Squat,3,5\n";
        let (_, book) = read(csv.as_bytes()).unwrap();
        let sheet = &book.sheets[0];
        assert_eq!(sheet.get(2, 2).unwrap().raw, "24\" box jump");
        assert_eq!(sheet.get(2, 4).unwrap().text, "10");
        assert_eq!(sheet.get(3, 2).unwrap().text, "Squat");
    }

    #[test]
    fn semicolons_and_tabs_separate_too() {
        let (_, book) = read(b"Exercise;Sets;Reps\nSquat;3;5\n").unwrap();
        assert_eq!(book.sheets[0].get(2, 3).unwrap().text, "5");
        let (_, book) = read(b"Exercise\tPrescription\nSquat\t3x5\n").unwrap();
        assert_eq!(book.sheets[0].get(2, 2).unwrap().text, "3x5");
    }

    #[test]
    fn legacy_xls_is_detected_and_other_text_is_not_a_csv() {
        let mut ole = OLE2_MAGIC.to_vec();
        ole.extend([0; 504]);
        assert_eq!(detect(&ole).unwrap(), FileKind::Xls);
        assert!(matches!(
            detect(b"just words, no table? yes"),
            Ok(FileKind::Csv)
        ));
        assert!(matches!(
            detect(b"plain words"),
            Err(CoreError::NotASpreadsheet)
        ));
        assert!(matches!(
            detect(&[0xFF, 0xFE, 0x00, 0x41]),
            Err(CoreError::NotASpreadsheet)
        ));
    }

    use super::*;

    #[test]
    fn floats_drop_trailing_zero() {
        assert_eq!(format_float(3.0), "3");
        assert_eq!(format_float(2.5), "2.5");
    }

    #[test]
    fn pdf_and_garbage_are_refused() {
        assert!(matches!(
            detect(b"%PDF-1.7 rest"),
            Err(CoreError::UnsupportedFileType { .. })
        ));
        assert_eq!(detect(b"hello"), Err(CoreError::NotASpreadsheet));
        assert_eq!(detect(b""), Err(CoreError::NotASpreadsheet));
    }
}
