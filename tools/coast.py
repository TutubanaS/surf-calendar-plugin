#!/usr/bin/env python3
"""How much swell each spot lets in, by direction, worked out from the shape of the coast around it.

Run once after adding or moving spots:  python tools/coast.py [spot-id ...]

The wave models give the sea a few kilometres out. Between there and the beach a headland, an island or
a harbour mole can stand in the way, and the models' grids (5 to 25 km) are too coarse to know. So for
every spot this tool takes the OpenStreetMap coastline and breakwaters around it, looks out from a point
just off the beach in every direction, and writes down which bearings are open water. From that it
derives a table: of a swell from direction D, which share of the height gets in.

Output: coast.json next to spots.json, read by surfwindows.py. Standard library only.
"""
from __future__ import annotations

import json
import math
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(__file__).resolve().parent / ".cache"
# public Overpass servers, tried in turn: the main one is often at capacity
OVERPASS = ["https://overpass.openstreetmap.fr/api/interpreter", "https://overpass-api.de/api/interpreter",
            "https://maps.mail.ru/osm/tools/overpass/api/interpreter"]

STEP = 2.5        # degrees between the rays
FAR = 30.0        # km: a ray that gets this far is open water
NEAR = 8.0        # land closer than this blocks a bearing completely: no wave model sees it
CLEAR = 25.0      # land farther than this does not count: the wave models already have it. Linear in between
SIGMA = 35.0      # degrees: how far a swell spreads and bends around what is in its way
OFF_KM = 0.25     # look out from this far off the beach, about where the waves break
ISLET_KM = 0.3    # swell bends around a rock smaller than this; it shelters nothing
WALL_KM = 0.1     # a breakwater shorter than this is a groyne
MAX_COAST_KM = 3.0
FETCH_KM = 32.0   # how much coast a spot needs around it
SHARE_KM = 25.0   # download this much more, so one request also serves the neighbouring spots
ODD_DEG = 45      # the nearest coast faces this far from the spot's facing_deg: the beach point is off
ODD_BEST = 0.85   # or no direction gets in well: it sits in a river mouth or a harbour
GOOD = 0.9        # the "works on" window: directions that let in at least this share of the best direction


def to_xy(lat: float, lon: float, lat0: float, lon0: float) -> tuple[float, float]:
    """Kilometres east and north of (lat0, lon0). Flat-earth, fine for a few tens of km."""
    return (lon - lon0) * 111.32 * math.cos(math.radians(lat0)), (lat - lat0) * 110.57


def bearing(x: float, y: float) -> float:
    return math.degrees(math.atan2(x, y)) % 360


