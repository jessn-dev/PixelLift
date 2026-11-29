"""Builds fixtures/packed_day_rows/packed_day_rows.xlsx: a synthetic program in
the layout a TestFlight tester's file used (Universal Import phase 1,
docs/designs/import_phase1_packed_day_rows.md). One row per day, with all of a
day's exercises in one cell, one per line; en dashes and the × sign; a rest
day; a minutes target; a per-side line; and a second, text-only sheet.

The tester's file is private, so this one only copies its structure.
No third-party packages: the .xlsx is written as plain XML with fixed zip
timestamps, so the output is byte-for-byte the same on every run.

Usage: python3 scripts/make-packed-day-rows-fixture.py fixtures/packed_day_rows/packed_day_rows.xlsx
"""
import sys
import zipfile
from xml.sax.saxutils import escape

PLAN = [
    ("Day", "Focus", "Exercises", "Estimated Duration"),
    (1, "Full Body", "Goblet squats – 3 × 12\nPush-ups – 3 × 10\nPlank – 3 × 30 sec", "30–45 min"),
    (2, "Cardio", "Brisk walking – 20 min\nJumping jacks – 3 × 30 sec\nMountain climbers – 3 × 20", "30–40 min"),
    (3, "Lower Body", "Split squats – 3 × 10 each leg\nCalf raises – 3 × 20\nWall sit – 3 × 45 sec", "30–40 min"),
    (4, "Rest Day", "Rest\nOptional gentle walk", "Rest / optional"),
    (5, "Recovery", "Walking – 15–20 min\nFull-body stretching – 10 min\nHip mobility – 5 min", "25–35 min"),
    (6, "Upper Body & Core", "Shoulder taps – 3 × 20\nTricep dips – 3 × 12\nBicycle crunches – 3 × 20", "30–40 min"),
]

GUIDELINES = [
    ("Workout Guidelines",),
    ("Warm up for 5 minutes before each workout.",),
    ("Rest 45–90 seconds between strength-training sets.",),
]


def col_letter(i):
    return "ABCDEFGHIJ"[i]


def sheet_xml(rows):
    out = []
    for r, values in enumerate(rows, start=1):
        cells = []
        for c, v in enumerate(values):
            ref = f"{col_letter(c)}{r}"
            if isinstance(v, int):
                cells.append(f'<c r="{ref}" t="n"><v>{v}</v></c>')
            else:
                text = escape(v)
                cells.append(f'<c r="{ref}" t="inlineStr"><is><t xml:space="preserve">{text}</t></is></c>')
        out.append(f'<row r="{r}">{"".join(cells)}</row>')
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        f'<sheetData>{"".join(out)}</sheetData></worksheet>'
    )


FILES = {
    "[Content_Types].xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        "</Types>"
    ),
    "_rels/.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        "</Relationships>"
    ),
    "xl/workbook.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Plan" sheetId="1" r:id="rId1"/><sheet name="Guidelines" sheetId="2" r:id="rId2"/></sheets>'
        "</workbook>"
    ),
    "xl/_rels/workbook.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
        "</Relationships>"
    ),
    "xl/worksheets/sheet1.xml": sheet_xml(PLAN),
    "xl/worksheets/sheet2.xml": sheet_xml(GUIDELINES),
}

with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for name, body in FILES.items():
        info = zipfile.ZipInfo(name, date_time=(2026, 11, 28, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(info, body.encode("utf-8"))
print("wrote", sys.argv[1])
