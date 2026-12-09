//! UniFFI mirror types (design entry #32). They keep the core free of UniFFI.
//! `Target::None` is mirrored as `NoTarget`, so Swift doesn't confuse it with
//! `Optional.none`.

use workout_core as core;
use workout_core::model as m;

/// The errors Swift sees, one per [`core::CoreError`] variant. The app maps
/// each to a message (`UserFacingError` in `ios/WorkoutApp/WorkoutApp/Core/CoreBridge.swift`).
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum FfiError {
    /// A file type the app never reads, for example a PDF.
    #[error("unsupported file type: {detected}")]
    UnsupportedFileType {
        /// The type or format that was detected.
        detected: String,
    },
    /// A readable spreadsheet whose layout no recognizer accepts.
    #[error("unsupported layout in {detected} file")]
    UnsupportedLayout {
        /// The type or format that was detected.
        detected: String,
    },
    /// The file, its zip entry count or its uncompressed size is over a limit.
    #[error("file too large (limit {limit_bytes} bytes)")]
    TooLarge {
        /// The limit that was exceeded, in bytes.
        limit_bytes: u64,
    },
    /// Not a zip-based spreadsheet, or damaged.
    #[error("not a spreadsheet")]
    NotASpreadsheet,
    /// No day containing at least one exercise row was found.
    #[error("no program found")]
    NoProgramFound,
    /// Text in the row editor that the grammar can't read.
    #[error("invalid text at {position}: {message}")]
    InvalidText {
        /// Byte offset into the parsed text.
        position: u32,
        /// What went wrong.
        message: String,
    },
    /// A bug, including a panic caught by the FFI guard.
    #[error("internal error: {message}")]
    Internal {
        /// What went wrong.
        message: String,
    },
}

impl From<core::CoreError> for FfiError {
    fn from(e: core::CoreError) -> Self {
        use core::CoreError as C;
        match e {
            C::UnsupportedFileType { detected } => FfiError::UnsupportedFileType { detected },
            C::UnsupportedLayout { detected } => FfiError::UnsupportedLayout { detected },
            C::TooLarge { limit_bytes } => FfiError::TooLarge { limit_bytes },
            C::NotASpreadsheet => FfiError::NotASpreadsheet,
            C::NoProgramFound => FfiError::NoProgramFound,
            C::InvalidText { position, message } => FfiError::InvalidText { position, message },
            C::Internal { message } => FfiError::Internal { message },
        }
    }
}

/// Where a parsed element came from. Rows and columns are 1-based.
/// An added row has no row or column.
#[derive(uniffi::Record)]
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

impl From<m::Src> for Src {
    fn from(s: m::Src) -> Self {
        Src {
            sheet: s.sheet,
            row: s.row,
            col: s.col,
            raw: s.raw,
        }
    }
}

/// A number or an inclusive range of numbers. `lo == hi` for one number.
#[derive(uniffi::Record)]
pub struct Qty {
    /// The low end.
    pub lo: u32,
    /// The high end (equal to `lo` for one number).
    pub hi: u32,
}

impl From<m::Qty> for Qty {
    fn from(q: m::Qty) -> Self {
        Qty { lo: q.lo, hi: q.hi }
    }
}

/// How many sets a [`SetGroup`] has.
#[derive(uniffi::Enum)]
pub enum Count {
    /// Exactly `n` sets.
    Exact {
        /// The number of sets.
        n: u32,
    },
    /// Between `lo` and `hi` sets, inclusive.
    Range {
        /// The low end, inclusive.
        lo: u32,
        /// The high end, inclusive.
        hi: u32,
    },
    /// Not given: as many as the lifter chooses.
    Open,
}

impl From<m::Count> for Count {
    fn from(c: m::Count) -> Self {
        match c {
            m::Count::Exact { n } => Count::Exact { n },
            m::Count::Range { lo, hi } => Count::Range { lo, hi },
            m::Count::Open => Count::Open,
        }
    }
}

