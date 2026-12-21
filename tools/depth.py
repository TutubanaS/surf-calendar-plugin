#!/usr/bin/env python3
"""The sea floor around the spots, and what it does to a swell on its way in. Used by tools/coast.py.

The depths are EMODnet's (https://emodnet.ec.europa.eu/en/bathymetry, a grid of 1/16 of a minute, about 115 m), free to
use with credit. They know headlands, shoals and canyons, not sandbanks or reefs, and nothing of breakwaters: those,
and where the land is, come from OpenStreetMap through the wave map's grid (tools/coast.py, sea_field).

`refraction` follows rays backwards from just outside the surf to the open sea. A ray bends towards shallow water
(dtheta/ds = (sin(theta) c_x - cos(theta) c_y) / c), and along it the energy per direction times c times the group speed
stays what it is. So the share of a swell's energy that reaches the point is the share of the directions seen from there
whose rays end where the swell comes from, weighted with how the swell is spread. Shoaling is left out: the score's own
factor for the breaker height has it."""
from __future__ import annotations

import math
import re
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

WCS = "https://ows.emodnet-bathymetry.eu/wcs"
CACHE = Path(__file__).resolve().parent / ".cache" / "depth"
KM = 36.0                       # how far around the spot the floor is read
PERIODS = (7, 10, 13, 16)       # seconds: the tables that are worked out; between them the bot interpolates
# How widely a swell of each period is spread, as the exponent of Goda's cos^2s(angle / 2): 10, 20, 45 and 75, widened
# by the 12 degrees the wave models are off by against the buoys (tools/verify.py), because a table read at a
# direction that is that uncertain should not be sharper than it.
SPREAD = {7: 8.4, 10: 13.9, 13: 22.6, 16: 28.0}
# Metres of water over the chart's zero (the lowest tide) at mean sea level. A rough number for each coast: it only
# matters over banks that nearly fall dry.
OVER_CHART = {"NL": 1.3, "PT": 2.0, "MA": 2.0, "ES": 2.2, "ES/Canary Islands": 1.4, "ES/Catalonia": 0.2, "TR": 0.2}
DRY = 0.6                       # metres: water shallower than this lets nothing through
OUT = 4.5                       # metres: the point the rays start from is at least this deep, outside the surf ...
OUT_KM = 1.5                    # ... or as far out as this
ALONG = (-200, -100, 0, 100, 200)       # metres along the beach: the mean of five points, not the luck of one


def read_tiff(data: bytes) -> list[list[float | None]]:
    """An uncompressed 32-bit float TIFF as rows from north to south; None where there is no value."""
    e = ">" if data[:2] == b"MM" else "<"
    at = struct.unpack(e + "I", data[4:8])[0]
    size, code = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 11: 4, 12: 8}, {1: "B", 3: "H", 4: "I", 11: "f", 12: "d"}
    tags = {}
    for k in range(struct.unpack(e + "H", data[at:at + 2])[0]):
        o = at + 2 + 12 * k
        tag, kind, count = struct.unpack(e + "HHI", data[o:o + 8])
        if kind in code:
            n = size[kind] * count
            q = o + 8 if n <= 4 else struct.unpack(e + "I", data[o + 8:o + 12])[0]
            tags[tag] = struct.unpack(f"{e}{count}{code[kind]}", data[q:q + n])
    w, h = tags[256][0], tags[257][0]
    if tags.get(259, (1,))[0] != 1 or tags[258][0] != 32:
        raise ValueError("not the kind of TIFF this reads")
    rows: list[list[float | None]] = [[None] * w for _ in range(h)]
    tiled = 324 in tags
    tw, th = (tags[322][0], tags[323][0]) if tiled else (w, tags[278][0])
    across = (w + tw - 1) // tw
    for k, o in enumerate(tags[324] if tiled else tags[273]):
        x0, y0 = k % across * tw, k // across * th
        for y in range(y0, min(h, y0 + th)):
            line = struct.unpack(f"{e}{tw}f", data[o + 4 * tw * (y - y0):o + 4 * tw * (y - y0 + 1)])
            rows[y][x0:min(w, x0 + tw)] = [None if v != v or v < -12000 else v for v in line[:min(w, x0 + tw) - x0]]
    return rows


