//! Builds the program draft from recognized rows, and rebuilds a program from
//! edited rows (design entry #18, review round 1 Item 1).

use std::collections::HashMap;

use serde::{Deserialize, Serialize};

use crate::error::{CoreError, CoreResult};
use crate::grammar::{canonical, parse_exercise_cell, parse_prescription};
use crate::model::{
    Block, Count, Day, Note, NoteKind, Program, Rest, SetGroup, Slot, Src, Target, WeekRange,
    WeekTemplate,
};
use crate::reader::FileKind;
use crate::recognize::{Recognition, RowRole};
use crate::report::{ParseReport, Severity, where_text};
use crate::sheet_score::SheetScore;

/// What a [`DraftRow`] holds.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RowKind {
    /// An exercise line with its prescription.
    Exercise,
    /// A day heading such as "Day 1".
    DayHeading,
    /// A section label inside a day, such as "Warm-up".
    SectionLabel,
    /// A program note.
    Note,
}

/// Where a [`DraftRow`] came from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Origin {
    /// Read from the file.
    Parsed,
    /// Added by the lifter on the review screen.
    Added,
}

/// How well a [`DraftRow`] was read.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RowStatus {
    /// Read cleanly.
    Ok,
    /// Read, but something needs a look (a warning).
    Unsure,
    /// Couldn't be read; it must be fixed or acknowledged before saving.
    Unreadable,
}

/// One row of the review screen.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DraftRow {
    /// A stable id for this row within the draft.
    pub row_id: u32,
    /// The day the row belongs to, if any (0-based).
    pub day_index: Option<u32>,
    /// The title of the block the row is in, if any.
    pub block_title: Option<String>,
    /// What the row holds.
    pub kind: RowKind,
    /// Whether it was read or added.
    pub origin: Origin,
    /// Where the row came from.
    pub src: Src,
    /// For exercise rows the exercise cell; for other kinds, the row's text.
    pub exercise_text: String,
    /// For exercise rows, the prescription text; empty for other kinds.
    pub prescription_text: String,
    /// The slot note (for example "Starting guidance" in a header table).
    pub note: Option<String>,
    /// For note rows: what kind of program note it is.
    pub note_kind: Option<NoteKind>,
    /// How well the row was read.
    pub status: RowStatus,
}

/// The editable text of a row, sent back from the review screen.
/// Rows created by a quick action have `row_id` 0; the app assigns a new id.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RowText {
    /// The [`DraftRow::row_id`] this text belongs to, or 0 for a new row.
    pub row_id: u32,
    /// What the row holds.
    pub kind: RowKind,
    /// The exercise text (or the row's text for other kinds).
    pub exercise_text: String,
    /// The prescription text.
    pub prescription_text: String,
    /// True when the lifter acknowledged an unreadable row, so it's kept as text.
    pub acknowledged: bool,
}

impl From<&DraftRow> for RowText {
    fn from(r: &DraftRow) -> Self {
        RowText {
            row_id: r.row_id,
            kind: r.kind,
            exercise_text: r.exercise_text.clone(),
            prescription_text: r.prescription_text.clone(),
            acknowledged: false,
        }
    }
}

/// Everything the review screen needs: the program as read, its rows, which
/// sheets were used and why, and the report of problems. Saved by the app as
/// JSON ([`crate::import_draft_to_json`]) until the lifter saves the program.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ImportDraft {
    /// The file name the lifter picked.
    pub source_file_name: String,
    /// The file's SHA-256, in lowercase hex.
    pub source_sha256: String,
    /// The spreadsheet format.
    pub file_kind: FileKind,
    /// Every sheet with its score, best first ([`crate::sheet_score`]).
    pub sheet_ranking: Vec<SheetScore>,
    /// The sheets the program was read from.
    pub selected_sheets: Vec<String>,
    /// The name of the [`crate::recognize::Recognizer`] that read the sheet.
    pub recognizer: String,
    /// The recognizer's confidence, from 0 to 1.
    pub confidence: f32,
    /// The program as read.
    pub program: Program,
    /// One row per review-screen line.
    pub rows: Vec<DraftRow>,
    /// Everything skipped, unsure or unreadable.
    pub report: ParseReport,
}

/// A saved program version, ready for the app to store.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BuiltProgram {
    /// The program, as program JSON ([`crate::codec`]).
    pub program_json: String,
    /// The [`ParseReport`] as JSON.
    pub report_json: String,
    /// Each day's label, in order, for the app's day picker.
    pub day_labels: Vec<String>,
}

