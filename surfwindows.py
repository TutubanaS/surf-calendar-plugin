#!/usr/bin/env python3
"""Find surfable windows at surf spots, and good ski days at ski resorts, and publish them as iCalendar feeds
plus the data for the forecast page.

Data: Open-Meteo Marine API (waves) + Open-Meteo Forecast API (wind, weather, daylight, snow).
Stdlib only, so the GitHub Action needs no dependencies.
"""
from __future__ import annotations

import functools
import hashlib
import json
import math
import statistics
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, asdict, replace
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent
UTC = timezone.utc
INF = float("inf")
COMPASS = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
           "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
COUNTRIES = {"NL": "Netherlands", "PT": "Portugal", "MA": "Morocco", "TR": "Türkiye", "ES": "Spain"}

MARINE_URL = "https://marine-api.open-meteo.com/v1/marine"
WEATHER_URL = "https://api.open-meteo.com/v1/forecast"
# Wave models, finest grid first. One model alone can be far off near the coast, so each hour uses
# the median across them.
MARINE_MODELS = ["ewam", "gwam", "meteofrance_wave", "ncep_gfswave025", "ecmwf_wam025"]
ACTIVE_MODELS = MARINE_MODELS      # run() narrows this when config.json names its own "wave_models"
PAST_DAYS = 0                      # run() sets this from config.json: days before today to fetch as well
# What each model publishes about the wave trains that make up the sea (checked against the API, December 2026).
# DWD: all swell together and the wind sea, with peak periods. Meteo-France and NOAA: first swell, second
# swell and wind sea, with one period each. ECMWF: only the whole sea. Open-Meteo counts fields x models
# against the quota, so each model is asked only for what it has (see fetch_marine).
_SEA = ["wave_height", "wave_direction"]
_DWD = _SEA + ["swell_wave_height", "swell_wave_direction", "swell_wave_peak_period",
               "wind_wave_height", "wind_wave_direction", "wind_wave_peak_period"]
_PARTS = _SEA + ["swell_wave_height", "swell_wave_direction", "swell_wave_period",
                 "secondary_swell_wave_height", "secondary_swell_wave_direction", "secondary_swell_wave_period",
                 "wind_wave_height", "wind_wave_direction", "wind_wave_period"]
MODEL_VARS = {"ewam": _DWD, "gwam": _DWD, "meteofrance_wave": _PARTS, "ncep_gfswave025": _PARTS,
              "ecmwf_wam025": _SEA + ["wave_peak_period"]}
DEFAULT_VARS = sorted(set(_DWD + _PARTS + ["wave_period", "wave_peak_period"]))    # a model named in config.json only
TRAINS = ["swell_wave", "secondary_swell_wave", "wind_wave"]
# The rules are written for peak periods. NOAA's "period" of a train is its peak period (0.97 to 1.03 of
# DWD's); Meteo-France's is a mean period, 10 to 30 % shorter. This factor brings it back.
MEAN_PERIOD_MODELS = {"meteofrance_wave"}
REGIONAL_MODELS = {"ewam"}         # cover Europe's seas only; the others are global
MEAN_TO_PEAK = 1.18
# How much each model counts in the median of the periods on a wind-swell coast (one where nothing is said): on the North
# Sea ECMWF's period leads by a third. On an ocean coast, where it sees one train and the others up to three, it counts
# there like any other. The heights count alike: ECMWF's led only where a model was read in a cell half on land
# (GRID_MODELS); read right, it adds nothing at fourteen Dutch buoys (October to December 2026) nor at 24 Spanish ones.
PERIOD_WEIGHT = {"ecmwf_wam025": 3}
# Models on a coarse grid (degrees between its points, 17 to 28 km here). The nearest point can lie behind an island or half
# on land and shows half the sea: at Vlieland, Domburg, Texel and Anchor Point three models of five were read there. So
# they are read at the up to four points around the spot and weighed by nearness, as a forecaster would read the map.
# tools/cells.py writes cells.json with the points that are sea; it changes when a spot's `marine` point does.
GRID_MODELS = {"gwam": 0.25, "ncep_gfswave025": 0.25, "ecmwf_wam025": 0.25}
CELL_LEAST = 0.05       # a point that would count for less than this is left out
CELL_BATCH = 10         # points asked for in one request

# The wind at the water's edge. Asked for a beach, Open-Meteo answers for the nearest cell of land, where trees and houses
# slow the wind: at IJmuiden that read 5 knots under the station on the pier, at Hoek van Holland 3. The cell at sea and
# the median of these models are off by about 2 (tools/verify.py measures it). Some end earlier: Meteo-France after
# four days, ICON after a week; the median is that of the ones left.
WIND_MODELS = ["ecmwf_ifs025", "gfs_seamless", "meteofrance_seamless", "icon_seamless"]
WIND_VARS = ["wind_speed_10m", "wind_direction_10m", "wind_gusts_10m"]
# What Rijkswaterstaat's buoys and platforms off the Dutch coast measure, a new value every ten minutes. Open data, no key.
BUOY_URL = "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenLaatsteWaarnemingen"
BUOY_KM = 35            # a buoy further from the beach than this says little about it
BUOY_HOURS = 3          # and an older value than this is no longer "now"

WIND_BATCH = 10         # spots in one request: Open-Meteo charges for each, but answers them in one go

# Scoring thresholds per kind of coast. "size" and "period" are step tables: (upper limit, points).
# Sizes are what breaks at the beach (see surf_of): height at sea times the spot's "exposure", swell_reach()
# and sqrt(period / ref_t), so a size reads as "metres at sea of a swell with the reference period".
# The page reads flat/best/too_big/chop_t/swell_t/ref_t from here to label its charts and score on its own.
PROFILES = {
    # Short-period wind swell: North Sea, Black Sea, Mediterranean. Tuned on real sessions in the Netherlands.
    "windswell": {
        "flat": 0.5, "mild": 0.7, "best": [1.2, 2.2], "too_big": None,   # what the page and the app call these sizes
        "chop_t": 6, "chop_h": 1.2, "swell_t": 8,
        "ref_t": 8,      # the period of the Dutch sessions the sizes were tuned on
    },
    # Open-ocean groundswell: Portugal, Morocco, Spain's Atlantic coasts.
    "groundswell": {
        "flat": 0.5, "mild": 0.8, "best": [1.1, 2.1], "too_big": 3.0,
        "chop_t": 7, "chop_h": 2.0, "swell_t": 11,
        "ref_t": 12,
    },
}
# The score (score_hour) is a product: what the waves are worth by their size, times the share their period leaves,
# times the share the wind leaves. One bad thing spoils an hour, and nothing good buys it back. Every table is a curve,
# read between its points, so a hair more wind never throws a score. Worked out at the turn of 2026 from three blind judges
# of 181 hours, somebody who defended the older sum of points, and 93 days told by people who were there; the numbers
# are judgement, not measurement (notes/scoring.md). `size` goes by the kind of wave a spot has ("wave" in spots.json).
SCORING = {
    "windswell": {
        "top": 9.0, "power": 0.75,          # a good North Sea day reads as good there
        "size": {"open": [(0.1, 0), (0.3, 0.15), (0.4, 0.35), (0.5, 0.55), (0.6, 0.67), (0.7, 0.75), (0.85, 0.85), (1.0, 0.94), (1.2, 1.0),
                          (1.5, 1.03), (2.0, 1.0), (2.5, 0.82), (3.0, 0.6), (5.0, 0)]},
        "period": [(3, 0.06), (4, 0.18), (5, 0.45), (5.5, 0.59), (6, 0.71), (6.5, 0.79), (7, 0.86), (8, 1.0), (9, 1.07), (10, 1.12)],
        "short": [(5.0, 2.5), (5.5, 4.0), (6.0, 6.5), (6.5, 10.0)],        # the most an hour of such short waves can be: a forecast 0.9 m at 5 s was flat
        # The way out through the white water: the breaking height over the period, more with wind from the sea, and the
        # share that leaves. There is no channel on a sandbank.
        "out": {"wind": 0.06, "share": [(0.34, 1.0), (0.75, 0.35)]},
    },
    "groundswell": {
        "top": 8.6, "power": 1.0,
        "size": {"open": [(0.1, 0), (0.3, 0.25), (0.5, 0.54), (0.7, 0.74), (0.9, 0.88), (1.2, 1.0), (1.6, 1.0), (2.0, 0.91), (2.4, 0.74), (2.8, 0.56),
                          (3.2, 0.41), (4.0, 0.15), (5.0, 0)],
                 "heavy": [(0.1, 0), (0.3, 0.15), (0.5, 0.42), (0.7, 0.66), (0.9, 0.81), (1.2, 0.9), (1.6, 0.83), (2.0, 0.68), (2.4, 0.55), (2.8, 0.44),
                           (3.2, 0.32), (4.0, 0.08), (5.0, 0)],
                 "point": [(0.1, 0), (0.3, 0.12), (0.5, 0.38), (0.7, 0.65), (0.9, 0.81), (1.2, 0.96), (1.6, 1.05), (2.0, 1.01), (2.4, 0.86), (2.8, 0.69),
                           (3.2, 0.49), (4.0, 0.23), (5.0, 0)],
                 "bay": [(0.1, 0), (0.3, 0.29), (0.5, 0.58), (0.7, 0.82), (0.9, 0.94), (1.2, 1.05), (1.6, 1.04), (2.0, 0.97), (2.4, 0.82), (2.8, 0.66),
                         (3.2, 0.51), (4.0, 0.29), (5.0, 0)]},
        "period": [(4, 0.25), (6, 0.54), (7, 0.66), (8, 0.8), (9, 0.87), (10, 0.93), (12, 0.99), (14, 1.0), (17, 0.89)],
        "long": 13,      # from here on a longer period closes out a beach; a point or a bay has no such end (read no further there)
    },
}
GALE = {"wind": 25, "gust": 35, "cap": 4.0}         # knots from which no hour is offered, from whichever side it blows
# The share the wind leaves, by its strength (columns) and how far it blows off the way from the land straight out to sea
# (rows, degrees). Wind from the land gets too strong as well: it holds you at the top of the wave. That sets in later than
# the judges had it: at 13 knots with gusts of 24 somebody was in the barrel on a soft-top (Scheveningen, 1 January 2027).
WIND_KN = (0, 5, 10, 15, 20, 25, 30, 40)
WIND_LEAVES = {
    "windswell": {0: (1, 1, 1, .98, .84, .58, .33, .05), 30: (1, 1, .99, .95, .79, .54, .3, .05), 45: (1, .99, .97, .89, .71, .47, .26, .05),
                  60: (1, .96, .89, .76, .56, .36, .21, .05), 75: (1, .95, .81, .63, .44, .28, .15, .05), 90: (1, .9, .75, .57, .39, .23, .13, .05),
                  120: (1, .87, .67, .5, .33, .17, .09, .05), 180: (1, .81, .62, .45, .29, .13, .06, .05)},
    "groundswell": {0: (1, 1, 1, .97, .85, .62, .4, .08), 45: (1, .99, .96, .87, .71, .48, .29, .08), 90: (1, .93, .81, .67, .47, .29, .16, .08),
                    180: (1, .85, .66, .45, .3, .15, .07, .05)},
}
GUST_COUNTS = 0.4        # of what the gusts are over 1.35 times the wind, this much is added to it
LIGHT_ONSHORE = 0.8      # up to 10 knots a wind-swell coast takes wind from the sea better than the judges thought (the days people told of); gone at 20
SEA_REMEMBERS = [(0, 0.16), (1, 0.13), (2, 0.1), (3, 0.06), (6, 0)]      # how much of the sea is still the wind of so many hours ago: a guess
# The tide, for a spot that says at which tide it works: "tide" in spots.json names one of the bands, "tide_flow"
# ("rising" or "falling") the way the water has to run as well. A level is the share of the way from low water (0)
# to high water (1), see tide_states(). The page and the app read this table. A first guess, like the spots' own
# preferences, which come from surf guides: nothing here has been checked against real sessions.
TIDE = {
    "bands": {"low": [0.0, 0.35], "low-mid": [0.0, 0.6], "mid": [0.3, 0.7], "mid-high": [0.4, 1.0], "high": [0.65, 1.0]},
    "inside": 0.5,       # points for an hour at the spot's tide; none when the water runs the other way
    "outside": -1.5,     # points for an hour `fade` or more past the band's edge; nearer to it, that share of them.
                         # A coast can have its own ("tide_out" in config.json)
    "fade": 0.35,
    "min_range": 0.5,    # metres between low and high water under which the tide plays no part (Mediterranean, Black Sea)
}
TIDE_REACH = 7           # hours either side in which an hour's low and high water are looked for; a tide takes 12.4
# Lightning. An hour with one of these WMO weather codes is never recommended, in the water or on a lift.
THUNDER = {95, 96, 99}
THUNDER_CAP = 2.0


# --------------------------------------------------------------------------- helpers

def compass(deg: float) -> str:
    return COMPASS[int((deg % 360) / 22.5 + 0.5) % 16]


def ang_diff(a: float, b: float) -> float:
    """Smallest absolute difference between two bearings (0..180)."""
    d = abs(a - b) % 360
    return 360 - d if d > 180 else d


def in_arc(deg: float, arc: list[float]) -> bool:
    """True if bearing lies in arc [start, end] going clockwise (wraps over N)."""
    start, end = arc[0] % 360, arc[1] % 360
    deg %= 360
    return start <= deg <= end if start <= end else deg >= start or deg <= end


class QuotaExhausted(Exception):
    """Open-Meteo will not serve more requests for a while; retrying only burns the job's time."""


# Open-Meteo's free tier, per public address: 600 weighted calls a minute, 5,000 an hour, 10,000 a day; it works on
# one request per address at a time, queues the next ones and turns away a sixth ("Too many concurrent requests").
# GitHub's runners share their addresses with other people's jobs, so a run can be told to wait although it asked
# for little itself. Every answer says what it cost and what is left (X-RateLimit-*), a refusal how long to wait.
PER_MINUTE = 300        # weighted calls a minute this bot paces itself to: half the limit, the rest is for the neighbours
MIN_GAP_S = 0.9         # between request starts, whatever their weight: about 65 a minute
WAIT_BUDGET_S = 480     # wall-clock time one run may stand still for rate limits and errors, both sides together
RUN_BUDGET_S = 2400     # no request starts later than this after the first one: the job publishes what it has by then
TIMEOUT_S = 10          # for one request to answer: on a bad address one in four never does, and the wait is the run's time
LOW_WATER = 10          # weighted calls left in the minute under which the run waits for the next one by itself


def weight_of(params: dict) -> float:
    """What Open-Meteo charges for a request, in calls: fields x models / 10, times days / 14 past two weeks,
    and never less than one (docs/api-rate-limiting.md in their repository); as much again for every further place."""
    def count(key: str) -> int:
        return len([x for x in str(params.get(key) or "").split(",") if x])
    fields = (count("hourly") + count("daily")) * max(1, count("models"))
    days = (params.get("forecast_days") or 7) + (params.get("past_days") or 0)
    return max(1.0, fields / 10 * max(1.0, days / 14)) * max(1, count("latitude"))


