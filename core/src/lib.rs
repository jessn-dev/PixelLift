//! `workout-core`: the stateless parser and program model behind the app.
//!
//! The public functions mirror the FFI table in the Epic 1 design. This crate
//! has no UniFFI types, so it can be tested without the bindings.

#![warn(missing_docs)]
#![forbid(unsafe_code)]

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

use reader::FileKind;
use report::{ParseReport, Severity};

/// Returns the core library's name and version, for example "core 0.1.0".
pub fn core_version() -> String {
    format!("core {}", env!("CARGO_PKG_VERSION"))
}

/// Full import: read the file, choose the sheet (or use `sheet_names`),
/// recognize it and build the draft for the review screen.
///
/// # Errors
///
/// * [`CoreError::UnsupportedFileType`], [`CoreError::TooLarge`] or
///   [`CoreError::NotASpreadsheet`] if the file can't be read.
/// * [`CoreError::UnsupportedLayout`] if no recognizer accepts a selected
///   sheet and the line-by-line fallback finds no exercise in it.
/// * [`CoreError::NoProgramFound`] if there's no sheet, or no day with an
///   exercise.
/// * [`CoreError::Internal`] if a named sheet doesn't exist.
pub fn parse_spreadsheet(
    bytes: &[u8],
    file_name: &str,
    sheet_names: Option<Vec<String>>,
) -> CoreResult<ImportDraft> {
    let (kind, workbook) = reader::read(bytes)?;
    parse_workbook(
        kind,
        &workbook,
        diagnostics::sha256_hex(bytes),
        file_name,
        sheet_names,
        OtherSheets::Import,
    )
}

/// What [`parse_workbook`] does with the sheets that weren't selected.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum OtherSheets {
    /// A text-only sheet becomes program notes; a schedule sheet is reported
    /// (the import).
    Import,
    /// Left out entirely: the diagnostics bundle promises the selected
    /// sheets' cells only, and a "Notes" sheet can be personal.
    Ignore,
}

/// The sheets an import reads: `sheet_names` when it names any, otherwise
/// the top-ranked sheet. One rule for the import and the diagnostics bundle,
/// so an empty list means the same in both.
pub(crate) fn chosen_sheets(
    ranking: &[sheet_score::SheetScore],
    sheet_names: Option<Vec<String>>,
) -> Vec<String> {
    match sheet_names {
        Some(names) if !names.is_empty() => names,
        _ => ranking
            .first()
            .map(|s| vec![s.name.clone()])
            .unwrap_or_default(),
    }
}

/// Import from text pulled out of a PDF, a photo, a web page or pasted by
/// the lifter (import phases 4-6; the app extracts the text on the device).
/// Each line becomes a row, with columns split on tabs, ` | ` or wide gaps,
/// and goes through the same recognizers and line-by-line fallback as a
/// spreadsheet. `source_bytes` is the original file (or the text itself),
/// kept only as its SHA-256 fingerprint.
///
/// # Errors
///
/// * [`CoreError::TooLarge`] if the text is over [`reader::text::MAX_TEXT_BYTES`].
/// * [`CoreError::NoProgramFound`] if the text is empty.
/// * [`CoreError::UnsupportedLayout`] if no exercise can be read from it.
///
/// # Examples
///
/// ```
/// use workout_core::{TextSource, parse_text};
///
/// let text = "Monday\nBack squat  3x5\nBench press  3x8 @ RPE 8\n";
/// let draft = parse_text(text, text.as_bytes(), "plan.pdf", TextSource::Pdf).unwrap();
/// assert_eq!(draft.program.weeks[0].days[0].label, "Monday");
/// assert_eq!(draft.file_kind.as_str(), "pdf");
/// ```
pub fn parse_text(
    text: &str,
    source_bytes: &[u8],
    file_name: &str,
    source: TextSource,
) -> CoreResult<ImportDraft> {
    // Phase 5: fix digits that text recognition often misreads, and flag
    // what to check against the photo.
    let (text, fixes) = if source == TextSource::Photo {
        reader::ocr::fix_misreads(text)
    } else {
        (text.to_string(), Vec::new())
    };
    let workbook = reader::text::workbook(&text)?;
    let mut draft = parse_workbook(
        source.file_kind(),
        &workbook,
        diagnostics::sha256_hex(source_bytes),
        file_name,
        None,
        OtherSheets::Import,
    )?;
    if source == TextSource::Photo {
        reader::ocr::flag_rows(&mut draft, &fixes);
    }
    Ok(draft)
}

