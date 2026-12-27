#!/usr/bin/env python3
"""What a year is like at every surf spot and ski resort: days a month with good hours, by the bot's own rules, over 2023 to 2025.

    python tools/year.py [id ...]        # writes year.json; without ids every spot and resort, with ids only those

For a new spot run it with the spot's id (about 100 weighted calls, two minutes, less where a neighbour has been asked for
already) and then tools/about.py, which hands the numbers to the page and the app. For all spots from nothing it takes
two hours and 7,900 weighted calls of the 10,000 Open-Meteo gives away a day; every answer is kept in tools/.cache/year/,
so the next run asks for nothing. After a change to the scoring, run it again without ids.

A spot's line: "good", days in an average January to December with at least one window (score_hour() and
find_windows() as they stand, with home water and the tide); "sea", the mean height at sea in metres; "water", degrees;
"best", the months to come for (best_months()).

Where the past comes from, and how it differs from what the bot sees:
- Waves: DWD's EWAM alone, the only model of the bot's five that has swell and wind sea apart, with peak periods, for all
  three years (GWAM lacks June 2024 to December 2025, NOAA and ECMWF begin later; ERA5's half-degree cells made it worse:
  12 good days instead of 21 at Famara). Off the Canaries and south of 30 degrees north, where EWAM ends, Meteo-France.
- One model reads some places higher or lower than the bot's five together: Texel by two thirds, where ECMWF, which
  the bot trusts most because the buoys do, stands far lower; Mundaka by a quarter the other way. So the size of the
  surf is multiplied, spot by spot, by the ratio between the two in a month for which all five answer (RECENT). It is
  much the same in summer (against_the_blend()).
- Wind: GFS over the water, of the bot's four the one nearest to their median.
- Tide: worked out from the first half of 2026, because no sea level is kept from before November 2025 (past_tide()).
- Left out: thunderstorms (two daylight hours in a thousand).

Against the bot's own sums, 23 November to 22 December 2026 at 29 spots: 406 good days where all models, winds and the
real tide give 402, one day a spot either way; in July 2026 at 12 spots 40 and 42. A day is right in nine cases of ten, a month's
count to a day or two. What no number here knows: whether a sandbank was in place, or how many people were out.

A ski resort's line has "good" and "best" alone. Its hours are the ones the bot would have fetched (the same forecast
models at the resort's own height, from Open-Meteo's archive of past forecasts), through merge_ski(), score_ski() and
find_ski_windows() as they stand. Only November to April are asked for, because the score does not know when the lifts
stop: the other months are 0. Snow from cannons is
not in it, and where the model sees little snow (Sestriere, Sarikamis) the days come out low, as the bot's own scores do. A resort costs about 35 weighted calls.
Against the bot's own scores, 25 November to 22 December 2026 at ten resorts: 233 of 248 days alike, 99 good days for 90."""
from __future__ import annotations

import gzip
import json
import math
import sys
import time
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import surfwindows as sw  # noqa: E402

OUT = ROOT / "year.json"
CACHE = ROOT / "tools" / ".cache" / "year"
FIRST, LAST = date(2023, 1, 1), date(2025, 12, 31)
PAST_WIND = "https://historical-forecast-api.open-meteo.com/v1/forecast"

RECENT = (date(2026, 11, 23), date(2026, 12, 22))       # a month for which all five of the bot's wave models answer
SECOND_SWELL = date(2025, 4, 14)                         # from here on Meteo-France gives a first and a second swell
SWELL_TO_PEAK = 1.3      # before that all swell in one, with a mean period this much shorter than GWAM's peak period (Famara)
EWAM = ["swell_wave_height", "swell_wave_direction", "swell_wave_peak_period",
        "wind_wave_height", "wind_wave_direction", "wind_wave_peak_period"]
MFWAM = ["swell_wave_height", "swell_wave_direction", "swell_wave_period",
         "wind_wave_height", "wind_wave_direction", "wind_wave_period"]