class Traffic:
    """The pace of every request of a run, and the count of what happened on the way.

    Requests are spaced by their weight. A pause is one pause for the whole run: whoever is told to wait stops
    everybody, and workers whose requests were already on the way when it began join it instead of adding
    their own, so the waiting counted is time on the clock, not time times workers."""

    def __init__(self, clock=time.monotonic, sleep=time.sleep):
        self.clock, self.sleep = clock, sleep
        self.lock = threading.Lock()
        self.next_slot = 0.0        # when the next request may start
        self.hold_from = -INF       # when the pause in force was called
        self.hold_until = -INF      # and when it ends
        self.first = None           # when the first request started
        self.waited = 0.0           # seconds stood still so far
        self.pauses = 0
        self.requests = 0
        self.weight = 0.0           # weighted calls as this bot reckons them
        self.charged = 0.0          # and as the answers said (X-RateLimit-Cost)
        self.troubles: dict[str, int] = {}      # refusals and failures, by what the server said
        self.least: dict[int, tuple[float, float]] = {}     # per window in seconds: the fewest calls left, and the limit

    def slot(self, weight: float = 1.0) -> float:
        """Wait for this request's turn; returns the clock at its start."""
        with self.lock:
            now = self.clock()
            if self.first is None:
                self.first = now
            if now - self.first > RUN_BUDGET_S:
                raise QuotaExhausted(f"out of time: {now - self.first:.0f} s of fetching already")
            at = max(now, self.next_slot, self.hold_until)
            self.next_slot = at + max(MIN_GAP_S, weight * 60 / PER_MINUTE)
            self.requests += 1
            self.weight += weight
        while True:         # a pause called while this one was waiting for its turn holds it too
            wait = max(at, self.hold_until) - self.clock()
            if wait <= 0:
                return max(at, self.hold_until)
            self.sleep(wait)

    def pause(self, seconds: float, sent: float, strict: bool = True) -> bool:
        """Hold every request for `seconds` from now. A request sent before the pause in force was called
        only joins that one. Raises QuotaExhausted when the run has no waiting left (or, when not strict,
        returns False)."""
        with self.lock:
            now = self.clock()
            if sent <= self.hold_from and now < self.hold_until + seconds:
                return True
            extra = now + seconds - max(now, self.hold_until)
            if extra <= 0:
                return True
            if self.waited + extra > WAIT_BUDGET_S:
                if strict:
                    raise QuotaExhausted(f"waited {self.waited:.0f} s on rate limits and errors already")
                return False
            self.waited += extra
            self.pauses += 1
            self.hold_from, self.hold_until = now, now + seconds
        return True

    def trouble(self, what: str) -> None:
        with self.lock:
            self.troubles[what] = self.troubles.get(what, 0) + 1

    def answered(self, headers, sent: float) -> None:
        """Read what an answer says about the quota, and wait for the next minute when this one is nearly spent."""
        try:
            cost = float(headers.get("X-RateLimit-Cost") or 0)
            window = int(float(headers.get("X-RateLimit-Window") or 0))
            left, limit = float(headers.get("X-RateLimit-Remaining")), float(headers.get("X-RateLimit-Limit"))
            reset = float(headers.get("X-RateLimit-Reset") or 0)
        except (AttributeError, TypeError, ValueError):
            return
        with self.lock:
            self.charged += cost
            if window and (window not in self.least or left < self.least[window][0]):
                self.least[window] = (left, limit)
        if window == 60 and left < LOW_WATER:
            self.pause(min(61.0, max(1.0, reset - time.time() + 1)), sent, strict=False)

    def report(self) -> str:
        """One line for the log: what the run asked for, what it cost and what stood in its way."""
        names = {60: "a minute", 3600: "an hour", 86400: "a day"}
        parts = [f"{self.requests} requests, {self.weight:.0f} weighted calls ({self.charged:.0f} charged)",
                 f"{self.pauses} pause(s), {self.waited:.0f} s waited"]
        if self.troubles:
            parts.append("; ".join(f"{n} x {what}" for what, n in sorted(self.troubles.items())))
        if self.least:
            parts.append("least left: " + ", ".join(f"{left:.0f} of {limit:.0f} {names.get(w, f'per {w} s')}"
                                                    for w, (left, limit) in sorted(self.least.items())))
        return "Open-Meteo: " + " | ".join(parts)


NET = Traffic()


def get_json(url: str, params: dict, waits=(5, 20, 61)) -> dict:
    """GET with retries. Open-Meteo answers 429 when a quota is used up (per minute, per hour or per day) and
    when too many requests of one address are open at once."""
    full = f"{url}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(full, headers={"User-Agent": "surf-windows (github.com/TutubanaS)"})
    weight = weight_of(params)
    for wait in (*waits, None):
        sent = NET.slot(weight)
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT_S) as r:
                data = json.load(r)
                NET.answered(getattr(r, "headers", None), sent)
                return data
        except urllib.error.HTTPError as e:
            try:
                reason = json.load(e).get("reason", "")
            except Exception:
                reason = ""
            NET.trouble(f"HTTP {e.code} {reason}".strip())
            if e.code == 429 and "inutely" in reason:
                if wait is not None:                 # the answer says when the minute is over
                    try:
                        wait = min(90.0, float(e.headers.get("Retry-After")) + 1)
                    except (AttributeError, TypeError, ValueError):
                        wait = 61
            elif e.code == 429 and "oncurrent" not in reason:    # hourly or daily quota: a minute's wait will not help
                raise QuotaExhausted(reason or "rate limited") from e
            if wait is None or e.code not in (429, 500, 502, 503, 504):
                raise
        except (urllib.error.URLError, TimeoutError) as e:
            NET.trouble(f"no answer ({getattr(e, 'reason', e)})")
            if wait is None:
                raise
        NET.pause(wait, sent)
    raise AssertionError("unreachable")


def parse_utc(s: str) -> datetime:
    return datetime.fromisoformat(s).replace(tzinfo=UTC)


@functools.lru_cache(maxsize=None)
def zone(name: str):
    """Time zone by IANA name; UTC when the zone database is missing (bare Windows Python)."""
    try:
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except Exception:  # pragma: no cover
        return UTC


def spot_zone(spot: dict):
    return zone(spot.get("tz", "Europe/Amsterdam"))


def coast_table(spot: dict) -> list[float] | None:
    """Share of a swell's height that gets in, for swell from 0, 10, ... 350 degrees, or None.

    Worked out from the shape of the coast by tools/coast.py (coast.json). A swell window set by hand
    ("good_swell_dir", "swell_from") is local knowledge, such as a point the swell wraps around, and wins.
    """
    if "good_swell_dir" in spot or "swell_from" in spot:
        return None
    return (spot.get("coast") or {}).get("reach")


def swell_from(spot: dict) -> float:
    """Bearing the swell has to come from. Differs from facing_deg at points and bays the swell wraps into."""
    if "swell_from" not in spot and coast_table(spot):
        return spot["coast"]["from"]
    return spot.get("swell_from", spot["facing_deg"])


def good_arc(spot: dict) -> list[float]:
    """The directions [from, to] (clockwise) the spot works on."""
    if spot.get("good_swell_dir"):
        return spot["good_swell_dir"]
    if coast_table(spot):
        return spot["coast"]["window"]
    return [(swell_from(spot) - 60) % 360, (swell_from(spot) + 60) % 360]


MOST = 1.4      # the sea floor can gather a swell at a point: no table lets in more than this


def reach_by_period(spot: dict) -> dict[int, list[float]] | None:
    """What gets in by period and direction, {seconds: 36 shares}, or None for a spot that has no rays over the sea
    floor ("rays" in coast.json, tools/depth.py) or opts out ("rays": false in spots.json).

    There are two estimates: the coastline's (or the swell window somebody set by hand), which knows no shoals and lets
    too much in, and the rays', which know no waves that spread behind the end of a wall and leave a lee too dark. At
    five buoys behind the banks off Zeeland the first was off by 0.28 of the swell's height, the rays by 0.17 and the mean
    of the two by 0.17, without the extremes of either: so it is the mean. A hand-set window has the shelter in its
    `exposure`, which surf_of() multiplies by, so there it is taken out of the rays' half."""
    rays = (spot.get("coast") or {}).get("rays")
    if not rays or spot.get("rays") is False:
        return None
    shelter = 1.0 if coast_table(spot) else spot.get("exposure", 1.0) or 1.0
    return {int(t): [round((swell_reach(spot, 10 * k) + min(MOST, v) / shelter) / 2, 2) for k, v in enumerate(row)]
            for t, row in rays.items()}


def reach_for_page(spot: dict) -> dict | None:
    """The tables of reach_by_period as data.js has them: the periods "t" and for each a row "r" in hundredths."""
    tables = spot.get("reach_t")
    return {"t": sorted(tables), "r": [[round(100 * v) for v in tables[t]] for t in sorted(tables)]} if tables else None


def _between(table: list[float], wave_dir: float) -> float:
    pos = (wave_dir % 360) / (360 / len(table))
    i, part = int(pos), pos - int(pos)
    return table[i % len(table)] * (1 - part) + table[(i + 1) % len(table)] * part


def swell_reach(spot: dict, wave_dir: float, period: float | None = None) -> float:
    """Share of the swell that gets in, judged by its direction and, where the sea floor is known, its period.

    With a period, from the rays over the sea floor (reach_by_period, which load_config hangs on the spot). Else from the spot's coast table when it has one. Otherwise 1 inside the spot's swell window, fading to 0
    at 60 degrees outside it: swell that has to bend around a headland arrives smaller, and swell running
    along the coast barely arrives at all.
    """
    tables = spot.get("reach_t")
    if period is not None and tables:
        known = sorted(tables)
        period = min(max(period, known[0]), known[-1])
        below = max(t for t in known if t <= period)
        above = min(t for t in known if t >= period)
        low, high = _between(tables[below], wave_dir), _between(tables[above], wave_dir)
        return low if below == above else low + (high - low) * (period - below) / (above - below)
    table = coast_table(spot)
    if table:
        return _between(table, wave_dir)
    arc = good_arc(spot)
    if in_arc(wave_dir, arc):
        return 1.0
    outside = min(ang_diff(wave_dir, arc[0]), ang_diff(wave_dir, arc[1]))
    return 0.0 if outside >= 60 else math.cos(math.radians(outside * 1.5))


def behind(spot: dict, wave_dir: float) -> float:
    """The share left of a swell that comes from behind a pier or a harbour wall (`blocked_swell_dir`), which neither the
    coastline nor a hand-set window knows: half of it, from 15 degrees inside that sector on. It used to be two points off
    the score. On 1 January 2027 the sea off Scheveningen turned to the south-south-west at noon, and the beach went flat."""
    arc = spot.get("blocked_swell_dir")
    if not arc or not in_arc(wave_dir, arc):
        return 1.0
    return 1 - 0.5 * min(1.0, min(ang_diff(wave_dir, arc[0]), ang_diff(wave_dir, arc[1])) / 15)


def load_config(root: Path = ROOT) -> dict:
    """Settings from config.json, surf spots from spots.json, ski resorts from resorts.json."""
    cfg = json.loads((root / "config.json").read_text(encoding="utf-8"))
    if "spots" not in cfg:
        cfg["spots"] = json.loads((root / "spots.json").read_text(encoding="utf-8"))
    if "resorts" not in cfg and (root / "resorts.json").exists():
        cfg["resorts"] = json.loads((root / "resorts.json").read_text(encoding="utf-8"))
    if (root / "coast.json").exists():       # what tools/coast.py worked out from the coastline, per spot id
        coast = json.loads((root / "coast.json").read_text(encoding="utf-8"))
        for spot in cfg["spots"]:
            if spot["id"] in coast:
                spot["coast"] = coast[spot["id"]]
                spot["reach_t"] = reach_by_period(spot)
    if (root / "cells.json").exists():       # where the coarse wave models are read (tools/cells.py), per spot id
        cells = json.loads((root / "cells.json").read_text(encoding="utf-8"))
        for spot in cfg["spots"]:
            if spot["id"] in cells:
                spot["cells"] = cells[spot["id"]]
    for spot in cfg["spots"]:
        spot.setdefault("bias_why", "")          # a sentence on what the coast is judged by, shown with the score
    # How many days ahead a coast's forecast is worth planning by ("sure_days", by country or "CC/Region" like the
    # points above). Nothing where nothing is said: then "calendar_days" holds.
    sure = cfg.get("sure_days", {})
    for spot in cfg["spots"]:
        country, region = spot.get("country", ""), f'{spot.get("country", "")}/{spot.get("region", "")}'
        if sure.get(region, sure.get(country)):
            spot.setdefault("sure_days", sure.get(region, sure.get(country)))
    # What the wrong tide costs on a coast where that is not TIDE["outside"] ("tide_out", by country or "CC/Region"). On the
    # Dutch sandbanks it is a preference and no more: on 24 December 2026 at least seven people were surfing Scheveningen
    # at dead low water in an hour that had lost a point and a half for it.
    out = cfg.get("tide_out", {})
    for spot in cfg["spots"]:
        country, region = spot.get("country", ""), f'{spot.get("country", "")}/{spot.get("region", "")}'
        if out.get(region, out.get(country)) is not None:
            spot.setdefault("tide_out", out.get(region, out.get(country)))
    # the same for the mountains ("ski_bias"): a small range is not the Alps
    bias, why = cfg.get("ski_bias", {}), cfg.get("ski_bias_why", {})
    # Where the official avalanche bulletin of a resort's mountains is ("avalanche", by country or "CC/Region" like
    # the points above): new snow sends people off the piste, and that is the page to read first. Nothing where
    # no service publishes one.
    bulletins = cfg.get("avalanche", {})
    for resort in cfg.get("resorts", []):
        country, region = resort.get("country", ""), f'{resort.get("country", "")}/{resort.get("region", "")}'
        resort.setdefault("bias", bias.get(region, bias.get(country, 0.0)))
        resort.setdefault("bias_why", why.get(region, why.get(country, "")))
        if bulletins.get(region, bulletins.get(country)):
            resort.setdefault("avalanche", bulletins.get(region, bulletins.get(country)))
    return cfg


# --------------------------------------------------------------------------- data

@dataclass
class Hour:
    time: datetime
    wave_h: float
    wave_t: float
    wave_dir: float
    wind_kn: float
    wind_dir: float
    gust_kn: float
    daylight: bool
    score: float = 0.0
    wind_kind: str = ""
    wave_lo: float | None = None   # lowest / highest wave height across the models
    wave_hi: float | None = None
    surf_h: float | None = None    # size of the surf at the beach (see surf_of); score_hour fills it in when missing
    n_models: int = 1
    weather: int | None = None     # WMO weather code
    temp_c: float | None = None
    tide: float | None = None      # sea level in metres against mean sea level
    sst: float | None = None       # water temperature at the surface, in Celsius
    tide_level: float | None = None    # where the hour stands in the tide: 0 at low water, 1 at high water (tide_states)
    tide_rising: bool | None = None
    tide_range: float | None = None    # metres between that low and that high water
    past: list | None = None           # the wind of the hours before, [(hours ago, knots, direction)] (with_past)
    left: float | None = None          # the share of the waves the wind leaves (wind_leaves); in the data files `wl`
    expert: float | None = None        # the score without what size takes off for most people, where that makes a good hour of it
    dark: datetime | None = None       # the sunset, in the hour it falls in: a window ends there
    kept: float | None = None          # the score it was called with: an hour that is over, or today's since the morning (keep_called)
    live: float | None = None          # what the newest forecast makes of it, beside that
    why: str = ""                      # and what moved it most (in_words)


def cells_around(lat: float, lon: float, step: float) -> list[tuple[float, float, float]]:
    """The four grid points around a place, (lat, lon, share), the nearer the larger the share; the shares add up to 1."""
    i, j = math.floor(lat / step + 1e-9), math.floor(lon / step + 1e-9)
    up, right = lat / step - i, lon / step - j
    return [(round((i + a) * step, 4), round((j + b) * step, 4), (up if a else 1 - up) * (right if b else 1 - right))
            for a in (0, 1) for b in (0, 1)]


