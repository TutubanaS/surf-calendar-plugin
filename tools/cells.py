#!/usr/bin/env python3
"""Where the coarse wave models are read for every spot: writes cells.json.

    python tools/cells.py              # all spots, about 4 minutes and 900 weighted calls
    python tools/cells.py domburg      # these only; the others keep their entry

A model on a grid of a quarter degree has a point every 17 to 28 km, and the one nearest to a beach can lie behind an
island or half on land. So the bot reads the up to four points around the spot (surfwindows.GRID_MODELS) and weighs
them by nearness. This asks the models once which of those points are sea to them and keeps those, with their shares:
{spot: {model: [[lat, lon, share], ...]}}. An empty list says that a model has no sea near the spot at all (GFS-Wave in the
Black Sea, EWAM off the Canary Islands), and the bot does not ask it there. Run it after adding a spot or moving its
`marine` point; a spot without an entry is read at the nearest points, as before. Standard library only."""
from __future__ import annotations

import json
import sys
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import surfwindows as sw  # noqa: E402

FILE = ROOT / "cells.json"


def answers(model: str, points: list[tuple[float, float]]) -> list[dict]:
    """The model's last three days at some points; one by one where the request for all is refused (a point out of its sea)."""
    try:
        got = sw.get_json(sw.MARINE_URL, {
            "latitude": ",".join(str(lat) for lat, _ in points), "longitude": ",".join(str(lon) for _, lon in points),
            "hourly": "wave_height", "models": model, "forecast_days": 1, "past_days": 3, "timezone": "GMT"})
    except urllib.error.HTTPError as e:
        if e.code != 400:
            raise
        return [{}] if len(points) == 1 else [a for p in points for a in answers(model, [p])]
    return got if isinstance(got, list) else [got]


def is_sea(answer: dict) -> bool:
    return any((answer.get("hourly") or {}).get("wave_height") or [])          # null and 0.0 are both land


def sea_points(model: str, points: list[tuple[float, float]]) -> set[tuple[float, float]]:
    """Those of a model's grid points that are sea to it. Asked for one on land, the API answers for a neighbour: that is no."""
    out = set()
    for k in range(0, len(points), sw.CELL_BATCH):
        some = points[k:k + sw.CELL_BATCH]
        for (lat, lon), a in zip(some, answers(model, some)):
            if is_sea(a) and abs(a["latitude"] - lat) < 0.02 and abs(a["longitude"] - lon) < 0.02:
                out.add((lat, lon))
    return out


def shares(around: list[tuple[float, float, float]], sea: set[tuple[float, float]]) -> list[list[float]]:
    """The points around a spot that are sea, their shares made to add up to 1; none that would hardly count."""
    kept = [(lat, lon, w) for lat, lon, w in around if (lat, lon) in sea and w > 0]
    total = sum(w for _, _, w in kept)
    kept = [(lat, lon, w) for lat, lon, w in kept if w / total >= sw.CELL_LEAST]
    total = sum(w for _, _, w in kept)
    return [[lat, lon, round(w / total, 3)] for lat, lon, w in kept]


def main(argv: list[str]) -> int:
    spots = sw.load_config()["spots"]
    unknown = set(argv) - {s["id"] for s in spots}
    if unknown:
        print("no such spot: " + ", ".join(sorted(unknown)), file=sys.stderr)
        return 1
    old = json.loads(FILE.read_text(encoding="utf-8")) if FILE.exists() else {}
    todo = [s for s in spots if not argv or s["id"] in argv]
    table: dict[str, dict[str, list]] = {s["id"]: {} for s in todo}
    for model, step in sw.GRID_MODELS.items():
        around = {s["id"]: sw.cells_around(s["marine"]["lat"], s["marine"]["lon"], step) for s in todo}
        sea = sea_points(model, sorted({(lat, lon) for at in around.values() for lat, lon, _ in at}))
        for s in todo:
            table[s["id"]][model] = shares(around[s["id"]], sea)
        print(f"{model}: {len(sea)} points", flush=True)
    # a model with nothing around a spot may still answer at the spot itself, for a point further off: then it is left to that
    for model in [*sw.GRID_MODELS, *sorted(sw.REGIONAL_MODELS)]:
        blank = [s for s in todo if not table[s["id"]].get(model)]
        for k in range(0, len(blank), sw.CELL_BATCH):
            some = blank[k:k + sw.CELL_BATCH]
            for s, a in zip(some, answers(model, [(s["marine"]["lat"], s["marine"]["lon"]) for s in some])):
                if is_sea(a):
                    table[s["id"]].pop(model, None)
                else:
                    table[s["id"]][model] = []
        print(f"{model}: nothing at {sum(table[s['id']].get(model) == [] for s in todo)} spots", flush=True)
    merged = {s["id"]: table.get(s["id"]) or old.get(s["id"]) for s in spots}
    lines = [f"{json.dumps(sid)}:{json.dumps(entry, separators=(',', ':'))}" for sid, entry in merged.items() if entry]
    FILE.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8", newline="\n")
    print(sw.NET.report())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