/// A distance unit.
#[derive(uniffi::Enum)]
pub enum DistanceUnit {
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

/// What each set of a [`SetGroup`] aims for.
#[derive(uniffi::Enum)]
pub enum Target {
    /// Reps per set.
    Reps {
        /// How much.
        qty: Qty,
    },
    /// Reps in total across the sets.
    TotalReps {
        /// How much.
        qty: Qty,
    },
    /// As many reps as possible.
    Failure,
    /// Seconds per set.
    Seconds {
        /// How much.
        qty: Qty,
    },
    /// A distance per set.
    Distance {
        /// How much.
        qty: Qty,
        /// The unit of `qty`.
        unit: DistanceUnit,
    },
    /// No target given (`Target::None` in the core; renamed so Swift doesn't
    /// confuse it with `Optional.none`).
    NoTarget,
    /// Text that couldn't be read as a target, kept as written.
    Unparsed {
        /// The text as written.
        text: String,
    },
}

impl From<m::Target> for Target {
    fn from(t: m::Target) -> Self {
        match t {
            m::Target::Reps(q) => Target::Reps { qty: q.into() },
            m::Target::TotalReps(q) => Target::TotalReps { qty: q.into() },
            m::Target::Failure => Target::Failure,
            m::Target::Seconds(q) => Target::Seconds { qty: q.into() },
            m::Target::Distance { qty, unit } => Target::Distance {
                qty: qty.into(),
                unit: match unit {
                    m::Unit::M => DistanceUnit::M,
                    m::Unit::Km => DistanceUnit::Km,
                    m::Unit::Ft => DistanceUnit::Ft,
                    m::Unit::Yd => DistanceUnit::Yd,
                    m::Unit::Mi => DistanceUnit::Mi,
                },
            },
            m::Target::None => Target::NoTarget,
            m::Target::Unparsed { text } => Target::Unparsed { text },
        }
    }
}

/// The prescribed effort of a [`SetGroup`].
#[derive(uniffi::Enum)]
pub enum Intensity {
    /// Rate of perceived exertion (RPE).
    Rpe {
        /// How much.
        qty: Qty,
    },
    /// A percentage of maximum effort.
    PercentEffort {
        /// How much.
        qty: Qty,
    },
}

/// Which sets of a group a [`Technique`] applies to.
#[derive(uniffi::Enum)]
pub enum AppliesTo {
    /// Every set.
    AllSets,
    /// Only the last set.
    LastSet,
}

/// The kind of [`Technique`].
#[derive(uniffi::Enum)]
pub enum TechniqueKind {
    /// A drop set: lower the weight and keep going.
    DropSet,
    /// Rest-pause: short rests inside the set.
    RestPause,
    /// Slow negatives.
    Negatives,
    /// Any other technique, as written.
    Other {
        /// The text as written.
        text: String,
    },
}

/// A training technique on a set group.
#[derive(uniffi::Record)]
pub struct Technique {
    /// Which sets it applies to.
    pub applies_to: AppliesTo,
    /// The technique.
    pub kind: TechniqueKind,
}

impl From<m::Technique> for Technique {
    fn from(t: m::Technique) -> Self {
        Technique {
            applies_to: match t.applies_to {
                m::AppliesTo::AllSets => AppliesTo::AllSets,
                m::AppliesTo::LastSet => AppliesTo::LastSet,
            },
            kind: match t.kind {
                m::TechniqueKind::DropSet => TechniqueKind::DropSet,
                m::TechniqueKind::RestPause => TechniqueKind::RestPause,
                m::TechniqueKind::Negatives => TechniqueKind::Negatives,
                m::TechniqueKind::Other { text } => TechniqueKind::Other { text },
            },
        }
    }
}

/// A number of sets that share a target, for example "3 sets of 12".
#[derive(uniffi::Record)]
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
    /// The prescribed weight (`@ 100 kg`), if any: filled in the first time
    /// the lifter logs the lift.
    pub load: Option<Load>,
    /// A warm-up set planned before the working sets (JBN-decision
    /// 2026-12-07). It logs as a warm-up and never counts as a working set.
    pub warm_up: bool,
}

/// A prescribed weight: see [`workout_core::model::Load`].
#[derive(uniffi::Record)]
pub struct Load {
    /// The weight, or the low end of a range.
    pub lo: f64,
    /// The high end of a range; equal to `lo` for one weight.
    pub hi: f64,
    /// Kilograms or pounds, as written.
    pub unit: LoadUnit,
}

/// The unit of a [`Load`].
#[derive(uniffi::Enum)]
pub enum LoadUnit {
    /// Kilograms.
    Kg,
    /// Pounds.
    Lb,
}

impl From<m::Load> for Load {
    fn from(l: m::Load) -> Self {
        Load {
            lo: l.lo,
            hi: l.hi,
            unit: match l.unit {
                m::LoadUnit::Kg => LoadUnit::Kg,
                m::LoadUnit::Lb => LoadUnit::Lb,
            },
        }
    }
}

