//! UniFFI mirror types (design entry #32). They keep the core free of UniFFI.
//! `Target::None` is mirrored as `NoTarget`, so Swift doesn't confuse it with
//! `Optional.none`.

use workout_core as core;
use workout_core::model as m;

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum FfiError {
    #[error("unsupported file type: {detected}")]
    UnsupportedFileType { detected: String },
    #[error("unsupported layout in {detected} file")]
    UnsupportedLayout { detected: String },
    #[error("file too large (limit {limit_bytes} bytes)")]
    TooLarge { limit_bytes: u64 },
    #[error("not a spreadsheet")]
    NotASpreadsheet,
    #[error("no program found")]
    NoProgramFound,
    #[error("invalid text at {position}: {message}")]
    InvalidText { position: u32, message: String },
    #[error("internal error: {message}")]
    Internal { message: String },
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

#[derive(uniffi::Record)]
pub struct Src {
    pub sheet: String,
    pub row: Option<u32>,
    pub col: Option<u32>,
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

#[derive(uniffi::Record)]
pub struct Qty {
    pub lo: u32,
    pub hi: u32,
}

impl From<m::Qty> for Qty {
    fn from(q: m::Qty) -> Self {
        Qty { lo: q.lo, hi: q.hi }
    }
}

#[derive(uniffi::Enum)]
pub enum Count {
    Exact { n: u32 },
    Range { lo: u32, hi: u32 },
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

#[derive(uniffi::Enum)]
pub enum DistanceUnit {
    M,
    Km,
    Ft,
    Yd,
    Mi,
}

#[derive(uniffi::Enum)]
pub enum Target {
    Reps { qty: Qty },
    TotalReps { qty: Qty },
    Failure,
    Seconds { qty: Qty },
    Distance { qty: Qty, unit: DistanceUnit },
    NoTarget,
    Unparsed { text: String },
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

#[derive(uniffi::Enum)]
pub enum Intensity {
    Rpe { qty: Qty },
    PercentEffort { qty: Qty },
}

#[derive(uniffi::Enum)]
pub enum AppliesTo {
    AllSets,
    LastSet,
}

#[derive(uniffi::Enum)]
pub enum TechniqueKind {
    DropSet,
    RestPause,
    Negatives,
    Other { text: String },
}

#[derive(uniffi::Record)]
pub struct Technique {
    pub applies_to: AppliesTo,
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

#[derive(uniffi::Record)]
pub struct SetGroup {
    pub count: Count,
    pub target: Target,
    pub per_side: bool,
    pub intensity: Option<Intensity>,
    pub label: Option<String>,
    pub technique: Option<Technique>,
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
        }
    }
}

#[derive(uniffi::Record)]
pub struct Rest {
    pub seconds: Option<u32>,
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

#[derive(uniffi::Record)]
pub struct Slot {
    pub options: Vec<String>,
    pub sets: Vec<SetGroup>,
    pub note: Option<String>,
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

#[derive(uniffi::Enum)]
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

#[derive(uniffi::Record)]
pub struct Day {
    pub label: String,
    pub rest_day: bool,
    pub blocks: Vec<Block>,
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

#[derive(uniffi::Enum)]
pub enum WeekRange {
    Open,
    Range { lo: u32, hi: u32 },
}

#[derive(uniffi::Record)]
pub struct WeekTemplate {
    pub applies_to: WeekRange,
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

#[derive(uniffi::Enum)]
pub enum NoteKind {
    RestRule,
    WarmUp,
    Banner,
    Title,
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

#[derive(uniffi::Record)]
pub struct Note {
    pub kind: NoteKind,
    pub text: String,
    pub src: Src,
}

#[derive(uniffi::Record)]
pub struct Program {
    pub schema_version: u32,
    pub title: Option<String>,
    pub notes: Vec<Note>,
    pub default_rest: Option<Rest>,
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

#[derive(uniffi::Enum, Clone, Copy)]
pub enum RowKind {
    Exercise,
    DayHeading,
    SectionLabel,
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

#[derive(uniffi::Enum)]
pub enum RowStatus {
    Ok,
    Unsure,
    Unreadable,
}

#[derive(uniffi::Enum)]
pub enum Origin {
    Parsed,
    Added,
}

#[derive(uniffi::Record)]
pub struct DraftRow {
    pub row_id: u32,
    pub day_index: Option<u32>,
    pub block_title: Option<String>,
    pub kind: RowKind,
    pub origin: Origin,
    pub src: Src,
    pub exercise_text: String,
    pub prescription_text: String,
    pub note: Option<String>,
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

#[derive(uniffi::Record)]
pub struct RowText {
    pub row_id: u32,
    pub kind: RowKind,
    pub exercise_text: String,
    pub prescription_text: String,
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

#[derive(uniffi::Enum)]
pub enum Severity {
    Info,
    Warning,
    Unreadable,
}

#[derive(uniffi::Record)]
pub struct ReportItem {
    pub severity: Severity,
    pub location: Src,
    pub raw: String,
    pub message: String,
}

#[derive(uniffi::Record)]
pub struct ParseReport {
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

#[derive(uniffi::Record)]
pub struct SheetScore {
    pub name: String,
    pub score: u32,
}

#[derive(uniffi::Record)]
pub struct ImportDraft {
    /// The whole draft as JSON, written by Rust, for saving and resuming.
    pub draft_json: String,
    pub source_file_name: String,
    pub source_sha256: String,
    pub file_kind: String,
    pub sheet_ranking: Vec<SheetScore>,
    pub selected_sheets: Vec<String>,
    pub recognizer: String,
    pub confidence: f32,
    pub program: Program,
    pub rows: Vec<DraftRow>,
    pub report: ParseReport,
}

impl ImportDraft {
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

#[derive(uniffi::Record)]
pub struct BuiltProgram {
    pub program_json: String,
    pub report_json: String,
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

#[derive(uniffi::Record)]
pub struct ExercisePreview {
    pub members: Vec<String>,
    pub superset_prefix: bool,
    pub each_target: Option<Target>,
    pub note: Option<String>,
    pub unparsed: bool,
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

#[derive(uniffi::Record)]
pub struct PrescriptionPreview {
    pub set_groups: Vec<SetGroup>,
    pub warnings: Vec<String>,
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

#[derive(uniffi::Enum)]
pub enum QuickAction {
    LastSetToDropSet,
    SetsIncrement,
    SetsDecrement,
    SplitSuperset { at_char: u32 },
    MergeWithNext,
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

#[derive(uniffi::Record)]
pub struct SlotRef {
    pub week_template: u32,
    pub day: u32,
    pub block: u32,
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