def fetch_cells(spots: list[dict], days: int) -> dict[tuple[str, float, float], dict]:
    """The coarse wave models at every grid point these spots are read from (spot["cells"]): {(model, lat, lon): hourly
    block}. Neighbouring spots share points, so each is asked for once. A point that is missing here (its request
    failed) is made up for in fetch_marine."""
    out: dict[tuple[str, float, float], dict] = {}
    for model in ACTIVE_MODELS:
        points = sorted({(lat, lon) for s in spots for lat, lon, _ in (s.get("cells") or {}).get(model, [])})
        for k in range(0, len(points), CELL_BATCH):
            some = points[k:k + CELL_BATCH]
            try:
                got = get_json(MARINE_URL, {
                    "latitude": ",".join(str(lat) for lat, _ in some), "longitude": ",".join(str(lon) for _, lon in some),
                    "hourly": ",".join(MODEL_VARS.get(model, DEFAULT_VARS)), "models": model,
                    "forecast_days": days, "past_days": PAST_DAYS, "timezone": "GMT",
                })
            except QuotaExhausted:
                return out
            except Exception as e:
                print(f"[warn] {model} failed at {len(some)} points of its grid: {e}", file=sys.stderr)
                continue
            got = got if isinstance(got, list) else [got]           # one place comes without the list
            if len(got) != len(some):
                print(f"[warn] {model}: {len(got)} answers for {len(some)} points", file=sys.stderr)
                continue
            out.update({(model, *point): one["hourly"] for point, one in zip(some, got)})
    return out


def fetch_marine(spot: dict, days: int, cells: dict | None = None) -> dict:
    """Wave data for a spot from every active model, as one hourly block with every key suffixed "_<model>".

    A model with entries in spot["cells"] is read at those points of its grid, from `cells` (fetch_cells; asked for here
    when not given), and has a column per point, suffixed "_<model>@0", "@1" ..., with the points' shares in the block's
    "cells". Where one of its points is missing the model is asked for at the spot itself, like the others.

    One request per group of models that publish the same fields: asking every model for every field
    would cost twice the quota for columns that come back empty.
    """
    wanted = {model: at for model, at in (spot.get("cells") or {}).items() if model in ACTIVE_MODELS and at}
    if wanted and cells is None:
        cells = fetch_cells([spot], days)
    on_grid = {model: at for model, at in wanted.items() if all((model, lat, lon) in cells for lat, lon, _ in at)}
    groups: dict[tuple[str, ...], list[str]] = {}
    for model in ACTIVE_MODELS:
        if model not in on_grid and (spot.get("cells") or {}).get(model) != []:       # (an empty list: no sea of its there)
            groups.setdefault(tuple(MODEL_VARS.get(model, DEFAULT_VARS)), []).append(model)
    hourly: dict = {}

    def add(part: dict, name_of) -> None:
        times = hourly.setdefault("time", part["time"])
        row = {t: i for i, t in enumerate(part["time"])}
        for key, col in part.items():
            if key != "time":
                hourly[name_of(key)] = col if part["time"] == times else [col[row[t]] if t in row else None for t in times]

    for names, models in groups.items():
        try:
            part = get_json(MARINE_URL, {
                "latitude": spot["marine"]["lat"], "longitude": spot["marine"]["lon"],
                "hourly": ",".join(names), "models": ",".join(models),
                "forecast_days": days, "past_days": PAST_DAYS, "timezone": "GMT",
            })["hourly"]
        except urllib.error.HTTPError as e:
            if e.code == 400 and on_grid and set(models) <= REGIONAL_MODELS:
                continue                                            # asked for alone outside its sea: "no data for this place"
            raise
        answering = [model for model in models if model not in REGIONAL_MODELS] if len(models) > 1 else models
        answering = answering or models
        # An answer from one model comes without the suffix. That is also what a request for several gets
        # where only one of them covers the point: off the Canary Islands "ewam,gwam" is GWAM alone.
        add(part, lambda key: key if any(key.endswith("_" + model) for model in models) else f"{key}_{answering[0]}")
    for model, at in on_grid.items():
        for k, (lat, lon, _) in enumerate(at):
            add(cells[model, lat, lon], lambda key: f"{key.removesuffix('_' + model)}_{model}@{k}")
    return {"hourly": hourly, "cells": {model: [share for _, _, share in at] for model, at in on_grid.items()}}


def marine_key(spot: dict, days: int) -> dict:
    """What a kept copy of a spot's wave data has to agree with to be used again."""
    return {"v": 2, "lat": spot["marine"]["lat"], "lon": spot["marine"]["lon"], "cells": spot.get("cells"),
            "models": {model: list(MODEL_VARS.get(model, DEFAULT_VARS)) for model in ACTIVE_MODELS},
            "forecast_days": days, "past_days": PAST_DAYS}


def read_marine(cache: Path, spot: dict, days: int, now: datetime, max_hours: float, short: bool = False) -> dict | None:
    """A spot's kept wave block ("marine"), tide block ("tide", None when that call had failed) and the time
    they were fetched ("fetched") from the cache directory, or None when they have to be fetched:
    no file, a file that cannot be read, one made for other coordinates, models, fields or days, one that is
    `max_hours` old or older, and one whose hours no longer reach from the first to the last day wanted
    (with `short`, to the day before the last: a copy from before midnight, for a spot whose turn is the next run)."""
    try:
        kept = json.loads((cache / f"{spot['id']}.json").read_text(encoding="utf-8"))
        if kept["key"] != marine_key(spot, days) or not 0 <= now.timestamp() - kept["fetched"] < max_hours * 3600:
            return None
        times = kept["marine"]["hourly"]["time"]
        first = (now - timedelta(days=PAST_DAYS)).strftime("%Y-%m-%dT00:00")
        last = (now + timedelta(days=days - (2 if short else 1))).strftime("%Y-%m-%dT23:00")
        if not times or times[0] > first or times[-1] < last:
            return None
        tide = kept.get("tide")
        if tide is not None and not isinstance(tide["hourly"]["time"], list):
            return None
        return kept
    except Exception:
        return None


def write_marine(cache: Path, spot: dict, days: int, now: datetime, marine: dict, tide: dict | None,
                 fetched: float | None = None) -> None:
    """Keep a spot's wave and tide blocks as they came, with what they were asked for and when."""
    cache.mkdir(parents=True, exist_ok=True)
    path = cache / f"{spot['id']}.json"
    part = path.with_suffix(".part")
    part.write_text(json.dumps({"key": marine_key(spot, days), "fetched": now.timestamp() if fetched is None else fetched,
                                "marine": marine, "tide": tide}, separators=(",", ":")), encoding="utf-8")
    part.replace(path)


def fetch_tide(spot: dict, days: int) -> dict | None:
    try:   # tide is a nice-to-have. It needs its own call: the field is empty when wave models are named
        return get_json(MARINE_URL, {
            "latitude": spot["marine"]["lat"], "longitude": spot["marine"]["lon"],
            "hourly": "sea_level_height_msl,sea_surface_temperature", "forecast_days": days,
            "past_days": PAST_DAYS, "timezone": "GMT",
        }, waits=(5,))
    except QuotaExhausted:
        raise
    except Exception:
        return None


def blend_wind(hourly: dict) -> dict[str, tuple[float, float, float]]:
    """One wind per hour from an hourly block with several models: {time: (knots, direction, gusts)}.

    The medians of speed and gusts, and the mean direction, taken as arrows so that north does not average to south."""
    names = sorted({k[len(WIND_VARS[0]):] for k in hourly if k.startswith(WIND_VARS[0])})
    out = {}
    for i, t in enumerate(hourly["time"]):
        rows = [[(hourly.get(v + n) or [None] * (i + 1))[i] for v in WIND_VARS] for n in names]
        rows = [row for row in rows if None not in row[:2]]
        if not rows:
            continue
        x = sum(math.sin(math.radians(d)) for _, d, _ in rows)
        y = sum(math.cos(math.radians(d)) for _, d, _ in rows)
        gusts = [g for _, _, g in rows if g is not None]
        out[t] = (round(statistics.median(v for v, _, _ in rows), 1), round(math.degrees(math.atan2(x, y))) % 360,
                  round(statistics.median(gusts), 1) if gusts else 0.0)
    return out


def fetch_winds(spots: list[dict], days: int) -> dict[str, dict]:
    """The wind over the water at every spot, {spot id: blend_wind()}, several spots a request.

    A spot that is missing here (its request failed) goes by the wind of its own weather request, which is the land's."""
    out: dict[str, dict] = {}
    for k in range(0, len(spots), WIND_BATCH):
        some = spots[k:k + WIND_BATCH]
        try:
            got = get_json(WEATHER_URL, {
                "latitude": ",".join(str(s["beach"]["lat"]) for s in some),
                "longitude": ",".join(str(s["beach"]["lon"]) for s in some),
                "hourly": ",".join(WIND_VARS), "models": ",".join(WIND_MODELS), "cell_selection": "sea",
                "wind_speed_unit": "kn", "forecast_days": days, "past_days": PAST_DAYS, "timezone": "GMT",
            })
        except QuotaExhausted:
            break
        except Exception as e:
            print(f"[warn] wind over the water failed for {len(some)} spots, they go by the land's: {e}", file=sys.stderr)
            continue
        got = got if isinstance(got, list) else [got]           # one place comes without the list
        if len(got) != len(some):
            print(f"[warn] wind over the water: {len(got)} answers for {len(some)} spots", file=sys.stderr)
            continue
        out.update({s["id"]: blend_wind(one["hourly"]) for s, one in zip(some, got)})
    return out


def fetch_buoys(cfg: dict, now: datetime) -> dict[str, dict]:
    """The newest wave measurement near every spot that has a buoy of `buoys` (config.json) within BUOY_KM:
    {spot id: {"km": how far off, "h": metres, "t": peak period in seconds or None, "at": epoch}}.

    A nice-to-have: nothing where the service does not answer. It is asked once a run, for all buoys together."""
    places = cfg.get("buoys") or {}
    if not places:
        return {}
    ask = {"LocatieLijst": [{"Code": code} for code in places],
           "AquoPlusWaarnemingMetadataLijst": [{"AquoMetadata": {"Compartiment": {"Code": "OW"}, "Grootheid": {"Code": what}}}
                                               for what in ("Hm0", "Tm-10")]}
    try:
        request = urllib.request.Request(BUOY_URL, json.dumps(ask).encode(), {"Content-Type": "application/json"})
        with urllib.request.urlopen(request, timeout=30) as r:
            answer = json.loads(r.read().decode("utf-8"))
        newest: dict[tuple[str, str], tuple[datetime, float]] = {}
        for series in answer.get("WaarnemingenLijst") or []:
            key = series["Locatie"]["Code"], series["AquoMetadata"]["Grootheid"]["Code"]
            for m in series["MetingenLijst"]:
                at, value = datetime.fromisoformat(m["Tijdstip"]), m["Meetwaarde"].get("Waarde_Numeriek")
                fresh = now - timedelta(hours=BUOY_HOURS) <= at <= now + timedelta(hours=2)      # (`now` is the run's whole hour)
                if value is not None and 0 < value < 3000 and fresh and (key not in newest or at > newest[key][0]):
                    newest[key] = at, value
    except (OSError, ValueError, KeyError, TypeError) as e:
        print(f"[warn] no buoys this time: {e}", file=sys.stderr)
        return {}
    out = {}
    for spot in cfg["spots"]:
        lat, lon = spot["beach"]["lat"], spot["beach"]["lon"]
        near = sorted((math.hypot((a - lat) * 111.2, (b - lon) * 111.2 * math.cos(math.radians(lat))), code)
                      for code, (a, b) in places.items() if (code, "Hm0") in newest)
        if near and near[0][0] <= BUOY_KM:
            km, code = near[0]
            at, cm = newest[code, "Hm0"]
            # the buoys give the energy period; a wind sea's peak period, which everything here is told in, is a tenth longer
            _, energy = newest.get((code, "Tm-10"), (None, None))
            out[spot["id"]] = {"km": round(km), "h": round(cm / 100, 1), "t": round(energy * 1.11, 1) if energy else None,
                               "at": int(at.timestamp())}
    return out


def sea_turns(spots: list[dict], cache: Path, days: int, now: datetime, marine_hours: float, share: float) -> set[str]:
    """The ids of the spots whose sea waits for the next run, so that no run fetches every spot's sea at once.

    A run asks for the sea of at most `share` of the spots. First come the ones that have no copy to go on
    with (none, one for other models or days, one twice `marine_hours` old); then, oldest copy first, the
    ones whose copy is `marine_hours` old or ends a day short since midnight. The rest go on with their copy."""
    must, old = 0, []
    for place, spot in enumerate(spots):
        if read_marine(cache, spot, days, now, marine_hours):
            continue
        kept = read_marine(cache, spot, days, now, 2 * marine_hours, short=True)
        if kept:
            old.append((kept["fetched"], place, spot["id"]))
        else:
            must += 1
    room = max(0, math.ceil(share * len(spots)) - must)
    return {sid for _, _, sid in sorted(old)[room:]}


def fetch_spot(spot: dict, days: int, cache: Path | None = None, now: datetime | None = None,
               marine_hours: float = 6, wait: bool = False, wind: dict | None = None, cells: dict | None = None) -> list[Hour]:
    """One spot's hours. The sea (wave models, tide, water temperature) is asked for again only when the copy
    in `cache` is `marine_hours` old: the wave models run two to four times a day. The wind and the weather
    are asked for every time. Without a cache directory everything is fetched. With `wait` the sea is another
    run's turn (see sea_turns) and the copy does until it is twice that old, even if it ends a day short. `wind` is
    the wind over the water (fetch_winds); hours it lacks keep the wind of the weather request. `cells` are the coarse wave models' points (fetch_cells)."""
    if cache and now:
        kept = read_marine(cache, spot, days, now, marine_hours * (2 if wait else 1), short=wait)
    else:
        kept = None
    if kept:
        marine, tide = kept["marine"], kept.get("tide")
        if tide is None:            # it failed last time: one more try, and the copy keeps its age
            tide = fetch_tide(spot, days)
            if tide is not None:
                write_marine(cache, spot, days, now, marine, tide, fetched=kept["fetched"])
    else:
        marine = fetch_marine(spot, days, cells)
        tide = fetch_tide(spot, days)
        if cache and now:
            write_marine(cache, spot, days, now, marine, tide)
    weather = get_json(WEATHER_URL, {
        "latitude": spot["beach"]["lat"], "longitude": spot["beach"]["lon"],
        "hourly": "wind_speed_10m,wind_direction_10m,wind_gusts_10m,weather_code,temperature_2m",
        "daily": "sunrise,sunset",
        "wind_speed_unit": "kn", "forecast_days": days, "past_days": PAST_DAYS, "timezone": "GMT",
    })
    if wind:
        hourly = weather["hourly"]
        for i, t in enumerate(hourly["time"]):
            if t in wind:
                for name, value in zip(WIND_VARS, wind[t]):
                    hourly[name][i] = value
    return merge(marine, weather, tide, spot)


def weighted_median(pairs: list[tuple[float, float]]) -> float:
    """The median of (value, weight) pairs: with equal weights the ordinary one."""
    pairs = sorted(pairs)
    half, so_far = sum(w for _, w in pairs) / 2, 0.0
    for i, (value, weight) in enumerate(pairs):
        so_far += weight
        if so_far == half:
            return (value + pairs[i + 1][0]) / 2
        if so_far > half:
            return value
    raise ValueError("no values")


