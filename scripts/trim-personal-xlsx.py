"""Trim the personal .xlsx program into a test fixture with no personal data.

Keeps the sheets the tests need (Training_#1, Split_Training, 12-Week Roadmap,
Workout Log), deletes Reminders, Nutrition, food_reminder_sheet and Body Progress,
blanks the training-window row, and strips document metadata.

Usage (needs openpyxl 3.1.5):
    python3 scripts/trim-personal-xlsx.py workout_samples/Jesse_12_Week_Muscle_Building_Program.xlsx \
        fixtures/personal_xlsx/Jesse_12_Week_Muscle_Building_Program.trimmed.xlsx
"""
import sys, openpyxl
src, dst = sys.argv[1], sys.argv[2]
keep = ["Training_#1", "Split_Training", "12-Week Roadmap", "Workout Log"]
wb = openpyxl.load_workbook(src)
for name in list(wb.sheetnames):
    if name not in keep:
        del wb[name]
# blank the training-window row in Split_Training
ws = wb["Split_Training"]
for row in ws.iter_rows():
    for c in row:
        if isinstance(c.value, str) and "training window" in c.value.lower():
            c.value = "Weekly split"
# strip document metadata
p = wb.properties
p.creator = None; p.lastModifiedBy = None; p.title = None; p.subject = None
p.description = None; p.keywords = None; p.category = None
wb.active = 0
wb.save(dst)
print("kept:", wb.sheetnames)
