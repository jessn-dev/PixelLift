//! The program model: the counted-group model from the RFC (design entry #10,
//! JSON shape fixed by review round 1 Item 2).

use serde::{Deserialize, Deserializer, Serialize, Serializer};

/// Where a parsed element came from. Rows and columns are 1-based.
/// An added row has no row or column.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Src {
    pub sheet: String,
    pub row: Option<u32>,
    pub col: Option<u32>,
    pub raw: String,
}

impl Src {
    pub fn cell(sheet: &str, row: u32, col: u32, raw: &str) -> Self {
        Src {
            sheet: sheet.to_string(),
            row: Some(row),
            col: Some(col),
            raw: raw.to_string(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Program {
    pub schema_version: u32,
    pub title: Option<String>,
    pub notes: Vec<Note>,
    pub default_rest: Option<Rest>,
    pub weeks: Vec<WeekTemplate>,
    pub src: Option<Src>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NoteKind {
    RestRule,
    WarmUp,
    Banner,
    Title,
    Other,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Note {
    pub kind: NoteKind,
    pub text: String,
    pub src: Src,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WeekTemplate {
    pub applies_to: WeekRange,
    pub days: Vec<Day>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum WeekRange {
    Open,
    Range { lo: u32, hi: u32 },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Day {
    pub label: String,
    pub rest_day: bool,
    pub blocks: Vec<Block>,
    pub src: Src,
}

/// One block of a day. Two or more slots in `Exercises` make a superset
/// (2) or giant set (3+). Unknown kinds from newer documents are kept.
#[derive(Debug, Clone, PartialEq)]
pub enum Block {
    Exercises {
        title: Option<String>,
        slots: Vec<Slot>,
        rest: Option<Rest>,
    },
    Raw {
        text: String,
    },
    Unknown {
        kind: String,
        raw: serde_json::Value,
    },
}

/// The known block kinds, used to (de)serialize everything except `Unknown`.
#[derive(Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
enum KnownBlock {
    Exercises {
        title: Option<String>,
        slots: Vec<Slot>,
        rest: Option<Rest>,
    },
    Raw {
        text: String,
    },
}

impl Serialize for Block {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        match self {
            Block::Exercises { title, slots, rest } => KnownBlock::Exercises {
                title: title.clone(),
                slots: slots.clone(),
                rest: rest.clone(),
            }
            .serialize(serializer),
            Block::Raw { text } => KnownBlock::Raw { text: text.clone() }.serialize(serializer),
            // Written back exactly as it was read.
            Block::Unknown { raw, .. } => raw.serialize(serializer),
        }
    }
}

impl<'de> Deserialize<'de> for Block {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let value = serde_json::Value::deserialize(deserializer)?;
        let kind = value
            .get("kind")
            .and_then(|k| k.as_str())
            .ok_or_else(|| serde::de::Error::custom("block without a string `kind`"))?
            .to_string();
        match kind.as_str() {
            "exercises" | "raw" => {
                let known: KnownBlock =
                    serde_json::from_value(value).map_err(serde::de::Error::custom)?;
                Ok(match known {
                    KnownBlock::Exercises { title, slots, rest } => {
                        Block::Exercises { title, slots, rest }
                    }
                    KnownBlock::Raw { text } => Block::Raw { text },
                })
            }
            _ => Ok(Block::Unknown { kind, raw: value }),
        }
    }
}

pub type ExerciseName = String;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Slot {
    /// Exercise name alternatives. Always exactly 1 in epic 1.
    pub options: Vec<ExerciseName>,
    pub sets: Vec<SetGroup>,
    pub note: Option<String>,
    pub src: Src,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SetGroup {
    pub count: Count,
    pub target: Target,
    pub per_side: bool,
    pub intensity: Option<Intensity>,
    pub label: Option<String>,
    pub technique: Option<Technique>,
    pub src: Option<Src>,
}

impl SetGroup {
    pub fn new(count: Count, target: Target) -> Self {
        SetGroup {
            count,
            target,
            per_side: false,
            intensity: None,
            label: None,
            technique: None,
            src: None,
        }
    }

    pub fn is_drop_set(&self) -> bool {
        matches!(
            self.technique,
            Some(Technique {
                kind: TechniqueKind::DropSet,
                ..
            })
        )
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Count {
    Exact { n: u32 },
    Range { lo: u32, hi: u32 },
    Open,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Qty {
    pub lo: u32,
    pub hi: u32,
}

impl Qty {
    pub fn exact(n: u32) -> Self {
        Qty { lo: n, hi: n }
    }
    pub fn range(lo: u32, hi: u32) -> Self {
        Qty { lo, hi }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Target {
    Reps(Qty),
    TotalReps(Qty),
    Failure,
    Seconds(Qty),
    Distance { qty: Qty, unit: Unit },
    None,
    Unparsed { text: String },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Unit {
    M,
    Km,
    Ft,
    Yd,
    Mi,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Intensity {
    Rpe(Qty),
    PercentEffort(Qty),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AppliesTo {
    AllSets,
    LastSet,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Technique {
    pub applies_to: AppliesTo,
    pub kind: TechniqueKind,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum TechniqueKind {
    DropSet,
    RestPause,
    Negatives,
    Other { text: String },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Rest {
    pub seconds: Option<u32>,
    pub raw: String,
}

/// Points at one slot inside one program version (review round 1 Item 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct SlotRef {
    pub week_template: u32,
    pub day: u32,
    pub block: u32,
    pub slot: u32,
}

impl Program {
    pub fn slot(&self, r: SlotRef) -> Option<&Slot> {
        let day = self
            .weeks
            .get(r.week_template as usize)?
            .days
            .get(r.day as usize)?;
        match day.blocks.get(r.block as usize)? {
            Block::Exercises { slots, .. } => slots.get(r.slot as usize),
            _ => None,
        }
    }
}
