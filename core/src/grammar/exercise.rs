//! Exercise cells: one exercise, or 2-3 done back to back
//! (`SUPERSET:Leg Extension - DB Walking Lunges`) (design entry #17).

use serde::{Deserialize, Serialize};

use crate::error::{CoreError, CoreResult};
use crate::grid::normalize_text;
use crate::model::{Qty, Target};

/// An exercise cell after parsing: its member names, and any target or note
/// written inside it.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExerciseCell {
    /// One name, or 2+ for a superset or giant set.
    pub members: Vec<String>,
    /// The cell started with `SUPERSET:`.
    pub superset_prefix: bool,
    /// From a trailing `N reps each`, applied to every member.
    pub each_target: Option<Target>,
    /// Set when reps are written inside the name; the whole cell is kept here.
    pub note: Option<String>,
    /// True when reps inside the name made the target unreadable.
    pub unparsed: bool,
}

/// Parses an exercise cell: one name, a `SUPERSET:` prefix, names joined
/// with ` - ` or `+`, and a trailing `N reps each`.
///
/// # Errors
///
/// [`CoreError::InvalidText`] if the cell is empty after normalizing.
///
/// # Examples
///
/// ```
/// use workout_core::grammar::parse_exercise_cell;
///
/// let cell = parse_exercise_cell("SUPERSET:Leg Extension - DB Walking Lunges").unwrap();
/// assert_eq!(cell.members, ["Leg Extension", "DB Walking Lunges"]);
/// assert!(cell.superset_prefix);
/// ```
pub fn parse_exercise_cell(text: &str) -> CoreResult<ExerciseCell> {
    let normalized = normalize_text(text);
    if normalized.is_empty() {
        return Err(CoreError::invalid(0, "the exercise name is empty"));
    }

    let (mut rest, superset_prefix) = strip_superset_prefix(&normalized);
    let each_target = match strip_each_suffix(rest) {
        Some((head, n)) => {
            rest = head;
            Some(Target::Reps(Qty::exact(n)))
        }
        None => None,
    };

    // Reps written inside the name: keep the whole cell as one slot.
    if has_reps_inside(rest) {
        return Ok(ExerciseCell {
            members: vec![normalized.clone()],
            superset_prefix,
            each_target: None,
            note: Some(normalized.clone()),
            unparsed: true,
        });
    }

    // `rest` is a sub-slice of `normalized`, so this is its byte offset.
    let offset = rest.as_ptr() as usize - normalized.as_ptr() as usize;
    let members = split_members(rest, offset)?;
    Ok(ExerciseCell {
        members,
        superset_prefix,
        each_target,
        note: None,
        unparsed: false,
    })
}

fn strip_superset_prefix(s: &str) -> (&str, bool) {
    let lower = s.to_ascii_lowercase();
    if let Some(after) = lower.strip_prefix("superset") {
        let after_trim = after.trim_start();
        if let Some(stripped) = after_trim.strip_prefix(':') {
            let cut = s.len() - stripped.len();
            return (s[cut..].trim_start(), true);
        }
    }
    (s, false)
}

/// `... - 7reps each` -> (`...`, 7).
fn strip_each_suffix(s: &str) -> Option<(&str, u32)> {
    let lower = s.to_ascii_lowercase();
    let t = lower.trim_end().strip_suffix("each")?.trim_end();
    let t = t
        .strip_suffix("reps")
        .or_else(|| t.strip_suffix("rep"))?
        .trim_end();
    let digits_start = t
        .char_indices()
        .rev()
        .take_while(|(_, c)| c.is_ascii_digit())
        .last()
        .map(|(i, _)| i)?;
    let n: u32 = t[digits_start..].parse().ok()?;
    let head = t[..digits_start].trim_end();
    let head = head.strip_suffix('-').unwrap_or(head).trim_end();
    Some((&s[..head.len()], n))
}

/// A number followed by "rep" anywhere in the name, like `(15 reps High)`.
fn has_reps_inside(s: &str) -> bool {
    let lower = s.to_ascii_lowercase();
    let b = lower.as_bytes();
    let mut i = 0;
    while i < b.len() {
        if b[i].is_ascii_digit() {
            let mut j = i;
            while j < b.len() && b[j].is_ascii_digit() {
                j += 1;
            }
            let mut k = j;
            while k < b.len() && b[k] == b' ' {
                k += 1;
            }
            if lower[k..].starts_with("rep") {
                return true;
            }
            i = j;
        } else {
            i += 1;
        }
    }
    false
}

