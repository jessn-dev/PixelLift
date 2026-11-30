//! Import phase 3: a CSV goes through the same recognizers as a spreadsheet.

use workout_core::{RowKind, RowStatus, parse_spreadsheet};

#[test]
fn a_header_table_csv_imports() {
    let csv = "Day,Exercise,Sets,Reps\nDay 1,Back squat,3,5\nDay 1,Bench press,3,8-10\nDay 2,Deadlift,1,5\n";
    let draft = parse_spreadsheet(csv.as_bytes(), "plan.csv", None).unwrap();
    assert_eq!(draft.file_kind.as_str(), "csv");
    let exercises: Vec<&str> = draft
        .rows
        .iter()
        .filter(|r| r.kind == RowKind::Exercise)
        .map(|r| r.exercise_text.as_str())
        .collect();
    assert_eq!(exercises, ["Back squat", "Bench press", "Deadlift"]);
    assert!(draft.rows.iter().all(|r| r.status == RowStatus::Ok));
    assert_eq!(draft.program.weeks[0].days.len(), 2);
}

#[test]
fn an_unknown_csv_layout_goes_through_the_fallback() {
    let csv = "Week 1\nMonday\nSquat,3x5 @ RPE 8\nRow,4,8-10\n";
    let draft = parse_spreadsheet(csv.as_bytes(), "notes.csv", None).unwrap();
    assert_eq!(draft.recognizer, "fallback");
    let days: Vec<&str> = draft.program.weeks[0]
        .days
        .iter()
        .map(|d| d.label.as_str())
        .collect();
    assert_eq!(days, ["Week 1 \u{00B7} Monday"]);
}
