#!/usr/bin/env python3
"""Regenerates the synthetic upload contracts (Epic 1b D14).

Payloads use the app's real event shapes (ios/.../Storage/Events.swift) and its
JSON style: snake_case, sorted keys, no spaces, slashes and non-ASCII unescaped.
So the Swift restore's dry-run decode accepts them, as it would a real diary.

After running it, regenerate the restore page from backend/:
    UPDATE_CONTRACTS=1 cargo test
"""
import json, pathlib

here = pathlib.Path(__file__).parent / "upload"
c = lambda o: json.dumps(o, sort_keys=True, separators=(",", ":"), ensure_ascii=False)

ids = [f"0190A1B2-C3D4-7E5F-8A9B-0C1D2E3F4A{n:02X}" for n in range(1, 11)]
ids[3] = ids[3].lower()  # one lower-case id, as the Rust uuid crate writes
PROGRAM, VERSION, SESSION = ("0190A1B2-0000-7000-8000-000000000001",
                             "0190A1B2-0000-7000-8000-000000000002",
                             "0190A1B2-0000-7000-8000-0000000000AA")
program_json = c({"days": [{"label": "Day 1", "slots": [{"exercise": "Squat", "prescription": "3x5"}]}],
                  "schema_version": 1, "title": "Synthetic 3-Day"})
performed = {"load": "100.5", "reps": 5, "status": "done", "unit": "kg"}
set_logged = {"day_index": 0, "exercise_name": "Squat", "performed": performed, "round_index": 0,
              "session_id": SESSION, "set_index": 0, "set_kind": "prescribed",
              "slot_ref": {"block": 0, "day": 0, "slot": 0, "week_template": 0}, "version_id": VERSION}

events = [
    ("ProgramVersionSaved", 1, {"day_labels": ["Day 1", "Day 2", "Day 3"], "parse_report_json": "{}",
                                "program_id": PROGRAM, "program_json": program_json,
                                "source_file_name": "synthetic.xlsx", "source_sha256": "0" * 64,
                                "version_id": VERSION, "version_no": 1}, 480),
    ("SessionStarted", 1, {"day_index": 0, "session_id": SESSION, "version_id": VERSION, "week": 1}, 480),
    ("SetLogged", 1, set_logged, 480),
    ("SetLogged", 1, {**set_logged, "set_index": 1,
                      "performed": {**performed, "note": "Ünïcode ok — 💪 / slash"}}, 480),
    ("SetVoided", 1, {"reason": "undo", "target_event_id": ids[3].upper()}, 480),
    ("SetCorrected", 1, {"performed": {**performed, "reps": 4}, "target_event_id": ids[2]}, 480),
    ("DaySkipped", 1, {"day_index": 1, "version_id": VERSION, "week": 1}, 480),
    ("SessionFinished", 1, {"session_id": SESSION}, 480),
    ("SomethingFromTheFuture", 7, {"anything": [1, 2.25, True, "x"]}, 480),
    ("ActivityLogged", 1, {"activity_id": "0190A1B2-0000-7000-8000-0000000000BB", "duration_minutes": 30,
                           "kind": "cardio", "note": "walk", "session_id": SESSION}, -300),
]

rows, items = [], []
for i, (t, v, p, tz) in enumerate(events):
    seq, ts = i + 1, f"2026-11-{10 + i:02d}T10:00:00.{i:03d}Z"
    rows.append((seq, ids[i], t, v, ts, tz, c(p)))
    items.append({"sk": ids[i].lower(), "seq": str(seq), "type": t, "schema_version": str(v),
                  "created_at_utc": ts, "tz_offset_minutes": str(tz), "payload": c(p)})

def body(rs, diary=ids[0], stub_seq=None):
    lines = []
    for (seq, i, t, v, ts, tz, p) in rs:
        tail = '"stub":true,' if seq == stub_seq else f'"payload":{p},'
        if seq == stub_seq:
            lines.append(f'    {{"created_at_utc":"{ts}","id":"{i}","schema_version":{v},"seq":{seq},{tail}"type":"{t}","tz_offset_minutes":{tz}}}')
        else:
            lines.append(f'    {{"created_at_utc":"{ts}","id":"{i}",{tail}"schema_version":{v},"seq":{seq},"type":"{t}","tz_offset_minutes":{tz}}}')
    return ('{\n  "diary_id": "' + diary + '",\n  "events": [\n' + ",\n".join(lines) +
            '\n  ],\n  "format": "pixellift-backup",\n  "format_version": 1\n}\n')

(here / "valid_upload.json").write_text(body(rows))
(here / "valid_upload.expected_items.json").write_text(json.dumps(items, indent=2, ensure_ascii=False) + "\n")
(here / "gap_in_seq.json").write_text(body(rows[:3] + rows[4:5]))
(here / "with_stub.json").write_text(body(rows[:3], stub_seq=2))