WIND = ["wind_speed_10m", "wind_direction_10m"]
# What is asked for: address, what is added to the request, the fields, the days.
KINDS = {
    "ewam": (sw.MARINE_URL, {"models": "ewam"}, EWAM, (FIRST, LAST)),
    "mfwam": (sw.MARINE_URL, {"models": "meteofrance_wave"}, MFWAM, (FIRST, LAST)),
    "second": (sw.MARINE_URL, {"models": "meteofrance_wave"}, [f.replace("swell", "secondary_swell") for f in MFWAM[:3]], (SECOND_SWELL, LAST)),
    "wind": (PAST_WIND, {"models": "gfs_seamless", "cell_selection": "sea", "wind_speed_unit": "kn"}, WIND, (FIRST, LAST)),
    "water": (sw.MARINE_URL, {}, ["sea_surface_temperature"], (FIRST, LAST)),
    "level": (sw.MARINE_URL, {}, ["sea_level_height_msl"], (date(2026, 1, 1), date(2026, 7, 15))),
}
# The ski months, and what score_ski() looks at.
WINTERS = [(date(2023, 1, 1), date(2023, 4, 30)), (date(2023, 11, 1), date(2024, 4, 30)),
           (date(2024, 11, 1), date(2025, 4, 30)), (date(2025, 11, 1), date(2025, 12, 31))]
SNOW = [v for v in sw.SKI_VARS if v not in ("wind_direction_10m", "freezing_level_height")]
NEAR = {"waves": 10, "blend": 10, "wind": 12, "level": 25, "water": 40}        # how many km apart two spots may lie to share one answer
A_MINUTE = 66            # weighted calls: just under 4,000 an hour of the 5,000 the free tier allows

# The tide's main beats, in degrees an hour: M2, S2, N2, K2, K1, O1, P1, Q1 and the shallow-water M4
BEATS = [28.9841042, 30.0, 28.4397295, 30.0821373, 15.0410686, 13.9430356, 14.9589314, 13.3986609, 57.9682084]
EPOCH = datetime(2023, 1, 1, tzinfo=timezone.utc)


# --------------------------------------------------------------------------- the past, from Open-Meteo

def weight(params: dict) -> float:
    """What a request for past days counts against the quota, in calls (sw.weight_of knows forecast days only)."""
    days = (date.fromisoformat(params["end_date"]) - date.fromisoformat(params["start_date"])).days + 1
    return max(1.0, len(params["hourly"].split(",")) * len(params.get("models", "").split(",")) / 10 * max(1.0, days / 14))


def be_patient() -> None:
    """The bot's own pace and retries (sw.get_json), set for a long job instead of a run of a few minutes."""
    sw.weight_of = weight
    sw.PER_MINUTE, sw.TIMEOUT_S, sw.RUN_BUDGET_S, sw.WAIT_BUDGET_S = A_MINUTE, 120, sw.INF, 3 * 3600


def patiently(fetch):
    """What fetch() returns; when the hour's quota is used up, after the hour. The day's is not waited for."""
    while True:
        try:
            return fetch()
        except sw.QuotaExhausted as e:
            if "ourly" not in str(e):
                raise
            print("  the hour's calls are used up: waiting for the next hour", file=sys.stderr)
            time.sleep(3660 - time.time() % 3600)


def kept(kind: str, point: dict, days: tuple[date, date], fetch) -> dict:
    """One place's hourly block: from the cache, or from fetch() and then into the cache."""
    path = CACHE / f"{kind}_{point['lat']}_{point['lon']}_{days[0]}_{days[1]}.json.gz"
    if path.exists():
        return json.loads(gzip.decompress(path.read_bytes()))
    block = patiently(fetch)
    CACHE.mkdir(parents=True, exist_ok=True)
    part = path.with_suffix(".part")
    part.write_bytes(gzip.compress(json.dumps(block, separators=(",", ":")).encode()))
    part.replace(path)
    return block


def ask(kind: str, point: dict) -> dict:
    url, more, fields, days = KINDS[kind]
    return kept(kind, point, days, lambda: sw.get_json(url, {
        "latitude": point["lat"], "longitude": point["lon"], "hourly": ",".join(fields), "timezone": "GMT",
        "start_date": str(days[0]), "end_date": str(days[1]), **more})["hourly"])


