"""Scoring cases for tests/page_parity.mjs: what surfwindows.py makes of them, as JSON on stdout.

The page has its own port of the scoring rules (it re-scores a single wave model in the browser).
This writes spots, wave trains, winds, tides and thunderstorms together with Python's answers, so the port can
be held to them.
"""
import itertools
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import surfwindows as sw  # noqa: E402

CFG = sw.load_config()
SPOTS = {s["id"]: s for s in CFG["spots"]}
FAKE = {"id": "fake-table", "facing_deg": 200, "profile": "groundswell", "exposure": 0.8,
        "coast": {"reach": [round(0.15 + 0.8 * abs(((d - 210 + 180) % 360) - 180) / 180, 2) for d in range(0, 360, 10)][::-1],
                  "window": [170, 250], "from": 210}}
PICK = ["scheveningen", "wijk-aan-zee", "zandvoort", "ribeira-dilhas", "imsouane-bay", "mareta", "carcavelos", "supertubos",
        "barceloneta", "el-confital"]      # a coast table with a blocked arc and home water; a sheltered reef with its own exposure
TRAIN_SETS = [
    [(0.45, 310, 8)], [(0.6, 310, 8)], [(0.9, 300, 5)], [(1.3, 310, 8)], [(1.8, 310, 7)], [(1.4, 90, 4)],
    [(1.3, 220, 8)], [(2.6, 285, 6.3)], [(0.7, 300, 12)], [(3.0, 300, 12)], [(1.8, 300, 13)], [(5.0, 300, 15)],
    [(0.9, 300, 17)], [(1.2, 300, 13), (1.5, 0, 5)], [(1.3, 285, 14.6), (0.5, 337, 6.4)],
    [(0.6, 287, 6.7), (1.5, 270, 5.1)], [(2.2, 320, 11), (0.8, 200, 9), (1.1, 350, 4.5)], [(1.1, 355, 9)], [(1.1, 5, 9)],
    [(2.5, 150, 10)], [(0.8, 250, 16), (0.8, 20, 3.5)],
]
WINDS = [(3, 100), (6, 110), (10, 120), (15, 220), (25, 300), (7, 20), (19, 200)]
# The tide: copies of a home-water beach and an ocean beach that like each band, with and without a flow, and one
# that says "all". States are (level, rising, range in metres); the last two are a sea that hardly moves and no tide.
LIKES = [dict(SPOTS[base], id=f"{base}/{band}/{flow}", tide=band, tide_flow=flow)
         for base in ("scheveningen", "supertubos") for band in [*sw.TIDE["bands"], "all"] for flow in (None, "rising", "falling")]
TIDES = [(level, rising, 1.8) for level in (0.0, 0.05, 0.2, 0.29, 0.3, 0.35, 0.36, 0.42, 0.5, 0.6, 0.61, 0.65, 0.7, 0.71, 0.86, 1.0)
         for rising in (True, False)] + [(0.5, True, 0.2), None]
TIDE_DAYS = [([(1.3, 310, 8)], (6, 110)), ([(0.9, 300, 7)], (10, 200)), ([(0.6, 310, 8)], (3, 100)), ([(1.8, 300, 13)], (15, 220))]
SKIES = [95, 96, 99, 3, 80]            # WMO weather codes: three thunderstorms, overcast, showers


def page_spot(spot: dict) -> dict:
    """The fields of a spot as to_data() hands them to the page."""
    d = {"id": spot["id"], "facing": spot["facing_deg"], "from": sw.swell_from(spot), "good": sw.good_arc(spot),
         "blocked": spot.get("blocked_swell_dir"), "profile": spot.get("profile", "windswell"),
         "exposure": spot.get("exposure", 1), "wave": spot.get("wave"), "rt": sw.coast_table(spot),
         "rts": sw.reach_for_page(spot),
         "tide_pref": spot.get("tide") if spot.get("tide") in sw.TIDE["bands"] else None,
         "tide_flow": spot.get("tide_flow") if spot.get("tide") in sw.TIDE["bands"] else None,
         "tide_out": spot.get("tide_out") if spot.get("tide") in sw.TIDE["bands"] else None}
    return {k: v for k, v in d.items() if v is not None}


