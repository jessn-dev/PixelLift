//! Untrusted-input tests (design entry #27, round 2 amendment A4).

use std::io::{Cursor, Write};

use workout_core::reader::{MAX_FILE_BYTES, detect};
use workout_core::{CoreError, parse_spreadsheet};
use zip::write::SimpleFileOptions;

fn zip_with(entries: &[(&str, Vec<u8>)]) -> Vec<u8> {
    let mut w = zip::ZipWriter::new(Cursor::new(Vec::new()));
    let opts = SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated);
    for (name, data) in entries {
        w.start_file(*name, opts).unwrap();
        w.write_all(data).unwrap();
    }
    w.finish().unwrap().into_inner()
}

#[test]
fn file_over_25_mb_is_refused() {
    let mut big = b"PK\x03\x04".to_vec();
    big.resize(MAX_FILE_BYTES as usize + 1, 0);
    assert!(matches!(detect(&big), Err(CoreError::TooLarge { .. })));
}

#[test]
fn zip_with_1000_entries_is_refused() {
    let entries: Vec<(String, Vec<u8>)> =
        (0..1000).map(|i| (format!("f{i}"), vec![b'x'])).collect();
    let refs: Vec<(&str, Vec<u8>)> = entries
        .iter()
        .map(|(n, d)| (n.as_str(), d.clone()))
        .collect();
    assert!(matches!(
        detect(&zip_with(&refs)),
        Err(CoreError::TooLarge { .. })
    ));
}

#[test]
fn zip_bomb_is_refused_before_reading() {
    // 101 MB of zeros compresses to about 100 KB.
    let zeros = vec![0u8; 101 * 1024 * 1024];
    let bytes = zip_with(&[
        ("[Content_Types].xml", b"<x/>".to_vec()),
        ("xl/workbook.xml", zeros),
    ]);
    assert!(bytes.len() < 2 * 1024 * 1024);
    assert!(matches!(detect(&bytes), Err(CoreError::TooLarge { .. })));
}

#[test]
fn random_bytes_and_empty_files_are_not_spreadsheets() {
    let random: Vec<u8> = (0..4096u32)
        .map(|i| (i.wrapping_mul(2654435761) >> 13) as u8)
        .collect();
    assert_eq!(detect(&random), Err(CoreError::NotASpreadsheet));
    assert_eq!(detect(&[]), Err(CoreError::NotASpreadsheet));
    // A zip that is neither .ods nor .xlsx.
    assert_eq!(
        detect(&zip_with(&[("hello.txt", b"hi".to_vec())])),
        Err(CoreError::NotASpreadsheet)
    );
}

#[test]
fn pdf_is_refused_by_type() {
    let r = parse_spreadsheet(b"%PDF-1.7\n...", "program.pdf", None);
    assert!(matches!(r, Err(CoreError::UnsupportedFileType { ref detected }) if detected == "pdf"));
}