def _model_suffixes(m: dict) -> list[str]:
    """Key suffixes of the wave models in an Open-Meteo hourly block ('' when only one model was requested); a model that
    is read at several points of its grid has one for each, "_gwam@0", "_gwam@1"."""
    if "wave_height" in m:
        return [""]
    order = {f"_{name}": i for i, name in enumerate(MARINE_MODELS)}
    found = [k[len("wave_height"):] for k in m if k.startswith("wave_height_")]
    return sorted(found, key=lambda sfx: (order.get(sfx.partition("@")[0], len(order)), sfx))


def _model_of(sfx: str) -> str:
    return sfx.lstrip("_").partition("@")[0]


def model_seas(marine: dict, i: int, spot: dict | None) -> list[tuple[str, float, tuple[float, float, float] | None]]:
    """What each wave model says of one hour, finest grid first: (model, height at sea, surf_of() its trains or None).

    A model read at several points of its grid is one opinion: the mean of the points by their shares. The trains of
    one point belong together, so the surf is worked out per point and the sizes are averaged; the period and the
    direction are those of the point that adds most. A point without waves (0.0 or null: land) leaves the others to it."""
    m, shares = marine["hourly"], marine.get("cells") or {}
    points: dict[str, list[tuple[float, float, tuple[float, float, float] | None]]] = {}
    for sfx in _model_suffixes(m):
        h = m["wave_height" + sfx][i]
        if not h or h <= 0 or m["wave_direction" + sfx][i] is None:
            continue
        model, _, k = sfx.lstrip("_").partition("@")
        trains = trains_of(m, sfx, i)
        points.setdefault(model, []).append((shares[model][int(k)] if k else 1.0, h, surf_of(trains, spot) if trains else None))
    out = []
    for model, at in points.items():
        height = sum(w * h for w, h, _ in at) / sum(w for w, _, _ in at)
        surfs = [(w, surf) for w, _, surf in at if surf]
        if surfs:
            _, top = max(surfs, key=lambda x: x[0] * x[1][0])
            out.append((model, height, (sum(w * surf[0] for w, surf in surfs) / sum(w for w, _ in surfs), *top[1:])))
        else:
            out.append((model, height, None))
    return out


def trains_of(m: dict, sfx: str, i: int) -> list[tuple[float, float, float]]:
    """The wave trains one model sees at one hour: (height in m, direction they come from, peak period in s).

    A sea is rarely one thing: a long swell from far away, a second one, and the wind sea the local wind is
    raising. They break differently and reach a beach differently, so they are kept apart. A model that
    publishes no trains gives the whole sea as one.
    """
    def get(key):
        col = m.get(key + sfx)
        return col[i] if col else None
    to_peak = MEAN_TO_PEAK if _model_of(sfx) in MEAN_PERIOD_MODELS else 1.0
    sea_dir = get("wave_direction")
    out = []
    for part in TRAINS:
        h, d = get(part + "_height"), get(part + "_direction")
        t = get(part + "_peak_period") or (get(part + "_period") or 0) * to_peak
        if h and h > 0 and t:
            out.append((h, sea_dir if d is None else d, t))
    if not out and all(get(part + "_height") is None for part in TRAINS):
        t = get("wave_peak_period") or get("wave_period")      # the mean period is a last resort: 20-30 % shorter
        if t:
            out.append((get("wave_height"), sea_dir, t))
    return out


def surf_of(trains: list[tuple[float, float, float]], spot: dict | None = None) -> tuple[float, float, float]:
    """Size of the surf these wave trains make at a spot, plus the period and direction of the train behind most of it.

    Per train: height at sea x the spot's exposure x swell_reach() for its direction and period x sqrt(period / ref_t).
    The last factor is the breaker height of Komar and Gaughan (1972), ~ T^0.4 H^0.8, rewritten as "the
    height at sea that breaks as big at the reference period": long-period swell breaks bigger than its
    height at sea says, short-period wind sea smaller. Breaker energies add up, hence the 1.6.
    Without a spot: nothing is sheltered (used to name the dominant train only).
    """
    prof = PROFILES[(spot or {}).get("profile", "windswell")]
    exposure = (spot or {}).get("exposure", 1.0)
    sizes = [h * exposure * (swell_reach(spot, d, t) * behind(spot, d) if spot else 1.0) * math.sqrt(t / prof["ref_t"]) for h, d, t in trains]
    top = max(range(len(trains)), key=sizes.__getitem__)
    return sum(x ** 1.6 for x in sizes) ** 0.625, trains[top][2], trains[top][1]


def tide_states(levels: list[float | None]) -> list[tuple[float, bool, float] | None]:
    """Where each hour of an hourly series of sea levels stands in the tide: (level, rising, range).

    The level is 0 at low water and 1 at high water, measured between the lowest and the highest sea level within
    TIDE_REACH hours either side, which always holds one of each; the range is the metres between the two. Rising
    is whether the next hour stands higher. None for an hour without a level, on a sea that does not move, and at
    the ends of the series, where less than a whole tide is in view.
    """
    out: list[tuple[float, bool, float] | None] = []
    for i, v in enumerate(levels):
        near = [x for x in levels[max(0, i - TIDE_REACH):i + TIDE_REACH + 1] if x is not None]
        after = levels[i + 1] if i + 1 < len(levels) else None
        before = levels[i - 1] if i else None
        if v is None or len(near) < 2 * TIDE_REACH - 1 or max(near) == min(near) or (after is None and before is None):
            out.append(None)
            continue
        lo, hi = min(near), max(near)
        rising = after > v if after is not None else v > before        # the last hour of a series looks back
        out.append((round((v - lo) / (hi - lo), 2), rising, round(hi - lo, 2)))
    return out


def merge(marine: dict, weather: dict, tide: dict | None = None, spot: dict | None = None) -> list[Hour]:
    m, w = marine["hourly"], weather["hourly"]
    levels = dict(zip(tide["hourly"]["time"], tide["hourly"].get("sea_level_height_msl") or [])) if tide else {}
    # the state of the tide comes from the whole series here: the hours below can have gaps, and the page's are thinned
    states = dict(zip(levels, tide_states(list(levels.values()))))
    water = dict(zip(tide["hourly"]["time"], tide["hourly"].get("sea_surface_temperature") or [])) if tide else {}
    wind_by_time = {t: i for i, t in enumerate(w["time"])}
    suns = [(parse_utc(a) - timedelta(minutes=30), parse_utc(b))
            for a, b in zip(weather["daily"]["sunrise"], weather["daily"]["sunset"]) if a and b]
    codes, temps = w.get("weather_code"), w.get("temperature_2m")

    hours = []
    for i, t in enumerate(m["time"]):
        j = wind_by_time.get(t)
        if j is None or None in (w["wind_speed_10m"][j], w["wind_direction_10m"][j]):
            continue
        # a model that does not cover this sea answers 0.0 instead of null (GFS-Wave in the Black Sea)
        seas = model_seas(marine, i, spot)
        surfs = [(model, surf) for model, _, surf in seas if surf]
        if not surfs:
            continue
        # each model's own surf (its trains belong together), then the median of the models
        heights = [h for _, h, _ in seas]
        size = statistics.median(surf[0] for _, surf in surfs)
        short = (spot or {}).get("profile", "windswell") == "windswell"
        period = weighted_median([(surf[1], max(1, min(PERIOD_WEIGHT.get(model, 1), len(surfs) - 1)) if short else 1)
                                  for model, surf in surfs])         # never more than all the others
        # direction from the finest model that agrees with the others on which train makes the surf
        direction = next((d for _, (_, p, d) in surfs if abs(p - period) <= 0.2 * period), surfs[0][1][2])
        ts = parse_utc(t)
        level, rising, swing = states.get(t) or (None, None, None)
        hours.append(Hour(
            time=ts, wave_h=round(statistics.median(heights), 2), wave_t=period, wave_dir=direction,
            surf_h=round(size, 2) if spot else None,
            wind_kn=w["wind_speed_10m"][j], wind_dir=w["wind_direction_10m"][j],
            gust_kn=w["wind_gusts_10m"][j] or 0.0,
            daylight=any(a <= ts <= b for a, b in suns), dark=next((b for _, b in suns if ts < b < ts + timedelta(hours=1)), None),
            wave_lo=round(min(heights), 2), wave_hi=round(max(heights), 2), n_models=len(seas),
            weather=codes[j] if codes else None, temp_c=temps[j] if temps else None, tide=levels.get(t), sst=water.get(t),
            tide_level=level, tide_rising=rising, tide_range=swing,
        ))
    return hours


# --------------------------------------------------------------------------- scoring

def near_light(light: list[bool], margin: int = 2) -> list[bool]:
    """For each hour, whether it is a lit (or lift) hour or within `margin` hours of one."""
    n = len(light)
    return [any(light[max(0, i - margin):min(n, i + margin + 1)]) for i in range(n)]


def _step(table: list[tuple[float, float]], x: float) -> float:
    return next(points for limit, points in table if x < limit)


HOME_UP_TO = 5.0    # home water and the home mountain lift a score as far as this, the calendar's line, and no further


def _home(pts: float, bias: float) -> float:
    """The points of the place's home water or home mountain. They are help for a modest day: an hour that
    comes to HOME_UP_TO by itself is a good one already and gets nothing, and a lifted hour stops there, so
    it never passes one that needed no lift. Points taken off (a negative bias) always count."""
    if bias <= 0:
        return pts + bias
    return pts if pts >= HOME_UP_TO else min(pts + bias, HOME_UP_TO)


def tide_of(hr: Hour) -> tuple[float, bool] | None:
    """(level, rising) of an hour whose tide can count; None without a tide state and where the sea hardly moves."""
    if hr.tide_level is None or hr.tide_range is None or hr.tide_range < TIDE["min_range"]:
        return None
    return hr.tide_level, bool(hr.tide_rising)


def tide_points(hr: Hour, spot: dict) -> float:
    """What the tide adds or takes at a spot that says at which tide it works; nothing anywhere else."""
    band, state = TIDE["bands"].get(spot.get("tide")), tide_of(hr)
    if not band or not state:
        return 0.0
    level, rising = state
    away = max(band[0] - level, level - band[1])        # how far outside the band, as a share of the tide
    if away > 0:
        return round(spot.get("tide_out", TIDE["outside"]) * min(1.0, away / TIDE["fade"]), 1)
    flow = spot.get("tide_flow")
    return 0.0 if flow in ("rising", "falling") and rising != (flow == "rising") else TIDE["inside"]


def curve(points: list, x: float) -> float:
    """A table read between its points; flat beyond its ends."""
    if x <= points[0][0]:
        return points[0][1]
    for (a, c), (b, d) in zip(points, points[1:]):
        if x <= b:
            return c + (d - c) * (x - a) / (b - a)
    return points[-1][1]


def with_past(hours: list[Hour]) -> None:
    """Hang on every hour the wind of the six before it: a sea that was blown over does not turn to glass at once."""
    at = {h.time: h for h in hours}
    for h in hours:
        if h.past is None:
            before = ((n, at.get(h.time - timedelta(hours=n))) for n in range(1, 7))
            h.past = [(n, x.wind_kn, x.wind_dir) for n, x in before if x]


def _wind_share(profile: str, knots: float, off: float) -> float:
    rows = WIND_LEAVES[profile]
    if profile == "windswell":
        spare = curve([(0, 1.0), (90, LIGHT_ONSHORE), (180, LIGHT_ONSHORE)], off)
        knots *= spare + (1 - spare) * curve([(10, 0.0), (20, 1.0)], knots)
    return curve([(a, curve(list(zip(WIND_KN, row)), knots)) for a, row in rows.items()], off)


def wind_leaves(hr: Hour, spot: dict) -> float:
    """The share of the waves' worth that the wind leaves: its strength with the gusts, its angle to the beach, and
    something of the wind of the hours before. More wind never leaves more."""
    profile, land = spot.get("profile", "windswell"), (spot["facing_deg"] + 180) % 360
    knots = hr.wind_kn + GUST_COUNTS * max(0.0, hr.gust_kn - 1.35 * hr.wind_kn)
    now = left = _wind_share(profile, knots, ang_diff(hr.wind_dir, land))
    for ago, was, came in hr.past or ():
        off = ang_diff(came, land)
        part = curve(SEA_REMEMBERS, ago) * curve([(45, 0.0), (100, 1.0)], off)
        left = min(left, now * (1 - part) + part * _wind_share(profile, was, off))
    return round(left, 3)


def breaking(size: float, profile: str) -> float:
    """The height of the better waves as they break, in metres (Komar and Gaughan)."""
    return 0.39 * 9.81 ** 0.2 * (PROFILES[profile]["ref_t"] * size * size) ** 0.4


def way_out(size: float, period: float, hr: Hour, spot: dict, rule: dict) -> float:
    """The share that is left because one has to get out first: what one paddles between two waves against what the next
    one takes back."""
    off = ang_diff(hr.wind_dir, (spot["facing_deg"] + 180) % 360)
    from_sea = max(0.0, -math.cos(math.radians(off))) * (hr.wind_kn + GUST_COUNTS * max(0.0, hr.gust_kn - 1.35 * hr.wind_kn))
    return curve(rule["share"], breaking(size, spot.get("profile", "windswell")) / max(period, 3.0) * (1 + rule["wind"] * from_sea))


def score_hour(hr: Hour, spot: dict) -> float:
    """0..10 for one hour at one spot: the worth of the waves, times what their period, the wind and the way out leave
    of it, then the tide and the ceilings (SCORING). It takes the numbers as rounded as the data files carry them, so the
    page and the app come to the same score from those."""
    profile = spot.get("profile", "windswell")
    rules = SCORING[profile]
    if hr.surf_h is None:      # an hour that came without its wave trains: the whole sea is one train
        hr.surf_h = round(surf_of([(hr.wave_h, hr.wave_dir, hr.wave_t)], spot)[0], 2)
    size, period = hr.surf_h, round(hr.wave_t, 1)          # what breaks at the beach
    hr = _as_written(hr)

    off = ang_diff(hr.wind_dir, (spot["facing_deg"] + 180) % 360)
    hr.wind_kind = "glassy" if hr.wind_kn < 5 else "offshore" if off <= 45 else "cross" if off <= 110 else "onshore"
    if hr.left is None:
        hr.left = wind_leaves(hr, spot)

    kind = spot.get("wave", "open")
    sizes = rules["size"].get(kind) or rules["size"]["open"]
    push = curve(rules["period"], min(period, rules["long"]) if kind in ("point", "bay") and "long" in rules else period)

    def worth(share: float) -> float:
        pts = rules["top"] * (share * push * hr.left) ** rules["power"]
        if "out" in rules:
            pts *= way_out(size, period, hr, spot, rules["out"])
        pts += tide_points(hr, spot) * min(1.0, pts / 4)          # the tide, at a spot that says at which one it works; it makes no waves
        if "short" in rules:
            pts = min(pts, curve(rules["short"], period))         # short waves are flat at the beach, whatever the chart says
        if not coast_table(spot) and ang_diff(hr.wave_dir, swell_from(spot)) > 100:
            pts = min(pts, 1.0)                 # the waves are travelling away from the beach (a coast table says so itself)
        if hr.wind_kn >= GALE["wind"] or hr.gust_kn >= GALE["gust"]:
            pts = min(pts, GALE["cap"])
        if hr.weather in THUNDER:
            pts = min(pts, THUNDER_CAP)         # lightning: nobody belongs in the water
        return round(max(0.0, min(10.0, pts)), 1)

    score, finest = worth(curve(sizes, size)), max(sizes, key=lambda p: p[1])
    hr.expert = None
    if finest[0] < size < 5:                    # bigger than most people want it: what is it to somebody who does?
        most = worth(finest[1])
        hr.expert = most if most >= 7 and score < 6.5 else None
    return score