/// Turns a recognition into draft rows plus the items that don't belong to a
/// row (noise, ignored columns). Row ids start at `next_id`.
pub fn rows_from_recognition(
    sheet: &str,
    rec: &Recognition,
    next_id: &mut u32,
    report: &mut ParseReport,
) -> Vec<DraftRow> {
    let mut out = Vec::new();
    let mut last_day: Option<String> = None;
    let mut alloc = || {
        let id = *next_id;
        *next_id += 1;
        id
    };

    for col in &rec.columns {
        if col.role == crate::recognize::ColumnRole::Ignored && !col.header.is_empty() {
            report.push(
                Severity::Info,
                Src {
                    sheet: sheet.into(),
                    row: None,
                    col: Some(col.col),
                    raw: col.header.clone(),
                },
                col.header.clone(),
                format!(
                    "Column {} '{}' ignored",
                    crate::report::column_letter(col.col),
                    col.header
                ),
                None,
            );
        }
    }

    for r in &rec.rows {
        let src = Src::cell(sheet, r.row, r.exercise_col.unwrap_or(1), &r.raw);
        match r.role {
            RowRole::Blank | RowRole::Header => {}
            RowRole::Noise => report.push(
                Severity::Warning,
                src.clone(),
                r.raw.clone(),
                format!("{}: not understood '{}'", where_text(&src), r.raw),
                None,
            ),
            RowRole::Banner | RowRole::Title | RowRole::ProgramNote => {
                let text = r.text.clone().unwrap_or_else(|| r.raw.clone());
                let note_kind = note_kind_for(&text, r.role);
                out.push(DraftRow {
                    row_id: alloc(),
                    day_index: None,
                    block_title: None,
                    kind: RowKind::Note,
                    origin: Origin::Parsed,
                    src,
                    exercise_text: text,
                    prescription_text: String::new(),
                    note: None,
                    note_kind: Some(note_kind),
                    status: RowStatus::Ok,
                });
            }
            RowRole::DayHeading | RowRole::SectionLabel => {
                let kind = if r.role == RowRole::DayHeading {
                    RowKind::DayHeading
                } else {
                    RowKind::SectionLabel
                };
                out.push(DraftRow {
                    row_id: alloc(),
                    day_index: None,
                    block_title: None,
                    kind,
                    origin: Origin::Parsed,
                    src,
                    exercise_text: r.text.clone().unwrap_or_else(|| r.raw.clone()),
                    prescription_text: String::new(),
                    note: None,
                    note_kind: None,
                    status: RowStatus::Ok,
                });
            }
            RowRole::Exercise => {
                // Day-column layouts: a new day starts when the label changes.
                if let Some(day) = &r.day_label
                    && last_day.as_ref() != Some(day)
                {
                    out.push(DraftRow {
                        row_id: alloc(),
                        day_index: None,
                        block_title: None,
                        kind: RowKind::DayHeading,
                        origin: Origin::Parsed,
                        src: Src::cell(sheet, r.row, 1, day),
                        exercise_text: day.clone(),
                        prescription_text: String::new(),
                        note: None,
                        note_kind: None,
                        status: RowStatus::Ok,
                    });
                    last_day = Some(day.clone());
                }
                let id = alloc();
                for w in &r.warnings {
                    // With the row's id, so the review screen can show it on the row.
                    report.push(
                        Severity::Warning,
                        src.clone(),
                        r.raw.clone(),
                        format!("{}: {w}", where_text(&src)),
                        Some(id),
                    );
                }
                // Show canonical text when the composed text parses.
                let prescription = r.prescription_text.clone().unwrap_or_default();
                let prescription = parse_prescription(&prescription)
                    .ok()
                    .and_then(|p| canonical::write_prescription(&p.groups).ok())
                    .unwrap_or(prescription);
                out.push(DraftRow {
                    row_id: id,
                    day_index: None,
                    block_title: None,
                    kind: RowKind::Exercise,
                    origin: Origin::Parsed,
                    src,
                    exercise_text: r.exercise_text.clone().unwrap_or_default(),
                    prescription_text: prescription,
                    note: r.note.clone(),
                    note_kind: None,
                    status: RowStatus::Ok,
                });
            }
        }
    }
    out
}

