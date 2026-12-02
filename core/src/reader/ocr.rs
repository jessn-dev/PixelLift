//! Checks for text recognized in photos and scans (Universal Import phase 5):
//! common digit misreads are fixed, and numbers that look wrong for a
//! workout are flagged for the lifter to check against the photo. Nothing is
//! dropped and nothing is guessed beyond these rules.

use crate::assemble::{ImportDraft, RowKind, RowStatus};
use crate::grammar::parse_prescription;
use crate::model::{Count, Target, Unit};
use crate::report::{Severity, where_text};

/// The most sets that look plausible in one group.
const MAX_SETS: u32 = 10;
/// The most reps that look plausible per set.
const MAX_REPS: u32 = 50;
/// The longest timed set that looks plausible, in seconds (1 hour).
const MAX_SECONDS: u32 = 3600;
/// Longer than a marathon is surely a misread (distances, 2026-12-02).
const MAX_METERS: f64 = 42_200.0;

/// Letters that text recognition often reads in place of digits.
fn as_digit(c: char) -> Option<char> {
    match c {
        'O' | 'o' => Some('0'),
        'l' | 'I' | '|' => Some('1'),
        'S' | 's' => Some('5'),
        'B' => Some('8'),
        _ => None,
    }
}

/// One word with its misread letters turned into digits, if the word has a
/// digit and the result is only digits and `x × - , .` (`3xl2` → `3x12`,
/// `1O` → `10`). Words like `Sets` or `3sets` are left alone.
fn fix_word(word: &str) -> Option<String> {
    if !word.chars().any(|c| c.is_ascii_digit()) {
        return None;
    }
    let fixed: String = word.chars().map(|c| as_digit(c).unwrap_or(c)).collect();
    let numeric = fixed
        .chars()
        .all(|c| c.is_ascii_digit() || matches!(c, 'x' | 'X' | '\u{00D7}' | '-' | ',' | '.'));
    (numeric && fixed != word).then_some(fixed)
}

/// A misread fixed on one line: the 1-based line, and the word as read.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Fix {
    /// The 1-based line of the recognized text.
    pub line: u32,
    /// The word as recognized.
    pub read: String,
    /// The word after the fix.
    pub fixed: String,
}

/// Fixes misread digits word by word, keeping each line's spacing (the
/// column gaps matter). Returns the fixed text and what changed.
///
/// # Examples
///
/// ```
/// use workout_core::reader::ocr::fix_misreads;
///
/// let (text, fixes) = fix_misreads("Squat   3xl2\nSets  4");
/// assert_eq!(text, "Squat   3x12\nSets  4");
/// assert_eq!(fixes[0].line, 1);
/// assert_eq!(fixes[0].read, "3xl2");
/// ```
pub fn fix_misreads(text: &str) -> (String, Vec<Fix>) {
    let mut fixes = Vec::new();
    let lines: Vec<String> = text
        .lines()
        .enumerate()
        .map(|(i, line)| {
            let mut out = String::with_capacity(line.len());
            let mut word = String::new();
            let mut flush = |word: &mut String, out: &mut String| {
                match fix_word(word) {
                    Some(fixed) => {
                        fixes.push(Fix {
                            line: u32::try_from(i + 1).unwrap_or(u32::MAX),
                            read: word.clone(),
                            fixed: fixed.clone(),
                        });
                        out.push_str(&fixed);
                    }
                    None => out.push_str(word),
                }
                word.clear();
            };
            for c in line.chars() {
                if c.is_whitespace() {
                    flush(&mut word, &mut out);
                    out.push(c);
                } else {
                    word.push(c);
                }
            }
            flush(&mut word, &mut out);
            out
        })
        .collect();
    (lines.join("\n"), fixes)
}

/// A distance in meters.
fn meters(n: u32, unit: Unit) -> f64 {
    let per = match unit {
        Unit::M => 1.0,
        Unit::Km => 1000.0,
        Unit::Ft => 0.3048,
        Unit::Yd => 0.9144,
        Unit::Mi => 1609.344,
    };
    f64::from(n) * per
}

/// Why a prescription looks wrong for a workout, if it does.
fn implausible(prescription: &str) -> Option<&'static str> {
    let parsed = parse_prescription(prescription).ok()?;
    for g in &parsed.groups {
        let sets = match g.count {
            Count::Exact { n } => n,
            Count::Range { hi, .. } => hi,
            Count::Open => 0,
        };
        if sets > MAX_SETS {
            return Some("more sets than usual");
        }
        match g.target {
            Target::Reps(q) | Target::TotalReps(q) if q.hi > MAX_REPS => {
                return Some("more reps than usual");
            }
            Target::Seconds(q) if q.hi > MAX_SECONDS => return Some("a very long timed set"),
            Target::Distance { qty, unit } if meters(qty.hi, unit) > MAX_METERS => {
                return Some("a very long distance");
            }
            _ => {}
        }
    }
    None
}

/// Marks exercise rows to check: rows on a line where a misread was fixed,
/// and rows whose numbers look wrong for a workout ("4 × 68"). They become
/// `Unsure` with a warning that says what to check; nothing else changes.
pub fn flag_rows(draft: &mut ImportDraft, fixes: &[Fix]) {
    for row in draft
        .rows
        .iter_mut()
        .filter(|r| r.kind == RowKind::Exercise)
    {
        let line = row.src.row;
        let fixed: Vec<&Fix> = fixes.iter().filter(|f| Some(f.line) == line).collect();
        let mut messages: Vec<String> = fixed
            .iter()
            .map(|f| format!("read '{}' as '{}'", f.read, f.fixed))
            .collect();
        if let Some(why) = implausible(&row.prescription_text) {
            messages.push(format!("'{}' has {why}", row.prescription_text));
        }
        if messages.is_empty() {
            continue;
        }
        if row.status == RowStatus::Ok {
            row.status = RowStatus::Unsure;
        }
        draft.report.push(
            Severity::Warning,
            row.src.clone(),
            row.src.raw.clone(),
            format!(
                "{}: {}; check it against the photo.",
                where_text(&row.src),
                messages.join(", ")
            ),
            Some(row.row_id),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_number_words_are_fixed() {
        assert_eq!(fix_word("3xl2").as_deref(), Some("3x12"));
        assert_eq!(fix_word("1O").as_deref(), Some("10"));
        assert_eq!(fix_word("4x8-lO").as_deref(), Some("4x8-10"));
        assert_eq!(fix_word("3sets"), None, "letters that aren't misreads stay");
        assert_eq!(fix_word("Squat"), None);
        assert_eq!(fix_word("3x12"), None, "nothing to fix");
    }

    #[test]
    fn implausible_numbers_are_named() {
        assert_eq!(implausible("4 x 68"), Some("more reps than usual"));
        assert_eq!(implausible("30 x 5"), Some("more sets than usual"));
        assert_eq!(
            implausible("3 sets 7200 sec"),
            Some("a very long timed set")
        );
        assert_eq!(implausible("4 x 8"), None);
        assert_eq!(implausible("3 x 400 km"), Some("a very long distance"));
        assert_eq!(implausible("4 x 20 m"), None);
        assert_eq!(implausible("1 x 26 mi"), None, "a marathon is fine");
    }
}