def ask_blend(point: dict) -> dict:
    """The recent month as the bot itself asks for it (sw.fetch_marine), all five models."""
    def fetch():
        real = sw.get_json
        sw.get_json = lambda url, params, waits=(5, 20, 61): real(url, {
            **{k: v for k, v in params.items() if k not in ("forecast_days", "past_days")},
            "start_date": str(RECENT[0]), "end_date": str(RECENT[1])}, waits)
        try:
            return sw.fetch_marine({"marine": point, "cells": point.get("cells")}, 1)
        finally:
            sw.get_json = real
    return kept("cells", point, RECENT, fetch)


def km(a: dict, b: dict) -> float:
    return 111.2 * math.hypot(a["lat"] - b["lat"], (a["lon"] - b["lon"]) * math.cos(math.radians(a["lat"])))


def own_model(point: dict) -> str:
    """EWAM covers Europe's seas down to 30 degrees north; the Canaries and the south of Morocco lie outside it."""
    return "ewam" if point["lat"] >= 30 and point["lon"] >= -10.5 else "meteofrance_wave"


def shared(spots: list[dict], what: str) -> dict[str, dict]:
    """The point each spot's answer is asked for: its own, or that of an earlier spot near enough to share it."""
    def same(a: dict, b: dict) -> bool:
        if what in ("waves", "blend") and own_model(a) != own_model(b):
            return False
        # ECMWF, NOAA and GWAM have quarter-degree cells, and next door to a cell in the lee can be one at sea
        return what != "blend" or all(round(a[k] * 4) == round(b[k] * 4) for k in ("lat", "lon"))
    points: list[dict] = []
    out = {}
    for spot in spots:
        here = spot["beach" if what == "wind" else "marine"]
        if what == "blend":
            here = {**here, "cells": spot.get("cells")}           # the grid points the bot reads the coarse models at
        close = [p for p in points if km(p, here) <= NEAR[what] and same(p, here)]
        if not close:
            points.append(here)
        out[spot["id"]] = min(close, key=lambda p: km(p, here)) if close else here
    return out


# --------------------------------------------------------------------------- laid out as the bot expects it

def past_waves(point: dict) -> dict:
    """Three years of one model's wave trains, as merge() reads them: every key with the model's name behind it."""
    model = own_model(point)
    if model == "ewam":
        return whole_sea(ask("ewam", point), model)
    block, second = ask("mfwam", point), ask("second", point)
    late = block["time"].index(second["time"][0])
    for key, col in second.items():
        if key != "time":
            block[key] = [None] * late + col
    to_peak = SWELL_TO_PEAK / sw.MEAN_TO_PEAK       # trains_of() does the rest
    block["swell_wave_period"] = [t if t is None or i >= late else t * to_peak for i, t in enumerate(block["swell_wave_period"])]
    return whole_sea(block, model)


def whole_sea(waves: dict, model: str) -> dict:
    """The trains with the height and direction of the whole sea added, worked out from them (energies add up): two
    fields that need not be asked for."""
    parts = [p for p in sw.TRAINS if p + "_height" in waves]
    height, direction = [], []
    for i in range(len(waves["time"])):
        trains = [(waves[p + "_height"][i], waves[p + "_direction"][i]) for p in parts]
        trains = [(h, d) for h, d in trains if h and d is not None]
        height.append(round(math.sqrt(sum(h * h for h, _ in trains)), 2) if trains else None)
        direction.append(max(trains)[1] if trains else None)
    block = {**waves, "wave_height": height, "wave_direction": direction}
    return {key if key == "time" else f"{key}_{model}": col for key, col in block.items()}


def against_the_blend(blend: dict, alone: dict, model: str, spot: dict) -> tuple[float, float]:
    """How much bigger the bot's five models together make the surf at this beach than the one model that has the three
    years, over the same recent month; and the same for the height at sea. `blend` is that month where the bot looks for this
    spot, `alone` where the three years were asked for."""
    alone = {key: col for key, col in alone["hourly"].items() if key == "time" or key.endswith("_" + model)}
    times = blend["hourly"]["time"]
    n = len(times)
    calm = {"hourly": {"time": times, "wind_speed_10m": [0] * n, "wind_direction_10m": [0] * n, "wind_gusts_10m": [0] * n},
            "daily": {"sunrise": [], "sunset": []}}
    five, one = ({h.time: h for h in sw.merge(sea, calm, None, spot)} for sea in (blend, {"hourly": alone}))
    both = five.keys() & one.keys()
    ratios = []
    for what in ("surf_h", "wave_h"):
        ours = sum(getattr(one[t], what) for t in both)
        ratios.append(sum(getattr(five[t], what) for t in both) / ours if ours else 1.0)
    return ratios[0], ratios[1]