/// Note rows for a text-only sheet, one per spreadsheet row with its cells
/// joined by spaces (the tester's "Guidelines" sheet; JBN-decision
/// 2026-12-02). The caller decides that the sheet is text only.
pub(crate) fn note_rows_from_sheet(sheet: &crate::grid::Sheet, next_id: &mut u32) -> Vec<DraftRow> {
    let mut out = Vec::new();
    let mut rows: Vec<u32> = sheet.cells.iter().map(|c| c.row).collect();
    rows.dedup();
    for row in rows {
        let cells: Vec<&crate::grid::Cell> = sheet.cells.iter().filter(|c| c.row == row).collect();
        let text = cells
            .iter()
            .map(|c| c.text.trim())
            .filter(|t| !t.is_empty())
            .collect::<Vec<_>>()
            .join(" ");
        if text.is_empty() {
            continue;
        }
        let raw = cells
            .iter()
            .map(|c| c.raw.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        let id = *next_id;
        *next_id += 1;
        out.push(DraftRow {
            row_id: id,
            day_index: None,
            block_title: None,
            kind: RowKind::Note,
            origin: Origin::Parsed,
            src: Src::cell(&sheet.name, row, cells[0].col, &raw),
            note_kind: Some(note_kind_for(&text, RowRole::ProgramNote)),
            exercise_text: text,
            prescription_text: String::new(),
            note: None,
            status: RowStatus::Ok,
        });
    }
    out
}

fn note_kind_for(text: &str, role: RowRole) -> NoteKind {
    let lower = text.to_ascii_lowercase();
    if lower.starts_with("rest:") || lower.starts_with("rest ") {
        NoteKind::RestRule
    } else if lower.starts_with("warm up") || lower.starts_with("warm-up") {
        NoteKind::WarmUp
    } else {
        match role {
            RowRole::Banner => NoteKind::Banner,
            RowRole::Title => NoteKind::Title,
            _ => NoteKind::Other,
        }
    }
}

/// `Rest: one minute` -> 60 seconds (review round 1 Item 2 word table).
pub fn parse_rest(text: &str) -> Rest {
    let lower = text.to_ascii_lowercase();
    let body = lower.split_once(':').map_or(lower.as_str(), |(_, b)| b);
    let words = [
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    ];
    let mut number: Option<u32> = None;
    let mut seconds = None;
    for token in body.split(|c: char| !c.is_ascii_alphanumeric()) {
        if token.is_empty() {
            continue;
        }
        if let Ok(n) = token.parse::<u32>() {
            number = Some(n);
        } else if let Some(i) = words.iter().position(|w| *w == token) {
            number = Some(i as u32 + 1);
        } else if token.starts_with("min") {
            seconds = number.map(|n| n.saturating_mul(60));
            break;
        } else if token.starts_with("sec") || token == "s" {
            seconds = number;
            break;
        }
    }
    Rest {
        seconds,
        raw: text.to_string(),
    }
}

/// The result of building a program from rows.
pub struct Built {
    /// The program built from the rows.
    pub program: Program,
    /// Problems found while parsing the rows.
    pub row_report: ParseReport,
    /// The rows, with their status updated.
    pub rows: Vec<DraftRow>,
}

/// Builds the program from rows in order. Used by both the importer and
/// `build_program`, so a saved version is parsed exactly like a fresh import.
///
/// # Errors
///
/// [`CoreError::NoProgramFound`] if no day has an exercise row. Rows the
/// grammar can't read don't fail the build; they're reported.
pub fn build_from_rows(sheet: &str, rows: &[DraftRow]) -> CoreResult<Built> {
    let mut report = ParseReport::default();
    let mut notes = Vec::new();
    let mut default_rest = None;
    let mut days: Vec<Day> = Vec::new();
    let mut block_title: Option<String> = None;
    let mut out_rows = Vec::with_capacity(rows.len());

    for row in rows {
        let mut row = row.clone();
        row.status = RowStatus::Ok;
        match row.kind {
            RowKind::Note => {
                let kind = row.note_kind.unwrap_or(NoteKind::Other);
                if kind == NoteKind::RestRule {
                    default_rest = Some(parse_rest(&row.exercise_text));
                }
                notes.push(Note {
                    kind,
                    text: row.exercise_text.clone(),
                    src: row.src.clone(),
                });
            }
            RowKind::DayHeading => {
                days.push(Day {
                    label: row.exercise_text.clone(),
                    rest_day: false,
                    blocks: Vec::new(),
                    src: row.src.clone(),
                });
                block_title = None;
            }
            RowKind::SectionLabel => {
                block_title = Some(row.exercise_text.trim_end_matches(':').trim().to_string());
            }
            RowKind::Exercise => {
                if days.is_empty() {
                    report.push(
                        Severity::Warning,
                        row.src.clone(),
                        row.exercise_text.clone(),
                        format!(
                            "{}: exercise before any day heading; put in 'Day 1'",
                            where_text(&row.src)
                        ),
                        Some(row.row_id),
                    );
                    days.push(Day {
                        label: "Day 1".into(),
                        rest_day: false,
                        blocks: Vec::new(),
                        src: row.src.clone(),
                    });
                }
                let (block, status) =
                    build_exercise_block(&row, block_title.clone(), &default_rest, &mut report);
                row.status = status;
                if let Some(day) = days.last_mut() {
                    day.blocks.push(block);
                }
            }
        }
        row.day_index = days.len().checked_sub(1).map(|i| i as u32);
        row.block_title = block_title.clone();
        out_rows.push(row);
    }

    let has_exercise = days.iter().any(|d| {
        d.blocks
            .iter()
            .any(|b| matches!(b, Block::Exercises { .. }))
    });
    if !has_exercise {
        return Err(CoreError::NoProgramFound);
    }

    let program = Program {
        schema_version: crate::codec::SCHEMA_VERSION,
        title: notes
            .iter()
            .find(|n| n.kind == NoteKind::Title)
            .map(|n| n.text.clone()),
        notes,
        default_rest,
        weeks: vec![WeekTemplate {
            applies_to: WeekRange::Open,
            days,
        }],
        src: Some(Src {
            sheet: sheet.into(),
            row: None,
            col: None,
            raw: String::new(),
        }),
    };
    Ok(Built {
        program,
        row_report: report,
        rows: out_rows,
    })
}

fn build_exercise_block(
    row: &DraftRow,
    title: Option<String>,
    rest: &Option<Rest>,
    report: &mut ParseReport,
) -> (Block, RowStatus) {
    let src = &row.src;
    let here = where_text(src);
    let mut status = RowStatus::Ok;
    let worse = |s: RowStatus, status: &mut RowStatus| {
        if s as u8 > *status as u8 {
            *status = s;
        }
    };

    let cell = match parse_exercise_cell(&row.exercise_text) {
        Ok(c) => c,
        Err(e) => {
            report.push(
                Severity::Unreadable,
                src.clone(),
                row.exercise_text.clone(),
                format!(
                    "{here}: could not read the exercise '{}': {e}",
                    row.exercise_text
                ),
                Some(row.row_id),
            );
            return (
                Block::Raw {
                    text: row.exercise_text.clone(),
                },
                RowStatus::Unreadable,
            );
        }
    };

    let mut groups: Vec<SetGroup> = Vec::new();
    if row.prescription_text.trim().is_empty() {
        worse(RowStatus::Unsure, &mut status);
        report.push(
            Severity::Warning,
            src.clone(),
            row.exercise_text.clone(),
            format!("{here}: no sets or reps for '{}'", row.exercise_text),
            Some(row.row_id),
        );
    } else {
        match parse_prescription(&row.prescription_text) {
            Ok(p) => {
                for w in &p.warnings {
                    worse(RowStatus::Unsure, &mut status);
                    report.push(
                        Severity::Warning,
                        src.clone(),
                        row.prescription_text.clone(),
                        format!("{here}: {}", w.message),
                        Some(row.row_id),
                    );
                }
                if p.groups.iter().any(|g| g.count == Count::Open) {
                    worse(RowStatus::Unsure, &mut status);
                    report.push(
                        Severity::Warning,
                        src.clone(),
                        row.prescription_text.clone(),
                        format!("{here}: sets missing in '{}'", row.prescription_text),
                        Some(row.row_id),
                    );
                }
                groups = p.groups;
            }
            Err(e) => {
                worse(RowStatus::Unreadable, &mut status);
                report.push(
                    Severity::Unreadable,
                    src.clone(),
                    row.prescription_text.clone(),
                    format!(
                        "{here}: could not read the sets and reps '{}': {e}",
                        row.prescription_text
                    ),
                    Some(row.row_id),
                );
                groups.push(SetGroup::new(
                    Count::Open,
                    Target::Unparsed {
                        text: row.prescription_text.clone(),
                    },
                ));
            }
        }
    }

    if let Some(each) = &cell.each_target {
        for g in groups.iter_mut().filter(|g| !g.is_drop_set()) {
            if g.target == Target::None {
                g.target = each.clone();
            }
        }
    }
    if cell.unparsed {
        worse(RowStatus::Unreadable, &mut status);
        report.push(
            Severity::Unreadable,
            src.clone(),
            row.exercise_text.clone(),
            format!("{here}: could not read reps in '{}'", row.exercise_text),
            Some(row.row_id),
        );
        if groups.is_empty() {
            groups.push(SetGroup::new(Count::Open, Target::None));
        }
        for g in groups.iter_mut().filter(|g| !g.is_drop_set()) {
            if g.target == Target::None {
                g.target = Target::Unparsed {
                    text: row.exercise_text.clone(),
                };
            }
        }
    }

    let note = match (&row.note, &cell.note) {
        (Some(a), Some(b)) => Some(format!("{a} / {b}")),
        (Some(a), None) => Some(a.clone()),
        (None, b) => b.clone(),
    };
    let slots = cell
        .members
        .iter()
        .map(|name| Slot {
            options: vec![name.clone()],
            sets: groups.clone(),
            note: note.clone(),
            src: src.clone(),
        })
        .collect();

    (
        Block::Exercises {
            title,
            slots,
            rest: rest.clone(),
        },
        status,
    )
}

/// Rebuilds a program from the saved draft and the edited rows
/// (review round 1 Item 1). Rows are matched to the draft by `row_id`.
///
/// # Errors
///
/// [`CoreError::NoProgramFound`] if the rows hold no day with an exercise, or
/// [`CoreError::Internal`] if the program can't be encoded.
pub fn build_program(draft: &ImportDraft, rows: &[RowText]) -> CoreResult<BuiltProgram> {
    let sheet = draft.selected_sheets.first().cloned().unwrap_or_default();
    let by_id: HashMap<u32, &DraftRow> = draft.rows.iter().map(|r| (r.row_id, r)).collect();
    let mut draft_rows = Vec::with_capacity(rows.len());
    // Rows whose text is as the draft had it: their import warnings (from a
    // recognizer or photo reading, which a rebuild doesn't run again) still
    // apply.
    let mut unchanged = std::collections::HashSet::new();
    let mut acknowledged = std::collections::HashSet::new();
    for (i, t) in rows.iter().enumerate() {
        let base = by_id.get(&t.row_id).filter(|_| t.row_id != 0);
        if let Some(b) = base
            && b.exercise_text == t.exercise_text
            && b.prescription_text == t.prescription_text
        {
            unchanged.insert(t.row_id);
        }
        let row = match base {
            Some(b) => DraftRow {
                kind: t.kind,
                exercise_text: t.exercise_text.clone(),
                prescription_text: t.prescription_text.clone(),
                ..(*b).clone()
            },
            None => DraftRow {
                row_id: if t.row_id == 0 {
                    1_000_000 + i as u32
                } else {
                    t.row_id
                },
                day_index: None,
                block_title: None,
                kind: t.kind,
                origin: Origin::Added,
                src: Src {
                    sheet: sheet.clone(),
                    row: None,
                    col: None,
                    raw: String::new(),
                },
                exercise_text: t.exercise_text.clone(),
                prescription_text: t.prescription_text.clone(),
                note: None,
                note_kind: (t.kind == RowKind::Note).then_some(NoteKind::Other),
                status: RowStatus::Ok,
            },
        };
        // By the id the row gets here: an added row (id 0) gets `1_000_000 + i`.
        if t.acknowledged {
            acknowledged.insert(row.row_id);
        }
        draft_rows.push(row);
    }

    let built = build_from_rows(&sheet, &draft_rows)?;
    let rebuilt: std::collections::HashSet<(u32, &str)> = built
        .row_report
        .items
        .iter()
        .filter_map(|i| i.row_id.map(|id| (id, i.message.as_str())))
        .collect();

    let mut report = ParseReport {
        items: draft
            .report
            .items
            .iter()
            .filter(|i| match i.row_id {
                None => true,
                // The rebuild makes the grammar warnings again; keep the rest
                // for rows the lifter didn't edit.
                Some(id) => unchanged.contains(&id) && !rebuilt.contains(&(id, i.message.as_str())),
            })
            .cloned()
            .collect(),
    };
    for item in &mut report.items {
        if item.severity == Severity::Warning
            && item.row_id.is_some_and(|id| acknowledged.contains(&id))
        {
            item.severity = Severity::Info;
        }
    }
    for mut item in built.row_report.items {
        // An acknowledged warning stays visible, but only as information.
        if item.severity == Severity::Warning
            && item.row_id.is_some_and(|id| acknowledged.contains(&id))
        {
            item.severity = Severity::Info;
        }
        report.items.push(item);
    }

    let day_labels = built
        .program
        .weeks
        .first()
        .map(|w| w.days.iter().map(|d| d.label.clone()).collect())
        .unwrap_or_default();
    Ok(BuiltProgram {
        program_json: crate::codec::to_json(&built.program)?,
        report_json: serde_json::to_string(&report)
            .map_err(|e| CoreError::internal(format!("encode report: {e}")))?,
        day_labels,
    })
}