def fetch_floor(name: str, lat: float, lon: float, km: float = KM) -> list[list[float | None]]:
    """Heights in metres (below zero under water) of the square of `km` either way around a point; kept on disk."""
    path = CACHE / f"{name}.tif"
    if not path.exists():
        dy = km / 111.2
        dx = dy / math.cos(math.radians(lat))
        query = [("service", "WCS"), ("version", "2.0.1"), ("request", "GetCoverage"), ("CoverageId", "emodnet__mean"),
                 ("format", "image/tiff"), ("subset", f"Lat({lat - dy:.5f},{lat + dy:.5f})"),
                 ("subset", f"Long({lon - dx:.5f},{lon + dx:.5f})")]
        for wait in (5, 20, 60, None):
            try:
                with urllib.request.urlopen(f"{WCS}?{urllib.parse.urlencode(query, safe='(),/')}", timeout=180) as r:
                    data = r.read()
                read_tiff(data)                     # an error comes as XML with a 200
                break
            except (OSError, struct.error, KeyError, ValueError) as err:
                if wait is None:
                    raise RuntimeError(f"no sea floor for {name}: {err}") from err
                time.sleep(wait)
        CACHE.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    return read_tiff(path.read_bytes())


class Floor:
    """The depth in metres at a place given in metres east and north of a spot: None beyond the map, 0 on land."""

    def __init__(self, rows: list[list[float | None]], over_chart: float, km: float = KM, field: dict | None = None,
                 lat: float = 0.0):
        self.h, self.w = len(rows), len(rows[0])
        self.z = [[max(0.0, over_chart - v) if v is not None and v < over_chart else 0.0 for v in row] for row in rows]
        self.my, self.mx = 2000 * km / self.h, 2000 * km / self.w
        self.field = None
        if field:
            self.field = Field(field, lat)

    def chart(self, x: float, y: float) -> float | None:
        gx, gy = x / self.mx + self.w / 2 - 0.5, self.h / 2 - 0.5 - y / self.my
        if not (0 <= gx < self.w - 1 and 0 <= gy < self.h - 1):
            return None
        i, j = int(gx), int(gy)
        a, b = gx - i, gy - j
        total = wet = 0.0
        up, down = self.z[j], self.z[j + 1]
        for v, part in ((up[i], (1 - a) * (1 - b)), (up[i + 1], a * (1 - b)), (down[i], (1 - a) * b), (down[i + 1], a * b)):
            if v > 0:
                total += v * part
                wet += part
        return total / wet if wet > 0.25 else 0.0

    def __call__(self, x: float, y: float) -> float | None:
        d = self.chart(x, y)
        if d is None or not self.field:
            return d
        land = self.field.metres_to_land(x, y)
        if land is None:
            return d
        if land == 0:
            return 0.0
        if land < 400 or d <= 0:
            # Beside the land the chart is too coarse: the depth of a sandy beach in balance (Dean), which goes over
            # into the chart's from 100 to 400 m out
            sand = 0.1 * land ** (2 / 3) + 0.4
            share = min(1.0, max(0.0, (land - 100) / 300)) if d > 0 else 0.0
            d = max(0.4, sand * (1 - share) + d * share)
        return d


class Field:
    """The wave map's grid of sea, land and walls (docs/sea/<spot>.json) as metres to the nearest land."""

    def __init__(self, field: dict, lat: float):
        self.w, self.h = w, h = field["w"], field["h"]
        self.metres = 156543.03392 * math.cos(math.radians(lat)) / 2 ** field["z"] * field["cell"]
        self.shut = shut = bytearray(w * h)
        at = 0
        for kind, n in re.findall(r"([.#=])([0-9a-z]+)", field["runs"]):
            n = int(n, 36)
            if kind != ".":
                shut[at:at + n] = (b"\x01" if kind == "#" else b"\x02") * n
            at += n
        self.dist = dist = [0.0 if v == 1 else 1e9 for v in shut]
        for ys, xs, back in ((range(h), range(w), -1), (range(h - 1, -1, -1), range(w - 1, -1, -1), 1)):
            for y in ys:
                row = 0 <= y + back < h
                for x in xs:
                    i = y * w + x
                    v = dist[i]
                    if not v:
                        continue
                    if 0 <= x + back < w:
                        v = min(v, dist[i + back] + 1)
                    if row:
                        j = i + back * w
                        v = min(v, dist[j] + 1)
                        if x:
                            v = min(v, dist[j - 1] + 1.414)
                        if x < w - 1:
                            v = min(v, dist[j + 1] + 1.414)
                    dist[i] = v

    def metres_to_land(self, x: float, y: float) -> float | None:
        """None beyond the grid, 0 on land and on a wall."""
        cx, cy = math.floor(x / self.metres + self.w / 2), math.floor(self.h / 2 - y / self.metres)
        if not (0 <= cx < self.w and 0 <= cy < self.h):
            return None
        i = cy * self.w + cx
        return 0.0 if self.shut[i] else self.dist[i] * self.metres


