//! File reading: type detection, size limits, and conversion to a [`Workbook`]
//! (design entry #13, round 2 amendment A1).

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
        }
    }
}

const ODS_MIMETYPE: &[u8] = b"application/vnd.oasis.opendocument.spreadsheet";

/// Detects the file type from its content (never the extension), enforces the
/// size limits, and reads every non-empty cell.
///
/// # Errors
///
/// As [`detect`], plus [`CoreError::NotASpreadsheet`] if the cells can't be
/// read.
pub fn read(bytes: &[u8]) -> CoreResult<(FileKind, Workbook)> {
    let kind = detect(bytes)?;
    let workbook = read_cells(bytes)?;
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
/// * [`CoreError::NotASpreadsheet`] if it isn't a readable `.xlsx` or `.ods`.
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
    if !bytes.starts_with(b"PK\x03\x04") {
        return Err(CoreError::NotASpreadsheet);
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