def ang(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def open_km(start: tuple[float, float], lines: list[list[tuple[float, float]]],
            step: float = STEP, far: float = FAR) -> list[float]:
    """Distance from start to the first line, for every bearing 0, step, 2*step...; capped at far."""
    n = round(360 / step)
    dist = [far] * n
    sx, sy = start
    for line in lines:
        for (ax, ay), (bx, by) in zip(line, line[1:]):
            ax, ay, bx, by = ax - sx, ay - sy, bx - sx, by - sy
            if min(math.hypot(ax, ay), math.hypot(bx, by)) > far + math.hypot(bx - ax, by - ay):
                continue
            a = bearing(ax, ay)
            sweep = (bearing(bx, by) - a + 540) % 360 - 180      # the short way round from a to b
            lo, hi = (a, a + sweep) if sweep >= 0 else (a + sweep, a)
            ex, ey = bx - ax, by - ay
            for k in range(math.ceil(lo / step), math.floor(hi / step) + 1):
                th = math.radians(k * step)
                dx, dy = math.sin(th), math.cos(th)
                den = ex * dy - ey * dx
                if abs(den) < 1e-12:
                    continue
                t = (ex * ay - ey * ax) / den                    # along the ray
                u = (dx * ay - dy * ax) / den                    # along the segment
                if t > 0 and -1e-9 <= u <= 1 + 1e-9 and t < dist[k % n]:
                    dist[k % n] = t
    return dist


def reach_table(dist: list[float], step: float = STEP, near: float = NEAR, clear: float = CLEAR,
                sigma: float = SIGMA) -> list[float]:
    """Share of a swell's height that gets in, for swell from 0, 10, ... 350 degrees.

    A swell is not a single ray: its energy is spread over a range of directions and it bends around
    obstacles. So each direction gets the open share of the bearings around it, weighted with a bell
    curve; height goes with the square root of energy.
    """
    is_open = [min(1.0, max(0.0, (d - near) / (clear - near))) for d in dist]
    out = []
    for th in range(0, 360, 10):
        num = den = 0.0
        for k, share in enumerate(is_open):
            w = math.exp(-0.5 * (ang(k * step, th) / sigma) ** 2)
            num += w * share
            den += w
        out.append(round(math.sqrt(num / den), 2))
    return out


def window_of(table: list[float]) -> tuple[list[float], float]:
    """The arc [from, to] (clockwise) around the best direction that lets in nearly as much, and its middle."""
    n, top = len(table), max(table)
    if top <= 0:
        raise ValueError("no direction is open")
    cut, best = GOOD * top, table.index(top)
    if all(v >= cut for v in table):
        return [0, 359], best * 10.0

    def edge(sign: int) -> float:
        i = best
        while table[(i + sign) % n] >= cut:
            i += sign
        inside, outside = table[i % n], table[(i + sign) % n]
        deg = (i + sign * (inside - cut) / (inside - outside)) * 10          # where the table crosses the cut
        return round(deg / 5) * 5 % 360

    start, end = edge(-1), edge(+1)
    return [start, end], (start + ((end - start) % 360) / 2) % 360


def _segments(lines):
    for line in lines:
        yield from zip(line, line[1:])


def _nearest(point, coast):
    """(distance, closest point, segment) of the coastline segment nearest to point."""
    px, py = point
    best = None
    for (ax, ay), (bx, by) in _segments(coast):
        ex, ey = bx - ax, by - ay
        length2 = ex * ex + ey * ey
        u = 0.0 if length2 == 0 else max(0.0, min(1.0, ((px - ax) * ex + (py - ay) * ey) / length2))
        cx, cy = ax + u * ex, ay + u * ey
        d = math.hypot(px - cx, py - cy)
        if best is None or d < best[0]:
            best = (d, (cx, cy), ((ax, ay), (bx, by)))
    if best is None:
        raise ValueError("no coastline")
    return best


def seaward(point: tuple[float, float], coast: list[list[tuple[float, float]]],
            radius: float = 0.5) -> tuple[tuple[float, float], float]:
    """The coast point nearest to `point` and the bearing that points out to sea there.

    OpenStreetMap draws coastlines with the land on the left and the sea on the right, so the sea is
    to the right of every segment. Adding up the segments within `radius` smooths out a crinkly shore.
    """
    _, c, ((ax, ay), (bx, by)) = _nearest(point, coast)
    nx = ny = total = 0.0
    for (px, py), (qx, qy) in _segments(coast):
        if math.hypot((px + qx) / 2 - c[0], (py + qy) / 2 - c[1]) <= radius:
            nx += qy - py
            ny += px - qx
            total += math.hypot(qx - px, qy - py)
    if math.hypot(nx, ny) < 0.2 * total or total == 0:        # a spit or a mole: both sides cancel out
        nx, ny = by - ay, ax - bx
    return c, bearing(nx, ny)


def _right_of(point, seg) -> bool:
    (ax, ay), (bx, by) = seg
    return (bx - ax) * (point[1] - ay) - (by - ay) * (point[0] - ax) < 0


def _at_sea(point, coast) -> bool:
    """Is the point to the right of the coastline (OpenStreetMap keeps the sea there)?

    Where the nearest coast point is a corner, both segments that meet there have a say: around the tip
    of a spit the sea is to the right of either one, inside a bay corner it is to the right of both.
    """
    d, c, seg = _nearest(point, coast)
    if c not in seg:
        return _right_of(point, seg)
    into = out = None
    for line in coast:
        for i, v in enumerate(line):
            if v != c:
                continue
            closed = line[0] == line[-1] and len(line) > 2
            if i > 0 or closed:
                into = (line[i - 1] if i > 0 else line[-2], v)
            if i < len(line) - 1 or closed:
                out = (v, line[i + 1] if i < len(line) - 1 else line[1])
            break
        if into or out:
            break
    if not (into and out):
        return _right_of(point, into or out or seg)
    turn = (into[1][0] - into[0][0]) * (out[1][1] - out[0][1]) - (into[1][1] - into[0][1]) * (out[1][0] - out[0][0])
    if turn < 0:                                              # the coast turns right: the sea is the narrow side
        return _right_of(point, into) and _right_of(point, out)
    return _right_of(point, into) or _right_of(point, out)


def analyse(spot: dict, ways: list[dict]) -> dict:
    """The coast.json entry for one spot, from the OpenStreetMap ways around it."""
    lat0, lon0 = spot["beach"]["lat"], spot["beach"]["lon"]
    coast, walls = [], []
    for w in ways:
        line = [to_xy(p["lat"], p["lon"], lat0, lon0) for p in w.get("geometry") or []]
        if len(line) < 2:
            continue
        xs, ys = [p[0] for p in line], [p[1] for p in line]
        if (w.get("tags") or {}).get("natural") == "coastline":
            if line[0] == line[-1] and math.hypot(max(xs) - min(xs), max(ys) - min(ys)) < ISLET_KM:
                continue
            coast.append(line)
        elif sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(line, line[1:])) >= WALL_KM:
            walls.append(line)
    away, c, _ = _nearest((0.0, 0.0), coast)
    if away > MAX_COAST_KM:
        raise ValueError(f"the nearest coastline is {away:.1f} km from the beach point")
    _, normal = seaward((0.0, 0.0), coast)
    table, start, error = None, "coast", "could not find open water off the beach point"
    for off in (OFF_KM, 0.4, 0.15, 0.6):
        th = math.radians(normal)
        p = (c[0] + off * math.sin(th), c[1] + off * math.cos(th))
        if _at_sea(p, coast):
            table = reach_table(open_km(p, coast + walls))
            break
    facing = spot.get("facing_deg")
    if facing is not None and (table is None or ang(normal, facing) > ODD_DEG or max(table) < ODD_BEST):
        # the beach point is rough and fell into a river mouth, a harbour or beside a headland:
        # go the way the spot says the beach faces until there is clear water
        p = _along(facing, coast)
        other = reach_table(open_km(p, coast + walls)) if p is not None else [0.0]
        odd = table is None or ang(normal, facing) > ODD_DEG
        if max(other) > (0 if odd else max(table)):        # a sheltered bay stays what it is
            table, start = other, "facing"
    if table is None:
        raise ValueError(error)
    window, middle = window_of(table)
    return {"reach": table, "window": window, "from": round(middle), "normal": round(normal) % 360,
            "coast_km": round(away, 2), "start": start}


