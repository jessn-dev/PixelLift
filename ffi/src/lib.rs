//! UniFFI bindings for the iOS app (design entry #31). Every exported function
//! wraps its core call in `catch_unwind`, so a panic becomes
//! `FfiError::Internal` and never crashes the app.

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

#[uniffi::export]
pub fn import_draft_from_json(json: String) -> Result<ImportDraft, FfiError> {
    guard(|| ImportDraft::from_core(workout_core::import_draft_from_json(&json)?))
}

#[uniffi::export]
pub fn preview_exercise_cell(text: String) -> Result<ExercisePreview, FfiError> {
    guard(|| Ok(workout_core::preview_exercise_cell(&text)?.into()))
}

#[uniffi::export]
pub fn preview_prescription(text: String) -> Result<PrescriptionPreview, FfiError> {
    guard(|| Ok(workout_core::preview_prescription(&text)?.into()))
}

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

#[uniffi::export]
pub fn build_program(draft_json: String, rows: Vec<RowText>) -> Result<BuiltProgram, FfiError> {
    guard(|| {
        let rows = rows.into_iter().map(Into::into).collect();
        Ok(workout_core::build_program(&draft_json, rows)?.into())
    })
}

#[uniffi::export]
pub fn program_from_json(json: String) -> Result<Program, FfiError> {
    guard(|| Ok(workout_core::program_from_json(&json)?.into()))
}

#[uniffi::export]
pub fn slot_snapshot_json(program_json: String, slot_ref: SlotRef) -> Result<String, FfiError> {
    guard(|| {
        Ok(workout_core::slot_snapshot_json(
            &program_json,
            slot_ref.into(),
        )?)
    })
}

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
