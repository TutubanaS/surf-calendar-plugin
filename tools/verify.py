#!/usr/bin/env python3
"""How far the forecast's ingredients are off, against what was measured in the Netherlands.

    python tools/verify.py [first day] [last day]        # 2026-10-01 2026-12-19; default: the last 60 days

Compares, hour by hour, the wave models and the bot's blend of them with Rijkswaterstaat's buoys, and the wind the
bot uses (over the water) and the wind of the beach's own point (over land) with KNMI's coastal stations. Then it
scores the daylight hours of two spots twice, with the forecast's numbers and with the measured ones, by the bot's own
rules, and counts how often "5 or more" was right. Standard library only; reads the network, writes nothing.

What it cannot say: the models' values for past days are their shortest forecasts, so this is the best case, not a
forecast of days ahead; the measured score is our rules fed with measured numbers, not what a surfer thought; and it is
the North Sea only. Run it after changing GRID_MODELS, PERIOD_WEIGHT, WIND_MODELS or how trains are read."""
from __future__ import annotations

import json
import statistics
import sys
import time
import urllib.parse
import urllib.request
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import cells  # noqa: E402
import surfwindows as sw  # noqa: E402

BUOYS = {"ijmuiden.munitiestort.1": (52.549, 4.057), "europlatform.3": (51.998, 3.266), "eurogeul.e13": (52.009, 3.742),
         "schouwenbank.1": (51.746, 3.305), "hollandsekust.zuid.alpha": (52.233, 4.196), "ijgeul.1": (52.464, 4.518)}
STATIONS = {"225": ("IJmuiden", 52.463, 4.555), "330": ("Hoek van Holland", 51.992, 4.122)}
SPOTS = [("wijk-aan-zee", "ijmuiden.munitiestort.1", "225"), ("scheveningen", "eurogeul.e13", "330")]
RWS = "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen"
KNMI = "https://www.daggegevens.knmi.nl/klimatologie/uurgegevens"
PAST_WIND = "https://historical-forecast-api.open-meteo.com/v1/forecast"
TM10_TO_PEAK = 1.11      # the buoys give the energy period; a wind sea's peak period is about this much longer


def ask(url: str, params: dict | None = None, body: bytes | None = None, kind: str = "application/json") -> str:
    if params:
        url += "?" + urllib.parse.urlencode(params)
    for wait in (5, 20, None):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, body, {"Content-Type": kind} if body else {}), timeout=90) as r:
                return r.read().decode("utf-8")
        except OSError as e:
            if wait is None:
                raise
            print(f"  once more: {e}", file=sys.stderr)
            time.sleep(wait)
    raise AssertionError


def buoy(code: str, what: str, first: date, last: date) -> dict[str, float]:
    """One quantity at one buoy on the whole hours, {"2026-10-01T00:00" UTC: value}; asked for twenty days at a time."""
    out: dict[str, float] = {}
    day = first
    while day <= last:
        end = min(day + timedelta(days=20), last + timedelta(days=1))
        text = ask(RWS, body=json.dumps({
            "Locatie": {"Code": code},
            "AquoPlusWaarnemingMetadata": {"AquoMetadata": {"Compartiment": {"Code": "OW"}, "Grootheid": {"Code": what}}},
            "Periode": {"Begindatumtijd": f"{day}T00:00:00.000+00:00", "Einddatumtijd": f"{end}T00:00:00.000+00:00"}}).encode())
        for series in (json.loads(text) if text else {}).get("WaarnemingenLijst") or []:
            for m in series["MetingenLijst"]:
                value = m["Meetwaarde"].get("Waarde_Numeriek")
                at = datetime.fromisoformat(m["Tijdstip"]).astimezone(timezone.utc)
                if value is not None and abs(value) < 9000 and at.minute == 0:
                    out[at.strftime("%Y-%m-%dT%H:%M")] = value
        day = end if end > day and end <= last else last + timedelta(days=1)
    return out


def station_winds(first: date, last: date) -> dict[tuple[str, str], tuple[float, float]]:
    """{(station, hour UTC): (knots, direction)}: the mean of the ten minutes before the hour."""
    text = ask(KNMI, body=urllib.parse.urlencode({"stns": ":".join(STATIONS), "vars": "DD:FF", "start": f"{first:%Y%m%d}01",
                                                "end": f"{last:%Y%m%d}24"}).encode(), kind="application/x-www-form-urlencoded")
    out = {}
    for line in text.splitlines():
        cells = [c.strip() for c in line.split(",")]
        if line.startswith("#") or len(cells) < 5 or not cells[3] or not cells[4] or not 0 < int(cells[3]) <= 360:
            continue                                                    # (0 is calm and 990 variable: no direction)
        at = datetime.strptime(cells[1], "%Y%m%d") + timedelta(hours=int(cells[2]))
        out[cells[0], at.strftime("%Y-%m-%dT%H:%M")] = (int(cells[4]) * 0.194384, int(cells[3]))
    return out


