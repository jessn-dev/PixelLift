//! Program JSON encoding and decoding with a schema upgrade chain
//! (design entry #11).

use crate::error::{CoreError, CoreResult};
use crate::model::Program;

/// The program document version this build writes.
pub const SCHEMA_VERSION: u32 = 1;

pub fn to_json(program: &Program) -> CoreResult<String> {
    let mut p = program.clone();
    p.schema_version = SCHEMA_VERSION;
    serde_json::to_string(&p).map_err(|e| CoreError::internal(format!("encode program: {e}")))
}

pub fn from_json(json: &str) -> CoreResult<Program> {
    let mut value: serde_json::Value = serde_json::from_str(json)
        .map_err(|e| CoreError::internal(format!("program JSON is not valid JSON: {e}")))?;
    let version = value
        .get("schema_version")
        .and_then(|v| v.as_u64())
        .ok_or_else(|| CoreError::internal("program JSON has no schema_version"))?;
    let version = u32::try_from(version)
        .map_err(|_| CoreError::internal("program schema_version is out of range"))?;
    if version > SCHEMA_VERSION {
        return Err(CoreError::internal(format!(
            "program schema_version {version} is newer than this app supports ({SCHEMA_VERSION})"
        )));
    }
    if version == 0 {
        return Err(CoreError::internal("program schema_version 0 is not valid"));
    }
    // Upgrade steps run in order: 1 -> 2, 2 -> 3, ... None exist yet.
    for from in version..SCHEMA_VERSION {
        upgrade(from, &mut value)?;
    }
    serde_json::from_value(value).map_err(|e| CoreError::internal(format!("decode program: {e}")))
}

fn upgrade(from: u32, _value: &mut serde_json::Value) -> CoreResult<()> {
    Err(CoreError::internal(format!(
        "no upgrade step from schema_version {from}"
    )))
}