def speeds(period: float) -> list[float]:
    """The speed of a wave of this period over 0, 0.5, 1, ... metres of water (Fenton and McKee)."""
    deep = 9.81 * period ** 2 / (2 * math.pi)
    return [deep * math.tanh((2 * math.pi * max(0.4, k / 2) / deep) ** 0.75) ** (2 / 3) / period for k in range(1201)]


def rays_out(floor, x0: float, y0: float, period: float, step: int = 3) -> list[tuple[float, float]]:
    """For the bearings 0, 3, ... degrees seen from a point: where the ray that arrives from there set out, as
    (bearing at sea, speed there / speed here). Rays that meet land are left out."""
    table = speeds(period)
    last = len(table) - 2

    def speed(d: float) -> float:
        k = min(last, int(d * 2))
        return table[k] + (table[k + 1] - table[k]) * min(1.0, d * 2 - k)
    here, deep, out = speed(floor(x0, y0)), 0.8 * period ** 2, []         # (0.8 T^2 is half the deep-water wavelength)
    for b in range(0, 360, step):
        x, y, a, there = x0, y0, math.radians(90 - b), here
        for _ in range(1500):
            d = floor(x, y)
            if d is None:
                break
            if d < DRY:
                there = 0.0
                break
            ds = max(30.0, min(250.0, 4 * d))
            there = speed(d)
            if d < deep:
                g = max(50.0, ds / 2)
                near = [floor(x + g, y), floor(x - g, y), floor(x, y + g), floor(x, y - g)]
                if None in near:
                    break
                east, west, north, south = (speed(v or d) for v in near)        # land beside the ray does not bend it
                a += ds / there * (math.sin(a) * (east - west) - math.cos(a) * (north - south)) / (2 * g)
            x += ds * math.cos(a)
            y += ds * math.sin(a)
        else:
            there = 0.0                     # caught over a bank: it never gets out
        if there:
            out.append(((90 - math.degrees(a)) % 360, there / here))
    return out


def refraction(floor, points: list[tuple[float, float]], period: float) -> list[float]:
    """Share of the height of a swell of this period that arrives at the points, for swell from 0, 10, ... 350 degrees."""
    s = SPREAD[period]

    def spread(deg: float) -> float:
        return max(0.0, math.cos(math.radians((deg + 180) % 360 - 180) / 2)) ** (2 * s)
    whole = sum(spread(j) for j in range(-90, 91, 3))
    row, n = [0.0] * 36, 0
    for t in (period * 0.93, period * 1.07):        # a swell is not one period either
        for x, y in points:
            n += 1
            for bearing, gain in rays_out(floor, x, y, t):
                for k in range(36):
                    row[k] += gain * spread(10 * k - bearing)
    return [round(math.sqrt(v / n / whole), 2) for v in row]


def start_points(floor, x: float, y: float, seaward: float) -> list[tuple[float, float]]:
    """Points along the beach just outside the surf, from a point off it and the bearing that leads out to sea."""
    ex, ey = math.sin(math.radians(seaward)), math.cos(math.radians(seaward))
    for _ in range(int(OUT_KM * 20)):
        if (floor(x, y) or 0) >= OUT:
            break
        x, y = x + 50 * ex, y + 50 * ey
    return [(x + o * ey, y - o * ex) for o in ALONG if (floor(x + o * ey, y - o * ex) or 0) >= OUT / 2]
