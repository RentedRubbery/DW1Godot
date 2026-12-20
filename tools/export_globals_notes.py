#!/usr/bin/env python3
"""Exports the 'All Globals' sheet of the user's disassembly workbook to globals_notes.csv
(columns: global, description, notes). Put the CSV next to the game data; the engine's globals panel (F5) shows it.
    python3 tools/export_globals_notes.py "Discworld  All Disassembly Notes.xlsx" globals_notes.csv
The notes are the user's own research and are not part of the repository."""
import csv, sys
import openpyxl
src, dst = sys.argv[1], sys.argv[2]
ws = openpyxl.load_workbook(src, data_only=True)["All Globals"]
n = 0
with open(dst, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["global", "description", "notes"])
    for row in ws.iter_rows(values_only=True):
        if isinstance(row[0], (int, float)):
            desc = (row[1] or "").strip()
            if desc.startswith("WHOLE SEQUENCE") or len(desc) > 400:
                desc = desc.split("\n")[0][:200] + " (long capture omitted)"
            w.writerow([int(row[0]), desc, row[2] or ""])
            n += 1
print(n, "rows written to", dst)
