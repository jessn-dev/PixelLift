//! The program model: the counted-group model from the RFC (design entry #10,
//! JSON shape fixed by review round 1 Item 2).

use serde::{Deserialize, Deserializer, Serialize, Serializer};

/// Where a parsed element came from. Rows and columns are 1-based.
/// An added row has no row or column.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Src {
    /// The sheet's name.
    pub sheet: String,
    /// The 1-based row, or `None` for a row the lifter added.
    pub row: Option<u32>,
    /// The 1-based column, or `None` for a row the lifter added.
    pub col: Option<u32>,
    /// The cell's raw text, as read.
    pub raw: String,
}

impl Src {
    /// A source pointing at one cell.
    ///
    /// # Examples
    ///
    /// ```
    /// use workout_core::model::Src;
    ///
    /// let src = Src::cell("Plan", 2, 3, "3x12");
    /// assert_eq!(src.row, Some(2));
    /// assert_eq!(src.raw, "3x12");
    /// ```
    pub fn cell(sheet: &str, row: u32, col: u32, raw: &str) -> Self {
        Src {
            sheet: sheet.to_string(),
            row: Some(row),
            col: Some(col),
            raw: raw.to_string(),
        }
    }
}

/// A whole workout program: notes, a default rest, and one or more week
/// templates of days. Serialized as the program JSON the app stores
/// (`codec`), with `schema_version` for forward compatibility.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Program {
    /// The program JSON schema version (`crate::codec`).
    pub schema_version: u32,
    /// The program's title, if the sheet has one.
    pub title: Option<String>,
    /// Program-wide notes: rest rules, warm-ups, banners and other text that
    /// isn't an exercise (nothing is dropped).
    pub notes: Vec<Note>,
    /// The rest between sets when a block doesn't give one.
    pub default_rest: Option<Rest>,
    /// Week templates. Each covers a [`WeekRange`].
    pub weeks: Vec<WeekTemplate>,
    /// Where the program came from, if known.
    pub src: Option<Src>,
}

/// What a [`Note`] is about.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NoteKind {
    /// A rule about rest between sets.
    RestRule,
    /// Warm-up instructions.
    WarmUp,
    /// A banner or heading line.
    Banner,
    /// The program's title line.
    Title,
    /// Any other text.
    Other,
}

/// Text that belongs to the program but not to one exercise.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Note {
    /// What the note is about.
    pub kind: NoteKind,
    /// The note's text.
    pub text: String,
    /// Where the note came from.
    pub src: Src,
}

/// The days that apply to a range of weeks.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WeekTemplate {
    /// The weeks this template covers.
    pub applies_to: WeekRange,
    /// The days, in order.
    pub days: Vec<Day>,
}

/// The weeks a [`WeekTemplate`] covers.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum WeekRange {
    /// Every week: the template repeats with no end.
    Open,
    /// Weeks `lo` to `hi`, inclusive, 1-based.
    Range {
        /// The first week.
        lo: u32,
        /// The last week.
        hi: u32,
    },
}

/// One day of a week template.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Day {
    /// The day's label, for example "Day 1 · Full Body".
    pub label: String,
    /// True for a rest day.
    pub rest_day: bool,
    /// The day's blocks, in order.
    pub blocks: Vec<Block>,
    /// Where the day came from.
    pub src: Src,
}

/// One block of a day. Two or more slots in `Exercises` make a superset
/// (2) or giant set (3+). Unknown kinds from newer documents are kept.
#[derive(Debug, Clone, PartialEq)]
pub enum Block {
    /// Exercises done together: one slot is a straight set, two a superset,
    /// three or more a giant set.
    Exercises {
        /// The block's title, if any.
        title: Option<String>,
        /// The exercise slots.
        slots: Vec<Slot>,
        /// The rest after the block, if given.
        rest: Option<Rest>,
    },
    /// Text kept as written because it couldn't be read as exercises.
    Raw {
        /// The text.
        text: String,
    },
    /// A block kind from a newer schema, kept so it survives a round trip.
    Unknown {
        /// The unknown `kind` value.
        kind: String,
        /// The block's JSON, written back unchanged.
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

/// An exercise name, as written in the program.
pub type ExerciseName = String;

/// One exercise line in a block, with its set groups.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Slot {
    /// Exercise name alternatives. Always exactly 1 in epic 1.
    pub options: Vec<ExerciseName>,
    /// The set groups, for example a top set then back-off sets.
    pub sets: Vec<SetGroup>,
    /// A note for this exercise, if any.
    pub note: Option<String>,
    /// Where the slot came from.
    pub src: Src,
}

/// A number of sets that share a target, for example "3 sets of 12".
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SetGroup {
    /// How many sets.
    pub count: Count,
    /// What each set aims for: reps, seconds, distance or failure.
    pub target: Target,
    /// True when the target is per side ("each leg").
    pub per_side: bool,
    /// The prescribed effort, if any.
    pub intensity: Option<Intensity>,
    /// A label such as "top set", if any.
    pub label: Option<String>,
    /// A technique such as a drop set, if any.
    pub technique: Option<Technique>,
    /// Where the group came from, if known.
    pub src: Option<Src>,
    /// The prescribed weight (`@ 100 kg`), if any. Absent in programs saved
    /// before 2026-12-02.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub load: Option<Load>,
    /// A warm-up set planned before the working sets (`warm-up 2 x 5 @ 60 kg,
    /// then 3 x 5 @ 100 kg`; JBN-decision 2026-12-07, W1 A). Absent, and
    /// false, in programs saved before it.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub warm_up: bool,
}

/// A prescribed weight such as `@ 100 kg` or `@ 40-45 lb`. The app fills in
/// `lo` the first time the lifter logs the lift, converted to their unit;
/// after that their own history leads (JBN-decision 2026-12-02). A
/// percentage (`@ 75%`) isn't a load: it stays note text.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Load {
    /// The weight, or the low end of a range.
    pub lo: f64,
    /// The high end of a range; equal to `lo` for one weight.
    pub hi: f64,
    /// Kilograms or pounds, as written.
    pub unit: LoadUnit,
}

