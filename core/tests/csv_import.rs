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

/// Import phases 4-6: text from a PDF, photo, web page or paste.
#[test]
fn pasted_text_imports_like_a_sheet() {
    use workout_core::{TextSource, parse_text};
    let text = "Week 1\nDay 1 - Legs\nBack squat – 3 × 5\nLeg press   3   10-12\nDay 2 - Push\nBench press: 4x6 @ RPE 8\nStretch for 10 minutes\n";
    let draft = parse_text(text, text.as_bytes(), "pasted", TextSource::Text).unwrap();
    assert_eq!(draft.file_kind.as_str(), "text");
    let days: Vec<&str> = draft.program.weeks[0]
        .days
        .iter()
        .map(|d| d.label.as_str())
        .collect();
    assert_eq!(
        days,
        [
            "Week 1 \u{00B7} Day 1 - Legs",
            "Week 1 \u{00B7} Day 2 - Push"
        ]
    );
    let exercises: Vec<&str> = draft
        .rows
        .iter()
        .filter(|r| r.kind == RowKind::Exercise)
        .map(|r| r.exercise_text.as_str())
        .collect();
    assert_eq!(exercises, ["Back squat", "Leg press", "Bench press"]);
    assert!(
        draft
            .rows
            .iter()
            .any(|r| r.exercise_text.contains("Stretch")),
        "nothing lost"
    );
}

/// Phase 5: misread digits in a photo are fixed and flagged; odd numbers too.
#[test]
fn photo_text_fixes_misreads_and_flags_odd_numbers() {
    use workout_core::{TextSource, parse_text};
    let text = "Day 1\nBack squat   3xl2\nLeg press   4 x 68\nRow   3x10\n";
    let draft = parse_text(text, text.as_bytes(), "board.jpg", TextSource::Photo).unwrap();
    let row = |name: &str| draft.rows.iter().find(|r| r.exercise_text == name).unwrap();
    assert_eq!(row("Back squat").status, RowStatus::Unsure);
    assert!(
        row("Back squat").prescription_text.contains("12"),
        "{}",
        row("Back squat").prescription_text
    );
    assert_eq!(row("Leg press").status, RowStatus::Unsure);
    assert_eq!(row("Row").status, RowStatus::Ok);
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.message.contains("read '3xl2' as '3x12'"))
    );
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.message.contains("more reps than usual"))
    );
    // Pasted text isn't changed: the lifter typed it.
    let pasted = parse_text(text, text.as_bytes(), "pasted", TextSource::Text).unwrap();
    assert!(
        pasted
            .rows
            .iter()
            .all(|r| r.status != RowStatus::Unsure || r.exercise_text == "Back squat")
    );
}
