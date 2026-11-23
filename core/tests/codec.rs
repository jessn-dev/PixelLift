//! Program JSON round trips and schema handling (design entry #26).

mod common;

use workout_core::codec::{from_json, to_json};
use workout_core::model::Block;
use workout_core::parse_spreadsheet;

fn program_json() -> String {
    let bytes =
        common::read_fixture("personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx");
    let draft = parse_spreadsheet(&bytes, "p.xlsx", None).unwrap();
    to_json(&draft.program).unwrap()
}

#[test]
fn program_survives_a_round_trip() {
    let json = program_json();
    let program = from_json(&json).unwrap();
    assert_eq!(to_json(&program).unwrap(), json);
}

#[test]
fn unknown_block_kind_is_kept_and_written_back() {
    let mut value: serde_json::Value = serde_json::from_str(&program_json()).unwrap();
    let blocks = value["weeks"][0]["days"][0]["blocks"]
        .as_array_mut()
        .unwrap();
    let alien = serde_json::json!({"kind": "circuit", "rounds": 3, "items": ["a", "b"]});
    blocks.push(alien.clone());
    let program = from_json(&value.to_string()).unwrap();
    let last = program.weeks[0].days[0].blocks.last().unwrap();
    assert!(matches!(last, Block::Unknown { kind, .. } if kind == "circuit"));
    let back: serde_json::Value = serde_json::from_str(&to_json(&program).unwrap()).unwrap();
    assert_eq!(
        back["weeks"][0]["days"][0]["blocks"]
            .as_array()
            .unwrap()
            .last()
            .unwrap(),
        &alien
    );
}

#[test]
fn missing_or_future_schema_version_is_a_clear_error() {
    let mut value: serde_json::Value = serde_json::from_str(&program_json()).unwrap();
    value.as_object_mut().unwrap().remove("schema_version");
    let e = from_json(&value.to_string()).unwrap_err().to_string();
    assert!(e.contains("schema_version"), "{e}");

    value["schema_version"] = serde_json::json!(99);
    let e = from_json(&value.to_string()).unwrap_err().to_string();
    assert!(e.contains("newer"), "{e}");
}