impl From<m::SetGroup> for SetGroup {
    fn from(g: m::SetGroup) -> Self {
        SetGroup {
            count: g.count.into(),
            target: g.target.into(),
            per_side: g.per_side,
            intensity: g.intensity.map(|i| match i {
                m::Intensity::Rpe(q) => Intensity::Rpe { qty: q.into() },
                m::Intensity::PercentEffort(q) => Intensity::PercentEffort { qty: q.into() },
            }),
            label: g.label,
            technique: g.technique.map(Into::into),
            load: g.load.map(Into::into),
            warm_up: g.warm_up,
        }
    }
}

/// A rest between sets or after a block.
#[derive(uniffi::Record)]
pub struct Rest {
    /// The rest in seconds, if it could be read.
    pub seconds: Option<u32>,
    /// The rest as written.
    pub raw: String,
}

impl From<m::Rest> for Rest {
    fn from(r: m::Rest) -> Self {
        Rest {
            seconds: r.seconds,
            raw: r.raw,
        }
    }
}

/// One exercise line in a block, with its set groups.
#[derive(uniffi::Record)]
pub struct Slot {
    /// Exercise name alternatives. Always exactly 1 in epic 1.
    pub options: Vec<String>,
    /// The set groups, for example a top set then back-off sets.
    pub sets: Vec<SetGroup>,
    /// A note for this exercise, if any.
    pub note: Option<String>,
    /// Where the slot came from.
    pub src: Src,
}

impl From<m::Slot> for Slot {
    fn from(s: m::Slot) -> Self {
        Slot {
            options: s.options,
            sets: s.sets.into_iter().map(Into::into).collect(),
            note: s.note,
            src: s.src.into(),
        }
    }
}

/// One block of a day. Two or more slots in `Exercises` make a superset
/// (2) or giant set (3+). Unknown kinds from newer documents are kept.
#[derive(uniffi::Enum)]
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
        raw_json: String,
    },
}

impl From<m::Block> for Block {
    fn from(b: m::Block) -> Self {
        match b {
            m::Block::Exercises { title, slots, rest } => Block::Exercises {
                title,
                slots: slots.into_iter().map(Into::into).collect(),
                rest: rest.map(Into::into),
            },
            m::Block::Raw { text } => Block::Raw { text },
            m::Block::Unknown { kind, raw } => Block::Unknown {
                kind,
                raw_json: raw.to_string(),
            },
        }
    }
}

/// One day of a week template.
#[derive(uniffi::Record)]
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

impl From<m::Day> for Day {
    fn from(d: m::Day) -> Self {
        Day {
            label: d.label,
            rest_day: d.rest_day,
            blocks: d.blocks.into_iter().map(Into::into).collect(),
            src: d.src.into(),
        }
    }
}

/// The weeks a [`WeekTemplate`] covers.
#[derive(uniffi::Enum)]
pub enum WeekRange {
    /// Every week: the template repeats with no end.
    Open,
    /// Weeks `lo` to `hi`, inclusive, 1-based.
    Range {
        /// The low end, inclusive.
        lo: u32,
        /// The high end, inclusive.
        hi: u32,
    },
}

/// The days that apply to a range of weeks.
#[derive(uniffi::Record)]
pub struct WeekTemplate {
    /// The weeks this template covers.
    pub applies_to: WeekRange,
    /// The days, in order.
    pub days: Vec<Day>,
}

impl From<m::WeekTemplate> for WeekTemplate {
    fn from(w: m::WeekTemplate) -> Self {
        WeekTemplate {
            applies_to: match w.applies_to {
                m::WeekRange::Open => WeekRange::Open,
                m::WeekRange::Range { lo, hi } => WeekRange::Range { lo, hi },
            },
            days: w.days.into_iter().map(Into::into).collect(),
        }
    }
}

/// What a [`Note`] is about.
#[derive(uniffi::Enum)]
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

impl From<m::NoteKind> for NoteKind {
    fn from(k: m::NoteKind) -> Self {
        match k {
            m::NoteKind::RestRule => NoteKind::RestRule,
            m::NoteKind::WarmUp => NoteKind::WarmUp,
            m::NoteKind::Banner => NoteKind::Banner,
            m::NoteKind::Title => NoteKind::Title,
            m::NoteKind::Other => NoteKind::Other,
        }
    }
}