def models_at(lat: float, lon: float, first: date, last: date) -> dict:
    """The bot's own requests for the sea at a point, for days that are over: the coarse models at the grid points around it."""
    real = sw.get_json
    sw.get_json = lambda url, params, waits=None: json.loads(ask(url, {
        **{k: v for k, v in params.items() if k not in ("forecast_days", "past_days")}, "start_date": first, "end_date": last}))
    try:
        around = {model: cells.shares(at, cells.sea_points(model, [(a, b) for a, b, _ in at]))
                  for model, at in ((model, sw.cells_around(lat, lon, step)) for model, step in sw.GRID_MODELS.items())}
        return sw.fetch_marine({"marine": {"lat": lat, "lon": lon}, "cells": around}, 1)
    finally:
        sw.get_json = real


def past_wind(lat: float, lon: float, first: date, last: date, sea: bool) -> dict:
    more = {"models": ",".join(sw.WIND_MODELS), "cell_selection": "sea"} if sea else {"models": "best_match"}
    return sw.blend_wind(json.loads(ask(PAST_WIND, {
        "latitude": lat, "longitude": lon, "hourly": ",".join(sw.WIND_VARS), "wind_speed_unit": "kn", "timezone": "GMT",
        "start_date": first, "end_date": last, **more}))["hourly"])


def off(pairs: list[tuple[float, float]], unit: str) -> str:
    if not pairs:
        return "nothing to compare"
    errors = [a - b for a, b in pairs]
    return (f"{statistics.mean(errors):+.2f} on average, {statistics.mean(map(abs, errors)):.2f} {unit} either way, "
            f"over {len(pairs)} hours (measured mean {statistics.mean(b for _, b in pairs):.2f})")


def main(argv: list[str]) -> int:
    last = date.fromisoformat(argv[1]) if len(argv) > 1 else datetime.now(timezone.utc).date() - timedelta(days=2)
    first = date.fromisoformat(argv[0]) if argv else last - timedelta(days=60)
    print(f"{first} to {last}\n\nWind")
    measured, winds = station_winds(first, last), {}
    for code, (name, lat, lon) in STATIONS.items():
        for sea in (False, True):
            wind = winds[code, sea] = past_wind(lat, lon, first, last, sea)
            pairs = [(wind[t][0], v[0]) for (c, t), v in measured.items() if c == code and t in wind]
            print(f"  {name:17s} {'over the water' if sea else 'over land':15s} {off(pairs, 'kn')}")
    print("\nWaves")
    seas, seen = {}, {}
    for code, (lat, lon) in BUOYS.items():
        seas[code] = sea = models_at(lat, lon, first, last)
        seen[code] = {what: buoy(code, what, first, last) for what in ("Hm0", "Tm-10", "Th0")}
        height = {t: v / 100 for t, v in seen[code]["Hm0"].items()}
        peak = {t: v * TM10_TO_PEAK for t, v in seen[code]["Tm-10"].items()}
        print(f"  {code}")
        times, by_model = sea["hourly"]["time"], {}
        for i, t in enumerate(times):
            for model, h, _ in sw.model_seas(sea, i, None) if t in height else ():
                by_model.setdefault(model, []).append((h, height[t]))
        for model, pairs in by_model.items():
            print(f"    {model:18s} {off(pairs, 'm')}")
        blend = sw.merge(sea, calm(times))
        for name, get, truth, unit in (("the bot's height", lambda h: h.wave_h, height, "m"),
                                       ("the bot's period", lambda h: h.wave_t, peak, "s")):
            print(f"    {name:18s} {off([(get(h), truth[key(h)]) for h in blend if key(h) in truth], unit)}")
    print("\nScores, 07 to 17 UTC, without the tide")
    spots = {s["id"]: s for s in sw.load_config()["spots"]}
    for sid, code, station in SPOTS:
        spot = {k: v for k, v in spots[sid].items() if k != "tide"}
        obs = seen[code]
        hours = [h for h in sw.merge(seas[code], calm(seas[code]["hourly"]["time"]), spot=spot) if 7 <= h.time.hour <= 17
                 and all(key(h) in obs[w] for w in obs) and (station, key(h)) in measured and key(h) in winds[station, True]]
        for sea in (False, True):
            said = right = real = 0
            errors = []
            for h in hours:
                t = key(h)
                h.wind_kn, h.wind_dir, _ = winds[station, sea][t]
                ours = sw.score_hour(h, spot)
                knots, wind_dir = measured[station, t]
                truth = sw.score_hour(sw.Hour(time=h.time, wave_h=obs["Hm0"][t] / 100, wave_t=obs["Tm-10"][t] * TM10_TO_PEAK,
                                              wave_dir=obs["Th0"][t], wind_kn=knots, wind_dir=wind_dir, gust_kn=0, daylight=True), spot)
                errors.append(abs(ours - truth))
                said, right, real = said + (ours >= 5), right + (ours >= 5 and truth >= 5), real + (truth >= 5)
            if errors:
                print(f"  {sid:13s} with the wind {'over the water' if sea else 'over land':15s} {statistics.mean(errors):.2f} points off; "
                      f"5 or more in {said} of {len(hours)} hours, right in {right}; {real} by the measurements")
    return 0


def key(h: sw.Hour) -> str:
    return h.time.strftime("%Y-%m-%dT%H:%M")


def calm(times: list[str]) -> dict:
    """A weather block for merge() where only the waves matter."""
    return {"hourly": {"time": times, "wind_speed_10m": [0] * len(times), "wind_direction_10m": [0] * len(times),
                       "wind_gusts_10m": [0] * len(times)}, "daily": {"sunrise": [], "sunset": []}}


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
