//! The consent-only diagnostics bundle (design entry #22, round 2 amendment
//! A11): only the selected sheets' cells are included; other sheets are
//! listed by name only, because they can hold personal data.

use serde::Serialize;
use sha2::{Digest, Sha256};

use crate::error::{CoreError, CoreResult};
use crate::grid::Sheet;
use crate::recognize::Recognition;

#[derive(Serialize)]
struct Bundle<'a> {
    core_version: String,
    file_name: &'a str,
    sha256: String,
    selected_sheets: Vec<String>,
    other_sheet_names: Vec<String>,
    grid: Vec<&'a Sheet>,
    recognition: Option<Recognition>,
    draft: Option<crate::assemble::ImportDraft>,
    error: Option<CoreError>,
}

/// The SHA-256 of `bytes`, in lowercase hex.
///
/// # Examples
///
/// ```
/// use workout_core::diagnostics::sha256_hex;
///
/// assert_eq!(
///     sha256_hex(b""),
///     "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
/// );
/// ```
pub fn sha256_hex(bytes: &[u8]) -> String {
    Sha256::digest(bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

/// The diagnostics bundle as JSON: the selected sheets' cells, what the
/// recognizer saw, the draft or the error, and only the names of the other
/// sheets. Built only with the lifter's consent.
///
/// # Errors
///
/// Whatever reading the file returns ([`CoreError::UnsupportedFileType`],
/// [`CoreError::TooLarge`], [`CoreError::NotASpreadsheet`]), or
/// [`CoreError::Internal`] if encoding fails.
pub fn diagnostics_bundle(
    bytes: &[u8],
    file_name: &str,
    sheet_names: Option<Vec<String>>,
) -> CoreResult<String> {
    let sha256 = sha256_hex(bytes);
    let (kind, workbook) = crate::reader::read(bytes)?;
    let ranking = crate::sheet_score::rank_sheets(&workbook);
    // The import's rule, so an empty list picks the same sheet in both.
    let selected = crate::chosen_sheets(&ranking, sheet_names);
    let grid: Vec<&Sheet> = workbook
        .sheets
        .iter()
        .filter(|s| selected.contains(&s.name))
        .collect();
    let other_sheet_names = workbook
        .sheets
        .iter()
        .filter(|s| !selected.contains(&s.name))
        .map(|s| s.name.clone())
        .collect();
    let recognition = grid.first().and_then(|sheet| {
        crate::recognize::registry()
            .into_iter()
            .find(|r| r.accepts(sheet))
            .map(|r| r.recognize(sheet))
    });
    // Only the selected sheets: an import would also turn an unselected
    // text-only sheet ("Notes") into program notes, and this bundle promises
    // the selected sheets' cells only.
    let parsed = crate::parse_workbook(
        kind,
        &workbook,
        sha256.clone(),
        file_name,
        Some(selected.clone()),
        crate::OtherSheets::Ignore,
    );
    let (draft, error) = match parsed {
        Ok(d) => (Some(d), None),
        Err(e) => (None, Some(e)),
    };
    let bundle = Bundle {
        core_version: crate::core_version(),
        file_name,
        sha256,
        selected_sheets: selected,
        other_sheet_names,
        grid,
        recognition,
        draft,
        error,
    };
    serde_json::to_string_pretty(&bundle)
        .map_err(|e| CoreError::internal(format!("encode diagnostics: {e}")))
}