def _along(facing: float, coast, reach: float = 5.0, step: float = 0.05):
    """The first point from the beach point towards `facing` that is at sea and OFF_KM clear of the land."""
    th = math.radians(facing)
    for i in range(int(reach / step) + 1):
        p = (i * step * math.sin(th), i * step * math.cos(th))
        if _at_sea(p, coast) and _nearest(p, coast)[0] >= OFF_KM - 1e-9:
            return p
    return None


# --------------------------------------------------------------------------- download and report

def _box(spot: dict, km: float) -> list[float]:
    lat, lon = spot["beach"]["lat"], spot["beach"]["lon"]
    dlat, dlon = km / 110.57, km / (111.32 * math.cos(math.radians(lat)))
    return [lat - dlat, lon - dlon, lat + dlat, lon + dlon]


def fetch_ways(spot: dict, refresh: bool = False) -> list[dict]:
    """Coastline and breakwaters around a spot from OpenStreetMap (Overpass), cached on disk.

    A download covers more than the spot needs, so neighbouring spots reuse it: public Overpass
    servers are busy and limit how often one address may ask.
    """
    index_path = CACHE / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8")) if index_path.exists() else {}
    need = _box(spot, FETCH_KM)
    own = CACHE / f"{spot['id']}.json"
    if not refresh:
        covering = [name for name, b in index.items()
                    if b[0] <= need[0] and b[1] <= need[1] and b[2] >= need[2] and b[3] >= need[3]]
        for path in [own] + [CACHE / name for name in covering]:
            if path.exists():
                return json.loads(path.read_text(encoding="utf-8"))
    box = _box(spot, FETCH_KM + SHARE_KM)
    area = "({:.4f},{:.4f},{:.4f},{:.4f})".format(*box)
    query = f'[out:json][timeout:170];(way["natural"="coastline"]{area};way["man_made"="breakwater"]{area};);out geom;'
    body = urllib.parse.urlencode({"data": query}).encode()
    for attempt, wait in enumerate((0, 5, 15, 30, 60, 120)):
        time.sleep(wait)
        try:
            req = urllib.request.Request(OVERPASS[attempt % len(OVERPASS)], data=body,
                                         headers={"User-Agent": "surf-coast-tool/1.0"})
            with urllib.request.urlopen(req, timeout=180) as r:
                answer = json.loads(r.read().decode())
            if "error" in str(answer.get("remark", "")):          # a timed-out query answers 200 with a remark
                raise ValueError(answer["remark"])
            ways = answer["elements"]
            break
        except (urllib.error.URLError, TimeoutError, ValueError, KeyError) as e:
            last = e
    else:
        raise RuntimeError(f"Overpass did not answer for {spot['id']}: {last}")
    CACHE.mkdir(exist_ok=True)
    own.write_text(json.dumps(ways, separators=(",", ":")), encoding="utf-8")
    index[own.name] = box
    index_path.write_text(json.dumps(index), encoding="utf-8")
    time.sleep(2)         # be polite to a free service
    return ways