def _as_written(hr: Hour) -> Hour:
    """The hour's wind and direction rounded the way the data files round them."""
    hr.wind_kn, hr.gust_kn, hr.wind_dir, hr.wave_dir = round(hr.wind_kn, 1), round(hr.gust_kn), round(hr.wind_dir), round(hr.wave_dir)
    return hr


def label(score: float) -> str:
    if score >= 8: return "🔥"
    if score >= 6.5: return "👍"
    return "🤏"


# --------------------------------------------------------------------------- windows

@dataclass
class Window:
    uid: str
    spot_id: str
    spot_name: str
    start: str
    end: str
    best: float
    summary: str
    description: str
    conf: str = ""


def find_windows(hours: list[Hour], spot: dict, cfg: dict, now: datetime) -> list[Window]:
    with_past(hours)
    for hr in hours:
        hr.score = score_hour(hr, spot) if hr.kept is None else hr.kept

    runs, cur = [], []
    for hr in hours:
        ok = hr.daylight and hr.score >= cfg["min_score"]
        if ok and cur and hr.time - cur[-1].time == timedelta(hours=1):
            cur.append(hr)
        elif ok:
            if cur: runs.append(cur)
            cur = [hr]
        else:
            if cur: runs.append(cur)
            cur = []
    if cur:
        runs.append(cur)

    tz = spot_zone(spot)
    local = lambda t: t.astimezone(tz)  # noqa: E731
    out = []
    for run in runs:
        if len(run) < cfg["min_window_hours"]:
            continue
        top = max(run, key=lambda x: x.score)
        start, end = run[0].time, run[-1].dark or run[-1].time + timedelta(hours=1)      # nobody is sent out after sunset
        lead_days = (start - now).total_seconds() / 86400
        short_sea = "sure_days" in spot         # its waves are made by the wind of the day, which is known later
        conf = "high" if lead_days < (1 if short_sea else 1.5) else "medium" if lead_days < (2.5 if short_sea else 3) else "low"
        spread = ""
        if top.n_models > 1 and top.wave_lo is not None:
            spread = f" {top.n_models} wave models say {top.wave_lo:.1f} to {top.wave_hi:.1f} m."
            if top.wave_hi - top.wave_lo > max(0.4, 0.5 * top.wave_h):  # models disagree: trust it less
                conf = {"high": "medium", "medium": "low"}.get(conf, conf)
        summary = (f"{label(top.score)} {spot['name']} {top.score:g}/10 · "
                   f"{top.wave_h:.1f}m {top.wave_t:.0f}s {compass(top.wave_dir)} · "
                   f"{top.wind_kn:.0f}kn {compass(top.wind_dir)}")
        lines = [f"Best {top.score:g}/10 at {local(top.time):%H:%M}. Forecast confidence: {conf}.{spread}", "",
                 "Hour (local)  score  at sea           at the beach  wind"]
        for x in run:
            lines.append(f"{local(x.time):%a %H:%M}    {x.score:>4g}   {x.wave_h:.1f}m {x.wave_t:4.1f}s "
                         f"{compass(x.wave_dir):>3}   {x.surf_h:.1f}m          {x.wind_kn:2.0f}kn (g{x.gust_kn:.0f}) "
                         f"{compass(x.wind_dir):>3} {x.wind_kind}")
        lines.append("")
        if moved := turned([x for x in run if x.time + timedelta(hours=1) > now]):
            lines.append(f"Called {moved[0]:g}/10 in the morning. The newest forecast has it at {moved[1]:g}/10.")
        if spot.get("webcam"):
            lines.append(f"Check the webcam before you go: {spot['webcam']}")
        if spot.get("notes"):
            lines.append(f"Notes: {spot['notes']}")
        lines.append(f"Generated {now:%Y-%m-%d %H:%M} UTC from Open-Meteo.")
        uid_src = f"{spot['id']}-{start:%Y%m%dT%H}"
        out.append(Window(
            uid=hashlib.sha1(uid_src.encode()).hexdigest()[:16] + "@surf-windows",
            spot_id=spot["id"], spot_name=spot["name"],
            start=start.isoformat(), end=end.isoformat(), best=top.score,
            summary=summary, description="\n".join(lines), conf=conf,
        ))
    return out


def conditions(w: Window) -> str:
    """The wave and wind part of a window summary, e.g. '1.3m 8s NW, 6kn ESE'."""
    return ", ".join(p.strip() for p in w.summary.split("·")[1:])


# --------------------------------------------------------------------------- output

def ics_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")


def ics_fold(line: str) -> str:
    """Fold lines to 75 octets as RFC 5545 requires."""
    raw = line.encode()
    if len(raw) <= 75:
        return line
    parts, chunk = [], b""
    for ch in line:
        b = ch.encode()
        if len(chunk) + len(b) > (75 if not parts else 74):
            parts.append(chunk.decode())
            chunk = b""
        chunk += b
    parts.append(chunk.decode())
    return "\r\n ".join(parts)


def ics_dt(iso: str) -> str:
    return datetime.fromisoformat(iso).astimezone(UTC).strftime("%Y%m%dT%H%M%SZ")


def alarm_at(start: str, tz, at: str | None) -> datetime | None:
    """When a window's reminder goes off: at `at` ("06:00") on its day by the place's own clock, and an hour
    before it starts when that leaves less than an hour. None when `calendar_alarm` is switched off."""
    if not at:
        return None
    begin = datetime.fromisoformat(start).astimezone(tz)
    hour, minute = (int(x) for x in at.split(":"))
    wake = begin.replace(hour=hour, minute=minute, second=0, microsecond=0)
    return min(wake, begin - timedelta(hours=1)).astimezone(UTC)


def cal_scores(cfg: dict) -> list[float]:
    """The scores a calendar can be subscribed from: `min_score`, then the stricter `calendar_scores`."""
    return [cfg["min_score"]] + sorted({n for n in cfg.get("calendar_scores", []) if n > cfg["min_score"]})


def calendar_end(item: dict, cfg: dict, now: datetime) -> str:
    """Windows that start before this go into a place's calendar feeds: `calendar_days` from now, or fewer where the
    coast's forecast is worth less that far ahead (`sure_days`)."""
    days = cfg.get("calendar_days", cfg["forecast_days"])
    return (now + timedelta(days=min(days, item.get("sure_days", days)))).isoformat()


def put(path: Path, text: str, encoding: str = "utf-8", newline: str | None = None) -> None:
    """Writes a file beside the old one and then puts it in its place: a full disk or a power cut halfway leaves the old
    one whole, which the next run starts from."""
    part = path.with_name(path.name + ".part")
    part.write_text(text, encoding=encoding, newline=newline)
    part.replace(path)


def write_strict_feeds(cal: Path, item: dict, hours: list, find, cfg: dict, now: datetime, name: str, site: str) -> None:
    """docs/cal/<score>/<id>.ics: the same calendar with only the stretches that score <score> or more.

    A window of 5 and up can hold a shorter one of 7 and up, so each feed has its own events and UIDs."""
    horizon = calendar_end(item, cfg, now)
    for n in cal_scores(cfg)[1:]:
        ws = [replace(w, uid=f"from{n:g}-{w.uid}") for w in find(hours, item, dict(cfg, min_score=n), now)
              if w.start < horizon and w.end > now.isoformat()]
        (cal / f"{n:g}").mkdir(parents=True, exist_ok=True)
        put(cal / f"{n:g}" / f"{item['id']}.ics", to_ics(ws, now, f"{name} ({n:g}/10 and up)", item.get("tz", "Europe/Amsterdam"), site,
                   cfg.get("calendar_alarm")),
            encoding="utf-8", newline="")


def to_ics(windows: list[Window], now: datetime, name: str = "Fish Forecast",
           tz: str = "Europe/Amsterdam", site: str = "", alarm: str | None = None,
           zones: dict[str, str] | None = None) -> str:
    """site: the forecast page; each event links to its spot there (in the notes, which Google shows, and as URL).

    alarm: `calendar_alarm`, the hour of the morning a reminder is set for in every event, so the calendar itself
    tells its reader on the day of a window. It is written as a moment in UTC: a time before the start would be
    the middle of the night for a window at first light. zones: the time zone per place, for a feed with places
    in more than one (surf.ics); the others are in `tz`."""
    stamp = now.strftime("%Y%m%dT%H%M%SZ")
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//TutubanaS//surf-windows//EN",
             "CALSCALE:GREGORIAN", "METHOD:PUBLISH", f"X-WR-CALNAME:{ics_escape(name)}",
             f"X-WR-TIMEZONE:{tz}", "REFRESH-INTERVAL;VALUE=DURATION:PT6H",
             "X-PUBLISHED-TTL:PT6H"]
    for w in sorted(windows, key=lambda x: x.start):
        link = f"{site}#spot={w.spot_id}" if site else ""
        desc = w.description + (f"\n\nFull forecast: {link}" if link else "")
        lines += ["BEGIN:VEVENT", f"UID:{w.uid}", f"DTSTAMP:{stamp}",
                  f"DTSTART:{ics_dt(w.start)}", f"DTEND:{ics_dt(w.end)}",
                  f"SUMMARY:{ics_escape(w.summary)}",
                  f"DESCRIPTION:{ics_escape(desc)}",
                  *([f"URL:{link}"] if link else []),
                  f"LOCATION:{ics_escape(w.spot_name)}",
                  "TRANSP:TRANSPARENT"]
        ring = alarm_at(w.start, zone((zones or {}).get(w.spot_id, tz)), alarm)
        if ring:
            lines += ["BEGIN:VALARM", "ACTION:DISPLAY", f"DESCRIPTION:{ics_escape(w.summary)}",
                      f"TRIGGER;VALUE=DATE-TIME:{ring:%Y%m%dT%H%M%SZ}", "END:VALARM"]
        lines.append("END:VEVENT")
    lines.append("END:VCALENDAR")
    return "\r\n".join(ics_fold(l) for l in lines) + "\r\n"


def to_markdown(spot_hours: dict[str, tuple[dict, list[Hour]]], windows: list[Window],
                now: datetime, total_spots: int) -> str:
    """Plain-text forecast for the calendar spots only; the page covers the rest."""
    zones = {sid: spot_zone(spot) for sid, (spot, _) in spot_hours.items()}
    md = ["# Fish Forecast", "", f"_Updated {now:%Y-%m-%d %H:%M} UTC. Calendar spots only; "
          f"the forecast page has all {total_spots}._", ""]
    upcoming = [w for w in windows if datetime.fromisoformat(w.end) > now]
    md += ["## Upcoming windows", ""]
    if upcoming:
        md += ["| When (local) | Spot | Best | Conditions |", "|---|---|---|---|"]
        for w in sorted(upcoming, key=lambda x: x.start):
            tz = zones.get(w.spot_id, zone("Europe/Amsterdam"))
            s, e = (datetime.fromisoformat(x).astimezone(tz) for x in (w.start, w.end))
            cond = w.summary.split("·", 1)[1].strip()
            md.append(f"| {s:%a %d %b %H:%M}–{e:%H:%M} | {w.spot_name} | {w.best:g}/10 | {cond} |")
    else:
        md.append("Nothing surfable in the forecast. Go swimming.")
    md += ["", "## Daily best score (daylight hours)", ""]
    for sid, (spot, hours) in spot_hours.items():
        days: dict[str, Hour] = {}
        for h in hours:
            if not h.daylight:
                continue
            k = h.time.astimezone(zones[sid]).strftime("%a %d %b")
            if k not in days or h.score > days[k].score:
                days[k] = h
        md += [f"**{spot['name']}**", "", "| Day | Best | At | Waves | Wind |", "|---|---|---|---|---|"]
        for k, h in days.items():
            md.append(f"| {k} | {h.score:g} | {h.time.astimezone(zones[sid]):%H:%M} | "
                      f"{h.wave_h:.1f}m {h.wave_t:.0f}s {compass(h.wave_dir)} | "
                      f"{h.wind_kn:.0f}kn {compass(h.wind_dir)} ({h.wind_kind}) |")
        md.append("")
    return "\n".join(md)


