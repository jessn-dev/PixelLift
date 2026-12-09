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

/// Import phase 3 leftovers (JBN-decisions 2026-12-02): as many reps as
/// possible, max reps in a time window, `N+`, and distances.
#[test]
fn failure_time_windows_plus_and_distances() {
    assert_eq!(
        exercises(
            "Push-ups 3 x AMRAP\nPull-ups - 3 sets to failure\nBurpees: max reps in 60 sec\nSquat 3 x 5+\nSled push 4 x 20 m\nFarmer carry 3 x 40 yd\nYoke walk 120 ft"
        ),
        [
            "Push-ups [3sets amrap]",
            "Pull-ups [3sets amrap]",
            "Burpees [max reps in 60 sec]",
            "Squat [3 x 5+]",
            "Sled push [4sets 20 m]",
            "Farmer carry [3sets 40 yd]",
            "Yoke walk [120 ft]"
        ]
    );
}

/// A time-capped circuit isn't a set target: it stays a note, as before.
#[test]
fn a_time_capped_amrap_stays_a_note() {
    let text = "Day 1\nSquat 3 x 5\nAMRAP 20 min: 10 burpees, 15 air squats";
    let draft = parse_text(text, text.as_bytes(), "p.txt", TextSource::Web).expect("imports");
    assert!(
        draft
            .rows
            .iter()
            .any(|r| r.prescription_text.is_empty() && r.exercise_text.contains("AMRAP 20 min"))
    );
}

/// A table PDF that stores each column whole: only the layout reading keeps
/// a name beside its reps and sets, so it wins (2026-12-02). A two-column
/// page reads best as stored, so the stored reading wins there.
#[test]
fn a_pdf_is_read_the_way_that_finds_more() {
    let stored = "Day 1\nExercise # of Reps # of Sets\nGoblet Squats\nSplit Squats\nFront Plank\n10-12\n8e-10e\n20-30 sec\n3-4\n2-3\n2-3\n";
    let layout = "Day 1\nExercise # of Reps # of Sets\nGoblet Squats   10-12   3-4\nSplit Squats   8e-10e   2-3\nFront Plank   20-30 sec   2-3\n";
    let draft = workout_core::parse_pdf_text(stored, layout, b"pdf", "plan.pdf").unwrap();
    let rows: Vec<String> = draft
        .rows
        .iter()
        .filter(|r| r.kind == workout_core::RowKind::Exercise)
        .map(|r| format!("{} [{}]", r.exercise_text, r.prescription_text))
        .collect();
    assert_eq!(
        rows,
        [
            "Goblet Squats [3-4sets 10-12 reps]",
            "Split Squats [2-3sets 8-10 reps per side]",
            "Front Plank [2-3sets 20-30sec]",
        ]
    );

    let two_columns_stored = "Day 1\nSquat 3x5\nBench 3x5\nDay 2\nDeadlift 1x5\nPress 3x5\n";
    let two_columns_layout = "Day 1   Day 2\nSquat 3x5   Deadlift 1x5\nBench 3x5   Press 3x5\n";
    let draft =
        workout_core::parse_pdf_text(two_columns_stored, two_columns_layout, b"pdf", "plan.pdf")
            .unwrap();
    let names: Vec<&str> = draft
        .rows
        .iter()
        .filter(|r| r.kind == workout_core::RowKind::Exercise)
        .map(|r| r.exercise_text.as_str())
        .collect();
    assert_eq!(names, ["Squat", "Bench", "Deadlift", "Press"]);
}

/// Warm-ups (JBN-decision 2026-12-07, W1 A): the line the program form writes
/// reads as one exercise with its warm-up groups first.
#[test]
fn warm_up_lines_read_as_one_exercise() {
    let text = "Day 1 - Lower\nSquat - warm-up 2 x 5 @ 60 kg, then 3 x 5 @ 100 kg\nWarm-up - 10 min bike\n";
    let draft = parse_text(text, text.as_bytes(), "p.txt", TextSource::Web).expect("imports");
    let squat = draft
        .rows
        .iter()
        .find(|r| r.exercise_text == "Squat")
        .expect("a squat row");
    assert!(
        squat.prescription_text.starts_with("warm-up "),
        "{}",
        squat.prescription_text
    );
    let day = &draft.program.weeks[0].days[0];
    let groups: Vec<bool> = day
        .blocks
        .iter()
        .flat_map(|b| match b {
            workout_core::model::Block::Exercises { slots, .. } => slots.clone(),
            _ => Vec::new(),
        })
        .find(|s| s.options.first().is_some_and(|o| o == "Squat"))
        .expect("a squat slot")
        .sets
        .iter()
        .map(|g| g.warm_up)
        .collect();
    assert_eq!(groups, vec![true, false]);
}

/// Saving keeps a photo-reading warning on a row the lifter didn't edit (the
/// save doesn't read the photo again), and drops it once the row is edited.
#[test]
fn photo_warnings_survive_saving_an_unedited_row() {
    use workout_core::{RowText, build_program, import_draft_to_json};
    let text = "Day 1\nSquat 4 x 68\nBench Press 3 x 8";
    let draft = parse_text(text, text.as_bytes(), "p.jpg", TextSource::Photo).expect("imports");
    let warned = |report_json: &str| report_json.contains("more reps than usual");
    let json = import_draft_to_json(&draft).unwrap();
    assert!(warned(&json), "the import flags 68 reps");

    let rows: Vec<RowText> = draft.rows.iter().map(RowText::from).collect();
    let built = build_program(&json, rows.clone()).unwrap();
    assert!(warned(&built.report_json), "kept for the unedited row");

    let mut edited = rows;
    let squat = edited
        .iter_mut()
        .find(|r| r.exercise_text == "Squat")
        .unwrap();
    squat.prescription_text = "4sets 8 reps".into();
    let built = build_program(&json, edited).unwrap();
    assert!(!warned(&built.report_json), "gone once the row is fixed");
}