def scaled(waves: dict, by: float) -> dict:
    return {key: [None if x is None else x * by for x in col] if "_height" in key else col for key, col in waves.items()}


def sun(day: date, lat: float, lon: float) -> tuple[str, str]:
    """Sunrise and sunset in UTC, right to a few minutes (the usual almanac formulas)."""
    g = 2 * math.pi * (day.timetuple().tm_yday - 0.5) / 365.25
    decl = (0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g) + 0.000907 * math.sin(2 * g))
    late = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g) - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
    a = math.radians(lat)
    half = 4 * math.degrees(math.acos(math.cos(math.radians(90.833)) / (math.cos(a) * math.cos(decl)) - math.tan(a) * math.tan(decl)))
    noon = datetime(day.year, day.month, day.day) + timedelta(minutes=720 - 4 * lon - late)
    return tuple((noon + timedelta(minutes=m)).strftime("%Y-%m-%dT%H:%M") for m in (-half, half))


def _angles(t: str) -> list[float]:
    hours = (sw.parse_utc(t) - EPOCH).total_seconds() / 3600
    return [math.radians(v * hours % 360) for v in BEATS]


def past_tide(level: dict, times: list[str]) -> list[float]:
    """Sea levels at `times`, from the beats of the tide found in a later half year: a tide keeps its clock for years.

    Least squares over a constant and a sine and a cosine per beat. Only when high and low water come and how far apart
    they stand matters here (tide_states), so storm surges and the slow change of the beats over 18 years are left out."""
    rows = []
    for t, v in zip(level["time"], level["sea_level_height_msl"]):
        if v is not None:
            rows.append([1.0] + [f(a) for a in _angles(t) for f in (math.cos, math.sin)] + [v])
    n = 1 + 2 * len(BEATS)
    m = [[sum(r[i] * r[j] for r in rows) for j in range(n + 1)] for i in range(n)]
    for i in range(n):                                          # Gauss, with the largest pivot first
        p = max(range(i, n), key=lambda k: abs(m[k][i]))
        m[i], m[p] = m[p], m[i]
        for k in range(n):
            if k != i:
                f = m[k][i] / m[i][i]
                m[k] = [x - f * y for x, y in zip(m[k], m[i])]
    fit = [m[i][n] / m[i][i] for i in range(n)]
    return [fit[0] + sum(fit[1 + 2 * k] * math.cos(a) + fit[2 + 2 * k] * math.sin(a) for k, a in enumerate(_angles(t))) for t in times]


def hours_of(spot: dict, waves: dict, wind: dict, levels: list[float] | None = None) -> list:
    """The spot's hours as the bot's own merge() makes them. `wind` is an hourly block of one model, `levels` go with its hours."""
    times = wind["time"]
    first, last = date.fromisoformat(times[0][:10]), date.fromisoformat(times[-1][:10])
    suns = [sun(first + timedelta(days=i), spot["beach"]["lat"], spot["beach"]["lon"]) for i in range((last - first).days + 1)]
    weather = {"hourly": {**wind, "wind_gusts_10m": [0.0] * len(times)},
               "daily": {"sunrise": [a for a, _ in suns], "sunset": [b for _, b in suns]}}
    return sw.merge({"hourly": waves}, weather, {"hourly": {"time": times, "sea_level_height_msl": levels}} if levels else None, spot)


# --------------------------------------------------------------------------- twelve months out of three years

def good_days(hours: list, spot: dict, cfg: dict) -> tuple[set[date], set[date]]:
    """(days with at least one window, days there is data for), by the spot's own clock."""
    tz = sw.spot_zone(spot)
    found = sw.find_windows(hours, spot, cfg, hours[-1].time) if hours else []
    return ({datetime.fromisoformat(w.start).astimezone(tz).date() for w in found},
            {h.time.astimezone(tz).date() for h in hours if h.daylight})


def by_month(good: set[date], seen: set[date]) -> list[float]:
    """Good days in an average January to December. A day without data counts as neither good nor bad."""
    out = []
    for month in range(1, 13):
        known = sum(d.month == month for d in seen)
        length = 28.25 if month == 2 else 30 if month in (4, 6, 9, 11) else 31
        out.append(length * sum(d.month == month for d in good & seen) / known if known else 0.0)
    return out


