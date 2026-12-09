//! Universal Import phase 1 gate (`docs/designs/import_phase1_packed_day_rows.md`):
//! one row per day, with a day's exercises packed in one cell. The fixture is
//! synthetic, with a TestFlight tester's layout (`scripts/make-packed-day-rows-fixture.py`).

mod common;

use common::read_fixture;
use workout_core::model::{Block, Count, Qty, Slot, Target};
use workout_core::recognize::registry;
use workout_core::{RowStatus, RowText, build_program, parse_spreadsheet, program_from_json};

const FILE: &str = "packed_day_rows/packed_day_rows.xlsx";

/// Every exercise slot of a day, in order.
fn slots(day: &workout_core::model::Day) -> Vec<&Slot> {
    day.blocks
        .iter()
        .flat_map(|b| match b {
            Block::Exercises { slots, .. } => slots.iter().collect::<Vec<_>>(),
            _ => Vec::new(),
        })
        .collect()
}

#[test]
fn gate_every_exercise_line_imports_in_order() {
    let draft = parse_spreadsheet(&read_fixture(FILE), "plan.xlsx", None).expect("parses");
    assert_eq!(draft.recognizer, "packed_day_rows");
    assert_eq!(
        draft.selected_sheets,
        ["Plan"],
        "the plan outranks the guidelines sheet"
    );

    let days = &draft.program.weeks[0].days;
    let labels: Vec<&str> = days.iter().map(|d| d.label.as_str()).collect();
    // Day 4 is a rest day: kept as a note, not as an empty workout.
    assert_eq!(
        labels,
        [
            "Day 1 \u{00B7} Full Body",
            "Day 2 \u{00B7} Cardio",
            "Day 3 \u{00B7} Lower Body",
            "Day 5 \u{00B7} Recovery",
            "Day 6 \u{00B7} Upper Body & Core",
        ]
    );
    let names: Vec<Vec<&str>> = days
        .iter()
        .map(|d| slots(d).iter().map(|s| s.options[0].as_str()).collect())
        .collect();
    assert_eq!(
        names,
        [
            vec!["Goblet squats", "Push-ups", "Plank"],
            vec!["Brisk walking", "Jumping jacks", "Mountain climbers"],
            vec!["Split squats", "Calf raises", "Wall sit"],
            vec!["Walking", "Full-body stretching", "Hip mobility"],
            vec!["Shoulder taps", "Tricep dips", "Bicycle crunches"],
        ]
    );
    // "Brisk walking – 20 min" is one continuous bout, so it imports as one
    // set (the author's rule, 2026-11-28): every row reads cleanly.
    assert!(draft.rows.iter().all(|r| r.status == RowStatus::Ok));
}

#[test]
fn prescriptions_keep_their_meaning() {
    let draft = parse_spreadsheet(&read_fixture(FILE), "plan.xlsx", None).unwrap();
    let days = &draft.program.weeks[0].days;
    let group = |day: usize, slot: usize| slots(&days[day])[slot].sets[0].clone();

    let squats = group(0, 0);
    assert_eq!(squats.count, Count::Exact { n: 3 });
    assert_eq!(squats.target, Target::Reps(Qty::exact(12)));

    let plank = group(0, 2);
    assert_eq!(plank.count, Count::Exact { n: 3 });
    assert_eq!(plank.target, Target::Seconds(Qty::exact(30)));

    let walk = group(1, 0);
    assert_eq!(
        walk.count,
        Count::Exact { n: 1 },
        "one continuous bout is one set"
    );
    assert_eq!(walk.target, Target::Seconds(Qty::exact(1200)));

    let split = group(2, 0);
    assert_eq!(split.target, Target::Reps(Qty::exact(10)));
    assert!(split.per_side, "'each leg' sets per_side");

    let recovery_walk = group(3, 0);
    assert_eq!(recovery_walk.target, Target::Seconds(Qty::range(900, 1200)));
}