def model_blocks() -> list[dict]:
    """One hour of each model's answer, as the API shapes it for a single-model request (no suffix)."""
    blocks = [
        ("ncep_gfswave025", {"wave_height": 1.4, "wave_direction": 290, "swell_wave_height": 1.3, "swell_wave_direction": 285,
                             "swell_wave_period": 14.6, "secondary_swell_wave_height": 0.5,
                             "secondary_swell_wave_direction": 337, "secondary_swell_wave_period": 6.4,
                             "wind_wave_height": 0.0, "wind_wave_direction": 0, "wind_wave_period": None}),
        ("meteofrance_wave", {"wave_height": 1.0, "wave_direction": 300, "swell_wave_height": 1.0, "swell_wave_direction": 300,
                              "swell_wave_period": 10.0, "wind_wave_height": 0.3, "wind_wave_direction": 20, "wind_wave_period": 3.0}),
        ("ecmwf_wam025", {"wave_height": 1.4, "wave_direction": 296, "wave_peak_period": 15.2, "wave_period": 11.0}),
        ("gwam", {"wave_height": 0.7, "wave_direction": 310, "swell_wave_height": 0.6, "swell_wave_peak_period": 7.0}),
        ("ncep_gfswave025", {"wave_height": 2.1, "wave_direction": 270, "swell_wave_height": 0.0, "swell_wave_direction": 0,
                             "wind_wave_height": 0.0, "wind_wave_direction": 0}),
        ("era5", {"wave_height": 1.2, "wave_direction": 300, "wave_period": 6.0}),
    ]
    out = []
    for model, fields in blocks:
        m = {f"{k}_{model}": [v] for k, v in fields.items()}
        out.append({"model": model, "hourly": {k: [v] for k, v in fields.items()},
                    "trains": [list(t) for t in sw.trains_of(m, "_" + model, 0)]})
    return out


def case(spot: dict, trains: list, wind: tuple, tide: tuple | None = None, sky: int | None = None) -> dict:
    """One hour at one spot, with Python's score, and with the tide and the sky as to_data() hands them to the page."""
    size, period, direction = sw.surf_of(trains, spot)
    level, rising, swing = tide or (None, None, None)
    hour = sw.Hour(time=datetime(2026, 11, 24, 10, tzinfo=timezone.utc), wave_h=1.0, wave_t=period, wave_dir=direction,
                   wind_kn=wind[0], wind_dir=wind[1], gust_kn=wind[0] * 1.6, daylight=True, surf_h=round(size, 2),
                   weather=sky, tide_level=level, tide_rising=rising, tide_range=swing)
    score, state = sw.score_hour(hour, spot), sw.tide_of(hour)
    return {"spot": spot["id"], "trains": [list(t) for t in trains], "wind": list(wind), "sf": hour.surf_h,
            "wt": round(period, 1), "wd": round(direction), "dom": [period, direction], "wg": hour.gust_kn, "wl": hour.left, "score": score, "kind": hour.wind_kind, "wc": -1 if sky is None else sky,
            "tl": state[0] if state else None, "tf": "-" if not state else "r" if state[1] else "f"}


def main() -> None:
    spots = [SPOTS[i] for i in PICK] + [FAKE]
    cases = [case(spot, trains, wind) for spot, (trains, wind) in itertools.product(spots, zip(TRAIN_SETS * 2, itertools.cycle(WINDS)))]
    cases += [case(spot, trains, wind, tide=tide) for spot, (trains, wind), tide in itertools.product(LIKES, TIDE_DAYS, TIDES)]
    cases += [case(spot, trains, wind, tide=tide, sky=sky)
              for spot, (trains, wind), tide, sky in itertools.product([*spots, LIKES[0]], TIDE_DAYS[:2], (None, TIDES[8]), SKIES)]
    json.dump({"page": json.loads(sw.to_data(dict(CFG, spots=[]), {}, {}, datetime.now(timezone.utc))[len("window.SURF="):].rstrip().rstrip(";")),
               "spots": {s["id"]: page_spot(s) for s in spots + LIKES}, "cases": cases, "blocks": model_blocks()}, sys.stdout)


if __name__ == "__main__":
    main()