/// Text that belongs to the program but not to one exercise.
#[derive(uniffi::Record)]
pub struct Note {
    /// What the note is about.
    pub kind: NoteKind,
    /// The note's text.
    pub text: String,
    /// Where the note came from.
    pub src: Src,
}

/// A whole workout program: notes, a default rest, and one or more week
/// templates of days. Serialized as the program JSON the app stores
/// (`codec`), with `schema_version` for forward compatibility.
#[derive(uniffi::Record)]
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
}

impl From<m::Program> for Program {
    fn from(p: m::Program) -> Self {
        Program {
            schema_version: p.schema_version,
            title: p.title,
            notes: p
                .notes
                .into_iter()
                .map(|n| Note {
                    kind: n.kind.into(),
                    text: n.text,
                    src: n.src.into(),
                })
                .collect(),
            default_rest: p.default_rest.map(Into::into),
            weeks: p.weeks.into_iter().map(Into::into).collect(),
        }
    }
}

/// What a [`DraftRow`] holds.
#[derive(uniffi::Enum, Clone, Copy)]
pub enum RowKind {
    /// An exercise line with its prescription.
    Exercise,
    /// A day heading such as "Day 1".
    DayHeading,
    /// A section label inside a day, such as "Warm-up".
    SectionLabel,
    /// A program note.
    Note,
}

impl From<core::RowKind> for RowKind {
    fn from(k: core::RowKind) -> Self {
        match k {
            core::RowKind::Exercise => RowKind::Exercise,
            core::RowKind::DayHeading => RowKind::DayHeading,
            core::RowKind::SectionLabel => RowKind::SectionLabel,
            core::RowKind::Note => RowKind::Note,
        }
    }
}

impl From<RowKind> for core::RowKind {
    fn from(k: RowKind) -> Self {
        match k {
            RowKind::Exercise => core::RowKind::Exercise,
            RowKind::DayHeading => core::RowKind::DayHeading,
            RowKind::SectionLabel => core::RowKind::SectionLabel,
            RowKind::Note => core::RowKind::Note,
        }
    }
}

/// How well a [`DraftRow`] was read.
#[derive(uniffi::Enum)]
pub enum RowStatus {
    /// Read cleanly.
    Ok,
    /// Read, but something needs a look (a warning).
    Unsure,
    /// Couldn't be read; it must be fixed or acknowledged before saving.
    Unreadable,
}

/// Where a [`DraftRow`] came from.
#[derive(uniffi::Enum)]
pub enum Origin {
    /// Read from the file.
    Parsed,
    /// Added by the lifter on the review screen.
    Added,
}

/// One row of the review screen.
#[derive(uniffi::Record)]
pub struct DraftRow {
    /// A stable id for this row within the draft.
    pub row_id: u32,
    /// The day the row belongs to, if any (0-based).
    pub day_index: Option<u32>,
    /// The title of the block the row is in, if any.
    pub block_title: Option<String>,
    /// What the row holds.
    pub kind: RowKind,
    /// Whether it was read or added.
    pub origin: Origin,
    /// Where the row came from.
    pub src: Src,
    /// For exercise rows the exercise cell; for other kinds, the row's text.
    pub exercise_text: String,
    /// For exercise rows, the prescription text; empty for other kinds.
    pub prescription_text: String,
    /// The slot note (for example "Starting guidance" in a header table).
    pub note: Option<String>,
    /// How well the row was read.
    pub status: RowStatus,
}

impl From<core::DraftRow> for DraftRow {
    fn from(r: core::DraftRow) -> Self {
        DraftRow {
            row_id: r.row_id,
            day_index: r.day_index,
            block_title: r.block_title,
            kind: r.kind.into(),
            origin: match r.origin {
                core::assemble::Origin::Parsed => Origin::Parsed,
                core::assemble::Origin::Added => Origin::Added,
            },
            src: r.src.into(),
            exercise_text: r.exercise_text,
            prescription_text: r.prescription_text,
            note: r.note,
            status: match r.status {
                core::RowStatus::Ok => RowStatus::Ok,
                core::RowStatus::Unsure => RowStatus::Unsure,
                core::RowStatus::Unreadable => RowStatus::Unreadable,
            },
        }
    }
}

