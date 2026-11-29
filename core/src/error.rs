//! The one error type every public core function returns (design entry #9).

use serde::{Deserialize, Serialize};
use thiserror::Error;

/// Errors returned by the core. The FFI layer maps each variant to a
/// user-facing message (design "Error handling" table).
#[derive(Debug, Clone, PartialEq, Eq, Error, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum CoreError {
    /// A file type epic 1 never reads, for example a PDF.
    #[error("unsupported file type: {detected}")]
    UnsupportedFileType {
        /// The type that was detected, for example "pdf".
        detected: String,
    },

    /// A readable spreadsheet whose layout no recognizer accepts,
    /// for example a LiftVault `.xlsx` (round 2 amendment A1).
    #[error("unsupported layout in {detected} file")]
    UnsupportedLayout {
        /// The spreadsheet format, for example "xlsx".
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
    /// `position` is a byte offset into the text that was parsed.
    #[error("invalid text at {position}: {message}")]
    InvalidText {
        /// Byte offset into the parsed text.
        position: u32,
        /// What's wrong.
        message: String,
    },

    /// A bug, including a caught panic in the FFI layer.
    #[error("internal error: {message}")]
    Internal {
        /// What went wrong.
        message: String,
    },
}

impl CoreError {
    pub(crate) fn internal(message: impl Into<String>) -> Self {
        CoreError::Internal {
            message: message.into(),
        }
    }

    pub(crate) fn invalid(position: usize, message: impl Into<String>) -> Self {
        CoreError::InvalidText {
            position: u32::try_from(position).unwrap_or(u32::MAX),
            message: message.into(),
        }
    }
}

/// The result type of every public core function.
pub type CoreResult<T> = Result<T, CoreError>;
