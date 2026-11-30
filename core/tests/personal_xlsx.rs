//! M2a gate: the author's personal `.xlsx` (round 2 amendments A1-A3).
//! 100% of counted fields must be correct.

mod common;

use common::{load_expected, read_fixture, score};
use workout_core::grid::{Cell, CellKind, Sheet, normalize_text};
use workout_core::recognize::{Recognizer, RowRole, header_table::HeaderTableRecognizer};
use workout_core::report::Severity;
use workout_core::{CoreError, RowKind, parse_spreadsheet};

const FILE: &str = "personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx";

#[test]
fn gate_all_counted_fields_correct() {
    let bytes = read_fixture(FILE);
    let draft = parse_spreadsheet(&bytes, "program.xlsx", None).expect("parses");
    let expected = load_expected("personal_xlsx/expected/program.json");
    let s = score(&draft, &expected);
    assert!(
        s.wrong.is_empty(),
        "accuracy {:.1}% ({}/{}), wrong fields:\n{}",
        s.accuracy() * 100.0,
        s.correct,
        s.total,
        s.wrong.join("\n")
    );
    let labels: Vec<_> = draft.program.weeks[0]
        .days
        .iter()
        .map(|d| d.label.clone())
        .collect();
    assert_eq!(labels, expected.days);
}

#[test]
fn training_sheet_is_preselected_over_the_workout_log() {
    let bytes = read_fixture(FILE);
    let draft = parse_spreadsheet(&bytes, "program.xlsx", None).unwrap();
    assert_eq!(draft.selected_sheets, ["Training_#1"]);
    assert_eq!(draft.sheet_ranking[0].name, "Training_#1");
    assert_eq!(draft.recognizer, "header_table");
}

#[test]
fn workout_log_never_matches_the_personal_header() {
    let bytes = read_fixture(FILE);
    // Import phase 2: a sheet no recognizer accepts goes to the line-by-line
    // fallback (or is refused if it has no exercise), never the header table.
    match parse_spreadsheet(&bytes, "program.xlsx", Some(vec!["Workout Log".into()])) {
        Err(CoreError::UnsupportedLayout { .. }) => {}
        Ok(draft) => assert_eq!(draft.recognizer, "fallback"),
        Err(e) => panic!("unexpected error {e:?}"),
    }
}

#[test]
fn guidance_becomes_the_slot_note_and_actual_columns_are_reported_once() {
    let bytes = read_fixture(FILE);
    let draft = parse_spreadsheet(&bytes, "program.xlsx", None).unwrap();
    let bench = draft
        .rows
        .iter()
        .find(|r| r.kind == RowKind::Exercise && r.exercise_text == "Barbell bench press")
        .unwrap();
    assert_eq!(
        bench.note.as_deref(),
        Some("135 lb baseline; Week 1 was 3×5")
    );
    assert_eq!(bench.prescription_text, "3sets 5-8 reps");
    let ignored: Vec<_> = draft
        .report
        .items
        .iter()
        .filter(|i| i.message.contains("ignored"))
        .map(|i| i.raw.clone())
        .collect();
    assert_eq!(ignored, ["Actual weight", "Actual reps"]);
    // A10: the weekly schedule sheet is mentioned, not imported.
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.severity == Severity::Info && i.message.contains("Split_Training"))
    );
    // No warnings or unreadable items for this clean file.
    assert_eq!(
        draft.report.count(Severity::Warning),
        0,
        "{:#?}",
        draft.report
    );
    assert_eq!(draft.report.count(Severity::Unreadable), 0);
}