/// The editable text of a row, sent back from the review screen.
/// Rows created by a quick action have `row_id` 0; the app assigns a new id.
#[derive(uniffi::Record)]
pub struct RowText {
    /// The [`DraftRow::row_id`] this text belongs to, or 0 for a new row.
    pub row_id: u32,
    /// What the row holds.
    pub kind: RowKind,
    /// The exercise text (or the row's text for other kinds).
    pub exercise_text: String,
    /// The prescription text.
    pub prescription_text: String,
    /// True when the lifter acknowledged an unreadable row, so it's kept as text.
    pub acknowledged: bool,
}

impl From<RowText> for core::RowText {
    fn from(r: RowText) -> Self {
        core::RowText {
            row_id: r.row_id,
            kind: r.kind.into(),
            exercise_text: r.exercise_text,
            prescription_text: r.prescription_text,
            acknowledged: r.acknowledged,
        }
    }
}

impl From<core::RowText> for RowText {
    fn from(r: core::RowText) -> Self {
        RowText {
            row_id: r.row_id,
            kind: r.kind.into(),
            exercise_text: r.exercise_text,
            prescription_text: r.prescription_text,
            acknowledged: r.acknowledged,
        }
    }
}

/// How serious a [`ReportItem`] is.
#[derive(uniffi::Enum)]
pub enum Severity {
    /// For information only.
    Info,
    /// Read, but worth a look.
    Warning,
    /// Couldn't be read.
    Unreadable,
}

/// One thing the importer skipped, couldn't read or was unsure about.
#[derive(uniffi::Record)]
pub struct ReportItem {
    /// How serious it is.
    pub severity: Severity,
    /// Where in the file it is.
    pub location: Src,
    /// The text involved.
    pub raw: String,
    /// A message for the lifter.
    pub message: String,
}

/// Everything the importer skipped, couldn't read or was unsure about.
#[derive(uniffi::Record)]
pub struct ParseReport {
    /// The items, in the order they were found.
    pub items: Vec<ReportItem>,
}

impl From<core::report::ParseReport> for ParseReport {
    fn from(r: core::report::ParseReport) -> Self {
        use core::report::Severity as S;
        ParseReport {
            items: r
                .items
                .into_iter()
                .map(|i| ReportItem {
                    severity: match i.severity {
                        S::Info => Severity::Info,
                        S::Warning => Severity::Warning,
                        S::Unreadable => Severity::Unreadable,
                    },
                    location: i.location.into(),
                    raw: i.raw,
                    message: i.message,
                })
                .collect(),
        }
    }
}

/// How likely a sheet is to hold the program.
#[derive(uniffi::Record)]
pub struct SheetScore {
    /// The sheet's name.
    pub name: String,
    /// Higher is more likely.
    pub score: u32,
}

/// Everything the review screen needs: the program as read, its rows, which
/// sheets were used and why, and the report of problems. Saved by the app as
/// JSON ([`workout_core::import_draft_to_json`]) until the lifter saves the program.
#[derive(uniffi::Record)]
pub struct ImportDraft {
    /// The whole draft as JSON, written by Rust, for saving and resuming.
    pub draft_json: String,
    /// The file name the lifter picked.
    pub source_file_name: String,
    /// The file's SHA-256, in lowercase hex.
    pub source_sha256: String,
    /// The spreadsheet format.
    pub file_kind: String,
    /// Every sheet with its score, best first ([`workout_core::sheet_score`]).
    pub sheet_ranking: Vec<SheetScore>,
    /// The sheets the program was read from.
    pub selected_sheets: Vec<String>,
    /// The name of the [`workout_core::recognize::Recognizer`] that read the sheet.
    pub recognizer: String,
    /// The recognizer's confidence, from 0 to 1.
    pub confidence: f32,
    /// The program as read.
    pub program: Program,
    /// One row per review-screen line.
    pub rows: Vec<DraftRow>,
    /// Everything skipped, unsure or unreadable.
    pub report: ParseReport,
}