def monthly_mean(times: list[str], values: list) -> list[float | None]:
    sums = defaultdict(lambda: [0.0, 0])
    for t, v in zip(times, values):
        if v is not None:
            s = sums[int(t[5:7])]
            s[0] += v
            s[1] += 1
    return [sums[m][0] / sums[m][1] if sums[m][1] else None for m in range(1, 13)]


MOST_MONTHS = 7


def _runs(on: set[int]) -> list[list[int]]:
    """The months of `on`, 0 to 11, as stretches without a gap; one may run over New Year."""
    runs = []
    for first in sorted(m for m in on if (m - 1) % 12 not in on):
        run = [first]
        while (run[-1] + 1) % 12 in on:
            run.append((run[-1] + 1) % 12)
        runs.append(run)
    return runs


def best_months(good: list[float]) -> list[int]:
    """The months to come for, 1 to 12, in the order they run (October to February is 10, 11, 12, 1, 2).

    Every month with three quarters of the best month's days or more, each judged together with its neighbours (a
    quarter from either side): three years are ninety days of one month, a dozen storms, and one of them more or less is
    no season. At most two runs: where midwinter is too big, autumn and spring are both best. A lone month takes its
    better neighbour along; a second run of one month is left out. A year that is much the same all round would name
    nearly every month: then the weakest at the ends go until seven are left. Where not even the best months have a good
    day to count on, there are none.

    The chart shows the days as they were counted, so last of all each run is looked at beside its neighbours there: a
    month next to it with more days than the run's own end joins it (and one or two between two runs join them), or, with
    eight months already, that end goes."""
    days = good
    good = [(good[m - 1] + 2 * good[m] + good[(m + 1) % 12]) / 4 for m in range(12)]
    top = max(good)
    if top < 1:
        return []
    on = {m for m in range(12) if good[m] >= 0.75 * top}
    if len(on) == 12:
        on.remove(min(on, key=good.__getitem__))
    runs = _runs(on)
    main = next(run for run in runs if good.index(top) in run)
    others = [run for run in runs if run is not main and len(run) > 1]
    if len(main) == 1:
        before, after = (main[0] - 1) % 12, (main[0] + 1) % 12
        main = [before] + main if good[before] > good[after] else main + [after]
        others = [run for run in others if not set(run) & set(main)]
    runs = [main] + sorted(others, key=lambda run: -sum(good[m] for m in run))[:1]
    while sum(map(len, runs)) > MOST_MONTHS:
        run, end = min(((run, end) for run in runs for end in (0, -1)), key=lambda x: good[x[0][x[1]]])
        run.pop(end)
    runs = [run for run in runs if len(run) > 1 or run is main]
    on = {m for run in runs for m in run}
    days = [round(d) for d in days]                             # as the chart has them
    weakest = min(days[m] for m in on)
    for m in range(12):                                         # one month or two between runs, as good as the weakest of them
        for gap in ({m}, {m, (m + 1) % 12}):
            around = {(m - 1) % 12, (m + len(gap)) % 12}
            if not gap & on and around <= on and min(days[k] for k in gap) >= weakest and len(on | gap) <= MOST_MONTHS + 1:
                on |= gap
    while higher := [(m, end) for end in on for m in ((end - 1) % 12, (end + 1) % 12) if m not in on and days[m] > days[end]]:
        m, end = max(higher, key=lambda pair: days[pair[0]])
        if len(on) <= MOST_MONTHS:
            on.add(m)
        else:
            break
    while len(on) > 2 and (low := [end for end in on for m in ((end - 1) % 12, (end + 1) % 12) if m not in on and days[m] > days[end]]):
        on.remove(min(low, key=days.__getitem__))
    runs = _runs(on)
    # the autumn's run first, then the spring's: the season starts after the summer
    return [m + 1 for run in sorted(runs, key=lambda run: (run[0] - 7) % 12) for m in run]


# --------------------------------------------------------------------------- the whole of it