#[test]
fn nothing_is_dropped() {
    let draft = parse_spreadsheet(&read_fixture(FILE), "plan.xlsx", None).unwrap();
    let notes: Vec<&str> = draft
        .program
        .notes
        .iter()
        .map(|n| n.text.as_str())
        .collect();
    assert!(
        notes.contains(&"Day 4 \u{00B7} Rest Day: Rest; Optional gentle walk; Estimated Duration: Rest / optional"),
        "{notes:?}"
    );
    for (day, duration) in [
        ("Day 1 \u{00B7} Full Body", "30\u{2013}45 min"),
        ("Day 5 \u{00B7} Recovery", "25\u{2013}35 min"),
    ] {
        let expected = format!("{day} \u{00B7} Estimated Duration: {duration}");
        assert!(
            notes.iter().any(|n| n.replace('-', "\u{2013}") == expected),
            "{expected} in {notes:?}"
        );
    }
    // 15 exercise lines plus the 2 rest-day lines: every line of the packed
    // column is accounted for.
    let exercise_rows = draft
        .rows
        .iter()
        .filter(|r| r.kind == workout_core::RowKind::Exercise)
        .count();
    assert_eq!(exercise_rows, 15);
}

#[test]
fn saving_the_unchanged_rows_gives_the_same_program() {
    let draft = parse_spreadsheet(&read_fixture(FILE), "plan.xlsx", None).unwrap();
    let json = workout_core::import_draft_to_json(&draft).unwrap();
    let rows: Vec<RowText> = draft.rows.iter().map(RowText::from).collect();
    let built = build_program(&json, rows).unwrap();
    assert_eq!(
        program_from_json(&built.program_json).unwrap(),
        draft.program
    );
    assert_eq!(built.day_labels.len(), 5);
}

/// The recognizers' accept rules never overlap on any fixture sheet (G4).
#[test]
fn no_fixture_sheet_is_accepted_by_two_recognizers() {
    let files = [
        "personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx",
        "review_broken/broken_program.xlsx",
        "packed_day_rows/packed_day_rows.xlsx",
        "liftvault/8 Week Mass Building Hypertrophy Workout _ LiftVault.com.xlsx",
        "liftvault/Barbell Medicine Free Strongman Program _ LiftVault.com.xlsx",
        "liftvault/Power Muscle Burn 5-Day Powerbuilding Split _ LiftVault.com.xlsx",
    ];
    let recognizers = registry();
    for file in files {
        let (_, workbook) = workout_core::reader::read(&read_fixture(file)).unwrap();
        for sheet in &workbook.sheets {
            let accepting: Vec<&str> = recognizers
                .iter()
                .filter(|r| r.accepts(sheet))
                .map(|r| r.name())
                .collect();
            assert!(
                accepting.len() <= 1,
                "{file} / {}: {accepting:?}",
                sheet.name
            );
        }
    }
}

/// The text-only "Guidelines" sheet becomes program notes (JBN-decision
/// 2026-12-02), and the report says so.
#[test]
fn the_guidelines_sheet_becomes_program_notes() {
    use workout_core::model::NoteKind;
    let draft = parse_spreadsheet(&read_fixture(FILE), "plan.xlsx", None).unwrap();
    let from_guidelines: Vec<(NoteKind, &str)> = draft
        .program
        .notes
        .iter()
        .filter(|n| n.src.sheet == "Guidelines")
        .map(|n| (n.kind, n.text.as_str()))
        .collect();
    assert_eq!(from_guidelines.len(), 3, "{from_guidelines:?}");
    assert_eq!(from_guidelines[0].1, "Workout Guidelines");
    assert_eq!(from_guidelines[1].0, NoteKind::WarmUp);
    assert_eq!(from_guidelines[2].0, NoteKind::RestRule);
    assert!(
        draft
            .report
            .items
            .iter()
            .any(|i| i.message == "Sheet 'Guidelines' imported as program notes")
    );
    assert_eq!(
        draft.selected_sheets.len(),
        1,
        "the program sheet is still the only one selected"
    );
}

/// The diagnostics bundle holds the selected sheets only: the "Guidelines"
/// sheet an import turns into notes stays out of its draft, and an empty
/// sheet list picks the same sheet as the import.
#[test]
fn the_diagnostics_bundle_leaves_out_unselected_sheets() {
    let bytes = read_fixture(FILE);
    for sheets in [None, Some(vec![])] {
        let bundle: serde_json::Value = serde_json::from_str(
            &workout_core::diagnostics_bundle(&bytes, "plan.xlsx", sheets.clone()).unwrap(),
        )
        .unwrap();
        let draft = &bundle["draft"];
        assert_eq!(
            bundle["selected_sheets"], draft["selected_sheets"],
            "{sheets:?}"
        );
        let text = draft.to_string();
        assert!(!text.contains("Workout Guidelines"), "{sheets:?}");
        assert!(!text.contains("imported as program notes"), "{sheets:?}");
        assert!(
            bundle["other_sheet_names"]
                .as_array()
                .unwrap()
                .iter()
                .any(|n| n == "Guidelines")
        );
    }
}
