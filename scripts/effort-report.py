#!/usr/bin/env python3
"""Effort-Aware measuring report (docs/designs/effort_aware_set_suggestions.md, §8).

Reads a diary export (Settings › Export my data, a `workout-diary` JSON file)
and prints, per ISO week:

* v0: working sets, and the share with a reps-left answer (saved as RPE);
* v1: pain flags per 100 working sets, and readiness answers;
* v1: heavier suggestions, recomputed with the app's rule
  (`Domain/HeavierSuggestion.swift`), and what was logged: as suggested,
  edited, or restored to last time's weight.

No analytics, no network: everything comes from the export. Standard library
only. Usage:

    python3 scripts/effort-report.py ~/Downloads/workout-diary-....json
"""
import json
import sys
from collections import defaultdict
from datetime import datetime
from decimal import Decimal

KG_PER_LB = Decimal("0.45359237")
DEFAULT_RPE_LIMIT = 8


def kilograms(load, unit):
    value = Decimal(load)
    return value if unit == "kg" else value * KG_PER_LB


def step(unit):
    return Decimal("5") if unit == "lb" else Decimal("2.5")


def load_sets(diary):
    """Every SetLogged with corrections and voids applied, in diary order."""
    sets, order = {}, []
    for e in diary["events"]:
        p = e["payload"]
        if e["type"] == "SetLogged":
            s = dict(p)
            s["id"] = e["id"]
            s["seq"] = e["seq"]
            s["at"] = datetime.fromisoformat(e["createdAtUtc"].replace("Z", "+00:00"))
            s["voided"] = False
            sets[e["id"]] = s
            order.append(e["id"])
        elif e["type"] == "SetCorrected" and p["targetEventId"] in sets:
            sets[p["targetEventId"]]["performed"] = p["performed"]
        elif e["type"] == "SetVoided" and p["targetEventId"] in sets:
            sets[p["targetEventId"]]["voided"] = True
    return [sets[i] for i in order]


def is_working(s):
    return (not s["voided"] and s["setKind"] != "warmup"
            and s["performed"].get("status") == "done")


def week_of(s):
    y, w, _ = s["at"].isocalendar()
    return f"{y}-W{w:02d}"


def planned_group(s):
    """The set group this prescribed set came from, from its snapshot."""
    snap = s.get("prescriptionSnapshot")
    if not snap:
        return None
    groups = json.loads(snap).get("sets", [])
    i = s.get("setGroupIndex") or 0
    return groups[i] if i < len(groups) else None


def heavier(group, last_sets, readiness):
    """The app's rule (HeavierSuggestion.suggest), or None."""
    target = group.get("target", {})
    if target.get("kind") != "reps" or not target["hi"] > target["lo"]:
        return None
    if not last_sets or readiness == "low":
        return None
    intensity = group.get("intensity") or {}
    limit = intensity["hi"] if intensity.get("kind") == "rpe" else DEFAULT_RPE_LIMIT
    weights = []
    for s in last_sets:
        p = s["performed"]
        if p.get("load") is None or p.get("reps") is None or p.get("pain"):
            return None
        if p["reps"] < target["hi"] or p.get("rpe") is None or int(p["rpe"]) > limit:
            return None
        weights.append((kilograms(p["load"], p["unit"]), Decimal(p["load"]), p["unit"]))
    if len({w[0] for w in weights}) != 1:
        return None
    _, value, unit = weights[0]
    return {"last": kilograms(value, unit), "suggested": kilograms(value + step(unit), unit)}


def report(diary):
    sets = load_sets(diary)
    working = [s for s in sets if is_working(s)]
    weeks = defaultdict(lambda: defaultdict(int))
    for s in working:
        w = weeks[week_of(s)]
        w["working"] += 1
        w["with_rpe"] += s["performed"].get("rpe") is not None
        w["pain"] += bool(s["performed"].get("pain"))
    readiness_by_session = {}
    for s in sets:
        if s.get("readiness"):
            readiness_by_session.setdefault(s["sessionId"], s["readiness"])
            weeks[week_of(s)]["readiness_" + s["readiness"]] += 1

    # Recompute heavier suggestions for set 1 of each exercise in a session.
    by_exercise = defaultdict(list)
    for s in working:
        by_exercise[s["exerciseName"]].append(s)
    for name, all_sets in by_exercise.items():
        sessions = []
        for s in all_sets:
            if not sessions or sessions[-1][0] != s["sessionId"]:
                sessions.append((s["sessionId"], []))
            sessions[-1][1].append(s)
        for (_, prev), (session, cur) in zip(sessions, sessions[1:]):
            first = next((s for s in cur if s["setKind"] == "prescribed" and s["setIndex"] == 0), None)
            group = first and planned_group(first)
            if not group:
                continue
            h = heavier(group, prev, readiness_by_session.get(session))
            if not h:
                continue
            w = weeks[week_of(first)]
            w["heavier_shown"] += 1
            p = first["performed"]
            logged = kilograms(p["load"], p["unit"]) if p.get("load") else None
            if logged is not None and abs(logged - h["suggested"]) < Decimal("0.01"):
                w["heavier_as_suggested"] += 1
            elif logged is not None and abs(logged - h["last"]) < Decimal("0.01"):
                w["heavier_restored"] += 1
            else:
                w["heavier_edited"] += 1

    lines = [
        "| Week | Working sets | With reps left | Pain per 100 | Readiness L/N/H | Heavier shown | As suggested | Edited | Restored |",
        "| :--- | ---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: |",
    ]
    for week in sorted(weeks):
        w = weeks[week]
        n = w["working"]
        share = f"{100 * w['with_rpe'] / n:.0f}%" if n else "-"
        pain = f"{100 * w['pain'] / n:.1f}" if n else "-"
        ready = f"{w['readiness_low']}/{w['readiness_normal']}/{w['readiness_high']}"
        lines.append(f"| {week} | {n} | {share} | {pain} | {ready} | {w['heavier_shown']} | "
                     f"{w['heavier_as_suggested']} | {w['heavier_edited']} | {w['heavier_restored']} |")
    total = len(working)
    rpe = sum(1 for s in working if s["performed"].get("rpe") is not None)
    lines.append("")
    lines.append(f"Total: {total} working sets, {rpe} with reps left. "
                 f"v1 data gate (design Q2): at least 3 weeks and 50 sets with reps left: "
                 f"{'met' if len(weeks) >= 3 and rpe >= 50 else 'not yet'}.")
    return "\n".join(lines)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as f:
        diary = json.load(f)
    if diary.get("format") != "workout-diary":
        sys.exit("This isn't a PixelLift diary export.")
    print(report(diary))


if __name__ == "__main__":
    main()
