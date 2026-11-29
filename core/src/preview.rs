//! Live preview for the row editor (design entry #20).

use serde::{Deserialize, Serialize};

use crate::error::CoreResult;
use crate::grammar::{ExerciseCell, ParsedPrescription, parse_exercise_cell, parse_prescription};
use crate::model::{Count, Qty, SetGroup, Target};

/// An exercise cell's preview: the parsed cell and a one-line summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExercisePreview {
    /// The parsed cell.
    pub cell: ExerciseCell,
    /// For example "Superset: Leg Extension + DB Walking Lunges".
    pub summary: String,
}

/// A prescription's preview: the parse and a one-line summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PrescriptionPreview {
    /// The parsed prescription.
    pub parsed: ParsedPrescription,
    /// For example "3 sets of 12 reps".
    pub summary: String,
}

/// Parses an exercise cell and summarizes it.
///
/// # Errors
///
/// [`CoreError::InvalidText`](crate::error::CoreError::InvalidText) if the cell is empty.
pub fn preview_exercise_cell(text: &str) -> CoreResult<ExercisePreview> {
    let cell = parse_exercise_cell(text)?;
    let summary = if cell.unparsed {
        "Reps are written inside the name; check this row".to_string()
    } else {
        match cell.members.len() {
            1 => cell.members[0].clone(),
            2 => format!("Superset: {}", cell.members.join(" + ")),
            _ => format!("Giant set: {}", cell.members.join(" + ")),
        }
    };
    Ok(ExercisePreview { cell, summary })
}

/// Parses a prescription and summarizes it.
///
/// # Errors
///
/// [`CoreError::InvalidText`](crate::error::CoreError::InvalidText) if the grammar can't read the text.
pub fn preview_prescription(text: &str) -> CoreResult<PrescriptionPreview> {
    let parsed = parse_prescription(text)?;
    let summary = summarize(&parsed.groups);
    Ok(PrescriptionPreview { parsed, summary })
}

fn qty(q: &Qty) -> String {
    if q.lo == q.hi {
        q.lo.to_string()
    } else {
        format!("{}-{}", q.lo, q.hi)
    }
}

fn target(t: &Target) -> String {
    match t {
        Target::Reps(q) => format!("{} reps", qty(q)),
        Target::TotalReps(q) => format!("{} total reps", qty(q)),
        Target::Seconds(q) => format!("{} sec", qty(q)),
        Target::Failure => "to failure".into(),
        Target::Distance { qty: q, unit } => format!("{} {unit:?}", qty(q)),
        Target::None => "no reps given".into(),
        Target::Unparsed { text } => format!("could not read '{text}'"),
    }
}

fn count(c: &Count) -> String {
    match c {
        Count::Exact { n: 1 } => "1 set".into(),
        Count::Exact { n } => format!("{n} sets"),
        Count::Range { lo, hi } => format!("{lo}-{hi} sets"),
        Count::Open => "sets missing".into(),
    }
}

/// "4 sets: 12, 10, 8, 6 reps + 1 drop set: 15 reps".
pub fn summarize(groups: &[SetGroup]) -> String {
    let (drops, main): (Vec<&SetGroup>, Vec<&SetGroup>) =
        groups.iter().partition(|g| g.is_drop_set());
    let mut parts = Vec::new();
    let is_list = main.len() >= 2 && main.iter().all(|g| g.count == Count::Exact { n: 1 });
    if is_list {
        let nums: Vec<String> = main
            .iter()
            .map(|g| match &g.target {
                Target::Reps(q) | Target::Seconds(q) => qty(q),
                other => target(other),
            })
            .collect();
        let unit = if matches!(main[0].target, Target::Seconds(_)) {
            "sec"
        } else {
            "reps"
        };
        parts.push(format!("{} sets: {} {unit}", main.len(), nums.join(", ")));
    } else {
        for g in &main {
            parts.push(format!("{}: {}", count(&g.count), target(&g.target)));
        }
    }
    for d in drops {
        let n = match d.count {
            Count::Exact { n } => n,
            _ => 1,
        };
        let label = if n == 1 { "drop set" } else { "drop sets" };
        parts.push(format!("{n} {label}: {}", target(&d.target)));
    }
    parts.join(" + ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn summary_examples() {
        let p = preview_prescription("4sets 12,10,8, 6 reps - 1 Dropset (15reps)").unwrap();
        assert_eq!(p.summary, "4 sets: 12, 10, 8, 6 reps + 1 drop set: 15 reps");
        let p = preview_prescription("2sets 60sec").unwrap();
        assert_eq!(p.summary, "2 sets: 60 sec");
        let e = preview_exercise_cell("BB Row - Wide Lat Pull Down").unwrap();
        assert_eq!(e.summary, "Superset: BB Row + Wide Lat Pull Down");
    }
}
