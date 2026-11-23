"""Builds fixtures/review_broken/broken_program.xlsx: a personal-layout table
with deliberately broken rows, so the review screen's warning and unreadable
states can be tested (Epic 1 round 3, M4 gate). Needs openpyxl 3.1.5.

Usage: python3 scripts/make-broken-fixture.py fixtures/review_broken/broken_program.xlsx
"""
import datetime
import sys

import openpyxl

wb = openpyxl.Workbook()
ws = wb.active
ws.title = "Training_#1"
ws.append(["TRAINING · BROKEN ON PURPOSE"])
ws.append(["Each row below tests one review state."])
ws.append([])
ws.append(["Session", "Exercise", "Sets", "Rep target", "Starting guidance"])
rows = [
    ("Monday · Day A", "Bench press", 3, "5-8", "ok"),
    ("Monday · Day A", "Squat", None, "10-12", "sets missing: unsure"),
    ("Monday · Day A", "Barbell row", 3, "twelve", "unreadable reps"),
    ("Monday · Day A", "Walking lunge", 3, datetime.datetime(2026, 10, 12), "date in reps: unreadable"),
    ("Monday · Day A", "Cable fly (15 reps high)", 3, "15", "reps inside the name: unreadable"),
    ("Monday · Day A", None, 3, "10", "no exercise name: reported"),
    ("Monday · Day A", "Plank", 2, "60 sec", "ok, timed"),
    ("Wednesday · Day B", "Deadlift", 3, "5", "ok"),
    ("Wednesday · Day B", "Leg press - Leg curl", 3, "12", "superset, ok"),
]
for r in rows:
    ws.append(list(r))
p = wb.properties
p.creator = None
p.lastModifiedBy = None
wb.save(sys.argv[1])
print("wrote", sys.argv[1])