/// The unit of a [`Load`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum LoadUnit {
    /// Kilograms (`kg`, `kgs`).
    Kg,
    /// Pounds (`lb`, `lbs`).
    Lb,
}

impl SetGroup {
    /// A group with only a count and a target: not per side, with no
    /// intensity, label, technique or source.
    ///
    /// # Examples
    ///
    /// ```
    /// use workout_core::model::{Count, Qty, SetGroup, Target};
    ///
    /// let g = SetGroup::new(Count::Exact { n: 3 }, Target::Reps(Qty::exact(12)));
    /// assert!(!g.per_side);
    /// assert!(!g.is_drop_set());
    /// ```
    pub fn new(count: Count, target: Target) -> Self {
        SetGroup {
            count,
            target,
            per_side: false,
            intensity: None,
            label: None,
            technique: None,
            src: None,
            load: None,
            warm_up: false,
        }
    }

    /// True when the group's technique is a drop set.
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

/// How many sets a [`SetGroup`] has.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Count {
    /// Exactly `n` sets.
    Exact {
        /// The number of sets.
        n: u32,
    },
    /// Between `lo` and `hi` sets, inclusive.
    Range {
        /// The fewest sets.
        lo: u32,
        /// The most sets.
        hi: u32,
    },
    /// Not given: as many as the lifter chooses.
    Open,
}

/// A number or an inclusive range of numbers. `lo == hi` for one number.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Qty {
    /// The low end.
    pub lo: u32,
    /// The high end (equal to `lo` for one number).
    pub hi: u32,
}

impl Qty {
    /// One number.
    ///
    /// # Examples
    ///
    /// ```
    /// use workout_core::model::Qty;
    ///
    /// assert_eq!(Qty::exact(12), Qty::range(12, 12));
    /// ```
    pub fn exact(n: u32) -> Self {
        Qty { lo: n, hi: n }
    }
    /// An inclusive range.
    pub fn range(lo: u32, hi: u32) -> Self {
        Qty { lo, hi }
    }
}

/// What each set of a [`SetGroup`] aims for.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Target {
    /// Reps per set.
    Reps(Qty),
    /// Reps in total across the sets.
    TotalReps(Qty),
    /// As many reps as possible.
    Failure,
    /// Seconds per set.
    Seconds(Qty),
    /// A distance per set.
    Distance {
        /// How far.
        qty: Qty,
        /// The unit of `qty`.
        unit: Unit,
    },
    /// No target given.
    None,
    /// Text that couldn't be read as a target, kept as written.
    Unparsed {
        /// The text as written.
        text: String,
    },
}

/// A distance unit.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Unit {
    /// Meters.
    M,
    /// Kilometers.
    Km,
    /// Feet.
    Ft,
    /// Yards.
    Yd,
    /// Miles.
    Mi,
}

/// The prescribed effort of a [`SetGroup`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Intensity {
    /// Rate of perceived exertion (RPE).
    Rpe(Qty),
    /// A percentage of maximum effort.
    PercentEffort(Qty),
}

/// Which sets of a group a [`Technique`] applies to.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AppliesTo {
    /// Every set.
    AllSets,
    /// Only the last set.
    LastSet,
}

/// A training technique on a set group.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Technique {
    /// Which sets it applies to.
    pub applies_to: AppliesTo,
    /// The technique.
    pub kind: TechniqueKind,
}

/// The kind of [`Technique`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum TechniqueKind {
    /// A drop set: lower the weight and keep going.
    DropSet,
    /// Rest-pause: short rests inside the set.
    RestPause,
    /// Slow negatives.
    Negatives,
    /// Any other technique, as written.
    Other {
        /// The technique as written.
        text: String,
    },
}

/// A rest between sets or after a block.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Rest {
    /// The rest in seconds, if it could be read.
    pub seconds: Option<u32>,
    /// The rest as written.
    pub raw: String,
}

/// Points at one slot inside one program version (review round 1 Item 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct SlotRef {
    /// The week template's index.
    pub week_template: u32,
    /// The day's index in the week template.
    pub day: u32,
    /// The block's index in the day.
    pub block: u32,
    /// The slot's index in the block.
    pub slot: u32,
}

impl Program {
    /// The slot a [`SlotRef`] points at, or `None` if any index is out of
    /// range or the block isn't an `Exercises` block.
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