/// Imports a PDF's text layer, read two ways by the app: `text` in the
/// order the PDF stores it, and `layout_text` rebuilt line by line from where
/// each piece sits on the page (a table's name, reps and sets side by side).
/// The reading with more exercises read cleanly wins; on a tie, `text`. A
/// table PDF often stores each column whole, so only the layout reading
/// keeps a name beside its sets; a page set in two columns reads best as
/// stored (2026-12-02).
///
/// # Errors
///
/// As [`parse_text`], when neither reading imports.
pub fn parse_pdf_text(
    text: &str,
    layout_text: &str,
    source_bytes: &[u8],
    file_name: &str,
) -> CoreResult<ImportDraft> {
    let clean = |d: &ImportDraft| {
        d.rows
            .iter()
            .filter(|r| r.kind == RowKind::Exercise && r.status == RowStatus::Ok)
            .count()
    };
    let stored = parse_text(text, source_bytes, file_name, TextSource::Pdf);
    let laid_out = parse_text(layout_text, source_bytes, file_name, TextSource::Pdf);
    match (stored, laid_out) {
        (Ok(a), Ok(b)) if clean(&b) > clean(&a) => Ok(b),
        (Ok(a), _) => Ok(a),
        (Err(_), Ok(b)) => Ok(b),
        (Err(e), Err(_)) => Err(e),
    }
}

/// Where imported text came from (import phases 4-6).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TextSource {
    /// A PDF with a text layer, read by PDFKit.
    Pdf,
    /// A photo or a scanned PDF, read by on-device text recognition (Vision).
    Photo,
    /// Text the lifter pasted or shared to the app.
    Text,
    /// A web page the app fetched, reduced to its visible text.
    Web,
}

impl TextSource {
    fn file_kind(self) -> FileKind {
        match self {
            TextSource::Pdf => FileKind::Pdf,
            TextSource::Photo => FileKind::Photo,
            TextSource::Text => FileKind::Text,
            TextSource::Web => FileKind::Web,
        }
    }
}

