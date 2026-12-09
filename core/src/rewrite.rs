//! Quick-button text rewrites (design entry #21). Every action returns new
//! canonical text that parses again without error.

use serde::{Deserialize, Serialize};

use crate::assemble::{RowKind, RowText};
use crate::error::{CoreError, CoreResult};
use crate::grammar::{canonical, parse_exercise_cell, parse_prescription};
use crate::model::{AppliesTo, Count, Qty, SetGroup, Target, Technique, TechniqueKind};

/// A quick button on the review screen.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum QuickAction {
    /// The last listed set becomes the drop-set tail.
    LastSetToDropSet,
    /// Adds one set to the row's first group.
    SetsIncrement,
    /// Removes one set from the row's first group (never below 1).
    SetsDecrement,
    /// Split a superset into two rows at the member boundary nearest this
    /// character offset in the exercise text.
    SplitSuperset {
        /// A character offset into the exercise text.
        at_char: u32,
    },
    /// Needs exactly two rows: this one and the next.
    MergeWithNext,
    /// Removes the row.
    DeleteRow,
}

/// Applies `action` (see [`crate::apply_quick_action`]).
///
/// # Errors
///
/// As [`crate::apply_quick_action`].
pub fn apply_quick_action(rows: Vec<RowText>, action: QuickAction) -> CoreResult<Vec<RowText>> {
    let first = rows
        .first()
        .cloned()
        .ok_or_else(|| CoreError::internal("no row given"))?;
    match action {
        QuickAction::DeleteRow => Ok(Vec::new()),
        QuickAction::MergeWithNext => {
            let second = rows
                .get(1)
                .ok_or_else(|| CoreError::internal("merge needs the next row"))?;
            let a = parse_exercise_cell(&first.exercise_text)?;
            let b = parse_exercise_cell(&second.exercise_text)?;
            let members: Vec<String> = a.members.into_iter().chain(b.members).collect();
            Ok(vec![RowText {
                exercise_text: canonical::write_exercise(&members, a.each_target.as_ref()),
                acknowledged: false,
                ..first
            }])
        }
        QuickAction::SplitSuperset { at_char } => {
            let cell = parse_exercise_cell(&first.exercise_text)?;
            if cell.members.len() < 2 {
                return Err(CoreError::invalid(0, "this row has only one exercise"));
            }
            // Split after the member whose end is nearest `at_char`. Counted in
            // characters, as the app counts them; bytes put the split in the
            // wrong place for names like `Développé`.
            let mut end = 0usize;
            let mut best = (usize::MAX, 1usize);
            for (i, m) in cell.members.iter().enumerate().take(cell.members.len() - 1) {
                end += m.chars().count() + if i == 0 { 0 } else { 3 };
                let d = end.abs_diff(at_char as usize);
                if d < best.0 {
                    best = (d, i + 1);
                }
            }
            let (left, right) = cell.members.split_at(best.1);
            Ok(vec![
                RowText {
                    exercise_text: canonical::write_exercise(left, cell.each_target.as_ref()),
                    acknowledged: false,
                    ..first.clone()
                },
                RowText {
                    row_id: 0,
                    kind: RowKind::Exercise,
                    exercise_text: canonical::write_exercise(right, cell.each_target.as_ref()),
                    prescription_text: first.prescription_text.clone(),
                    acknowledged: false,
                },
            ])
        }
        QuickAction::LastSetToDropSet | QuickAction::SetsIncrement | QuickAction::SetsDecrement => {
            let parsed = parse_prescription(&first.prescription_text)?;
            let groups = match action {
                QuickAction::LastSetToDropSet => last_set_to_drop(parsed.groups)?,
                QuickAction::SetsIncrement => adjust_sets(parsed.groups, 1)?,
                _ => adjust_sets(parsed.groups, -1)?,
            };
            let text = canonical::write_prescription(&groups)?;
            parse_prescription(&text)?; // the output must parse again
            Ok(vec![RowText {
                prescription_text: text,
                acknowledged: false,
                ..first
            }])
        }
    }
}

fn drop_group(n: u32, target: Target) -> SetGroup {
    let mut g = SetGroup::new(Count::Exact { n }, target);
    g.label = Some("drop set".into());
    g.technique = Some(Technique {
        applies_to: AppliesTo::LastSet,
        kind: TechniqueKind::DropSet,
    });
    g
}