def main(argv: list[str]) -> int:
    refresh = "--refresh" in argv
    only = [a for a in argv if not a.startswith("--")]
    spots = json.loads((ROOT / "spots.json").read_text(encoding="utf-8"))
    out_path = ROOT / "coast.json"
    result = json.loads(out_path.read_text(encoding="utf-8")) if out_path.exists() else {}
    failed = []
    print(f"{'spot':26} {'coast':>6} {'normal':>6} {'facing':>6} {'diff':>5}  {'window':>10} {'best':>5}  hand-set", flush=True)
    for spot in spots:
        sid = spot["id"]
        if only and sid not in only:
            continue
        try:
            entry = analyse(spot, fetch_ways(spot, refresh))
        except RuntimeError as e:              # no download: what was known about the spot still holds
            failed.append(f"{sid}: {e}")
            continue
        except ValueError as e:
            failed.append(f"{sid}: {e}")
            result.pop(sid, None)
            continue
        result[sid] = entry
        hand = spot.get("good_swell_dir") or (f"from {spot['swell_from']}" if "swell_from" in spot else "")
        diff = ang(entry["normal"], spot["facing_deg"])
        print(f"{sid:26} {entry['coast_km']:6.2f} {entry['normal']:6d} {spot['facing_deg']:6d} {diff:5.0f}{'!' if diff > 45 else ' '} "
              f"{entry['window'][0]:4.0f}-{entry['window'][1]:<4.0f} {max(entry['reach']):5.2f}  {'along facing  ' if entry['start'] == 'facing' else ''}{hand}", flush=True)
    order = [s["id"] for s in spots if s["id"] in result]
    lines = [f'"{sid}": {json.dumps(result[sid], separators=(", ", ": "))}' for sid in order]
    out_path.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")
    print(f"\n{len(order)} spots written to {out_path.name}")
    for f in failed:
        print("FAILED", f)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