/// The shared import steps after reading: rank the sheets, recognize, and
/// build the draft.
pub(crate) fn parse_workbook(
    kind: FileKind,
    workbook: &grid::Workbook,
    sha256: String,
    file_name: &str,
    sheet_names: Option<Vec<String>>,
    other_sheets: OtherSheets,
) -> CoreResult<ImportDraft> {
    let ranking = sheet_score::rank_sheets(workbook);
    let selected = chosen_sheets(&ranking, sheet_names);
    if selected.is_empty() {
        return Err(CoreError::NoProgramFound);
    }

    let mut report = ParseReport::default();
    let mut rows = Vec::new();
    let mut next_id = 1u32;
    let mut recognizer_name = String::new();
    let mut confidence = 0.0f32;

    for name in &selected {
        let sheet = workbook
            .sheet(name)
            .ok_or_else(|| CoreError::internal(format!("no sheet named '{name}'")))?;
        // A known layout first; otherwise the line-by-line fallback (import
        // phase 2). A sheet where even the fallback finds no exercise is
        // refused.
        let recognizer: Box<dyn recognize::Recognizer> = match recognize::registry()
            .into_iter()
            .find(|r| r.accepts(sheet))
        {
            Some(r) => r,
            None if recognize::Recognizer::accepts(
                &recognize::fallback::FallbackRecognizer,
                sheet,
            ) =>
            {
                report.push(
                        Severity::Info,
                        model::Src {
                            sheet: name.clone(),
                            row: None,
                            col: None,
                            raw: String::new(),
                        },
                        "",
                        "This layout wasn't recognized, so PixelLift read it line by line. Check every row before saving.",
                        None,
                    );
                Box::new(recognize::fallback::FallbackRecognizer)
            }
            None => {
                return Err(CoreError::UnsupportedLayout {
                    detected: kind.as_str().into(),
                });
            }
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

    // A10: the weekly schedule sheet is not imported; say so. A text-only
    // sheet ("Guidelines": warm-up, rest, stop if it hurts) becomes program
    // notes (JBN-decision 2026-12-02).
    for s in workbook
        .sheets
        .iter()
        .filter(|_| other_sheets == OtherSheets::Import)
    {
        let lower = s.name.to_ascii_lowercase().replace(['_', '-'], " ");
        let schedule = lower.contains("split") || lower.contains("weekly");
        if selected.contains(&s.name) {
            continue;
        }
        let message = if schedule {
            format!("Sheet '{}' (weekly schedule) not imported", s.name)
        } else if is_text_only(s) {
            rows.extend(assemble::note_rows_from_sheet(s, &mut next_id));
            format!("Sheet '{}' imported as program notes", s.name)
        } else {
            continue;
        };
        let src = model::Src {
            sheet: s.name.clone(),
            row: None,
            col: None,
            raw: String::new(),
        };
        report.push(Severity::Info, src, s.name.clone(), message, None);
    }

    let sheet_for_src = selected.first().cloned().unwrap_or_default();
    let mut built = assemble::build_from_rows(&sheet_for_src, &rows)?;
    report.items.extend(built.row_report.items);
    // `build_from_rows` reads every row as fresh text, so a recognizer's
    // warning on a row (a date in the reps, an unsure packed line) didn't
    // show on the row. Mark it unsure, as photo reading does.
    for row in &mut built.rows {
        let warned = report
            .items
            .iter()
            .any(|i| i.severity == Severity::Warning && i.row_id == Some(row.row_id));
        if warned && row.status == assemble::RowStatus::Ok {
            row.status = assemble::RowStatus::Unsure;
        }
    }

    Ok(ImportDraft {
        source_file_name: file_name.to_string(),
        source_sha256: sha256,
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

/// A sheet of advice, not a program: at most 40 rows, no recognizer (not
/// even the line-by-line fallback) finds an exercise in it, and every cell
/// has a letter, so calculators and number tables are left out.
fn is_text_only(sheet: &grid::Sheet) -> bool {
    let mut rows: Vec<u32> = sheet.cells.iter().map(|c| c.row).collect();
    rows.dedup();
    !rows.is_empty()
        && rows.len() <= 40
        && sheet
            .cells
            .iter()
            .all(|c| c.text.trim().is_empty() || c.text.chars().any(|ch| ch.is_alphabetic()))
        && !recognize::registry().iter().any(|r| r.accepts(sheet))
        && !recognize::Recognizer::accepts(&recognize::fallback::FallbackRecognizer, sheet)
}

/// Restores a draft saved by the app (`ImportDraft` as JSON, written by Rust).
///
/// # Errors
///
/// [`CoreError::Internal`] if the JSON isn't a draft.
pub fn import_draft_from_json(json: &str) -> CoreResult<ImportDraft> {
    serde_json::from_str(json).map_err(|e| CoreError::internal(format!("draft JSON: {e}")))
}

/// The draft as JSON, for the app to save.
///
/// # Errors
///
/// [`CoreError::Internal`] if encoding fails, which would be a bug.
pub fn import_draft_to_json(draft: &ImportDraft) -> CoreResult<String> {
    serde_json::to_string(draft).map_err(|e| CoreError::internal(format!("draft JSON: {e}")))
}

/// A live preview of an exercise cell for the row editor.
///
/// # Errors
///
/// [`CoreError::InvalidText`] if the cell is empty.
pub fn preview_exercise_cell(text: &str) -> CoreResult<ExercisePreview> {
    preview::preview_exercise_cell(text)
}

/// A live preview of a prescription for the row editor.
///
/// # Errors
///
/// [`CoreError::InvalidText`] if the grammar can't read the text.
///
/// # Examples
///
/// ```
/// let p = workout_core::preview_prescription("3x12").unwrap();
/// assert_eq!(p.parsed.groups.len(), 1);
/// ```
pub fn preview_prescription(text: &str) -> CoreResult<PrescriptionPreview> {
    preview::preview_prescription(text)
}

/// Applies a review-screen quick button to one row (or two, for
/// [`QuickAction::MergeWithNext`]). The returned rows parse again without error.
///
/// # Errors
///
/// [`CoreError::InvalidText`] if a row's text can't be read, or
/// [`CoreError::Internal`] if no row is given or the action doesn't fit the
/// rows (for example a merge without a next row).
pub fn apply_quick_action(rows: Vec<RowText>, action: QuickAction) -> CoreResult<Vec<RowText>> {
    rewrite::apply_quick_action(rows, action)
}

/// Saves a version: re-parses every edited row and returns the program JSON.
///
/// # Errors
///
/// [`CoreError::Internal`] if `draft_json` isn't a draft, plus the errors of
/// [`assemble::build_program`].
pub fn build_program(draft_json: &str, rows: Vec<RowText>) -> CoreResult<BuiltProgram> {
    let draft = import_draft_from_json(draft_json)?;
    assemble::build_program(&draft, &rows)
}

/// Decodes stored program JSON (see [`codec::from_json`]).
///
/// # Errors
///
/// [`CoreError::Internal`] if the JSON isn't a program this build can read.
pub fn program_from_json(json: &str) -> CoreResult<Program> {
    codec::from_json(json)
}

/// The prescription copy stored with each logged set.
///
/// # Errors
///
/// [`CoreError::Internal`] if the program JSON can't be read or `slot_ref`
/// points at no slot.
pub fn slot_snapshot_json(program_json: &str, slot_ref: SlotRef) -> CoreResult<String> {
    let program = codec::from_json(program_json)?;
    let slot = program
        .slot(slot_ref)
        .ok_or_else(|| CoreError::internal(format!("no slot at {slot_ref:?}")))?;
    serde_json::to_string(slot).map_err(|e| CoreError::internal(format!("encode slot: {e}")))
}

/// The consent-only diagnostics bundle (see
/// [`diagnostics::diagnostics_bundle`]).
///
/// # Errors
///
/// As [`diagnostics::diagnostics_bundle`].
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
