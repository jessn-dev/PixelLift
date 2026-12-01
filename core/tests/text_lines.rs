//! Text from web pages, photos and pasted notes: the exercise is found inside
//! each line, whatever the layout (2026-12-01). Before this, a line like
//! `Squat 4 x 6-8` (single spaces, no dash) was refused as an unrecognized
//! layout.

use workout_core::{TextSource, parse_text};

/// `name [prescription]` for each exercise row of `text` read as a web page,
/// with the prescription in the draft's canonical form.
fn exercises(text: &str) -> Vec<String> {
    let draft = parse_text(text, text.as_bytes(), "p.txt", TextSource::Web).expect("imports");
    draft
        .rows
        .iter()
        .filter(|r| !r.prescription_text.is_empty())
        .map(|r| format!("{} [{}]", r.exercise_text, r.prescription_text))
        .collect()
}

#[test]
fn single_spaces_numbered_lists_and_brackets() {
    assert_eq!(
        exercises("1. Squat 4 x 6-8\n2. Bench press 3x10\nRow (3 x 12)\nPlank 3 x 30 sec"),
        [
            "Squat [4sets 6-8 reps]",
            "Bench press [3sets 10 reps]",
            "Row [3sets 12 reps]",
            "Plank [3sets 30sec]"
        ]
    );
}

#[test]
fn common_wordings() {
    assert_eq!(
        exercises(
            "Bench Press: 3 sets of 8-12 reps\nSquat - Sets: 4, Reps: 8\nBarbell Row \u{2014} 3 sets, 5 reps\nCurl 10 reps x 3 sets"
        ),
        [
            "Bench Press [3sets 8-12 reps]",
            "Squat [4sets 8 reps]",
            "Barbell Row [3sets 5 reps]",
            "Curl [3sets 10 reps]"
        ]
    );
}

#[test]
fn a_photographed_table_and_split_columns() {
    // Text recognition reads a table row as single-spaced words, or a column
    // at a time: the name, then sets, then reps on their own lines.
    assert_eq!(
        exercises("Exercise Sets Reps\nBench Press 3 10\nSquat\n4\n8\nLeg Press\n3 sets x 12 reps"),
        [
            "Bench Press [3sets 10 reps]",
            "Squat [4sets 8 reps]",
            "Leg Press [3sets 12 reps]"
        ]
    );
}

#[test]
fn page_text_around_the_program_stays_as_notes() {
    let text = "Day 1\nLeg Press 3 x 12\nRead more\nDay 2\nLat Pulldown 3 x 10\nSubscribe";
    let draft = parse_text(text, text.as_bytes(), "p.txt", TextSource::Web).expect("imports");
    assert_eq!(
        exercises(text),
        ["Leg Press [3sets 12 reps]", "Lat Pulldown [3sets 10 reps]"]
    );
    assert!(
        draft.rows.len() >= 4,
        "nothing is dropped: headings and page text are kept"
    );
}
