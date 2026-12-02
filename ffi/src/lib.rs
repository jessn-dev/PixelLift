//! UniFFI bindings for the iOS app (design entry #31). Every exported function
//! wraps its core call in `catch_unwind`, so a panic becomes
//! `FfiError::Internal` and never crashes the app.
//!
//! # FFI contract
//!
//! The Swift package `WorkoutCore` (`ios/WorkoutCoreBindings/`) calls these
//! functions through UniFFI. Every function is synchronous, takes owned
//! values and returns owned values; nothing is shared across the boundary.
//! The crate has no `unsafe` code of its own (`#![forbid(unsafe_code)]`);
//! the C ABI glue comes from `uniffi::setup_scaffolding!`. Doc comments are
//! copied into the generated Swift file.

#![warn(missing_docs)]
#![forbid(unsafe_code)]

mod types;

use std::panic::{AssertUnwindSafe, catch_unwind};

pub use types::*;

uniffi::setup_scaffolding!();

fn guard<T>(f: impl FnOnce() -> Result<T, FfiError>) -> Result<T, FfiError> {
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(result) => result,
        Err(panic) => {
            let message = panic
                .downcast_ref::<&str>()
                .map(|s| s.to_string())
                .or_else(|| panic.downcast_ref::<String>().cloned())
                .unwrap_or_else(|| "panic".to_string());
            Err(FfiError::Internal { message })
        }
    }
}

/// Version of the core library.
#[uniffi::export]
pub fn core_version() -> String {
    workout_core::core_version()
}

/// Full import for the app's importer (`ImportFlow`): see
/// [`workout_core::parse_spreadsheet`].
///
/// # Errors
///
/// The core's errors, mapped one to one to [`FfiError`]. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn parse_spreadsheet(
    bytes: Vec<u8>,
    file_name: String,
    sheet_names: Option<Vec<String>>,
) -> Result<ImportDraft, FfiError> {
    guard(|| {
        let draft = workout_core::parse_spreadsheet(&bytes, &file_name, sheet_names)?;
        ImportDraft::from_core(draft)
    })
}

/// Import from text the app pulled out of a PDF (PDFKit), a photo or scan
/// (Vision), a web page, or pasted text: see [`workout_core::parse_text`].
///
/// # Errors
///
/// [`FfiError::TooLarge`], [`FfiError::NoProgramFound`] or
/// [`FfiError::UnsupportedLayout`], as in the core. A panic inside the core is
/// caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn parse_text(
    text: String,
    source_bytes: Vec<u8>,
    file_name: String,
    source: TextSource,
) -> Result<ImportDraft, FfiError> {
    guard(|| {
        let draft = workout_core::parse_text(&text, &source_bytes, &file_name, source.into())?;
        ImportDraft::from_core(draft)
    })
}

/// Imports a PDF's text layer read two ways (stored order and page layout):
/// see [`workout_core::parse_pdf_text`].
///
/// # Errors
///
/// As [`parse_text`]. A panic inside the core is caught and returned as
/// [`FfiError::Internal`].
#[uniffi::export]
pub fn parse_pdf_text(
    text: String,
    layout_text: String,
    source_bytes: Vec<u8>,
    file_name: String,
) -> Result<ImportDraft, FfiError> {
    guard(|| {
        let draft = workout_core::parse_pdf_text(&text, &layout_text, &source_bytes, &file_name)?;
        ImportDraft::from_core(draft)
    })
}

/// Restores a draft the app saved: see
/// [`workout_core::import_draft_from_json`].
///
/// # Errors
///
/// [`FfiError::Internal`] if the JSON isn't a draft. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn import_draft_from_json(json: String) -> Result<ImportDraft, FfiError> {
    guard(|| ImportDraft::from_core(workout_core::import_draft_from_json(&json)?))
}

/// Live preview of an exercise cell for the row editor.
///
/// # Errors
///
/// [`FfiError::InvalidText`] if the cell is empty. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn preview_exercise_cell(text: String) -> Result<ExercisePreview, FfiError> {
    guard(|| Ok(workout_core::preview_exercise_cell(&text)?.into()))
}

/// Live preview of a prescription for the row editor.
///
/// # Errors
///
/// [`FfiError::InvalidText`] if the grammar can't read the text. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn preview_prescription(text: String) -> Result<PrescriptionPreview, FfiError> {
    guard(|| Ok(workout_core::preview_prescription(&text)?.into()))
}

/// Applies a review-screen quick button: see
/// [`workout_core::apply_quick_action`].
///
/// # Errors
///
/// [`FfiError::InvalidText`] or [`FfiError::Internal`], as in the core. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn apply_quick_action(
    rows: Vec<RowText>,
    action: QuickAction,
) -> Result<Vec<RowText>, FfiError> {
    guard(|| {
        let rows = rows.into_iter().map(Into::into).collect();
        Ok(workout_core::apply_quick_action(rows, action.into())?
            .into_iter()
            .map(Into::into)
            .collect())
    })
}

/// Saves a version: re-parses the edited rows against the saved draft (see
/// [`workout_core::build_program`]).
///
/// # Errors
///
/// [`FfiError::NoProgramFound`] or [`FfiError::Internal`], as in the core. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn build_program(draft_json: String, rows: Vec<RowText>) -> Result<BuiltProgram, FfiError> {
    guard(|| {
        let rows = rows.into_iter().map(Into::into).collect();
        Ok(workout_core::build_program(&draft_json, rows)?.into())
    })
}

/// Decodes stored program JSON for the app's session screens.
///
/// # Errors
///
/// [`FfiError::Internal`] if the JSON isn't a program this build can read. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn program_from_json(json: String) -> Result<Program, FfiError> {
    guard(|| Ok(workout_core::program_from_json(&json)?.into()))
}

/// The prescription copy stored with each logged set.
///
/// # Errors
///
/// [`FfiError::Internal`] if the program can't be read or `slot_ref` points at
/// no slot. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn slot_snapshot_json(program_json: String, slot_ref: SlotRef) -> Result<String, FfiError> {
    guard(|| {
        Ok(workout_core::slot_snapshot_json(
            &program_json,
            slot_ref.into(),
        )?)
    })
}

/// The consent-only diagnostics bundle (see
/// [`workout_core::diagnostics_bundle`]).
///
/// # Errors
///
/// The file-reading errors, as in the core. A panic inside the core is caught and returned as [`FfiError::Internal`].
#[uniffi::export]
pub fn diagnostics_bundle(
    bytes: Vec<u8>,
    file_name: String,
    sheet_names: Option<Vec<String>>,
) -> Result<String, FfiError> {
    guard(|| {
        Ok(workout_core::diagnostics_bundle(
            &bytes,
            &file_name,
            sheet_names,
        )?)
    })
}

/// Debug builds only: lets the Swift tests check the panic path.
#[cfg(debug_assertions)]
#[uniffi::export]
pub fn debug_trigger_panic() -> Result<(), FfiError> {
    guard(|| panic!("debug_trigger_panic"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn panics_become_internal_errors() {
        let r: Result<(), FfiError> = guard(|| panic!("boom"));
        assert!(matches!(r, Err(FfiError::Internal { message }) if message == "boom"));
    }
}