/// Import phase 2 gate: layouts no recognizer accepts import through the
/// line-by-line fallback with nothing lost; a sheet where it finds no
/// exercise is still refused.
#[test]
fn liftvault_files_import_through_the_fallback_with_nothing_lost() {
    for (name, exercises) in [
        (
            "8 Week Mass Building Hypertrophy Workout _ LiftVault.com.xlsx",
            27,
        ),
        (
            "Power Muscle Burn 5-Day Powerbuilding Split _ LiftVault.com.xlsx",
            22,
        ),
    ] {
        let bytes = read_fixture(&format!("liftvault/{name}"));
        let draft =
            parse_spreadsheet(&bytes, name, None).unwrap_or_else(|e| panic!("{name}: {e:?}"));
        assert_eq!(draft.recognizer, "fallback", "{name}");
        let exercise_rows: Vec<_> = draft
            .rows
            .iter()
            .filter(|r| r.kind == workout_core::RowKind::Exercise)
            .collect();
        assert_eq!(exercise_rows.len(), exercises, "{name}");
        assert!(
            draft
                .rows
                .iter()
                .all(|r| r.status == workout_core::RowStatus::Ok),
            "{name}: every row reads"
        );
        assert!(
            draft
                .report
                .items
                .iter()
                .any(|i| i.message.contains("line by line")),
            "{name}: the review screen says the layout wasn't recognized"
        );
        // Nothing lost: every non-empty row of the sheet is a draft row, or
        // a day heading kept as a day's label.
        let (_, workbook) = workout_core::reader::read(&bytes).unwrap();
        let sheet = workbook.sheet(&draft.selected_sheets[0]).unwrap();
        let labels: Vec<&str> = draft
            .rows
            .iter()
            .filter(|r| r.kind == workout_core::RowKind::DayHeading)
            .map(|r| r.exercise_text.as_str())
            .collect();
        for row in sheet.row_numbers() {
            let first = &sheet.row(row)[0].text;
            let kept = draft.rows.iter().any(|r| r.src.row == Some(row))
                || labels.contains(&first.as_str());
            assert!(kept, "{name}: row {row} ({first}) was dropped");
        }
    }

    // Import phase 3: RPE lists, week headings and `x N sets` after the target.
    let name = "Barbell Medicine Free Strongman Program _ LiftVault.com.xlsx";
    let draft = parse_spreadsheet(&read_fixture(&format!("liftvault/{name}")), name, None)
        .unwrap_or_else(|e| panic!("{name}: {e:?}"));
    assert_eq!(draft.recognizer, "fallback");
    let labels: Vec<&str> = draft
        .rows
        .iter()
        .filter(|r| r.kind == workout_core::RowKind::DayHeading)
        .map(|r| r.exercise_text.as_str())
        .collect();
    assert_eq!(labels.first(), Some(&"Week 1 \u{00B7} Day 1"));
    assert!(labels.contains(&"Week 2 \u{00B7} Day 1"), "{labels:?}");
    let deadlift = draft
        .rows
        .iter()
        .find(|r| r.exercise_text == "Deadlift")
        .expect("deadlift");
    assert_eq!(deadlift.status, workout_core::RowStatus::Ok);
    assert_eq!(
        deadlift.prescription_text,
        "6 reps @ RPE 6, 7, 8 (1 set each)"
    );
}

// --- Small generated sheets -------------------------------------------------

fn cell(row: u32, col: u32, text: &str) -> Cell {
    Cell {
        row,
        col,
        raw: text.into(),
        text: normalize_text(text),
        kind: CellKind::Text,
    }
}

fn sheet(rows: &[&[&str]]) -> Sheet {
    let mut cells = Vec::new();
    for (r, cols) in rows.iter().enumerate() {
        for (c, text) in cols.iter().enumerate() {
            if !text.is_empty() {
                cells.push(cell(r as u32 + 1, c as u32 + 1, text));
            }
        }
    }
    Sheet::new("T", cells)
}

#[test]
fn fill_down_blank_day_cells() {
    let s = sheet(&[
        &["Session", "Exercise", "Sets", "Reps"],
        &["Day A", "Squat", "3", "5"],
        &["", "Row", "3", "8"],
        &["Day B", "Press", "2", "10"],
    ]);
    let rec = HeaderTableRecognizer.recognize(&s);
    let days: Vec<_> = rec
        .rows
        .iter()
        .filter(|r| r.role == RowRole::Exercise)
        .map(|r| r.day_label.clone().unwrap())
        .collect();
    assert_eq!(days, ["Day A", "Day A", "Day B"]);
}

#[test]
fn blank_sets_cell_is_unsure() {
    use workout_core::assemble::{build_from_rows, rows_from_recognition};
    use workout_core::report::ParseReport;
    let s = sheet(&[
        &["Day", "Exercise", "Sets", "Rep target"],
        &["Mon", "Squat", "", "10-12"],
    ]);
    let rec = HeaderTableRecognizer.recognize(&s);
    let mut report = ParseReport::default();
    let rows = rows_from_recognition("T", &rec, &mut 1, &mut report);
    let built = build_from_rows("T", &rows).unwrap();
    let squat = built
        .rows
        .iter()
        .find(|r| r.kind == RowKind::Exercise)
        .unwrap();
    assert_eq!(squat.status, workout_core::RowStatus::Unsure);
    assert!(
        built
            .row_report
            .items
            .iter()
            .any(|i| i.message.contains("sets missing"))
    );
}

