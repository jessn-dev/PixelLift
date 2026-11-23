//! Shared helpers for the fixture gates: loading files and scoring field
//! accuracy against a hand-written expected output (review round 1 Item 6).

#![allow(dead_code)]

use std::path::PathBuf;

use serde::Deserialize;
use workout_core::model::{Block, Count, Target, Technique};
use workout_core::{ImportDraft, RowStatus};

pub fn fixture(path: &str) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("fixtures")
        .join(path)
}

pub fn read_fixture(path: &str) -> Vec<u8> {
    std::fs::read(fixture(path)).unwrap_or_else(|e| panic!("read {path}: {e}"))
}

#[derive(Debug, Deserialize)]
pub struct Expected {
    pub sheet: String,
    pub days: Vec<String>,
    pub rows: Vec<ExpectedRow>,
}

#[derive(Debug, Deserialize)]
pub struct ExpectedRow {
    pub row: u32,
    pub day: String,
    pub slots: Vec<String>,
    pub set_groups: Vec<ExpectedGroup>,
    pub status: RowStatus,
}

#[derive(Debug, Deserialize)]
pub struct ExpectedGroup {
    pub count: Count,
    pub target: Target,
    pub technique: Option<Technique>,
}

pub fn load_expected(path: &str) -> Expected {
    let text = std::fs::read_to_string(fixture(path)).expect("expected file");
    serde_json::from_str(&text).expect("expected JSON")
}

pub struct Score {
    pub correct: usize,
    pub total: usize,
    pub wrong: Vec<String>,
}

impl Score {
    pub fn accuracy(&self) -> f64 {
        if self.total == 0 {
            1.0
        } else {
            self.correct as f64 / self.total as f64
        }
    }
}

struct ActualRow {
    day: String,
    slots: Vec<String>,
    groups: Vec<(Count, Target, Option<Technique>)>,
    status: Option<RowStatus>,
}

fn actual_rows(draft: &ImportDraft, sheet: &str) -> Vec<(u32, ActualRow)> {
    let mut out: Vec<(u32, ActualRow)> = Vec::new();
    let week = &draft.program.weeks[0];
    for day in &week.days {
        for block in &day.blocks {
            if let Block::Exercises { slots, .. } = block {
                let Some(first) = slots.first() else { continue };
                if first.src.sheet != sheet {
                    continue;
                }
                let Some(row) = first.src.row else { continue };
                out.push((
                    row,
                    ActualRow {
                        day: day.label.clone(),
                        slots: slots.iter().map(|s| s.options[0].clone()).collect(),
                        groups: first
                            .sets
                            .iter()
                            .map(|g| (g.count, g.target.clone(), g.technique.clone()))
                            .collect(),
                        status: draft
                            .rows
                            .iter()
                            .find(|r| {
                                r.src.row == Some(row) && r.kind == workout_core::RowKind::Exercise
                            })
                            .map(|r| r.status),
                    },
                ));
            }
        }
    }
    out
}

/// Counted fields per row: the day, each slot's name, each set group's count,
/// target and technique, and the row status. A missing or extra row counts
/// all its fields wrong.
pub fn score(draft: &ImportDraft, expected: &Expected) -> Score {
    let actual = actual_rows(draft, &expected.sheet);
    let mut s = Score {
        correct: 0,
        total: 0,
        wrong: Vec::new(),
    };
    let check = |ok: bool, what: String, s: &mut Score| {
        s.total += 1;
        if ok {
            s.correct += 1;
        } else {
            s.wrong.push(what);
        }
    };
    for e in &expected.rows {
        let fields = 2 + e.slots.len() + 3 * e.set_groups.len();
        let Some((_, a)) = actual.iter().find(|(r, _)| *r == e.row) else {
            s.total += fields;
            s.wrong.push(format!("row {}: missing", e.row));
            continue;
        };
        check(
            a.day == e.day,
            format!("row {}: day {:?} != {:?}", e.row, a.day, e.day),
            &mut s,
        );
        for (i, name) in e.slots.iter().enumerate() {
            let got = a.slots.get(i);
            check(
                got == Some(name),
                format!("row {}: slot {i} {got:?} != {name:?}", e.row),
                &mut s,
            );
        }
        for (i, g) in e.set_groups.iter().enumerate() {
            let got = a.groups.get(i);
            check(
                got.map(|x| x.0) == Some(g.count),
                format!("row {}: group {i} count {:?}", e.row, got.map(|x| x.0)),
                &mut s,
            );
            check(
                got.map(|x| &x.1) == Some(&g.target),
                format!("row {}: group {i} target {:?}", e.row, got.map(|x| &x.1)),
                &mut s,
            );
            check(
                got.map(|x| &x.2) == Some(&g.technique),
                format!("row {}: group {i} technique", e.row),
                &mut s,
            );
        }
        check(
            a.status == Some(e.status),
            format!("row {}: status {:?} != {:?}", e.row, a.status, e.status),
            &mut s,
        );
    }
    for (row, a) in &actual {
        if !expected.rows.iter().any(|e| e.row == *row) {
            s.total += 2 + a.slots.len() + 3 * a.groups.len();
            s.wrong
                .push(format!("row {row}: extra row not in the expected output"));
        }
    }
    s
}