fn last_set_to_drop(groups: Vec<SetGroup>) -> CoreResult<Vec<SetGroup>> {
    if groups.iter().any(SetGroup::is_drop_set) {
        return Err(CoreError::invalid(0, "this row already has a drop set"));
    }
    let mut main = groups;
    let last = main
        .last_mut()
        .ok_or_else(|| CoreError::invalid(0, "no sets to change"))?;
    let target = match &last.target {
        Target::Reps(q) => Target::Reps(Qty::exact(q.hi)),
        other => other.clone(),
    };
    match last.count {
        // A rep list: the last listed set moves to the tail.
        Count::Exact { n: 1 } => {
            main.pop();
            if main.is_empty() {
                return Err(CoreError::invalid(0, "a drop set needs a set before it"));
            }
        }
        Count::Exact { n } if n >= 2 => last.count = Count::Exact { n: n - 1 },
        _ => return Err(CoreError::invalid(0, "the set count is needed first")),
    }
    main.push(drop_group(1, target));
    Ok(main)
}

fn adjust_sets(groups: Vec<SetGroup>, delta: i32) -> CoreResult<Vec<SetGroup>> {
    let (drops, mut main): (Vec<SetGroup>, Vec<SetGroup>) =
        groups.into_iter().partition(SetGroup::is_drop_set);
    let is_list = main.len() >= 2 && main.iter().all(|g| g.count == Count::Exact { n: 1 });
    if is_list {
        if delta > 0 {
            if let Some(last) = main.last().cloned() {
                main.push(last);
            }
        } else if main.len() > 2 {
            main.pop();
        } else {
            // 2 listed sets down to 1: a single set of the first value.
            main.truncate(1);
        }
    } else if let Some(g) = main.first_mut() {
        g.count = match g.count {
            Count::Exact { n } => Count::Exact {
                // In i64: a count past `i32::MAX` wrapped negative as `i32`.
                n: (i64::from(n) + i64::from(delta)).clamp(1, i64::from(u32::MAX)) as u32,
            },
            // A missing set count becomes 1 either way.
            Count::Open => Count::Exact { n: 1 },
            other => other,
        };
    } else {
        return Err(CoreError::invalid(0, "no sets to change"));
    }
    main.extend(drops);
    Ok(main)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn row(ex: &str, rx: &str) -> RowText {
        RowText {
            row_id: 7,
            kind: RowKind::Exercise,
            exercise_text: ex.into(),
            prescription_text: rx.into(),
            acknowledged: false,
        }
    }

    fn rx(text: &str, action: QuickAction) -> String {
        apply_quick_action(vec![row("A", text)], action).unwrap()[0]
            .prescription_text
            .clone()
    }

    #[test]
    fn quick_actions() {
        assert_eq!(
            rx("4sets 20,15,12,10 reps", QuickAction::LastSetToDropSet),
            "3sets 20,15,12 reps + 1 dropset 10"
        );
        assert_eq!(
            rx("3sets 5-8 reps", QuickAction::LastSetToDropSet),
            "2sets 5-8 reps + 1 dropset 8"
        );
        assert_eq!(
            rx("3sets 5-8 reps", QuickAction::SetsIncrement),
            "4sets 5-8 reps"
        );
        assert_eq!(
            rx("4sets 12,10,8 reps", QuickAction::SetsIncrement),
            "4sets 12,10,8,8 reps"
        );
        assert_eq!(
            rx("4sets 12,10,8 reps", QuickAction::SetsDecrement),
            "2sets 12,10 reps"
        );
        assert_eq!(
            rx("1sets 5 reps", QuickAction::SetsDecrement),
            "1sets 5 reps"
        );
    }

    #[test]
    fn split_and_merge() {
        let out = apply_quick_action(
            vec![row("BB Row - Wide Lat Pull Down", "4sets 12 reps")],
            QuickAction::SplitSuperset { at_char: 6 },
        )
        .unwrap();
        assert_eq!(out.len(), 2);
        assert_eq!(out[0].exercise_text, "BB Row");
        assert_eq!(out[1].exercise_text, "Wide Lat Pull Down");
        assert_eq!(out[1].row_id, 0);

        let merged = apply_quick_action(
            vec![row("A", "3sets 10 reps"), row("B", "2sets 8 reps")],
            QuickAction::MergeWithNext,
        )
        .unwrap();
        assert_eq!(merged[0].exercise_text, "A - B");
        assert_eq!(merged[0].prescription_text, "3sets 10 reps");
    }

    /// The split offset counts characters, as the app does: `Développé écarté`
    /// is 16 characters but 20 bytes. Offset 22 is the end of "Row"; counted
    /// in bytes, the split landed after the first member.
    #[test]
    fn split_counts_characters() {
        let out = apply_quick_action(
            vec![row("Développé écarté - Row - Fly", "3sets 10 reps")],
            QuickAction::SplitSuperset { at_char: 22 },
        )
        .unwrap();
        assert_eq!(out[0].exercise_text, "Développé écarté - Row");
        assert_eq!(out[1].exercise_text, "Fly");
    }

    #[test]
    fn a_huge_set_count_never_wraps() {
        assert_eq!(
            rx("4294967295sets 5 reps", QuickAction::SetsIncrement),
            "4294967295sets 5 reps"
        );
    }
}
