//! `workout-core`: the stateless parser and program model behind the app.
//!
//! The public functions mirror the FFI table in the Epic 1 design. This crate
//! has no UniFFI types, so it can be tested without the bindings.

pub mod assemble;
pub mod codec;
pub mod diagnostics;
pub mod error;
pub mod grammar;
pub mod grid;
pub mod model;
pub mod preview;
pub mod reader;
pub mod recognize;
pub mod report;
pub mod rewrite;
pub mod sheet_score;

pub use assemble::{BuiltProgram, DraftRow, ImportDraft, RowKind, RowStatus, RowText};
pub use error::{CoreError, CoreResult};
pub use model::{Program, SlotRef};
pub use preview::{ExercisePreview, PrescriptionPreview};
pub use rewrite::QuickAction;

use report::{ParseReport, Severity};

/// Returns the core library's name and version, for example "core 0.1.0".
pub fn core_version() -> String {
    format!("core {}", env!("CARGO_PKG_VERSION"))
}

/// Full import: read the file, choose the sheet (or use `sheet_names`),
/// recognize it and build the draft for the review screen.
pub fn parse_spreadsheet(
    bytes: &[u8],
    file_name: &str,
    sheet_names: Option<Vec<String>>,
) -> CoreResult<ImportDraft> {
    let (kind, workbook) = reader::read(bytes)?;
    let ranking = sheet_score::rank_sheets(&workbook);
    let selected = match sheet_names {
        Some(names) if !names.is_empty() => names,
        _ => ranking
            .first()
            .map(|s| vec![s.name.clone()])
            .ok_or(CoreError::NoProgramFound)?,
    };

    let mut report = ParseReport::default();
    let mut rows = Vec::new();
    let mut next_id = 1u32;
    let mut recognizer_name = String::new();
    let mut confidence = 0.0f32;

    for name in &selected {
        let sheet = workbook
            .sheet(name)
            .ok_or_else(|| CoreError::internal(format!("no sheet named '{name}'")))?;
        let Some(recognizer) = recognize::registry().into_iter().find(|r| r.accepts(sheet)) else {
            // The generic recognizer for other layouts is out of epic 1
            // (round 3); until it exists, other layouts are refused.
            return Err(CoreError::UnsupportedLayout {
                detected: kind.as_str().into(),
            });
        };
        let rec = recognizer.recognize(sheet);
        recognizer_name = rec.recognizer.clone();
        confidence = rec.confidence;
        rows.extend(assemble::rows_from_recognition(
            name,
            &rec,
            &mut next_id,
            &mut report,
        ));
    }

    // A10: the weekly schedule sheet is not imported; say so.
    for s in &workbook.sheets {
        let lower = s.name.to_ascii_lowercase().replace(['_', '-'], " ");
        if !selected.contains(&s.name) && (lower.contains("split") || lower.contains("weekly")) {
            report.push(
                Severity::Info,
                model::Src {
                    sheet: s.name.clone(),
                    row: None,
                    col: None,
                    raw: String::new(),
                },
                s.name.clone(),
                format!("Sheet '{}' (weekly schedule) not imported", s.name),
                None,
            );
        }
    }

    let sheet_for_src = selected.first().cloned().unwrap_or_default();
    let built = assemble::build_from_rows(&sheet_for_src, &rows)?;
    report.items.extend(built.row_report.items);

    Ok(ImportDraft {
        source_file_name: file_name.to_string(),
        source_sha256: diagnostics::sha256_hex(bytes),
        file_kind: kind,
        sheet_ranking: ranking,
        selected_sheets: selected,
        recognizer: recognizer_name,
        confidence,
        program: built.program,
        rows: built.rows,
        report,
    })
}

/// Restores a draft saved by the app (`ImportDraft` as JSON, written by Rust).
pub fn import_draft_from_json(json: &str) -> CoreResult<ImportDraft> {
    serde_json::from_str(json).map_err(|e| CoreError::internal(format!("draft JSON: {e}")))
}

/// The draft as JSON, for the app to save.
pub fn import_draft_to_json(draft: &ImportDraft) -> CoreResult<String> {
    serde_json::to_string(draft).map_err(|e| CoreError::internal(format!("draft JSON: {e}")))
}

pub fn preview_exercise_cell(text: &str) -> CoreResult<ExercisePreview> {
    preview::preview_exercise_cell(text)
}

pub fn preview_prescription(text: &str) -> CoreResult<PrescriptionPreview> {
    preview::preview_prescription(text)
}

pub fn apply_quick_action(rows: Vec<RowText>, action: QuickAction) -> CoreResult<Vec<RowText>> {
    rewrite::apply_quick_action(rows, action)
}

/// Saves a version: re-parses every edited row and returns the program JSON.
pub fn build_program(draft_json: &str, rows: Vec<RowText>) -> CoreResult<BuiltProgram> {
    let draft = import_draft_from_json(draft_json)?;
    assemble::build_program(&draft, &rows)
}

pub fn program_from_json(json: &str) -> CoreResult<Program> {
    codec::from_json(json)
}

/// The prescription copy stored with each logged set.
pub fn slot_snapshot_json(program_json: &str, slot_ref: SlotRef) -> CoreResult<String> {
    let program = codec::from_json(program_json)?;
    let slot = program
        .slot(slot_ref)
        .ok_or_else(|| CoreError::internal(format!("no slot at {slot_ref:?}")))?;
    serde_json::to_string(slot).map_err(|e| CoreError::internal(format!("encode slot: {e}")))
}

pub fn diagnostics_bundle(
    bytes: &[u8],
    file_name: &str,
    sheet_names: Option<Vec<String>>,
) -> CoreResult<String> {
    diagnostics::diagnostics_bundle(bytes, file_name, sheet_names)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn core_version_names_the_crate_version() {
        assert_eq!(
            core_version(),
            format!("core {}", env!("CARGO_PKG_VERSION"))
        );
    }
}