impl ImportDraft {
    /// Converts a core draft, keeping its JSON in `draft_json` for
    /// [`workout_core::build_program`].
    ///
    /// # Errors
    ///
    /// [`FfiError::Internal`] if the draft can't be encoded.
    pub fn from_core(d: core::ImportDraft) -> Result<Self, FfiError> {
        let draft_json = core::import_draft_to_json(&d)?;
        Ok(ImportDraft {
            draft_json,
            source_file_name: d.source_file_name,
            source_sha256: d.source_sha256,
            file_kind: d.file_kind.as_str().to_string(),
            sheet_ranking: d
                .sheet_ranking
                .into_iter()
                .map(|s| SheetScore {
                    name: s.name,
                    score: s.score,
                })
                .collect(),
            selected_sheets: d.selected_sheets,
            recognizer: d.recognizer,
            confidence: d.confidence,
            program: d.program.into(),
            rows: d.rows.into_iter().map(Into::into).collect(),
            report: d.report.into(),
        })
    }
}

/// A saved program version, ready for the app to store.
#[derive(uniffi::Record)]
pub struct BuiltProgram {
    /// The program, as program JSON ([`workout_core::codec`]).
    pub program_json: String,
    /// The [`ParseReport`] as JSON.
    pub report_json: String,
    /// Each day's label, in order, for the app's day picker.
    pub day_labels: Vec<String>,
}

impl From<core::BuiltProgram> for BuiltProgram {
    fn from(b: core::BuiltProgram) -> Self {
        BuiltProgram {
            program_json: b.program_json,
            report_json: b.report_json,
            day_labels: b.day_labels,
        }
    }
}

/// An exercise cell's preview: the parsed cell and a one-line summary.
#[derive(uniffi::Record)]
pub struct ExercisePreview {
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
    /// For example "Superset: Leg Extension + DB Walking Lunges".
    pub summary: String,
}

impl From<core::ExercisePreview> for ExercisePreview {
    fn from(p: core::ExercisePreview) -> Self {
        ExercisePreview {
            members: p.cell.members,
            superset_prefix: p.cell.superset_prefix,
            each_target: p.cell.each_target.map(Into::into),
            note: p.cell.note,
            unparsed: p.cell.unparsed,
            summary: p.summary,
        }
    }
}

/// A prescription's preview: the parse and a one-line summary.
#[derive(uniffi::Record)]
pub struct PrescriptionPreview {
    /// The set groups, in order.
    pub set_groups: Vec<SetGroup>,
    /// Problems that didn't stop parsing, as messages.
    pub warnings: Vec<String>,
    /// For example "3 sets of 12 reps".
    pub summary: String,
}

impl From<core::PrescriptionPreview> for PrescriptionPreview {
    fn from(p: core::PrescriptionPreview) -> Self {
        PrescriptionPreview {
            set_groups: p.parsed.groups.into_iter().map(Into::into).collect(),
            warnings: p.parsed.warnings.into_iter().map(|w| w.message).collect(),
            summary: p.summary,
        }
    }
}

/// A quick button on the review screen.
#[derive(uniffi::Enum)]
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

impl From<QuickAction> for core::QuickAction {
    fn from(a: QuickAction) -> Self {
        match a {
            QuickAction::LastSetToDropSet => core::QuickAction::LastSetToDropSet,
            QuickAction::SetsIncrement => core::QuickAction::SetsIncrement,
            QuickAction::SetsDecrement => core::QuickAction::SetsDecrement,
            QuickAction::SplitSuperset { at_char } => core::QuickAction::SplitSuperset { at_char },
            QuickAction::MergeWithNext => core::QuickAction::MergeWithNext,
            QuickAction::DeleteRow => core::QuickAction::DeleteRow,
        }
    }
}

/// Points at one slot inside one program version (review round 1 Item 3).
#[derive(uniffi::Record)]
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

impl From<SlotRef> for core::SlotRef {
    fn from(s: SlotRef) -> Self {
        core::SlotRef {
            week_template: s.week_template,
            day: s.day,
            block: s.block,
            slot: s.slot,
        }
    }
}

/// Where imported text came from (mirrors [`workout_core::TextSource`]).
#[derive(Debug, Clone, Copy, uniffi::Enum)]
pub enum TextSource {
    /// A PDF with a text layer, read by PDFKit.
    Pdf,
    /// A photo or a scanned PDF, read by on-device text recognition.
    Photo,
    /// Text the lifter pasted or shared to the app.
    Text,
    /// A web page the app fetched, reduced to its visible text.
    Web,
}

impl From<TextSource> for core::TextSource {
    fn from(s: TextSource) -> Self {
        match s {
            TextSource::Pdf => core::TextSource::Pdf,
            TextSource::Photo => core::TextSource::Photo,
            TextSource::Text => core::TextSource::Text,
            TextSource::Web => core::TextSource::Web,
        }
    }
}