def year_of(spot: dict, at: dict[str, dict], cfg: dict, tides: dict) -> dict:
    """One spot's line of year.json. `at` says where each kind of answer is asked for, `tides` keeps what several spots share."""
    waves, wind, water = past_waves(at["waves"]), ask("wind", at["wind"]), ask("water", at["water"])
    size, height = against_the_blend(ask_blend(at["blend"]), ask_blend(at["waves"]), own_model(at["waves"]), spot)
    levels = None
    if spot.get("tide") in sw.TIDE["bands"]:
        key = (at["level"]["lat"], at["level"]["lon"])
        if key not in tides:
            tides[key] = past_tide(ask("level", at["level"]), wind["time"])
        levels = tides[key]
    hours = hours_of(spot, scaled(waves, size), wind, levels)
    good = by_month(*good_days(hours, spot, cfg))
    sea = monthly_mean([h.time.strftime("%Y-%m") for h in hours], [h.wave_h / size * height for h in hours])
    warm = monthly_mean(water["time"], water["sea_surface_temperature"])
    return {"good": [round(x) for x in good], "sea": [round(x or 0, 1) for x in sea],
            "water": [None if x is None else round(x) for x in warm], "best": best_months(good)}


def ask_winter(resort: dict, days: tuple[date, date]) -> dict:
    point = {"lat": resort["lat"], "lon": resort["lon"]}
    return kept(f"snow{resort['elev']}", point, days, lambda: sw.get_json(PAST_WIND, {
        "latitude": point["lat"], "longitude": point["lon"], "elevation": resort["elev"], "hourly": ",".join(SNOW),
        "timezone": "GMT", "start_date": str(days[0]), "end_date": str(days[1])})["hourly"])


def good_ski_days(resort: dict, winters: list[dict], cfg: dict) -> tuple[set[date], set[date]]:
    """good_days() for a resort. `winters` are hourly blocks as the forecast API gives them."""
    tz, good, seen = sw.spot_zone(resort), set(), set()
    for hourly in winters:
        first, last = (date.fromisoformat(hourly["time"][i][:10]) for i in (0, -1))
        suns = [sun(first + timedelta(days=i), resort["lat"], resort["lon"]) for i in range((last - first).days + 1)]
        hours = sw.merge_ski({"hourly": hourly, "daily": {"sunrise": [a for a, _ in suns], "sunset": [b for _, b in suns]}}, resort)
        if hours:
            good |= {datetime.fromisoformat(w.start).astimezone(tz).date() for w in sw.find_ski_windows(hours, resort, cfg, hours[-1].time)}
            seen |= {h.time.astimezone(tz).date() for h in hours if h.lifts}
    return good, seen


def ski_year_of(resort: dict, cfg: dict) -> dict:
    good = by_month(*good_ski_days(resort, [ask_winter(resort, days) for days in WINTERS], cfg))
    return {"good": [round(g) for g in good], "best": best_months(good)}


def main(ids: list[str]) -> int:
    cfg = sw.load_config()
    spots = cfg["spots"]
    resorts = [r for r in cfg["resorts"] if r.get("enabled", True)]
    unknown = set(ids) - {s["id"] for s in spots + resorts}
    if unknown:
        print("no such spot: " + ", ".join(sorted(unknown)), file=sys.stderr)
        return 1
    be_patient()
    years = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {}
    points = {what: shared(spots, what) for what in NEAR}
    tides: dict = {}
    done = True
    for spot in spots + resorts:
        if ids and spot["id"] not in ids:
            continue
        try:
            if spot["id"] in points["waves"]:
                years[spot["id"]] = year_of(spot, {what: points[what][spot["id"]] for what in NEAR}, cfg, tides)
            else:
                years[spot["id"]] = ski_year_of(spot, cfg)
        except sw.QuotaExhausted as e:
            print(f"stopped at {spot['id']}: {e}. What has come is kept: run it again tomorrow.", file=sys.stderr)
            done = False
            break
        print(f"{spot['id']:26s} {sum(years[spot['id']]['good']):4d} days a year   {years[spot['id']]}", flush=True)
    OUT.write_text("{\n" + ",\n".join(f"{json.dumps(s['id'])}: {json.dumps(years[s['id']])}" for s in spots + resorts if s["id"] in years) + "\n}\n",
                   encoding="utf-8", newline="\n")
    print(sw.NET.report())
    return 0 if done else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