#[test]
fn date_in_reps_column_is_a_warning() {
    let mut s = sheet(&[
        &["Workout", "Exercise", "Sets", "Reps"],
        &["Mon", "Squat", "3", "2026-10-12"],
    ]);
    for c in &mut s.cells {
        if c.text == "2026-10-12" {
            c.kind = CellKind::DateIso;
        }
    }
    let rec = HeaderTableRecognizer.recognize(&s);
    let row = rec
        .rows
        .iter()
        .find(|r| r.role == RowRole::Exercise)
        .unwrap();
    assert_eq!(row.warnings.len(), 1);
}

#[test]
fn a_sheet_with_a_date_column_is_a_log() {
    let s = sheet(&[
        &["Date", "Session", "Exercise", "Sets", "Reps"],
        &["2026-11-16", "Monday A", "Bench", "3", "5"],
    ]);
    assert!(!HeaderTableRecognizer.accepts(&s));
}

// --- Saving a version -------------------------------------------------------

#[test]
fn build_program_from_unchanged_rows_equals_the_import() {
    use workout_core::{
        RowText, SlotRef, build_program, import_draft_from_json, program_from_json,
        slot_snapshot_json,
    };
    let bytes = read_fixture(FILE);
    let draft = parse_spreadsheet(&bytes, "program.xlsx", None).unwrap();
    let json = workout_core::import_draft_to_json(&draft).unwrap();
    assert_eq!(import_draft_from_json(&json).unwrap(), draft);

    let rows: Vec<RowText> = draft.rows.iter().map(RowText::from).collect();
    let built = build_program(&json, rows.clone()).unwrap();
    assert_eq!(
        program_from_json(&built.program_json).unwrap(),
        draft.program
    );
    assert_eq!(
        built.day_labels,
        [
            "Monday · Full Body A",
            "Wednesday · Full Body B",
            "Friday · Full Body C"
        ]
    );

    // Editing a row's text changes only that slot.
    let mut edited = rows;
    let bench = edited
        .iter_mut()
        .find(|r| r.exercise_text == "Barbell bench press")
        .unwrap();
    bench.prescription_text = "4sets 5-8 reps".into();
    let built = build_program(&json, edited).unwrap();
    let program = program_from_json(&built.program_json).unwrap();
    let snapshot = slot_snapshot_json(
        &built.program_json,
        SlotRef {
            week_template: 0,
            day: 0,
            block: 0,
            slot: 0,
        },
    )
    .unwrap();
    assert!(snapshot.contains("\"n\":4"), "{snapshot}");
    assert_eq!(program.weeks[0].days.len(), 3);
}

// --- M4 gate input: the deliberately broken file ----------------------------

#[test]
fn broken_fixture_shows_every_review_state() {
    use workout_core::RowStatus;
    let bytes = read_fixture("review_broken/broken_program.xlsx");
    let draft = parse_spreadsheet(&bytes, "broken.xlsx", None).expect("parses");
    let status = |name: &str| {
        draft
            .rows
            .iter()
            .find(|r| r.kind == RowKind::Exercise && r.exercise_text == name)
            .unwrap_or_else(|| panic!("row {name}"))
            .status
    };
    assert_eq!(status("Bench press"), RowStatus::Ok);
    assert_eq!(status("Squat"), RowStatus::Unsure);
    assert_eq!(status("Barbell row"), RowStatus::Unreadable);
    assert_eq!(status("Walking lunge"), RowStatus::Unreadable);
    assert_eq!(status("Cable fly (15 reps high)"), RowStatus::Unreadable);
    assert_eq!(status("Plank"), RowStatus::Ok);
    assert_eq!(status("Leg press - Leg curl"), RowStatus::Ok);
    // The row with no exercise name is reported, not dropped.
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.message.contains("not understood"))
    );
    // The date in the reps column is reported as a warning.
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.message.contains("holds a date"))
    );
}