def to_data(cfg: dict, spot_hours: dict[str, tuple[dict, list[Hour]]],
            by_spot: dict[str, list[Window]], now: datetime, previous: dict[str, dict] | None = None,
            buoys: dict[str, dict] | None = None) -> str:
    """docs/data.js: everything the page needs, as one script that sets window.SURF.

    A script rather than JSON so the page also works when opened straight from disk.
    """
    kinds = {"offshore": "o", "onshore": "n", "cross": "c", "glassy": "g"}
    epoch = lambda iso: int(datetime.fromisoformat(iso).timestamp())  # noqa: E731
    spots = []
    for sid, (spot, all_hours) in spot_hours.items():
        # Every hour for the first days. After that, every hour from two hours before first light to two after
        # dark (the hours someone is on the way, in the water or packing up), and the night as one hour per
        # 3-hour block. A block keeps its best daylight hour, so a day's best score matches its windows.
        t0 = all_hours[0].time
        today = now.replace(hour=0, minute=0, second=0, microsecond=0)
        fine_from = today - timedelta(days=3)       # the past days are hourly too: the server keeps each day once it has ended
        fine_to = today + timedelta(days=cfg.get("hourly_days", cfg["forecast_days"]))
        near = near_light([h.daylight for h in all_hours])
        blocks: dict = {}
        for i, h in enumerate(all_hours):
            key = h.time if fine_from <= h.time < fine_to or near[i] else (h.time.date(), h.time.hour // 3)
            best = blocks.get(key)
            if best is None or (h.daylight, h.score) > (best.daylight, best.score):
                blocks[key] = h
        hours = sorted(blocks.values(), key=lambda h: h.time)
        offsets = [int((h.time - t0).total_seconds() // 3600) for h in hours]
        d = {
            "id": sid, "name": spot["name"], "country": spot.get("country", ""), "region": spot.get("region", ""),
            "tz": spot.get("tz", "Europe/Amsterdam"), "facing": spot["facing_deg"], "from": swell_from(spot),
            "lat": spot["beach"]["lat"], "lon": spot["beach"]["lon"],
            "mlat": spot["marine"]["lat"], "mlon": spot["marine"]["lon"],
            "good": good_arc(spot), "blocked": spot.get("blocked_swell_dir"),
            "profile": spot.get("profile", "windswell"), "exposure": spot.get("exposure", 1),
            "bias_why": spot.get("bias_why") or None,        # what this coast is judged by, in a sentence
            "wave": spot.get("wave"),                        # the kind of wave, which says how big is too big: heavy, point or bay
            "rt": coast_table(spot),                         # reach by direction, when it comes from the coastline
            # the same by period, over the real sea floor, in hundredths: what the sizes ("sf") are made with
            "rts": reach_for_page(spot),
            "webcam": spot.get("webcam"), "notes": spot.get("notes"),
            "cam": spot.get("cam"),                          # a player that may be shown inside the page
            "tide_pref": spot.get("tide") if spot.get("tide") in TIDE["bands"] else None,    # the tide it works at, if it says
            "tide_flow": spot.get("tide_flow") if spot.get("tide") in TIDE["bands"] else None,
            "tide_out": spot.get("tide_out") if spot.get("tide") in TIDE["bands"] else None,         # what the wrong one costs here, where that is not the table's
            "dark": [int(h.dark.timestamp()) for h in all_hours if h.dark],      # the sunsets, for the windows the page finds itself
            "buoy": {k: v for k, v in (buoys or {}).get(sid, {}).items() if v is not None} or None,     # the last measurement near it
            "live": live_block(all_hours),                   # today's hours by the newest forecast, beside what was called in the morning
            "sure": spot.get("sure_days"),                   # days ahead this coast's forecast is worth planning by, where that is said
            "at": int(now.timestamp()),                      # the run that fetched this; the next run starts with the oldest
            "t0": int(t0.timestamp()), "t": None if offsets == list(range(len(hours))) else offsets,
            "score": [h.score for h in hours],
            "sf": [h.surf_h for h in hours],                 # size of the surf at the beach
            "wh": [round(h.wave_h, 2) for h in hours], "wt": [round(h.wave_t, 1) for h in hours],
            "wd": [round(h.wave_dir) for h in hours],
            "ws": [round(h.wind_kn, 1) for h in hours],      # one decimal: the page's own scoring has thresholds at whole knots
            "wg": [round(h.gust_kn) for h in hours],
            "wdir": [round(h.wind_dir) for h in hours],
            "kind": "".join(kinds.get(h.wind_kind, "c") for h in hours),
            "day": "".join("1" if h.daylight else "0" for h in hours),
            "windows": [{"s": epoch(w.start), "e": epoch(w.end), "best": w.best, "cond": conditions(w),
                         "conf": w.conf} for w in by_spot.get(sid, [])],
        }
        d["wl"] = [1.0 if h.left is None else h.left for h in hours]          # the share of the waves the wind leaves
        if any(h.expert is not None for h in hours):
            d["xs"] = [h.expert for h in hours]                                # what too big an hour is to somebody who wants it so
        if any(h.n_models > 1 for h in hours):
            d["lo"] = [round(h.wave_lo if h.wave_lo is not None else h.wave_h, 2) for h in hours]
            d["hi"] = [round(h.wave_hi if h.wave_hi is not None else h.wave_h, 2) for h in hours]
        if any(h.weather is not None for h in hours):
            d["wc"] = [-1 if h.weather is None else int(h.weather) for h in hours]
            d["tc"] = [None if h.temp_c is None else round(h.temp_c) for h in hours]
        if any(h.tide is not None for h in hours):
            d["tide"] = [None if h.tide is None else round(h.tide, 2) for h in hours]
        # Where each hour stands in the tide (0 low water, 1 high water) and which way it runs. The page and the app
        # score with these and cannot work them out themselves: their hours are thinned. Unknown (null, "-") also
        # where the sea hardly moves, so nobody else has to ask for the range.
        states = [tide_of(h) for h in hours]
        if any(states):
            d["tl"] = [None if st is None else st[0] for st in states]
            d["tf"] = "".join("-" if st is None else "r" if st[1] else "f" for st in states)
        if any(h.sst is not None for h in hours):
            d["sst"] = [None if h.sst is None else round(h.sst, 1) for h in hours]
        spots.append({k: v for k, v in d.items() if v is not None})
    # a spot that could not be fetched this time stays on the page with what we had, in the configured order
    fresh = {d["id"]: d for d in spots}
    wanted = [s["id"] for s in cfg["spots"] if s.get("enabled", True)]
    spots = [fresh.get(sid) or (previous or {}).get(sid) for sid in wanted]
    spots = [d for d in spots if d]
    data = {
        "generated": int(now.timestamp()), "min_score": cfg["min_score"], "forecast_days": cfg["forecast_days"],
        "min_window_hours": cfg["min_window_hours"], "past_days": cfg.get("past_days", 0),
        "defaults": cfg.get("calendar_spots") or [], "feed_base": cfg.get("feed_base", ""),
        "cal_scores": cal_scores(cfg), "cal_days": cfg.get("calendar_days"), "lock": cfg.get("lock_hour", LOCK_HOUR),
        "cal_alarm": cfg.get("calendar_alarm") or None,      # when the events' reminder goes off; the pop-up says so
        "countries": COUNTRIES,
        # the whole scoring table goes to the page: it scores a single wave model itself when the reader picks one
        "profiles": {name: {k: p.get(k) for k in ("flat", "mild", "best", "too_big", "chop_t", "chop_h", "swell_t", "ref_t")}
                     for name, p in PROFILES.items()},
        # how to read a model's wave trains, for the same reason (see trains_of)
        "trains": {"mean_models": sorted(MEAN_PERIOD_MODELS), "to_peak": MEAN_TO_PEAK},
        # and the rules that are not about the waves: the thunderstorm ceiling and the tide table
        "rules": {"thunder": sorted(THUNDER), "thunder_cap": THUNDER_CAP, "tide": TIDE, "scoring": SCORING, "gale": GALE,
                  "gusts": GUST_COUNTS},
        "spots": spots,
    }
    return "window.SURF=" + json.dumps(data, ensure_ascii=False, separators=(",", ":")) + ";\n"


# --------------------------------------------------------------------------- ski and snowboard

SKI_COUNTRIES = {"TR": "Türkiye", "AT": "Austria", "CH": "Switzerland", "FR": "France", "IT": "Italy", "DE": "Germany",
                 "RO": "Romania", "BG": "Bulgaria"}
SKI_VARS = ["temperature_2m", "apparent_temperature", "precipitation", "weather_code", "cloud_cover", "visibility",
            "wind_speed_10m", "wind_gusts_10m", "wind_direction_10m", "snow_depth", "freezing_level_height"]
LIFTS = (9, 16)          # local hours the lifts usually run, 09:00 to 16:00; a resort can set its own "lifts"
SNOW_CODES = {71, 73, 75, 77, 85, 86}
# Scoring for one hour on the mountain. Step tables are (upper limit, points), like PROFILES; the page reads them.
SKI = {
    "base": [(10, 0.0), (30, 0.5), (60, 1.0), (120, 1.5), (INF, 2.0)],           # snow on the ground, cm
    "fresh": [(2, 0.0), (5, 0.5), (10, 1.5), (20, 2.5), (35, 3.5), (INF, 4.0)],   # new snow in the last 24 h, cm
    "wind": [(15, 1.5), (30, 0.75), (45, -1.0), (INF, -2.5)],                    # mean wind, km/h
    "sky": {"clear": 2.0, "partly": 1.0, "overcast": 0.0, "snow": 0.0, "fog": -1.5},
    "thin": 10,          # cm on the ground below which the model sees hardly any snow
    "powder": 10,        # cm of new snow that makes it a powder day
    "gust_hold": 70,     # km/h gusts: the upper lifts usually stop
    "gust_stop": 90,     # km/h gusts: most lifts stop
    "fog_vis": 1000,     # m: flat light, you cannot see the bumps
}
KIND_CHARS = {"rain": "r", "storm": "w", "thin": "t", "powder": "p", "snow": "s", "fog": "f",
              "clear": "c", "partly": "h", "overcast": "o"}


def snow_share(t: float) -> float:
    """Share of the precipitation that falls as snow at t °C: all of it at or below 0.5, none from 2.5 up."""
    return 1.0 if t <= 0.5 else 0.0 if t >= 2.5 else (2.5 - t) / 2.0


def snow_ratio(t: float) -> float:
    """Centimetres of snow per millimetre of water: cold snow is fluffier. On the low side, so a storm is not oversold."""
    return 1.0 if t <= -5 else 0.8


SEAM_CM = 3      # in one hour the snow on the ground does not grow or shrink by more than this beyond what fell


@dataclass
class SkiHour:
    time: datetime
    temp_c: float            # at the resort's forecast elevation ("elev")
    feels_c: float
    snow_cm: float           # new snow this hour at that elevation
    rain_mm: float           # the part of the precipitation that falls as rain there
    fresh_cm: float          # new snow over the 24 hours up to and including this hour
    depth_cm: float | None   # snow on the ground, estimated: see merge_ski(). Not the resort's own report
    wind_kmh: float
    gust_kmh: float
    wind_dir: float
    lifts: bool              # inside the lift hours and in daylight
    weather: int | None = None
    cloud: float | None = None
    vis_m: float | None = None
    freezing_m: float | None = None
    score: float = 0.0
    kind: str = ""
    kept: float | None = None    # as in Hour, like the two after it
    live: float | None = None
    why: str = ""


def fetch_resort(resort: dict, days: int) -> list[SkiHour]:
    weather = get_json(WEATHER_URL, {
        "latitude": resort["lat"], "longitude": resort["lon"], "elevation": resort["elev"],
        "hourly": ",".join(SKI_VARS), "daily": "sunrise,sunset",
        "forecast_days": days, "past_days": PAST_DAYS, "timezone": "GMT",
    })
    return merge_ski(weather, resort)


def merge_ski(weather: dict, resort: dict) -> list[SkiHour]:
    """One SkiHour per hour with data. Open-Meteo scales the temperature to the resort's elevation; whether the
    precipitation falls as snow or rain is worked out here from that temperature, because the model's own split
    is for its smoothed terrain, which sits hundreds of metres below a ski area. For the same reason the model's
    snow depth is too low up there: the depth used is the larger of it and the snow that fell at the resort's
    elevation over the last week, settled to 60 %.

    The forecast is one weather model after another, the finest first, and each has its own idea of the snow on the ground:
    at Zermatt 105 cm became 243 within four hours of the eighth day (26 December 2026), without a flake. So where the depth
    of a day to come moves by more than SEAM_CM an hour beyond what fell, the level stays and only the later model's changes
    count. Up to tomorrow it is one model, and its jumps, at six in the morning, are what was measured: they stay."""
    H = weather["hourly"]
    get = lambda k, i: (H.get(k) or [None] * len(H["time"]))[i]  # noqa: E731
    tz = spot_zone(resort)
    lo, hi = resort.get("lifts", LIFTS)
    sun = {}
    daily = weather.get("daily") or {}
    for rise, sset in zip(daily.get("sunrise", []), daily.get("sunset", [])):
        sun[rise[:10]] = (parse_utc(rise), parse_utc(sset))
    hours: list[SkiHour] = []
    recent: list[tuple[datetime, float]] = []
    ahead = f"{parse_utc(H['time'][0]) + timedelta(days=PAST_DAYS + 1):%Y-%m-%dT%H:%M}" if H["time"] else ""        # tomorrow
    before, shift, fallen = None, 0.0, 0.0        # the model's depth last seen, what its successor is off by, the snow since (cm)
    for i, ts in enumerate(H["time"]):
        t, p, w = get("temperature_2m", i), get("precipitation", i), get("wind_speed_10m", i)
        if t is None or p is None or w is None:
            continue
        when = parse_utc(ts)
        share = snow_share(t)
        snow = p * share * snow_ratio(t)
        recent = [(x, s) for x, s in recent if when - x < timedelta(days=7)] + [(when, snow)]
        local = when.astimezone(tz)
        rise, sset = sun.get(ts[:10], (None, None))
        light = rise is None or (rise - timedelta(minutes=30) <= when and when + timedelta(minutes=30) <= sset)
        depth = get("snow_depth", i)
        fallen += snow
        if depth is not None:
            depth *= 100
            if before is not None and ts >= ahead and not -SEAM_CM <= depth - before <= SEAM_CM + 1.5 * fallen:
                shift -= depth - before
            before, fallen = depth, 0.0
            depth = max(0.0, depth + shift)
        feels = get("apparent_temperature", i)
        gust = get("wind_gusts_10m", i)
        hours.append(SkiHour(
            time=when, temp_c=t, feels_c=t if feels is None else feels,
            snow_cm=round(snow, 2), rain_mm=round(p * (1 - share), 2),
            fresh_cm=round(sum(s for x, s in recent if when - x < timedelta(hours=24)), 1),
            depth_cm=None if depth is None else round(max(depth, 0.6 * sum(s for _, s in recent))), wind_kmh=w,
            gust_kmh=w if gust is None else gust, wind_dir=get("wind_direction_10m", i) or 0,
            lifts=lo <= local.hour < hi and light, weather=get("weather_code", i), cloud=get("cloud_cover", i),
            vis_m=get("visibility", i), freezing_m=get("freezing_level_height", i),
        ))
    return hours


def sky_of(h: SkiHour) -> str:
    """'snow' while it is snowing, else 'fog' in poor visibility, else clear, partly or overcast."""
    if h.snow_cm >= 0.3 or (h.weather in SNOW_CODES and h.rain_mm < 0.2):
        return "snow"
    if h.weather in (45, 48) or (h.vis_m is not None and h.vis_m < SKI["fog_vis"]):
        return "fog"
    cloud = h.cloud if h.cloud is not None else {0: 0, 1: 20, 2: 50}.get(h.weather, 90)
    return "clear" if cloud < 30 else "partly" if cloud < 70 else "overcast"


def score_ski(h: SkiHour, resort: dict | None = None) -> float:
    """0-10 for one hour on the mountain: snow on the ground, new snow, sky, wind and temperature, the points of
    the home mountain (the resort's `bias`), then the vetoes, which stay where they are for every mountain."""
    sky = sky_of(h)
    thin = h.depth_cm is not None and h.depth_cm < SKI["thin"]
    pts = 1.0 if h.depth_cm is None else _step(SKI["base"], h.depth_cm)
    pts += _step(SKI["fresh"], h.fresh_cm)
    pts += SKI["sky"][sky]
    pts += _step(SKI["wind"], h.wind_kmh)
    t = h.temp_c
    if h.feels_c < -25:
        pts -= 1.5                              # bitter: faces and fingers freeze on the lift
    elif -12 <= t < -2:
        pts += 1.0                              # cold enough to keep the snow dry
    elif -2 <= t < 3:
        pts += 0.5                              # soft
    elif t >= 8:
        pts -= 1.0                              # slush
    pts = _home(pts, (resort or {}).get("bias", 0.0))      # home mountain: a small range is judged by what it gets
    if thin:
        pts = min(pts, 3.5)                     # the model sees hardly any snow: only machine-made runs, if that
    if h.rain_mm >= 1.0:
        pts = min(pts, 1.5)
    elif h.rain_mm >= 0.2:
        pts = min(pts, 3.0)                     # rain on the snow
    if h.gust_kmh >= SKI["gust_stop"]:
        pts = min(pts, 1.0)
    elif h.gust_kmh >= SKI["gust_hold"]:
        pts = min(pts, 3.0)                     # the upper lifts are on hold
    if h.weather in THUNDER:
        pts = min(pts, THUNDER_CAP)             # lightning: the lifts stop
    h.kind = ("rain" if h.rain_mm >= 0.2 else "storm" if h.gust_kmh >= SKI["gust_hold"] or h.wind_kmh >= 45
              else "thin" if thin else "powder" if h.fresh_cm >= SKI["powder"] and sky != "fog" else sky)
    return round(max(0.0, min(10.0, pts)), 1)


SKY_WORDS = {"clear": "sunny", "partly": "partly sunny", "overcast": "cloudy", "snow": "snowing", "fog": "foggy"}


def ski_conditions(h: SkiHour) -> str:
    """The short part of a ski summary, e.g. '25 cm new snow · sunny · -6°C'."""
    snow = (f"{h.fresh_cm:.0f} cm new snow" if h.fresh_cm >= 2
            else f"{h.depth_cm:.0f} cm of snow" if h.depth_cm is not None else "no new snow")
    return f"{snow} · {SKY_WORDS[sky_of(h)]} · {h.temp_c:.0f}°C"


def find_ski_windows(hours: list[SkiHour], resort: dict, cfg: dict, now: datetime) -> list[Window]:
    for h in hours:
        h.score = score_ski(h, resort) if h.kept is None else h.kept
    runs, cur = [], []
    for h in hours:
        ok = h.lifts and h.score >= cfg["min_score"]
        if ok and cur and h.time - cur[-1].time == timedelta(hours=1):
            cur.append(h)
        else:
            if cur:
                runs.append(cur)
            cur = [h] if ok else []
    if cur:
        runs.append(cur)
    tz = spot_zone(resort)
    out = []
    for run in runs:
        if len(run) < cfg["min_window_hours"]:
            continue
        top = max(run, key=lambda x: x.score)
        start, end = run[0].time, run[-1].time + timedelta(hours=1)
        lead = (start - now).total_seconds() / 86400
        conf = "high" if lead < 1.5 else "medium" if lead < 3 else "low"
        lines = [f"Best {top.score:g}/10 at {top.time.astimezone(tz):%H:%M}. Forecast confidence: {conf}.", "",
                 "Hour (local)  score  new snow  sky           temp   wind"]
        for x in run:
            lines.append(f"{x.time.astimezone(tz):%a %H:%M}    {x.score:>4g}   {x.fresh_cm:4.0f} cm   "
                         f"{SKY_WORDS[sky_of(x)]:<12}  {x.temp_c:4.0f}°C  {x.wind_kmh:3.0f} km/h (g{x.gust_kmh:.0f})")
        if moved := turned([x for x in run if x.time + timedelta(hours=1) > now]):
            lines += ["", f"Called {moved[0]:g}/10 in the morning. The newest forecast has it at {moved[1]:g}/10."]
        lines += ["", f"Weather at {resort['elev']} m. Snow depth and new snow are the weather model's numbers, "
                  "not the resort's own snow report."]
        if resort.get("notes"):
            lines.append(f"Notes: {resort['notes']}")
        lines.append(f"Generated {now:%Y-%m-%d %H:%M} UTC from Open-Meteo.")
        out.append(Window(
            uid=hashlib.sha1(f"{resort['id']}-{start:%Y%m%dT%H}".encode()).hexdigest()[:16] + "@surf-windows",
            spot_id=resort["id"], spot_name=resort["name"], start=start.isoformat(), end=end.isoformat(),
            best=top.score, summary=f"{label(top.score)} {resort['name']} {top.score:g}/10 · {ski_conditions(top)}",
            description="\n".join(lines), conf=conf,
        ))
    return out


def to_ski_data(cfg: dict, resort_hours: dict[str, tuple[dict, list[SkiHour]]], by_resort: dict[str, list[Window]],
                now: datetime, previous: dict[str, dict] | None = None) -> str:
    """docs/ski.js, the ski side of the page: window.SKI, shaped like window.SURF where it can be."""
    epoch = lambda iso: int(datetime.fromisoformat(iso).timestamp())  # noqa: E731
    today = now.replace(hour=0, minute=0, second=0, microsecond=0)
    fine_from, fine_to = today - timedelta(days=3), today + timedelta(days=cfg.get("hourly_days", cfg["forecast_days"]))
    out = []
    for rid, (r, all_hours) in resort_hours.items():
        # like the surf data: hourly near today and around the lift hours, the rest as 3-hour blocks. Snow and rain are
        # amounts, so a block carries the sum of its hours
        near = near_light([h.lifts for h in all_hours])
        blocks: dict = {}
        for i, h in enumerate(all_hours):
            key = h.time if fine_from <= h.time < fine_to or near[i] else (h.time.date(), h.time.hour // 3)
            blocks.setdefault(key, []).append(h)
        hours, snow, rain = [], [], []
        for key in sorted(blocks, key=lambda k: blocks[k][0].time):
            group = blocks[key]
            hours.append(max(group, key=lambda h: (h.lifts, h.score)))
            snow.append(sum(h.snow_cm for h in group))
            rain.append(sum(h.rain_mm for h in group))
        t0 = all_hours[0].time
        offsets = [int((h.time - t0).total_seconds() // 3600) for h in hours]
        d = {
            "id": rid, "name": r["name"], "country": r["country"], "region": r.get("region", ""), "tz": r["tz"],
            "bias": r.get("bias", 0), "bias_why": r.get("bias_why") or None,     # home mountain, and why
            "lat": r["lat"], "lon": r["lon"], "base": r["base"], "top": r["top"], "elev": r["elev"],
            "notes": r.get("notes"), "webcam": r.get("webcam"), "cam": r.get("cam"),
            "avalanche": r.get("avalanche"),                 # the region's official avalanche bulletin, where there is one
            "at": int(now.timestamp()), "live": live_block(all_hours),
            "t0": int(t0.timestamp()), "t": None if offsets == list(range(len(hours))) else offsets,
            "score": [h.score for h in hours],
            "sf": [round(x, 1) for x in snow], "rn": [round(x, 1) for x in rain],
            "fr": [round(h.fresh_cm) for h in hours],
            "sd": [None if h.depth_cm is None else round(h.depth_cm) for h in hours],
            "tc": [round(h.temp_c, 1) for h in hours], "ta": [round(h.feels_c) for h in hours],
            "ws": [round(h.wind_kmh) for h in hours], "wg": [round(h.gust_kmh) for h in hours],
            "wdir": [round(h.wind_dir) for h in hours],
            "wc": [-1 if h.weather is None else int(h.weather) for h in hours],
            "cc": [None if h.cloud is None else round(h.cloud) for h in hours],
            "vis": [None if h.vis_m is None else round(min(h.vis_m, 50000) / 1000, 1) for h in hours],
            "fl": [None if h.freezing_m is None else int(round(h.freezing_m, -1)) for h in hours],
            "kind": "".join(KIND_CHARS.get(h.kind, "o") for h in hours),
            "day": "".join("1" if h.lifts else "0" for h in hours),
            "windows": [{"s": epoch(w.start), "e": epoch(w.end), "best": w.best, "cond": conditions(w), "conf": w.conf}
                        for w in by_resort.get(rid, [])],
        }
        out.append({k: v for k, v in d.items() if v is not None})
    fresh = {d["id"]: d for d in out}
    wanted = [r["id"] for r in cfg.get("resorts", []) if r.get("enabled", True)]
    out = [d for d in (fresh.get(rid) or (previous or {}).get(rid) for rid in wanted) if d]
    rules = {k: ([[None if lim == INF else lim, pts] for lim, pts in v] if isinstance(v, list) else v)
             for k, v in SKI.items()}
    rules.update(thunder=sorted(THUNDER), thunder_cap=THUNDER_CAP)
    data = {
        "generated": int(now.timestamp()), "min_score": cfg["min_score"], "forecast_days": cfg["forecast_days"],
        "min_window_hours": cfg["min_window_hours"], "past_days": cfg.get("past_days", 0),
        "defaults": [], "feed_base": cfg.get("feed_base", ""), "countries": SKI_COUNTRIES,
        "cal_scores": cal_scores(cfg), "cal_days": cfg.get("calendar_days"), "home_up_to": HOME_UP_TO, "lock": cfg.get("lock_hour", LOCK_HOUR), "cal_alarm": cfg.get("calendar_alarm") or None,
        "lifts": list(LIFTS), "rules": rules, "spots": out,
    }
    return "window.SKI=" + json.dumps(data, ensure_ascii=False, separators=(",", ":")) + ";\n"


def _read_previous(path: Path, prefix: str) -> dict[str, dict]:
    """The spots of an earlier data file, by id; empty when there is none or it cannot be read."""
    try:
        text = path.read_text(encoding="utf-8")
        return {d["id"]: d for d in json.loads(text[len(prefix):].rstrip().rstrip(";"))["spots"]}
    except Exception:
        return {}


# What an hour that is over keeps, as (field of the hour, list in the data file)
KEPT_SURF = [("kept", "score"), ("surf_h", "sf"), ("wave_h", "wh"), ("wave_t", "wt"), ("wave_dir", "wd"), ("wind_kn", "ws"),
             ("gust_kn", "wg"), ("wind_dir", "wdir"), ("wave_lo", "lo"), ("wave_hi", "hi"), ("weather", "wc"), ("temp_c", "tc"),
             ("tide", "tide"), ("sst", "sst"), ("left", "wl"), ("expert", "xs")]
KEPT_SKI = [("kept", "score"), ("snow_cm", "sf"), ("rain_mm", "rn"), ("fresh_cm", "fr"), ("depth_cm", "sd"), ("temp_c", "tc"),
            ("feels_c", "ta"), ("wind_kmh", "ws"), ("gust_kmh", "wg"), ("wind_dir", "wdir"), ("weather", "wc"), ("cloud", "cc"),
            ("freezing_m", "fl")]


LOCK_HOUR = 6            # by the place's own clock: what is said at that hour stands for the day ("lock_hour" in config.json)
TURN = 1.0               # points from which the newest forecast is told beside the morning's
# What can move an hour's score since the morning, and the numbers of the hour behind it (see what_moved)
WHY_SURF = {"waves": ("surf_h", "wave_h", "wave_lo", "wave_hi"), "period": ("wave_t",), "swell": ("wave_dir",),
            "wind": ("wind_kn", "gust_kn", "wind_dir", "left"), "thunder": ("weather",)}
WHY_SKI = {"snow": ("fresh_cm", "depth_cm", "snow_cm"), "wind": ("wind_kmh", "gust_kmh"), "rain": ("rain_mm", "temp_c", "feels_c"),
           "sky": ("cloud", "vis_m", "weather")}


def called_until(tz, now: datetime, lock: int = LOCK_HOUR) -> datetime:
    """Up to when a place's hours stand as they were called: the end of its day once its clock has passed the lock
    hour, and before that only what is over."""
    local = now.astimezone(tz)
    if local.hour < lock:
        return now
    return max(now, (local.replace(hour=0, minute=0, second=0, microsecond=0, tzinfo=None) + timedelta(days=1)).replace(tzinfo=tz))


def keep_called(hours: list, entry: dict | None, now: datetime, item: dict, lock: int = LOCK_HOUR) -> None:
    """Give the hours that are over, and from the morning on all of today's, the score and the numbers they had in
    the last data file (`entry`, the place there).

    The weather models go on correcting all day, also hours that have passed: Scheveningen's four o'clock went
    5, 1, 5 within one day (1 January 2027), and somebody who had looked in the morning found another forecast at
    noon. So the day is called once, at six by the place's own clock, when the reminders go off too. What the newest
    run makes of today's hours is kept beside it (`live`, with the reason in `why`) and told where it differs; of an
    hour that is over the last one before it ended. An hour the file has not, or only as part of a 3-hour block, is
    taken as the models have it now."""
    if not entry:
        return
    ski = bool(hours) and isinstance(hours[0], SkiHour)
    fields, causes = (KEPT_SKI, WHY_SKI) if ski else (KEPT_SURF, WHY_SURF)
    score = (lambda h: score_ski(h, item)) if ski else (lambda h: score_hour(h, item))
    tz = spot_zone(item)
    until, today = called_until(tz, now, lock), now.astimezone(tz).date()
    at = entry.get("t") or list(range(len(entry["score"])))
    where = {entry["t0"] + 3600 * o: i for i, o in enumerate(at) if i + 1 < len(at) and at[i + 1] == o + 1}
    before = entry.get("live") or {}
    last = {before["t"] + 3600 * i: pair for i, pair in enumerate(zip(before["score"], before["why"]))} if before else {}
    for h in hours:
        when = int(h.time.timestamp())
        i = where.get(when) if h.time < until else None
        if i is None:
            continue
        fresh = replace(h)
        for name, column in fields:
            if column in entry:
                value = entry[column][i]
                setattr(h, name, None if column == "wc" and value == -1 else value)
        if ski:
            h.kind = next((k for k, c in KIND_CHARS.items() if c == entry["kind"][i]), h.kind)
            if entry.get("vis"):
                h.vis_m = None if entry["vis"][i] is None else entry["vis"][i] * 1000
        else:
            h.wind_kind = {"o": "offshore", "n": "onshore", "c": "cross", "g": "glassy"}[entry["kind"][i]]
            h.tide_level = entry["tl"][i] if "tl" in entry else None
            h.tide_rising = None if h.tide_level is None else entry["tf"][i] == "r"
        if until <= now or h.time.astimezone(tz).date() != today:
            continue
        if h.time < now:
            h.live, h.why = last.get(when, (h.kept, ""))
            continue
        h.live = score(fresh)               # (fills in its size at the beach, where it came without one)
        if abs(h.live - h.kept) >= TURN:
            h.why = what_moved(h, fresh, causes, score)


def what_moved(called, fresh, causes: dict, score) -> str:
    """The one thing that explains most of the way from the called score to the new one: the called hour is scored
    again with each group of numbers from the new forecast in turn."""
    down = called.live < called.kept
    base, best, reason = score(replace(called, kept=None)), 0.0, ""
    for name, fields in causes.items():
        moved = base - score(replace(called, kept=None, **{f: getattr(fresh, f) for f in fields}))
        moved = moved if down else -moved
        if moved > best + 1e-9:
            best, reason = moved, name
    return reason and in_words(reason, called, fresh)


def in_words(reason: str, called, fresh) -> str:
    """The code for a cause, by what its numbers did: the page and the app have a phrase for each."""
    def more(field: str, than: float = 0.0) -> bool:
        return (getattr(fresh, field, None) or 0) - (getattr(called, field, None) or 0) > than
    if reason == "wind":
        speed = "wind_kn" if hasattr(called, "wind_kn") else "wind_kmh"
        gust = "gust_kn" if speed == "wind_kn" else "gust_kmh"
        if not hasattr(called, "wind_kn"):
            return "windier" if more(speed) or more(gust) else "calmer"
        return "windier" if more(speed, 2) else "calmer" if called.wind_kn - fresh.wind_kn > 2 else "turned"
    return {"waves": "bigger" if more("surf_h") else "smaller", "period": "longer" if more("wave_t") else "shorter", "swell": "swell",
            "thunder": "thunder" if fresh.weather in THUNDER else "clear", "snow": "snow" if more("fresh_cm") else "nosnow",
            "rain": "rain" if more("rain_mm") else "warmer" if more("temp_c") else "colder",
            "sky": "cloud" if more("cloud") else "clear"}[reason]


def live_block(hours: list) -> dict | None:
    """Today's hours as the newest forecast has them, for the data files: the first hour and two lists from there."""
    today = [h for h in hours if h.live is not None]
    if not today:
        return None
    span = [h for h in hours if today[0].time <= h.time <= today[-1].time]       # without a gap, whatever the file lacked
    return {"t": int(span[0].time.timestamp()), "score": [h.score if h.live is None else h.live for h in span], "why": [h.why for h in span]}


def turned(hours: list) -> tuple[float, float, str] | None:
    """(called, now, reason) for a stretch of hours whose best score has moved by TURN or more since the morning."""
    told = [h for h in hours if h.live is not None]
    if not told or len(told) < len(hours):
        return None
    called, new = max(told, key=lambda h: h.score), max(told, key=lambda h: h.live)
    return (called.score, new.live, called.why or new.why) if abs(called.score - new.live) >= TURN else None


TODAY_DAYS = 8      # the local days in docs/today.json, today first


def hour_says(h) -> str:
    """One hour in the words of a calendar summary: '1.3m 8s NW, 6kn ESE', or '25 cm new snow, sunny, -6°C'."""
    if isinstance(h, SkiHour):
        return ", ".join(p.strip() for p in ski_conditions(h).split("·"))
    return f"{h.wave_h:.1f}m {h.wave_t:.0f}s {compass(h.wave_dir)}, {h.wind_kn:.0f}kn {compass(h.wind_dir)}"


def today_days(item: dict, hours: list, windows: list[Window], now: datetime) -> list[dict]:
    """The coming days of one place for docs/today.json, by the place's own clock: the best daylight (or lift)
    hour of each day, its best window, and the conditions in a few words. Of today only what is still to come counts,
    while there is any: a window that is over is no reason to go."""
    tz = spot_zone(item)
    today = now.astimezone(tz).date()
    lit = [h for h in hours if (h.lifts if isinstance(h, SkiHour) else h.daylight)]
    left = [h for h in lit if h.time + timedelta(hours=1) > now]
    if any(h.time.astimezone(tz).date() == today for h in left):
        lit, windows = left, [w for w in windows if w.end > now.isoformat()]
    best: dict = {}
    for h in lit:
        d = h.time.astimezone(tz).date()
        if d not in best or h.score > best[d].score:
            best[d] = h
    finest: dict = {}
    for w in sorted(windows, key=lambda w: (-w.best, w.start)):
        finest.setdefault(datetime.fromisoformat(w.start).astimezone(tz).date(), w)
    epoch = lambda iso: int(datetime.fromisoformat(iso).timestamp())  # noqa: E731
    days = []
    for i in range(TODAY_DAYS):
        d = today + timedelta(days=i)
        h, w = best.get(d), finest.get(d)
        day = {"d": d.isoformat(), "best": h.score if h else None, "at": int(h.time.timestamp()) if h else None}
        if w:
            day["win"] = [epoch(w.start), epoch(w.end), w.best]
        moved = turned([x for x in lit if x.time.astimezone(tz).date() == d]) if i == 0 else None
        if moved:
            day["now"] = moved[1]           # the newest forecast's best, where it has left the morning's
        if w or h:
            day["say"] = conditions(w) if w else hour_says(h)
        days.append(day)
    return days


def write_today(out_dir: Path, cfg: dict, now: datetime, world: str, got: dict[str, tuple[dict, list]],
                windows: dict[str, list[Window]]) -> None:
    """docs/today.json: the next days of every place, small enough for the iPhone app's widget.

    Both sides share the file and run one after the other, so each rewrites its own places and keeps the other
    side's as they were. That also holds when the surf side gave up and only the ski side writes. A place that
    could not be fetched keeps its entry for as long as it still has days from today on."""
    path = out_dir / "docs" / "today.json"
    try:
        old = {(p["world"], p["id"]): p for p in json.loads(path.read_text(encoding="utf-8"))["places"]}
    except Exception:
        old = {}
    places = []
    for side, items in (("surf", cfg["spots"]), ("ski", cfg.get("resorts", []))):
        for item in items:
            if not item.get("enabled", True):
                continue
            if side == world and item["id"] in got:
                place = {"id": item["id"], "name": item["name"], "world": side, "country": item.get("country", ""),
                         "tz": item.get("tz", "Europe/Amsterdam"),
                         "days": today_days(item, got[item["id"]][1], windows.get(item["id"], []), now)}
            else:
                place = old.get((side, item["id"]))
                if place:
                    today = now.astimezone(zone(place["tz"])).date().isoformat()
                    place = dict(place, days=[d for d in place["days"] if d["d"] >= today])
                if not place or not place["days"]:
                    continue
            places.append(place)
    data = {"generated": int(now.timestamp()), "min_score": cfg["min_score"],
            "defaults": {"surf": cfg.get("calendar_spots") or [], "ski": []}, "places": places}
    put(path, json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def run_ski(cfg: dict, now: datetime, fetch=fetch_resort, out_dir: Path = ROOT) -> dict[str, list[Window]]:
    """Fetch every ski resort, write its feed docs/cal/<id>.ics, docs/ski.js and its part of docs/today.json.
    Never stops the surf side."""
    global PAST_DAYS
    PAST_DAYS = cfg.get("past_days", 0)
    resorts = [r for r in cfg.get("resorts", []) if r.get("enabled", True)]
    if not resorts:
        return {}
    started = time.monotonic()
    path = out_dir / "docs" / "ski.js"
    previous = _read_previous(path, "window.SKI=")
    results, quota = _fetch_all(oldest_first(resorts, previous), fetch, cfg)
    place = {r["id"]: i for i, r in enumerate(resorts)}
    results.sort(key=lambda res: place[res[0]["id"]])           # what is written does not depend on who went first
    resort_hours, by_resort = {}, {}
    for r, hours, err in results:
        if hours is None:
            if err is not None:
                print(f"[warn] {r['id']}: fetch failed: {err}", file=sys.stderr)
            continue
        keep_called(hours, previous.get(r["id"]), now, r, cfg.get("lock_hour", LOCK_HOUR))
        by_resort[r["id"]] = find_ski_windows(hours, r, cfg, now)
        resort_hours[r["id"]] = (r, hours)
    print(f"fetched {len(resort_hours)} of {len(resorts)} ski resorts in {time.monotonic() - started:.0f} s"
          + (" (API quota exhausted)" if quota else ""), flush=True)
    if NET.requests:
        print(NET.report() + " (both sides)", flush=True)
    if not resort_hours:
        return {}
    horizon = (now + timedelta(days=cfg.get("calendar_days", cfg["forecast_days"]))).isoformat()
    cal = out_dir / "docs" / "cal"
    cal.mkdir(parents=True, exist_ok=True)
    site = cfg.get("feed_base", "")
    for rid, (r, _) in resort_hours.items():
        near = [w for w in by_resort[rid] if w.start < horizon and w.end > now.isoformat()]
        put(cal / f"{rid}.ics", to_ics(near, now, f"Ski: {r['name']}", r["tz"], site, cfg.get("calendar_alarm")),
                                        encoding="utf-8", newline="")
        write_strict_feeds(cal, r, resort_hours[rid][1], find_ski_windows, cfg, now, f"Ski: {r['name']}", site)
    put(path, to_ski_data(cfg, resort_hours, by_resort, now, previous), encoding="utf-8")
    write_today(out_dir, cfg, now, "ski", resort_hours, by_resort)
    return by_resort


def oldest_first(items: list[dict], previous: dict[str, dict], first: tuple = ()) -> list[dict]:
    """The order to fetch in, so that a run that cannot finish leaves nobody behind twice: the ids in `first`
    (the owner's own spots), then the places whose entry in the data file is oldest (one that has none yet
    before all others), and in the file's order where that says nothing."""
    def last(item: dict) -> int:
        entry = previous.get(item["id"])
        return -1 if entry is None else entry.get("at", entry.get("t0", 0))     # entries from before "at": by their first day
    return sorted(items, key=lambda item: (item["id"] not in first, 0 if item["id"] in first else last(item)))


def _fetch_all(items: list[dict], fetch, cfg: dict):
    """Fetch every item in parallel behind the shared rate limiter; once the quota is gone, skip the rest.

    Returns ([(item, hours or None, error or None)], quota_exhausted)."""
    stop = threading.Event()

    def load(item: dict):
        if stop.is_set():
            return item, None, None
        try:
            hours = fetch(item, cfg["forecast_days"])
            if not hours:
                raise ValueError("no data at this point")
            return item, hours, None
        except QuotaExhausted as e:
            stop.set()
            return item, None, e
        except Exception as e:       # this one keeps its old feed if the API hiccups
            return item, None, e

    # Open-Meteo works on one request per address at a time and turns the sixth open one away: three workers
    # keep the pace when an answer is slow and never get there
    with ThreadPoolExecutor(max_workers=cfg.get("fetch_workers", 3)) as pool:
        results = list(pool.map(load, items))
    return results, stop.is_set()


# --------------------------------------------------------------------------- main

def merge_history(old: list[dict], new: list[Window], fresh_spots: set[str],
                  now: datetime, keep_days: int) -> list[Window]:
    """Keep past windows (a log of what was forecast); replace future ones with the new run."""
    cutoff = now - timedelta(days=keep_days)
    kept = []
    for d in old:
        w = Window(**d)
        end = datetime.fromisoformat(w.end)
        if end < cutoff:
            continue
        if end > now and w.spot_id in fresh_spots:
            continue  # superseded by this run
        kept.append(w)
    new_uids = {w.uid for w in new}
    return [w for w in kept if w.uid not in new_uids] + new


def run(cfg: dict, now: datetime, fetch=fetch_spot, out_dir: Path = ROOT, marine_cache: Path | None = None) -> list[Window]:
    """Fetch every spot, write all outputs, return the windows of the main calendar feed.

    `marine_cache` is a directory that keeps each spot's wave and tide data between runs (see fetch_spot);
    without one everything is fetched every time. With one, a run fetches the sea of at most `marine_share`
    of the spots (see sea_turns)."""
    hist_path = out_dir / "data" / "windows.json"
    old = json.loads(hist_path.read_text(encoding="utf-8")) if hist_path.exists() else []
    global ACTIVE_MODELS
    ACTIVE_MODELS = cfg.get("wave_models") or MARINE_MODELS     # e.g. ["ncep_gfswave025"] to follow one model only
    global PAST_DAYS
    PAST_DAYS = cfg.get("past_days", 0)
    spots = [s for s in cfg["spots"] if s.get("enabled", True)]
    # the main feed (surf.ics), its history and FORECAST.md cover these; every spot still gets its own feed
    cal_ids = set(cfg.get("calendar_spots") or [s["id"] for s in spots])
    started = time.monotonic()
    data_path = out_dir / "docs" / "data.js"
    previous = _read_previous(data_path, "window.SURF=")
    requests_before = NET.requests
    turn = oldest_first(spots, previous, tuple(cfg.get("calendar_spots") or ()))
    buoys, cells, waiting, fetch_is_real = {}, {}, set(), fetch is fetch_spot
    if fetch_is_real:
        buoys = fetch_buoys(dict(cfg, spots=spots), now)
        print(f"buoys near {len(buoys)} spots", flush=True)
        winds, plain = fetch_winds(turn, cfg["forecast_days"]), fetch
        print(f"wind over the water at {len(winds)} of {len(spots)} spots", flush=True)

        def fetch(spot: dict, days: int, **more) -> list[Hour]:
            return plain(spot, days, wind=winds.get(spot["id"]), cells=cells, **more)
    if marine_cache is not None:
        sea_hours, with_cache = cfg.get("marine_hours", 6), fetch
        waiting = sea_turns(spots, Path(marine_cache), cfg["forecast_days"], now, sea_hours, cfg.get("marine_share", 1))

        def fetch(spot: dict, days: int) -> list[Hour]:
            return with_cache(spot, days, cache=Path(marine_cache), now=now, marine_hours=sea_hours,
                              wait=spot["id"] in waiting)
    if fetch_is_real:           # the grid points of the coarse wave models, once for all spots whose sea is asked for now
        due = [s for s in turn if s["id"] not in waiting and not (
            marine_cache is not None and read_marine(Path(marine_cache), s, cfg["forecast_days"], now, sea_hours))]
        cells.update(fetch_cells(due, cfg["forecast_days"]))
        print(f"coarse wave models at {len(cells)} points of their grids for {len(due)} spots", flush=True)
    # once the API quota is gone, the spots not yet asked are skipped: so the owner's spots go first, then the
    # ones that have waited longest
    results, quota = _fetch_all(turn, fetch, cfg)
    place = {s["id"]: i for i, s in enumerate(spots)}
    results.sort(key=lambda res: place[res[0]["id"]])           # what is written does not depend on who went first
    spot_hours: dict[str, tuple[dict, list[Hour]]] = {}
    by_spot: dict[str, list[Window]] = {}
    for spot, hours, err in results:
        if hours is None:
            if err is not None:
                print(f"[warn] {spot['id']}: fetch failed: {err}", file=sys.stderr)
            continue
        with_past(hours)
        keep_called(hours, previous.get(spot["id"]), now, spot, cfg.get("lock_hour", LOCK_HOUR))
        by_spot[spot["id"]] = find_windows(hours, spot, cfg, now)
        spot_hours[spot["id"]] = (spot, hours)
    if quota:
        print(f"[warn] API quota exhausted: only {len(spot_hours)} of {len(spots)} spots fetched; "
              "the others keep their old feeds", file=sys.stderr)
    print(f"fetched {len(spot_hours)} of {len(spots)} spots in {time.monotonic() - started:.0f} s", flush=True)
    if NET.requests > requests_before:
        print(NET.report(), flush=True)
    fresh = set(spot_hours)
    if not fresh:
        raise SystemExit("All fetches failed; leaving outputs untouched.")

    # the page shows every window; calendars only get the ones near enough to trust
    # (and not the hindcast of the past days: the calendar keeps what was forecast at the time)
    near = {sid: [w for w in ws if w.start < calendar_end(spot_hours[sid][0], cfg, now) and w.end > now.isoformat()]
            for sid, ws in by_spot.items()}
    new = [w for sid, ws in near.items() if sid in cal_ids for w in ws]
    windows = merge_history([d for d in old if d["spot_id"] in cal_ids], new, fresh, now, cfg["history_days"])

    docs, cal = out_dir / "docs", out_dir / "docs" / "cal"
    (out_dir / "data").mkdir(exist_ok=True)
    cal.mkdir(parents=True, exist_ok=True)
    put(hist_path, json.dumps([asdict(w) for w in windows], indent=1, ensure_ascii=False) + "\n",
                         encoding="utf-8")
    site = cfg.get("feed_base", "")
    alarm = cfg.get("calendar_alarm")
    zones = {s["id"]: s.get("tz", "Europe/Amsterdam") for s in cfg["spots"]}       # surf.ics can hold more than one
    put(docs / "surf.ics", to_ics(windows, now, site=site, alarm=alarm, zones=zones),
                                   encoding="utf-8", newline="")
    for sid, (spot, _) in spot_hours.items():
        feed = [w for w in windows if w.spot_id == sid] if sid in cal_ids else near[sid]
        put(cal / f"{sid}.ics", to_ics(feed, now, f"Surf: {spot['name']}", spot.get("tz", "Europe/Amsterdam"), site, alarm),
            encoding="utf-8", newline="")
        write_strict_feeds(cal, spot, spot_hours[sid][1], find_windows, cfg, now, f"Surf: {spot['name']}", site)
    known = {s["id"] for s in spots} | {r["id"] for r in cfg.get("resorts", []) if r.get("enabled", True)}
    offered = {f"{n:g}" for n in cal_scores(cfg)[1:]}
    for stale in list(cal.glob("*.ics")) + list(cal.glob("*/*.ics")):
        if stale.stem not in known or (stale.parent != cal and stale.parent.name not in offered):
            stale.unlink()
    for folder in cal.iterdir():
        if folder.is_dir() and not any(folder.iterdir()):
            folder.rmdir()
    put(out_dir / "FORECAST.md", to_markdown({sid: v for sid, v in spot_hours.items() if sid in cal_ids}, windows, now, len(spot_hours))
        + "\n", encoding="utf-8")
    put(data_path, to_data(cfg, spot_hours, by_spot, now, previous, buoys), encoding="utf-8")
    write_today(out_dir, cfg, now, "surf", spot_hours, by_spot)
    print(f"{sum(map(len, by_spot.values()))} window(s) at {len(fresh)} of {len(spots)} spots; "
          f"{len(windows)} in the main feed.")
    return windows


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--marine-cache", type=Path, metavar="DIR",
                        help="keep each spot's wave and tide data here and fetch them again only every "
                             "`marine_hours` (config.json); without it everything is fetched every time")
    args = parser.parse_args()
    config, started_at = load_config(), datetime.now(UTC).replace(minute=0, second=0, microsecond=0)
    try:
        run(config, started_at, marine_cache=args.marine_cache)
    finally:                   # the ski side runs even when the surf side gave up
        run_ski(config, started_at)