/// Splits on ` - `, a `-` with a space on at least one side, ` & ` and `, `,
/// never inside brackets and never on a `-` with no spaces (`V-bar Row`).
fn split_members(s: &str, offset: usize) -> CoreResult<Vec<String>> {
    let b = s.as_bytes();
    let mut depth: i32 = 0;
    let mut parts = Vec::new();
    let mut start = 0;
    let mut i = 0;
    while i < b.len() {
        let c = b[i];
        match c {
            b'(' | b'[' => depth += 1,
            b')' | b']' => depth = (depth - 1).max(0),
            _ => {}
        }
        if depth == 0 {
            // Bytes, not `s[i..]`: `i` can sit inside a multi-byte character
            // (`Farmer’s walk`, `45° incline`), where slicing `s` panics. The
            // separators are ASCII, so a match always starts on a boundary.
            let split_len = if b[i..].starts_with(b" & ") {
                Some((i, 3))
            } else if b[i..].starts_with(b", ") {
                Some((i, 2))
            } else if c == b'-' {
                let prev_space = i > 0 && b[i - 1] == b' ';
                let next_space = i + 1 < b.len() && b[i + 1] == b' ';
                (prev_space || next_space).then_some((i, 1))
            } else {
                None
            };
            if let Some((at, len)) = split_len {
                parts.push((start, &s[start..at]));
                start = at + len;
                i = start;
                continue;
            }
        }
        i += 1;
    }
    parts.push((start, &s[start..]));

    let mut members = Vec::new();
    for (pos, p) in parts {
        let name = p.trim();
        if name.is_empty() {
            return Err(CoreError::invalid(
                offset + pos,
                "an exercise name is missing around this separator",
            ));
        }
        members.push(name.to_string());
    }
    Ok(members)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn members(text: &str) -> Vec<String> {
        parse_exercise_cell(text).unwrap().members
    }

    /// Multi-byte characters outside brackets used to panic ("byte index N
    /// is not a char boundary").
    #[test]
    fn non_ascii_names_never_panic() {
        assert_eq!(members("Farmer\u{2019}s walk"), ["Farmer\u{2019}s walk"]);
        assert_eq!(
            members("45\u{b0} incline press"),
            ["45\u{b0} incline press"]
        );
        assert_eq!(
            members("Développé couché & Soulevé de terre"),
            ["Développé couché", "Soulevé de terre"]
        );
        // The dash is normalized to `-`, a member separator.
        assert_eq!(members("Côte – Squat"), ["Côte", "Squat"]);
    }

    #[test]
    fn single_names_stay_whole() {
        assert_eq!(
            members("Chest-supported dumbbell row"),
            ["Chest-supported dumbbell row"]
        );
        assert_eq!(
            members("Hack squat or goblet squat"),
            ["Hack squat or goblet squat"]
        );
        assert_eq!(members("V-bar Row"), ["V-bar Row"]);
        assert_eq!(
            members("Close grip lat pull down (V-Bar)"),
            ["Close grip lat pull down (V-Bar)"]
        );
    }

    #[test]
    fn supersets_split() {
        assert_eq!(
            members("BB Row - Wide Lat Pull Down"),
            ["BB Row", "Wide Lat Pull Down"]
        );
        assert_eq!(
            members("Upright Row -DB Front Raise"),
            ["Upright Row", "DB Front Raise"]
        );
        let c = parse_exercise_cell("SUPERSET:Leg Extension - DB Walking Lunges").unwrap();
        assert!(c.superset_prefix);
        assert_eq!(c.members, ["Leg Extension", "DB Walking Lunges"]);
        assert_eq!(members("A & B"), ["A", "B"]);
        assert_eq!(members("A, B, C"), ["A", "B", "C"]);
    }

    #[test]
    fn reps_each_suffix() {
        let c = parse_exercise_cell(
            "Seated V-bar Row - Wide Lat pull Down - Reverse Grip Lat pulldown - 7reps each",
        )
        .unwrap();
        assert_eq!(c.members.len(), 3);
        assert_eq!(c.each_target, Some(Target::Reps(Qty::exact(7))));
    }

    #[test]
    fn reps_inside_name_is_flagged() {
        let c =
            parse_exercise_cell("Cable Cross Over (15 reps High) & (15 reps Low) Total of 30 reps")
                .unwrap();
        assert!(c.unparsed);
        assert_eq!(c.members.len(), 1);
        assert!(c.note.is_some());
    }

    #[test]
    fn empty_member_is_an_error() {
        assert!(parse_exercise_cell("A - ").is_err());
        assert!(parse_exercise_cell("").is_err());
    }
}
