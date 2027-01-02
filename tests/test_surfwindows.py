import io
import json
import shutil
import math
import re
import sys
import threading
import urllib.error
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import pytest  # noqa: E402

import surfwindows as sw  # noqa: E402

UTC = timezone.utc
CFG = sw.load_config()
for _resort in CFG["resorts"]:                          # the tests below are about the rules themselves:
    _resort["bias"] = 0.0                               # the home mountain is judged in a test of its own
SPOTS = {s["id"]: s for s in CFG["spots"]}
SCHEV = {k: v for k, v in SPOTS["scheveningen"].items() if k != "cells"}      # read at the nearest points; the grid has tests of its own


def hr(h, t, d, wind, wdir, daylight=True, time=None):
    return sw.Hour(time=time or datetime(2026, 11, 24, 10, tzinfo=UTC), wave_h=h, wave_t=t,
                   wave_dir=d, wind_kn=wind, wind_dir=wdir, gust_kn=wind * 1.3, daylight=daylight)


def told(size, period, knots, off, spot=None, gust=None, past=()):
    """The score of an hour by the size at the beach and how far the wind is off the way from the land to the sea."""
    spot = spot or SCHEV
    land = spot["facing_deg"] + 180
    hour = sw.Hour(time=datetime(2026, 11, 24, 10, tzinfo=UTC), wave_h=size, wave_t=period, wave_dir=spot["facing_deg"], wind_kn=knots,
                   wind_dir=(land + off) % 360, gust_kn=gust or knots * 1.35, daylight=True, surf_h=size,
                   past=[(n, kn, (land + o) % 360) for n, kn, o in past])
    score = sw.score_hour(hour, spot)
    return (score, hour.expert) if spot.get("_expert") else score


def test_short_period_small_swell_is_flat():
    # the Nov 2026 miss: ~0.8-1 m at 5 s looked fine on the model, was flat
    assert sw.score_hour(hr(0.9, 5, 300, 6, 100), SCHEV) <= 2.5


def test_days_at_scheveningen():
    # 1 January 2027, the owner in the water from noon to three: really good at noon, somebody in the barrel on a soft-top, about a 7
    assert 6.5 <= told(1.0, 6.3, 13, 15, gust=23) <= 7.5
    # Sunday 3 January 2027: 1.7 m with 14 knots from the sea, a wall of white water to get through. Not a day for the calendar
    assert told(1.67, 7.8, 13.9, 163, gust=20) < CFG["min_score"] and told(1.59, 7.2, 15.1, 146, gust=20) < 4.5
    # the same waves with the wind from the land are another story
    assert told(1.67, 7.8, 13.9, 0, gust=20) >= 8


def test_one_bad_thing_spoils_an_hour_and_nothing_buys_it_back():
    for profile, spot, size, period in (("windswell", SCHEV, 1.2, 8), ("groundswell", SPOTS["ribeira-dilhas"], 1.6, 13)):
        best = told(size, period, 4, 0, spot)
        assert best >= 8.5, profile
        assert told(size, period, 19, 180, spot) <= 3.7 and told(size, period, 26, 180, spot) <= 2     # blown out
        assert told(size, period, 40, 0, spot) <= 1.5                                    # a gale from the land as well
        assert told(size, period, 25, 0, spot) <= sw.GALE["cap"] and told(size, period, 12, 0, spot, gust=36) <= sw.GALE["cap"]
        assert told(0.1, period, 4, 0, spot) == 0 and told(5.5, period, 4, 0, spot) == 0          # nothing to ride, nobody belongs there
    assert told(1.2, 4, 4, 0) <= 2.5                                                     # four seconds apart


def test_the_score_has_no_steps():
    """A degree, a knot or a tenth of a second is never worth more than a little: the sum of points before went from 3.5 to 7 when
    the wind turned by one degree."""
    for spot, size, period in ((SCHEV, 1.2, 6.3), (SPOTS["ribeira-dilhas"], 1.4, 11), (SPOTS["supertubos"], 1.4, 13)):
        line = lambda f, xs: [f(x) for x in xs]      # noqa: E731
        for row in (line(lambda o: told(size, period, 15, o, spot), range(0, 181)), line(lambda k: told(size, period, k, 30, spot), range(0, 25)),
                    line(lambda t: told(size, 4 + t / 10, 8, 20, spot), range(0, 120)), line(lambda m: told(m / 50, period, 8, 20, spot), range(0, 250))):
            assert max(abs(a - b) for a, b in zip(row, row[1:])) <= 0.6, spot["id"]
        for o in (0, 45, 90, 180):           # and more wind never makes a better hour, whatever blew before
            for past in ((), ((1, 20, 180),), ((1, 20, 90), (3, 25, 180))):
                row = line(lambda k: told(size, period, k, o, spot, past=past), range(0, 45))
                assert row == sorted(row, reverse=True), (spot["id"], o, past)


def test_a_sea_that_was_blown_over_is_not_glass_at_once():
    calm = told(1.2, 8, 5, 0)
    hour_ago, three, six = (told(1.2, 8, 5, 0, past=((n, 20, 180),)) for n in (1, 3, 6))
    assert hour_ago < three < six == calm and calm - hour_ago <= 1.5
    hours = [hr(1.2, 8, 310, kn, d, time=datetime(2026, 11, 24, 8 + i, tzinfo=UTC)) for i, (kn, d) in enumerate([(20, 300), (20, 300), (5, 120)])]
    sw.with_past(hours)
    assert hours[2].past == [(1, 20, 300), (2, 20, 300)] and hours[0].past == []


def test_too_big_goes_by_the_kind_of_wave_and_an_expert_hears_of_it():
    open_, heavy, point = ({**SPOTS["ribeira-dilhas"], "wave": w, "_expert": True} for w in ("open", "heavy", "point"))
    size = {s["id"]: s.get("wave") for s in CFG["spots"]}
    assert size["supertubos"] == "heavy" and size["anchor-point"] == "point" and size["imsouane-bay"] == "bay"
    assert {w for w in size.values() if w} == set(sw.SCORING["groundswell"]["size"]) - {"open"}
    a, b, c = (told(2.4, 13, 5, 0, s)[0] for s in (heavy, open_, point))
    assert a < b < c
    score, expert = told(2.7, 14, 6, 0, heavy)
    assert score <= 5 and expert >= 7                                     # too heavy for most, a day for who wants it so
    assert told(2.7, 14, 20, 180, heavy)[1] is None and told(1.2, 14, 6, 0, heavy)[1] is None and told(6.0, 16, 6, 0, heavy) == (0.0, None)


def test_every_surf_spot_says_what_it_is_judged_by():
    for spot in sw.load_config()["spots"]:
        assert set(spot["bias_why"]) == {"en", "tr", "nl", "pt", "es", "de", "fr", "ar"} and all(spot["bias_why"].values()), spot["id"]
        assert spot["name"] in spot["bias_why"]["en"] and "+1" not in spot["bias_why"]["en"] and "bias" not in spot


def test_a_home_mountain_lifts_a_small_range_and_no_veto():
    cfg = sw.load_config()
    resorts = {r["id"]: r for r in cfg["resorts"]}
    assert resorts["uludag"]["bias"] > 0 and resorts["uludag"]["bias_why"] and resorts["st-anton"]["bias"] == 0
    plain, home = sw.score_ski(ski()), sw.score_ski(ski(), resorts["uludag"])
    lift = resorts["uludag"]["bias"]
    assert home == pytest.approx(plain if plain >= sw.HOME_UP_TO else min(sw.HOME_UP_TO, plain + lift))
    assert sw.score_ski(ski(), resorts["st-anton"]) == plain
    # rain, a storm and bare ground are what they are on every mountain
    assert sw.score_ski(ski(rain=2.0, temp=3), resorts["uludag"]) <= 1.5
    assert sw.score_ski(ski(depth=5), resorts["uludag"]) <= 3.5


def test_half_a_metre_is_mild_surf_not_flat():
    # at Scheveningen 0.5-0.6 m and up means mild surf; under that it is flat
    assert 5 <= told(0.55, 8, 4, 0) <= 6.5
    assert told(0.3, 8, 4, 0) <= 2.5 and told(0.2, 8, 4, 0) <= 1.5


def test_real_day_scores_high():
    assert sw.score_hour(hr(1.3, 8, 310, 6, 110), SCHEV) >= 8


def test_sw_swell_blocked_and_sw_wind_cross():
    good = sw.score_hour(hr(1.3, 8, 300, 10, 120), SCHEV)
    sw_case = sw.score_hour(hr(1.3, 8, 220, 10, 220), SCHEV)
    assert sw_case < good - 2


def test_strong_onshore_kills_it():
    assert sw.score_hour(hr(1.8, 7, 310, 22, 300), SCHEV) < 4


def test_waves_heading_out_to_sea_are_flat():
    # a strong easterly builds wind sea a few km out, but it travels away from a west-facing beach
    assert sw.score_hour(hr(1.4, 4, 90, 18, 90), SCHEV) <= 1


def test_arc_wraps_north():
    assert sw.in_arc(350, [260, 20]) and sw.in_arc(10, [260, 20]) and not sw.in_arc(90, [260, 20])


def test_groundswell_profile():
    spot = SPOTS["ribeira-dilhas"]                       # Atlantic reef, faces 290, so 110 is offshore
    clean = sw.score_hour(hr(1.8, 13, 300, 8, 110), spot)
    assert clean >= 8
    assert sw.score_hour(hr(1.8, 6, 300, 8, 110), spot) < clean - 3     # same size as wind chop
    assert sw.score_hour(hr(5.0, 15, 300, 8, 110), spot) <= 3           # too big


def test_exposure_scales_the_swell():
    bay = SPOTS["imsouane-bay"]                          # sheltered bay: only part of the swell gets in
    assert bay["exposure"] < 1 and bay["swell_from"] != bay["facing_deg"]
    offshore = (bay["facing_deg"] + 180) % 360
    assert sw.score_hour(hr(0.7, 12, 300, 5, offshore), bay) < 5        # under half a metre inside the bay
    assert sw.score_hour(hr(3.0, 12, 300, 5, offshore), bay) >= 7


def test_swell_from_the_side_arrives_smaller():
    mareta = SPOTS["mareta"]                             # faces south; north-west swell has to wrap in
    offshore = (mareta["facing_deg"] + 180) % 360
    assert sw.swell_reach(mareta, sw.swell_from(mareta)) == 1
    assert 0 < sw.swell_reach(mareta, 310) < 0.8
    assert sw.swell_reach(mareta, 20) == 0
    direct = sw.score_hour(hr(2.5, 13, sw.swell_from(mareta), 5, offshore), mareta)
    assert sw.score_hour(hr(2.5, 13, 310, 5, offshore), mareta) < direct


def test_spots_file_is_valid():
    ids = [s["id"] for s in CFG["spots"]]
    assert len(ids) == len(set(ids)) and len(ids) > 100
    for s in CFG["spots"]:
        assert s["country"] in sw.COUNTRIES and s.get("profile", "windswell") in sw.PROFILES, s["id"]
        for k in ("marine", "beach"):
            assert -90 <= s[k]["lat"] <= 90 and -180 <= s[k]["lon"] <= 180, s["id"]
        assert 0 <= s["facing_deg"] < 360 and 0 < s.get("exposure", 1) <= 2, s["id"]
        assert s["name"] and s["tz"].count("/") == 1 and str(sw.zone(s["tz"])) == s["tz"], s["id"]      # a zone that exists
        assert s.get("webcam", "https://").startswith("https://"), s["id"]
        if "cam" in s:                         # a player the page can show itself; the webcam link stays next to it
            assert s["cam"].startswith("https://") and "webcam" in s, s["id"]
        # the tide a spot works at, and the way the water has to run: optional, and only these words
        assert s.get("tide", "all") in {*sw.TIDE["bands"], "all"} and s.get("tide_flow", "rising") in ("rising", "falling"), s["id"]
        if "coast" in s:                       # from coast.json: reach for swell from 0, 10, ... 350 degrees
            assert len(s["coast"]["reach"]) == 36 and all(0 <= v <= 1 for v in s["coast"]["reach"]), s["id"]
            assert len(s["coast"]["window"]) == 2 and 0 <= s["coast"]["from"] < 360, s["id"]
    assert set(CFG["calendar_spots"]) <= set(ids)
    # every country that has spots is named for the page, and the Canary Islands keep their own clock
    assert {s["country"] for s in CFG["spots"]} == set(sw.COUNTRIES)
    assert all((s["tz"] == "Atlantic/Canary") == (s["region"] == "Canary Islands") for s in CFG["spots"] if s["country"] == "ES")


def fake_fetch_factory(start):
    def fetch(spot, days):
        hours = []
        for i in range(days * 24):
            t = start + timedelta(hours=i)
            day = 7 <= t.hour < 16
            good = i // 24 == 1  # only tomorrow is good
            hours.append(sw.Hour(time=t, wave_h=1.4 if good else 0.6, wave_t=8 if good else 4,
                                 wave_dir=305, wind_kn=7, wind_dir=110, gust_kn=10, daylight=day))
        return hours
    return fetch


def read_data(tmp_path):
    text = (tmp_path / "docs" / "data.js").read_text(encoding="utf-8")
    assert text.startswith("window.SURF=") and text.rstrip().endswith(";")
    return json.loads(text[len("window.SURF="):].rstrip().rstrip(";"))


def events(path):
    return path.read_bytes().decode().count("BEGIN:VEVENT")


def test_a_window_ends_at_sunset():
    # 1 January 2027 at Scheveningen: the hour from 16:00 is light when it begins, the sun is gone at 16:41
    start, sunset = datetime(2027, 1, 1, 13, tzinfo=UTC), datetime(2027, 1, 1, 15, 41, tzinfo=UTC)
    hours = [hr(1.4, 8, 305, 7, 110, time=start + timedelta(hours=i)) for i in range(3)]
    hours[-1].dark = sunset
    assert [(w.start, w.end) for w in sw.find_windows(hours, SCHEV, CFG, start)] == [(start.isoformat(), sunset.isoformat())]
    hours[-1].dark = None
    assert sw.find_windows(hours, SCHEV, CFG, start)[0].end == (start + timedelta(hours=3)).isoformat()


def test_end_to_end(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV])
    wins = sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert len(wins) == 1
    w = wins[0]
    assert w.start.startswith("2026-11-24T07") and w.end.startswith("2026-11-24T16")
    ics = (tmp_path / "docs" / "surf.ics").read_bytes().decode()
    assert ics.startswith("BEGIN:VCALENDAR\r\n") and ics.count("BEGIN:VEVENT") == 1
    flat = ics.replace("\r\n ", "")                    # unfolded
    link = CFG["feed_base"] + "#spot=scheveningen"     # every event links back to its spot on the page
    assert "URL:" + link in flat and "Full forecast: " + link in flat
    assert all(len(l.encode()) <= 75 for l in ics.split("\r\n"))

    data = read_data(tmp_path)
    spot = data["spots"][0]
    assert spot["id"] == "scheveningen" and data["defaults"] == CFG["calendar_spots"]
    assert spot["cam"] == SCHEV["cam"] and spot["cam"].startswith("https://www.youtube-nocookie.com/embed/")
    n = len(spot["t"])
    assert len(spot["score"]) == len(spot["wh"]) == len(spot["kind"]) == len(spot["day"]) == n
    # hourly at first; later every hour from two before light to two after dark, and the night in 3-hour blocks
    steps = [b - a for a, b in zip(spot["t"], spot["t"][1:])]
    assert set(steps) <= {1, 2, 3} and 24 * CFG["hourly_days"] < n < 24 * CFG["forecast_days"]
    lit = [i for i, c in enumerate(spot["day"]) if c == "1"]
    assert all(b - a == 1 for i in lit[:-1] for a, b in [(spot["t"][i], spot["t"][i + 1])] if spot["day"][i + 1] == "1")
    assert len(spot["windows"]) == 1 and spot["windows"][0]["best"] == w.best
    assert max(spot["score"]) == w.best          # thinning the far-out days never drops a day's best hour
    assert set(data["profiles"]) == set(sw.PROFILES)

    # next day's run: yesterday's window is past and kept, future ones replaced
    later = datetime(2026, 11, 25, 4, tzinfo=UTC)
    wins2 = sw.run(cfg, later, fetch=fake_fetch_factory(later.replace(hour=0)), out_dir=tmp_path)
    starts = sorted(w.start[:10] for w in wins2)
    assert starts == ["2026-11-24", "2026-11-26"]
    assert (tmp_path / "FORECAST.md").exists()
    assert events(tmp_path / "docs" / "cal" / "scheveningen.ics") == 2     # its own feed keeps the history too


def test_stricter_calendar_feeds(tmp_path):
    # the subscribe pop-up offers "only from 7/10" and so on: one more feed per spot and score, in docs/cal/<score>/
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)

    def fetch(spot, days):                      # tomorrow: clean until 11:00 (9/10), then a cross wind (6.5/10)
        hours = fake_fetch_factory(now.replace(hour=0))(spot, days)
        for h in hours:
            if h.time.day == 24 and h.time.hour >= 11:
                h.wind_kn, h.wind_dir, h.gust_kn = 14, 210, 17
        return hours

    cfg = dict(CFG, spots=[SCHEV, SPOTS["zandvoort"]], calendar_spots=["scheveningen"], calendar_scores=[6, 7, 10])
    sw.run(cfg, now, fetch=fetch, out_dir=tmp_path)
    cal = tmp_path / "docs" / "cal"
    feeds = {n: (cal / n / "scheveningen.ics").read_bytes().decode().replace("\r\n ", "") for n in ("6", "7", "10")}
    plain = (cal / "scheveningen.ics").read_bytes().decode().replace("\r\n ", "")
    assert "DTSTART:20261124T070000Z" in plain and "DTEND:20261124T160000Z" in plain
    assert "DTSTART:20261124T070000Z" in feeds["6"] and "DTEND:20261124T160000Z" in feeds["6"]
    assert "DTSTART:20261124T070000Z" in feeds["7"] and "DTEND:20261124T110000Z" in feeds["7"]     # only the clean hours
    assert feeds["10"].startswith("BEGIN:VCALENDAR") and feeds["10"].count("BEGIN:VEVENT") == 0      # valid and empty
    assert "7/10 and up" in feeds["7"]                                                               # the calendar's name says so
    uid = lambda text: [l for l in text.split("\r\n") if l.startswith("UID:")]
    assert len(uid(feeds["7"])) == 1 and uid(feeds["7"]) != uid(plain) and uid(feeds["7"]) != uid(feeds["6"])
    assert (cal / "7" / "zandvoort.ics").exists()
    assert read_data(tmp_path)["cal_scores"] == [5, 6, 7, 10]

    # a spot that is taken out loses its stricter feeds too, and so does a score that is no longer offered
    sw.run(dict(cfg, spots=[SCHEV], calendar_scores=[7]), now, fetch=fetch, out_dir=tmp_path)
    assert (cal / "7" / "scheveningen.ics").exists() and not (cal / "7" / "zandvoort.ics").exists()
    assert not (cal / "6").exists() and not (cal / "10").exists()


def test_data_file_carries_the_surf_and_the_coast(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    sheltered = dict(SPOTS["zandvoort"], coast={"reach": [0.5] * 36, "window": [240, 330], "from": 285}, reach_t=None)
    cfg = dict(CFG, spots=[SCHEV, sheltered], calendar_spots=["scheveningen"])
    wins = sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    data = read_data(tmp_path)
    schev, zand = data["spots"]
    assert len(schev["sf"]) == len(schev["score"]) and max(schev["sf"]) == 1.4      # 1.4 m at 8 s, wide open: all of it
    assert "rt" not in schev                                    # its swell window is set by hand
    assert zand["rt"] == [0.5] * 36 and zand["good"] == [240, 330] and zand["from"] == 285
    assert max(zand["sf"]) == 0.7                               # half of it gets in
    assert "rts" not in zand and "rts" not in schev             # neither goes by the sea floor
    assert data["profiles"]["windswell"]["ref_t"] == 8 and data["profiles"]["groundswell"]["ref_t"] == 12
    assert data["trains"] == {"mean_models": ["meteofrance_wave"], "to_peak": 1.18}     # the page reads wave trains itself
    # the calendar says both: what is at sea and what breaks at the beach
    text = wins[0].description
    assert "at sea" in text and "at the beach" in text and "1.4m  8.0s  NW   1.4m" in text


def test_main_feed_has_only_the_calendar_spots(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV, SPOTS["wijk-aan-zee"], SPOTS["zandvoort"]], calendar_spots=["scheveningen"])
    wins = sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert {w.spot_id for w in wins} == {"scheveningen"}
    assert events(tmp_path / "docs" / "surf.ics") == 1
    cal = tmp_path / "docs" / "cal"
    assert sorted(p.stem for p in cal.glob("*.ics")) == ["scheveningen", "wijk-aan-zee", "zandvoort"]
    assert events(cal / "zandvoort.ics") == 1                # every spot still gets its own feed
    assert len(read_data(tmp_path)["spots"]) == 3
    assert "Zandvoort" not in (tmp_path / "FORECAST.md").read_text(encoding="utf-8")

    # a spot that leaves the config loses its feed; a failed fetch keeps the old one
    def flaky(spot, days):
        if spot["id"] == "wijk-aan-zee":
            raise OSError("api down")
        return fake_fetch_factory(now.replace(hour=0))(spot, days)
    sw.run(dict(cfg, spots=cfg["spots"][:2]), now, fetch=flaky, out_dir=tmp_path)
    assert sorted(p.stem for p in cal.glob("*.ics")) == ["scheveningen", "wijk-aan-zee"]
    assert events(cal / "wijk-aan-zee.ics") == 1


def test_quota_exhausted_publishes_what_arrived(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV, SPOTS["wijk-aan-zee"], SPOTS["zandvoort"]], fetch_workers=1)   # one at a time
    asked = []

    def fetch(spot, days):
        asked.append(spot["id"])
        if len(asked) == 2:
            raise sw.QuotaExhausted("Hourly API request limit exceeded")
        return fake_fetch_factory(now.replace(hour=0))(spot, days)
    sw.run(cfg, now, fetch=fetch, out_dir=tmp_path)
    assert asked == ["scheveningen", "wijk-aan-zee"]                 # the third spot is never asked for
    assert [s["id"] for s in read_data(tmp_path)["spots"]] == ["scheveningen"]

    # after a full run, a run that loses spots keeps their previous data on the page
    sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    asked.clear()
    sw.run(cfg, now, fetch=fetch, out_dir=tmp_path)
    assert [s["id"] for s in read_data(tmp_path)["spots"]] == ["scheveningen", "wijk-aan-zee", "zandvoort"]


def test_merge_api_shape():
    times = ["2026-11-24T07:00", "2026-11-24T08:00", "2026-11-24T09:00"]
    marine = {"hourly": {"time": times, "wave_height": [1.2, None, 1.3], "wave_direction": [300, 300, 310],
                         "wave_period": [6, 6, 6], "wave_peak_period": [8, 8, None]}}
    weather = {"hourly": {"time": times, "wind_speed_10m": [5, 5, 6], "wind_direction_10m": [100, 100, 110],
                          "wind_gusts_10m": [8, 8, 9], "weather_code": [0, 3, 61], "temperature_2m": [9.4, 9, 8]},
               "daily": {"sunrise": ["2026-11-24T07:20"], "sunset": ["2026-11-24T15:40"]}}
    tide = {"hourly": {"time": times, "sea_level_height_msl": [0.4, 0.1, -0.3], "sea_surface_temperature": [9.1, 9.1, 9.0]}}
    hours = sw.merge(marine, weather, tide)
    assert len(hours) == 2                      # null wave height skipped
    assert [h.tide for h in hours] == [0.4, -0.3] and [h.sst for h in hours] == [9.1, 9.0]
    assert hours[0].daylight                    # 07:00 within sunrise-30min
    assert hours[1].wave_t == 6                 # falls back to mean period
    assert (hours[1].weather, hours[1].temp_c) == (61, 8)


def test_merge_uses_median_of_models():
    # the real request asks for several wave models; keys come back suffixed with the model name
    times = ["2026-11-24T10:00", "2026-11-24T11:00"]
    marine = {"hourly": {
        "time": times,
        "wave_height_ewam": [0.6, None], "wave_direction_ewam": [300, None],
        "swell_wave_height_ewam": [0.5, None], "swell_wave_peak_period_ewam": [7.0, None],
        "wind_wave_height_ewam": [0.2, None], "wind_wave_peak_period_ewam": [2.0, None],
        "wave_height_gwam": [0.7, 0.8], "wave_direction_gwam": [310, 320],
        "swell_wave_height_gwam": [0.1, 0.1], "swell_wave_peak_period_gwam": [9.0, 9.0],
        "wind_wave_height_gwam": [0.6, 0.7], "wind_wave_peak_period_gwam": [4.0, 4.0],
        "wave_height_ecmwf_wam025": [1.3, 1.2], "wave_direction_ecmwf_wam025": [330, 330],
        "wave_peak_period_ecmwf_wam025": [6.0, 5.0], "wave_period_ecmwf_wam025": [4.5, 4.0],
        # a model that does not cover this sea answers zeros, not nulls; it must not drag the median down
        "wave_height_ncep_gfswave025": [0.0, 0.0], "wave_direction_ncep_gfswave025": [0, 0],
        "wave_period_ncep_gfswave025": [0.0, 0.0],
    }}
    weather = {"hourly": {"time": times, "wind_speed_10m": [5, 5], "wind_direction_10m": [100, 100],
                          "wind_gusts_10m": [8, 8]},
               "daily": {"sunrise": ["2026-11-24T07:20"], "sunset": ["2026-11-24T15:40"]}}
    a, b = sw.merge(marine, weather)
    assert (a.wave_h, a.wave_lo, a.wave_hi, a.n_models) == (0.7, 0.6, 1.3, 3)       # one model's outlier does not count
    assert a.wave_t == 6.0          # median of peak periods: swell 7 (ewam), wind sea 4 (gwam), 6 (ecmwf)
    assert a.wave_dir == 300        # direction from the finest model that has data
    assert (b.wave_h, b.n_models, b.wave_dir) == (1.0, 2, 320)   # ewam has run out
    assert b.wave_t == 4.5
    assert a.weather is None and a.tide is None      # weather and tide are optional


# --------------------------------------------------------------------------- the tide and the sky

BEACH = {k: v for k, v in SCHEV.items() if k not in ("tide", "tide_flow", "tide_out")}      # Scheveningen without a tide of its own:
                                                                                # these tests give it the one they are about


def sine_tide(n, metres=0.9):
    """Hourly sea levels of a 12.4-hour tide: low water at hour 0, high water at 6.2, 18.6 and exactly at hour 31."""
    return [-metres * math.cos(2 * math.pi * i / 12.4) for i in range(n)]


def at_tide(level, rising=True, swing=1.8, h=1.3):
    """A decent hour at Scheveningen (6.5 by itself: 1.3 m at 8 s, a 10 kn cross wind) at some state of the tide."""
    hour = hr(h, 8, 310, 10, 200)
    hour.tide_level, hour.tide_rising, hour.tide_range = level, rising, swing
    return hour


def test_merge_reads_where_each_hour_stands_in_the_tide():
    n = 48
    times = [f"2026-11-{24 + i // 24}T{i % 24:02d}:00" for i in range(n)]
    marine = {"hourly": {"time": times, "wave_height": [1.2] * n, "wave_direction": [300] * n, "wave_peak_period": [8] * n}}
    weather = {"hourly": {"time": times, "wind_speed_10m": [5] * n, "wind_direction_10m": [100] * n, "wind_gusts_10m": [8] * n},
               "daily": {"sunrise": ["2026-11-24T07:20", "2026-11-25T07:20"], "sunset": ["2026-11-24T15:40", "2026-11-25T15:40"]}}
    tide = {"hourly": {"time": times[:44], "sea_level_height_msl": sine_tide(44)}}       # the tide model stops before the waves do
    hours = sw.merge(marine, weather, tide, SCHEV)
    low, high = hours[25], hours[31]                    # low water at 24.8 hours, high water at 31
    assert (low.tide_level, low.tide_rising) == (0.0, True) and (high.tide_level, high.tide_rising) == (1.0, False)
    between = [h.tide_level for h in hours[25:32]]
    assert all(h.tide_rising for h in hours[25:31]) and between == sorted(between) and 0.4 < hours[28].tide_level < 0.6
    assert not hours[24].tide_rising and not hours[32].tide_rising          # still going out before, going out again after
    assert all(h.tide_range == pytest.approx(1.8, abs=0.05) for h in hours[5:39])      # 0.9 m either side of the mean
    # no state where less than a whole tide is in view (the ends of the series) and where there is no tide at all
    assert hours[0].tide == pytest.approx(-0.9) and hours[0].tide_level is None and hours[40].tide_level is None
    assert hours[45].tide is None and (hours[45].tide_level, hours[45].tide_rising, hours[45].tide_range) == (None, None, None)
    assert sw.tide_states([0.3] * 30) == [None] * 30    # a sea that does not move has no low and no high water


def test_the_tide_counts_at_a_spot_that_says_which_one_it_likes():
    T = sw.TIDE
    near = lambda x: pytest.approx(x, abs=0.11)      # noqa: E731
    likes_low = dict(BEACH, tide="low")
    base = sw.score_hour(at_tide(None, None, None), likes_low)          # an hour without a tide state: no part
    assert base == sw.score_hour(hr(1.3, 8, 310, 10, 200), BEACH) >= 5
    low, high = sw.score_hour(at_tide(0.0), likes_low), sw.score_hour(at_tide(1.0), likes_low)
    assert low == near(base + T["inside"]) and high == near(base + T["outside"])
    assert sw.score_hour(at_tide(0.35), likes_low) == low               # the band's own edge is still inside
    assert sw.score_hour(at_tide(0.42), likes_low) == near(base - 0.3)  # a fifth of the way out: a fifth of the points
    assert sw.score_hour(at_tide(0.7), likes_low) == sw.score_hour(at_tide(0.9), likes_low) == high    # no further than that
    for name, (lo, hi) in T["bands"].items():           # every band rewards its own middle and nothing else
        spot = dict(BEACH, tide=name)
        assert sw.score_hour(at_tide((lo + hi) / 2), spot) == low, name
        assert all(sw.score_hour(at_tide(x), spot) < base for x in (0.0, 1.0) if not lo <= x <= hi), name
    # no part: a sea that hardly moves (the Mediterranean, the Black Sea), and a spot that names no tide
    assert sw.score_hour(at_tide(1.0, swing=0.2), likes_low) == base and T["min_range"] == 0.5
    assert sw.score_hour(at_tide(1.0, swing=0.5), likes_low) == high
    for plain in (dict(BEACH, tide="all"), BEACH):
        assert sw.score_hour(at_tide(0.0), plain) == sw.score_hour(at_tide(1.0), plain) == base
    # a spot can also say which way the water has to run: at the right height the wrong way earns nothing
    incoming = dict(BEACH, tide="mid", tide_flow="rising")
    assert sw.score_hour(at_tide(0.5, rising=True), incoming) == low
    assert sw.score_hour(at_tide(0.5, rising=False), incoming) == base
    assert sw.score_hour(at_tide(0.5, rising=False), dict(incoming, tide_flow="falling")) == low
    assert sw.score_hour(at_tide(0.5, rising=False), dict(BEACH, tide="mid")) == low
    assert sw.score_hour(at_tide(1.0, rising=True), incoming) == sw.score_hour(at_tide(1.0, rising=False), incoming) < base
    # the right tide does not make waves: a flat sea stays flat
    assert sw.score_hour(at_tide(0.0, h=0.15), likes_low) <= 1


def test_the_wrong_tide_costs_little_on_the_dutch_sandbanks():
    # Scheveningen, 24 December 2026 at 11:00, dead low water: 1.64 m at the beach, 6.7 s from the west-north-west, 15 knots
    # onshore. The full points for the tide made it a 1.5 (2.5 with home water) while at least seven people were surfing.
    # (No day to send anybody to, either: it stays under a window.)
    hour = hr(1.8, 6.7, 279, 15.1, 267)
    hour.surf_h, hour.tide_level, hour.tide_rising, hour.tide_range = 1.64, 0.0, True, 1.7
    assert SCHEV["tide"] == "mid-high" and SCHEV["tide_out"] == -0.5
    assert 2.8 <= sw.score_hour(hour, SCHEV) <= 3.8 < CFG["min_score"]
    assert sw.score_hour(hour, {k: v for k, v in SCHEV.items() if k != "tide_out"}) < 2.8
    # a coast that says nothing keeps the table's, and every Dutch spot has the smaller one
    assert "tide_out" not in SPOTS["ribeira-dilhas"] and all(s["tide_out"] == -0.5 for s in SPOTS.values() if s["country"] == "NL")


def test_a_thunderstorm_is_never_recommended():
    def surf(code, h=1.3):
        hour = hr(h, 8, 310, 6, 110)
        hour.weather = code
        return sw.score_hour(hour, SCHEV)
    assert surf(None) == surf(3) >= 8                    # the real day of the test above, under any other sky
    assert surf(95) == surf(96) == surf(99) == sw.THUNDER_CAP == 2
    assert surf(95, h=0.1) <= 1                         # a ceiling, not a score: a flat sea stays flat
    # on the mountain the lifts stop in lightning, powder or not
    assert sw.score_ski(ski(fresh=25, weather=3)) == sw.score_ski(ski(fresh=25)) >= 9
    assert sw.score_ski(ski(fresh=25, weather=95)) == sw.score_ski(ski(fresh=25, weather=99)) == 2
    assert sw.score_ski(ski(fresh=12, temp=3, rain=1.4, cloud=100, weather=95)) <= 1.5      # the lower ceilings stay


def test_data_files_carry_the_tide_and_the_thunderstorm_rule(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    seas = {}

    def fetch(spot, days):                       # "med" is the same beach on a sea with 20 cm between low and high water
        hours = fake_fetch_factory(now.replace(hour=0))(spot, days)
        sea = seas[spot["id"]] = sine_tide(len(hours), 0.1 if spot["id"] == "med" else 0.9)
        for h, level, state in zip(hours, sea, sw.tide_states(sea)):
            h.tide = level
            h.tide_level, h.tide_rising, h.tide_range = state or (None, None, None)
        return hours

    spots = [dict(BEACH, tide="mid-high", tide_flow="rising"), dict(BEACH, id="med", tide="mid"), dict(BEACH, id="plain", tide="all")]
    sw.run(dict(CFG, spots=spots, calendar_spots=["scheveningen"]), now, fetch=fetch, out_dir=tmp_path)
    data = read_data(tmp_path)
    schev, med, plain = data["spots"]
    n = len(schev["score"])
    assert len(schev["tl"]) == len(schev["tf"]) == len(schev["tide"]) == n and n < len(seas["scheveningen"])     # one per hour kept
    assert all((level is None) == (flow == "-") for level, flow in zip(schev["tl"], schev["tf"])) and set(schev["tf"]) == {"r", "f", "-"}
    # an hour's state is its own in the whole series, also where the nights are thinned to one hour in three
    whole = sw.tide_states(seas["scheveningen"])
    assert schev["tl"] == [whole[i] and whole[i][0] for i in schev["t"]]
    assert schev["tf"] == "".join("-" if not whole[i] else "r" if whole[i][1] else "f" for i in schev["t"])
    assert schev["tl"][0] is None and {0, 1} <= set(schev["tl"])
    assert (schev["tide_pref"], schev["tide_flow"]) == ("mid-high", "rising")
    assert "tl" in plain and "tide_pref" not in plain and "tide_flow" not in plain     # "all": the state is there, no wish
    assert "tide" in med and "tl" not in med and "tf" not in med and med["tide_pref"] == "mid"       # too little tide to count
    assert data["rules"] == {"thunder": [95, 96, 99], "thunder_cap": 2.0, "tide": sw.TIDE,
                             "scoring": json.loads(json.dumps(sw.SCORING)), "gale": sw.GALE, "gusts": sw.GUST_COUNTS}
    # the tide is in the scores of the one beach it counts at: the three are the same beach with the same waves
    assert schev["score"] != plain["score"] and med["score"] == plain["score"]
    ski_file = sw.to_ski_data(dict(CFG, resorts=[]), {}, {}, now)
    rules = json.loads(ski_file[len("window.SKI="):].rstrip().rstrip(";"))["rules"]
    assert (rules["thunder"], rules["thunder_cap"]) == ([95, 96, 99], 2.0) and set(sw.SKI) <= set(rules)


# --------------------------------------------------------------------------- the coast

def test_reach_table_is_interpolated_and_wraps():
    table = [0.8] + [0.5] * 34 + [0.4]                   # from 0 degrees: 0.8 ... from 350 degrees: 0.4
    spot = {"facing_deg": 270, "coast": {"reach": table, "window": [330, 30], "from": 0}}
    assert sw.swell_reach(spot, 355) == pytest.approx(0.6)
    assert sw.swell_reach(spot, 0) == 0.8 and sw.swell_reach(spot, 360) == 0.8 and sw.swell_reach(spot, 350) == 0.4
    assert sw.good_arc(spot) == [330, 30] and sw.swell_from(spot) == 0


def test_real_coast_open_beach_and_sheltered_corner():
    # from coast.json, i.e. the OpenStreetMap coastline: Zandvoort is a straight open beach
    assert all(sw.swell_reach(SPOTS["zandvoort"], d) >= 0.9 for d in range(250, 330, 10))
    assert sw.swell_reach(SPOTS["zandvoort"], 110) <= 0.15                 # from the dunes: nothing
    # a north-west swell runs straight into Guincho; Sao Torpes sits in the lee of the cape at Sines
    # and gets a smaller, wrapped version of it; Carcavelos' own table is overruled by its hand-set window
    assert sw.swell_reach(SPOTS["guincho"], 310) >= 0.85
    assert 0.2 <= sw.swell_reach(SPOTS["sao-torpes"], 310) <= 0.5
    assert sw.coast_table(SPOTS["carcavelos"]) is None
    # the Bay of Biscay: a north-west swell runs into Sopelana, the city bay of Gijon behind its headland gets
    # under half of it, and Mundaka, a river mouth the swell wraps into, is set by hand
    assert sw.swell_reach(SPOTS["sopelana"], 310) >= 0.85
    assert 0.3 <= sw.swell_reach(SPOTS["gijon"], 310) <= 0.5
    assert sw.coast_table(SPOTS["mundaka"]) is None and sw.swell_reach(SPOTS["mundaka"], 310) == 1 and SPOTS["mundaka"]["exposure"] < 1
    # an island coast: El Confital looks south-west from behind La Isleta, and a north swell mostly passes it by
    assert sw.swell_reach(SPOTS["el-confital"], 0) <= 0.45 < 0.65 <= sw.swell_reach(SPOTS["el-confital"], 300)


def test_the_port_keeps_a_south_west_sea_out_of_barceloneta():
    # Barceloneta only breaks on an east to south-east wind swell; a sea from the south-west runs past behind the port
    beach = SPOTS["barceloneta"]                        
    assert beach.get("profile", "windswell") == "windswell"
    llevant, garbi = hr(1.3, 8, 100, 6, 290), hr(1.3, 8, 215, 6, 290)
    assert sw.score_hour(llevant, beach) >= 7 > CFG["min_score"] > sw.score_hour(garbi, beach)
    assert llevant.wind_kind == "offshore"


def test_hand_set_window_wins_over_the_coast():
    spot = {"facing_deg": 300, "good_swell_dir": [260, 20], "coast": {"reach": [0.1] * 36, "window": [0, 10], "from": 5}}
    assert sw.coast_table(spot) is None
    assert sw.swell_reach(spot, 300) == 1 and sw.good_arc(spot) == [260, 20] and sw.swell_from(spot) == 300
    wrap = {"facing_deg": 170, "swell_from": 220, "coast": {"reach": [0.1] * 36, "window": [0, 10], "from": 5}}
    assert sw.coast_table(wrap) is None and sw.good_arc(wrap) == [160, 280] and sw.swell_reach(wrap, 220) == 1


def test_spot_without_coast_entry_falls_back():
    spot = {"facing_deg": 270}                           # a spot added before tools/coast.py was run again
    assert sw.coast_table(spot) is None
    assert sw.good_arc(spot) == [210, 330] and sw.swell_from(spot) == 270
    assert sw.swell_reach(spot, 270) == 1 and sw.swell_reach(spot, 90) == 0


def test_sheltered_corner_works_on_a_big_swell():
    # with a coast table there is no "travelling away" veto: the table says how little arrives,
    # and a big swell passing by still sends something into a sheltered corner
    spot = {"facing_deg": 180, "profile": "groundswell",
            "coast": {"reach": [0.3] * 36, "window": [150, 210], "from": 180}}
    assert sw.score_hour(hr(5.0, 14, 320, 3, 0), spot) >= 5      # 5 m passing by: a third of it gets in
    assert sw.score_hour(hr(1.5, 14, 320, 3, 0), spot) < 5       # an ordinary swell: small in here


# --------------------------------------------------------------------------- wave trains

def cols(model, **fields):
    """An Open-Meteo hourly block for one model and one hour: cols("gwam", wave_height=1.2) -> {"wave_height_gwam": [1.2]}."""
    return {f"{k}_{model}": [v] for k, v in fields.items()}


WEATHER_1H = {"hourly": {"time": ["2026-11-24T10:00"], "wind_speed_10m": [5], "wind_direction_10m": [110],
                         "wind_gusts_10m": [8]},
              "daily": {"sunrise": ["2026-11-24T07:20"], "sunset": ["2026-11-24T15:40"]}}


def test_trains_of_reads_each_models_fields():
    gfs = cols("ncep_gfswave025", wave_height=1.4, wave_direction=290,
               swell_wave_height=1.3, swell_wave_direction=285, swell_wave_period=14.6,
               secondary_swell_wave_height=0.5, secondary_swell_wave_direction=337, secondary_swell_wave_period=6.4,
               wind_wave_height=0.0, wind_wave_direction=0, wind_wave_period=None)
    assert sw.trains_of(gfs, "_ncep_gfswave025", 0) == [(1.3, 285, 14.6), (0.5, 337, 6.4)]
    # Meteo-France gives the mean period of each train, about a fifth shorter than the peak period the rules use
    mf = cols("meteofrance_wave", wave_height=1.0, wave_direction=300,
              swell_wave_height=1.0, swell_wave_direction=300, swell_wave_period=10.0)
    assert sw.trains_of(mf, "_meteofrance_wave", 0) == [(1.0, 300, pytest.approx(11.8))]
    # ECMWF publishes only the whole sea: one train
    ecmwf = cols("ecmwf_wam025", wave_height=1.4, wave_direction=296, wave_peak_period=15.2)
    assert sw.trains_of(ecmwf, "_ecmwf_wam025", 0) == [(1.4, 296, 15.2)]
    # a train without a direction of its own takes the direction of the whole sea
    dwd = cols("gwam", wave_height=0.7, wave_direction=310, swell_wave_height=0.6, swell_wave_peak_period=7.0)
    assert sw.trains_of(dwd, "_gwam", 0) == [(0.6, 310, 7.0)]
    # all trains empty and no period for the whole sea: nothing to go on
    empty = cols("ncep_gfswave025", wave_height=2.1, wave_direction=270, swell_wave_height=0.0,
                 swell_wave_direction=0, wind_wave_height=0.0, wind_wave_direction=0)
    assert sw.trains_of(empty, "_ncep_gfswave025", 0) == []


def test_surf_of_adds_trains_and_names_the_dominant_one():
    spot = SPOTS["ribeira-dilhas"]
    swell, chop = (1.2, 300, 13), (1.5, 0, 5)
    alone = sw.surf_of([swell], spot)[0]
    size, period, direction = sw.surf_of([swell, chop], spot)
    assert (period, direction) == (13, 300)              # the swell makes the surf, although the chop is higher at sea
    assert alone < size < alone + 0.5                    # the chop adds a little, it does not add its full height


def test_long_period_swell_breaks_bigger():
    # the same height at sea breaks bigger with a longer period (Komar and Gaughan: breaker height ~ T^0.4 H^0.8)
    spot = SPOTS["ribeira-dilhas"]
    long, short = sw.surf_of([(1.0, 300, 16)], spot)[0], sw.surf_of([(1.0, 300, 8)], spot)[0]
    let_in = sw.swell_reach(spot, 300, 16) / sw.swell_reach(spot, 300, 8)      # (the sea floor turns them differently)
    assert long / short == pytest.approx(2 ** 0.5 * let_in, rel=0.01)
    assert sw.surf_of([(1.0, 300, 12)], spot)[0] == pytest.approx(sw.swell_reach(spot, 300, 12), rel=0.01)   # 12 s is this coast's reference


def test_the_sea_floor_says_what_gets_in_by_period():
    rays = {"7": [0.4] * 36, "10": [0.6] * 36, "13": [0.8] * 36, "16": [2.0] * 36}
    beach = {"facing_deg": 300, "coast": {"reach": [0.9] * 36, "window": [240, 0], "from": 300, "rays": rays}}
    beach["reach_t"] = sw.reach_by_period(beach)
    # the mean of what the coastline says (0.9) and what the rays do
    assert [sw.swell_reach(beach, 300, t) for t in (4, 7, 8.5, 13, 20)] == pytest.approx([0.65, 0.65, 0.7, 0.85, (0.9 + sw.MOST) / 2])
    assert sw.swell_reach(beach, 300) == 0.9                    # without a period: the coastline
    assert sw.reach_for_page(beach) == {"t": [7, 10, 13, 16], "r": [[65] * 36, [75] * 36, [85] * 36, [115] * 36]}
    # with a swell window set by hand its exposure counts once
    by_hand = {**beach, "swell_from": 300, "exposure": 0.5}
    by_hand["reach_t"] = sw.reach_by_period(by_hand)
    assert 0.5 * sw.swell_reach(by_hand, 300, 10) == pytest.approx((0.5 * 1 + 0.6) / 2)
    assert 0.5 * sw.swell_reach(by_hand, 120, 10) == pytest.approx(0.6 / 2)
    # and a spot can keep to its own: these were tuned on sessions, or sit deeper in a bay than the point the rays reach
    assert [i for i, s in SPOTS.items() if s.get("rays") is False] == ["scheveningen", "wijk-aan-zee", "imsouane-bay"]
    assert SCHEV["reach_t"] is None


def test_what_gets_in_agrees_with_what_is_known_of_the_coasts():
    def lets(spot_id, deg, period):
        return SPOTS[spot_id].get("exposure", 1) * sw.swell_reach(SPOTS[spot_id], deg, period)
    assert lets("supertubos", 260, 13) > 1 and lets("nazare-praia-do-norte", 300, 14) > 1         # the sea floor gathers the swell there
    assert lets("carcavelos", 310, 13) < 0.7 * lets("guincho", 310, 13)      # round the corner of the cape
    assert lets("renesse", 300, 7) < 0.8                        # behind the banks off Zeeland


def test_wind_sea_no_longer_hides_the_swell():
    # Portugal in summer: a clean 13 s swell with a higher 5 s wind sea running down the coast from the north.
    # Judged as one sea this was "1.9 m of 5 s chop" and vetoed; the swell is what breaks on the reef.
    spot = SPOTS["ribeira-dilhas"]
    marine = {"hourly": {"time": ["2026-11-24T10:00"], **cols(
        "gwam", wave_height=1.9, wave_direction=340, swell_wave_height=1.2, swell_wave_direction=300,
        swell_wave_peak_period=13.0, wind_wave_height=1.5, wind_wave_direction=0, wind_wave_peak_period=5.0)}}
    (hour,) = sw.merge(marine, WEATHER_1H, spot=spot)
    assert (hour.wave_h, hour.wave_t, hour.wave_dir) == (1.9, 13.0, 300)
    assert 1.0 < hour.surf_h < 1.9
    assert sw.score_hour(hour, spot) >= 6


def test_model_with_empty_trains_does_not_flatten_the_hour():
    # GFS-Wave in the North Sea: a total height, but every train zero. The other models carry the hour.
    marine = {"hourly": {"time": ["2026-11-24T10:00"],
                         **cols("gwam", wave_height=1.5, wave_direction=280, swell_wave_height=0.0, swell_wave_direction=0,
                                swell_wave_peak_period=None, wind_wave_height=1.5, wind_wave_direction=280,
                                wind_wave_peak_period=6.5),
                         **cols("ncep_gfswave025", wave_height=1.7, wave_direction=275, swell_wave_height=0.0,
                                swell_wave_direction=0, swell_wave_period=None, wind_wave_height=0.0,
                                wind_wave_direction=0, wind_wave_period=None)}}
    (hour,) = sw.merge(marine, WEATHER_1H, spot=SCHEV)
    assert (hour.n_models, hour.wave_h, hour.wave_t, hour.wave_dir) == (2, 1.6, 6.5, 280)
    assert hour.surf_h == pytest.approx(1.5 * (6.5 / 8) ** 0.5, abs=0.01)


def test_a_coarse_model_is_the_mean_of_its_grid_points_and_one_opinion():
    # Vlieland on 25 December 2026: the nearest point of three models lies behind the island and shows half the sea
    # a kilometre outside it. Read there they outvoted the fine ones, and 1.1 m on the buoy became 0.66 m.
    times = ["2026-11-24T10:00"]
    sea = {"time": times}
    for model, h in {"ewam": 1.2, "meteofrance_wave": 1.1}.items():
        sea |= {f"wave_height_{model}": [h], f"wave_direction_{model}": [320], f"wave_peak_period_{model}": [7.0]}
    for model in sw.GRID_MODELS:
        for k, (h, d, t) in enumerate([(0.6, 300, 5.0), (1.5, 330, 8.0), (0.0, 0, 0.0)]):        # behind, outside, on land
            sea |= {f"wave_height_{model}@{k}": [h], f"wave_direction_{model}@{k}": [d], f"wave_peak_period_{model}@{k}": [t]}
    block = {"hourly": sea, "cells": {model: [0.5, 0.4, 0.1] for model in sw.GRID_MODELS}}
    weather = {"hourly": {"time": times, "wind_speed_10m": [5], "wind_direction_10m": [100], "wind_gusts_10m": [8]},
               "daily": {"sunrise": ["2026-11-24T07:20"], "sunset": ["2026-11-24T15:40"]}}
    hour, = sw.merge(block, weather, spot=SCHEV)
    assert (hour.wave_h, hour.wave_lo, hour.wave_hi, hour.n_models) == (1.0, 1.0, 1.2, 5)       # (0.5 x 0.6 + 0.4 x 1.5) / 0.9
    model, height, surf = sw.model_seas(block, 0, SCHEV)[1]
    assert (model, round(height, 2)) == ("gwam", 1.0) and surf[1:] == (8.0, 330)               # the point that adds most names the swell
    sizes = [sw.surf_of([(h, d, t)], SCHEV)[0] for h, d, t in ((0.6, 300, 5.0), (1.5, 330, 8.0))]
    assert surf[0] == pytest.approx((0.5 * sizes[0] + 0.4 * sizes[1]) / 0.9)


def test_the_grid_points_around_a_place():
    around = sw.cells_around(53.35, 5.0, 0.25)
    assert [(lat, lon, round(w, 2)) for lat, lon, w in around] == [(53.25, 5.0, 0.6), (53.25, 5.25, 0.0), (53.5, 5.0, 0.4), (53.5, 5.25, 0.0)]
    assert sum(w for *_, w in sw.cells_around(38.96, -9.43, 0.25)) == pytest.approx(1)


def test_every_spot_is_read_at_the_grid_points_around_it():
    # cells.json is made by tools/cells.py: a spot that is new or whose `marine` point moved needs it run again
    for spot in SPOTS.values():
        assert "cells" in spot, f"run python tools/cells.py {spot['id']}"
        for model, at in spot["cells"].items():
            if not at:
                continue
            around = {(lat, lon) for lat, lon, _ in sw.cells_around(spot["marine"]["lat"], spot["marine"]["lon"], sw.GRID_MODELS[model])}
            assert {(lat, lon) for lat, lon, _ in at} <= around, f"run python tools/cells.py {spot['id']}"
            assert sum(w for *_, w in at) == pytest.approx(1, abs=0.01)
        assert sum(at != [] for at in spot["cells"].values()) + 1 >= 2, spot["id"]


def test_neighbours_share_the_grid_points_and_a_failed_one_is_made_up_for(monkeypatch):
    here = dict(SCHEV, cells={"gwam": [[52.0, 4.0, 0.7], [52.25, 4.0, 0.3]], "ecmwf_wam025": [[52.0, 4.0, 1.0]], "ncep_gfswave025": []})
    near = dict(here, id="near", cells={"gwam": [[52.25, 4.0, 1.0]]})
    calls = []

    def fake(url, params, waits=None, broken=()):
        calls.append((params["models"], str(params["latitude"]).count(",") + 1))
        if params["models"] in broken:
            raise TimeoutError
        def one(lat):
            return {"hourly": {"time": ["2026-11-24T10:00"], **{v: [float(lat)] for v in params["hourly"].split(",")}}}
        got = [one(lat) for lat in str(params["latitude"]).split(",")]
        return got if len(got) > 1 else got[0]

    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    monkeypatch.setattr(sw, "get_json", fake)
    cells = sw.fetch_cells([here, near], 3)
    assert calls == [("gwam", 2), ("ecmwf_wam025", 1)] and len(cells) == 3
    calls.clear()
    block = sw.fetch_marine(here, 3, cells)
    assert calls == [("ewam", 1), ("meteofrance_wave", 1)]                    # GFS has no sea there and is not asked
    assert block["cells"] == {"gwam": [0.7, 0.3], "ecmwf_wam025": [1.0]}
    assert block["hourly"]["wave_height_gwam@1"] == [52.25] and block["hourly"]["wave_peak_period_ecmwf_wam025@0"] == [52.0]
    assert sw._model_suffixes(block["hourly"]) == ["_ewam", "_gwam@0", "_gwam@1", "_meteofrance_wave", "_ecmwf_wam025@0"]
    # a request for the grid that failed: the model is asked for at the spot itself
    monkeypatch.setattr(sw, "get_json", lambda *a, **k: fake(*a, **k, broken=("gwam",)))
    cells = sw.fetch_cells([here, near], 3)
    assert ("gwam", 52.0, 4.0) not in cells
    calls.clear()
    monkeypatch.setattr(sw, "get_json", fake)
    block = sw.fetch_marine(here, 3, cells)
    assert calls[0] == ("ewam,gwam", 1) and block["cells"] == {"ecmwf_wam025": [1.0]}


def test_fetch_marine_groups_models(monkeypatch):
    calls = []

    def fake(url, params, waits=None):
        models, names = params["models"].split(","), params["hourly"].split(",")
        calls.append((models, names))
        times = ["2026-11-24T10:00"] if "ewam" in models else ["2026-11-24T09:00", "2026-11-24T10:00"]
        hourly = {"time": times}
        for v in names:
            for model in models:
                hourly[v if len(models) == 1 else f"{v}_{model}"] = [9.0] * (len(times) - 1) + [1.0]
        return {"hourly": hourly}

    monkeypatch.setattr(sw, "get_json", fake)
    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    m = sw.fetch_marine(SCHEV, 3)["hourly"]
    # one request per group of models that publish the same fields: asking every model for every field costs twice the quota
    assert [c[0] for c in calls] == [["ewam", "gwam"], ["meteofrance_wave", "ncep_gfswave025"], ["ecmwf_wam025"]]
    assert sum(len(models) * len(names) for models, names in calls) == 41
    assert m["time"] == ["2026-11-24T10:00"]
    assert m["wave_peak_period_ecmwf_wam025"] == [1.0] and "wave_peak_period" not in m     # suffixed, lined up by time
    assert m["secondary_swell_wave_height_ncep_gfswave025"] == [1.0]
    assert "secondary_swell_wave_height_ewam" not in m


def test_fetch_marine_files_a_lone_answer_under_the_model_that_gave_it(monkeypatch):
    # off the Canary Islands only GWAM of "ewam,gwam" has data, and Open-Meteo then answers without suffixes
    def fake(url, params, waits=None):
        models, names = params["models"].split(","), params["hourly"].split(",")
        alone = models == ["ewam", "gwam"] or len(models) == 1
        hourly = {"time": ["2026-12-16T10:00"]}
        for v in names:
            for model in (models[:1] if alone else models):
                hourly[v if alone else f"{v}_{model}"] = [1.0]
        return {"hourly": hourly}

    monkeypatch.setattr(sw, "get_json", fake)
    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    m = sw.fetch_marine(SCHEV, 3)["hourly"]
    assert m["wave_height_gwam"] == [1.0] and "wave_height_ewam" not in m and "wave_height" not in m
    assert sw._model_suffixes(m) == ["_gwam", "_meteofrance_wave", "_ncep_gfswave025", "_ecmwf_wam025"]


# --------------------------------------------------------------------------- fetching: pace, pauses, the marine cache

class Clock:
    """A clock for sw.Traffic that only moves when somebody sleeps."""

    def __init__(self):
        self.t, self.lock = 0.0, threading.Lock()

    def __call__(self):
        return self.t

    def sleep(self, seconds):
        with self.lock:
            self.t += seconds


def refusal(reason, code=429, headers=None):
    return urllib.error.HTTPError("https://example.invalid", code, "refused", headers or {},
                                  io.BytesIO(json.dumps({"error": True, "reason": reason}).encode()))


class Answer(io.BytesIO):
    def __init__(self, data, headers=None):
        super().__init__(json.dumps(data).encode())
        self.headers = headers or {}


MINUTELY = "Minutely API request limit exceeded. Please try again in one minute."


def test_a_request_weighs_what_open_meteo_charges_for_it(monkeypatch):
    seen = []
    monkeypatch.setattr(sw, "get_json", lambda url, params, waits=None: seen.append(params) or {"hourly": {"time": []}})
    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    monkeypatch.setattr(sw, "PAST_DAYS", 3)
    sw.fetch_marine(SCHEV, 14)
    # fields x models / 10, times 17 days / 14, and never under one call
    assert [round(sw.weight_of(p), 2) for p in seen] == [1.94, 2.67, 1.0]
    assert sw.weight_of({"hourly": "a,b", "forecast_days": 14, "past_days": 3}) == 1.0                     # the tide
    assert sw.weight_of({"hourly": "a,b,c,d,e", "daily": "x,y", "forecast_days": 14, "past_days": 3}) == 1.0    # the weather
    ski = {"hourly": ",".join(sw.SKI_VARS), "daily": "sunrise,sunset", "forecast_days": 14, "past_days": 3}
    assert round(sw.weight_of(ski), 2) == 1.58
    seen.clear()
    sw.fetch_winds([SPOTS["scheveningen"], SPOTS["zandvoort"]], 14)
    assert round(sw.weight_of(seen[0]), 2) == 2.91                          # two places, 1.46 each
    assert sw.weight_of({"hourly": ",".join("abcdefghijklmno"), "forecast_days": 7}) == 1.5     # their own example


def test_six_workers_told_to_wait_at_once_use_up_one_pause(monkeypatch):
    net = sw.Traffic()                      # the real clock: one second of this test is the pause itself
    monkeypatch.setattr(sw, "NET", net)
    monkeypatch.setattr(sw, "MIN_GAP_S", 0.0)
    monkeypatch.setattr(sw, "PER_MINUTE", 1e9)
    together = threading.Barrier(6)
    calls = []

    def urlopen(req, timeout=None):
        calls.append(req.full_url)
        if len(calls) <= 6:
            together.wait(5)                # all six are on the way before the first is refused
            raise refusal(MINUTELY, headers={"Retry-After": "0"})       # (the bot adds a second to what it is told)
        return Answer({"ok": True})

    monkeypatch.setattr(sw.urllib.request, "urlopen", urlopen)
    started = sw.time.monotonic()
    with ThreadPoolExecutor(6) as pool:
        got = list(pool.map(lambda i: sw.get_json("https://example.invalid/", {"i": i}), range(6)))
    took = sw.time.monotonic() - started
    assert got == [{"ok": True}] * 6 and len(calls) == 12
    # one pause on the clock, not six: counted per worker, a minute's wait was 366 s of the 480 s budget and the
    # next refusal ended the run
    assert net.pauses == 1 and net.waited == pytest.approx(1.0) and 1.0 <= took < 3.0
    assert net.troubles == {"HTTP 429 " + MINUTELY: 6}


def test_the_wait_budget_is_time_on_the_clock(monkeypatch):
    clock = Clock()
    net = sw.Traffic(clock, clock.sleep)
    sent = [net.slot() for _ in range(6)]
    for s in sent:
        net.pause(61, s)                                # six refusals of requests that were on the way together
    assert (net.pauses, net.waited) == (1, 61)
    again = net.slot()
    assert again == pytest.approx(sent[-1] + 61)        # everybody starts again when the pause is over
    net.pause(61, again)                                # refused once more after it: that is a second pause
    assert (net.pauses, net.waited) == (2, 122)
    # a request that was waiting for its turn when a pause was called is held by it too
    early = sw.Traffic(clock, clock.sleep)
    first = early.slot()
    early.sleep = lambda s: (early.pause(30, first) if early.pauses == 0 else None, clock.sleep(s))
    assert early.slot() == pytest.approx(first + 30) and (early.pauses, early.waited) == (1, 30)
    for _ in range(5):                                  # seven minutes fit into the budget of 480 s
        net.pause(61, net.slot())
    assert net.waited == 7 * 61
    with pytest.raises(sw.QuotaExhausted, match="waited 427 s"):
        net.pause(61, net.slot())
    assert net.pause(61, net.slot(), strict=False) is False


def test_requests_are_paced_by_their_weight():
    clock = Clock()
    net = sw.Traffic(clock, clock.sleep)
    weights = [1.94, 2.67, 1.0, 1.0, 1.0] * 60 + [12.0] * 40 + [30.0] * 5      # a marine run's requests, then heavy ones
    starts = [net.slot(w) for w in weights]
    gaps = [b - a for a, b in zip(starts, starts[1:])]
    assert min(gaps) >= sw.MIN_GAP_S - 1e-9
    for i, t in enumerate(starts):                      # no minute carries more than the pace
        minute = sum(w for s, w in zip(starts[i:], weights[i:]) if s < t + 60)
        assert minute <= sw.PER_MINUTE + max(weights)
    assert sw.PER_MINUTE <= 600 / 2                     # and the pace leaves half of Open-Meteo's 600 to the neighbours
    assert (net.requests, round(net.weight)) == (len(weights), round(sum(weights)))


def test_get_json_tells_the_refusals_apart(monkeypatch):
    clock = Clock()
    answers = []

    def urlopen(req, timeout=None):
        a = answers.pop(0)
        if isinstance(a, Exception):
            raise a
        return a

    monkeypatch.setattr(sw.urllib.request, "urlopen", urlopen)
    monkeypatch.setattr(sw, "NET", sw.Traffic(clock, clock.sleep))
    # too many open requests is not a spent quota: wait a little and ask again
    answers[:] = [refusal("Too many concurrent requests"), Answer({"n": 1}, {
        "X-RateLimit-Cost": "2.67", "X-RateLimit-Limit": "600.0", "X-RateLimit-Remaining": "412.0",
        "X-RateLimit-Window": "60", "X-RateLimit-Reset": "0"})]
    assert sw.get_json("https://example.invalid/", {}) == {"n": 1}
    assert (sw.NET.pauses, sw.NET.waited, sw.NET.charged, sw.NET.least) == (1, 5, 2.67, {60: (412.0, 600.0)})
    # the minute's quota: the answer says how long
    answers[:] = [refusal(MINUTELY, headers={"Retry-After": "12"}), Answer({"n": 2})]
    assert sw.get_json("https://example.invalid/", {}) == {"n": 2} and sw.NET.waited == 5 + 13
    # the hour's and the day's: no waiting helps
    for reason in ("Hourly API request limit exceeded. Please try again in the next hour.",
                   "Daily API request limit exceeded. Please try again tomorrow."):
        answers[:] = [refusal(reason)]
        with pytest.raises(sw.QuotaExhausted, match=reason[:12]):
            sw.get_json("https://example.invalid/", {})
    assert sw.NET.waited == 18
    # a minute that is nearly spent (by whoever shares the address) is waited out before anyone is refused
    answers[:] = [Answer({"n": 3}, {"X-RateLimit-Cost": "1.0", "X-RateLimit-Limit": "600.0", "X-RateLimit-Remaining": "3.0",
                                    "X-RateLimit-Window": "60", "X-RateLimit-Reset": str(sw.time.time() + 20)})]
    sw.get_json("https://example.invalid/", {})
    assert sw.NET.pauses == 3 and 18 + 20 < sw.NET.waited <= 18 + 21.5
    # and no request starts once the run has taken its time
    clock.sleep(sw.RUN_BUDGET_S)
    with pytest.raises(sw.QuotaExhausted, match="out of time"):
        sw.get_json("https://example.invalid/", {})
    assert "7 requests" in sw.NET.report() and "least left: 3 of 600 a minute" in sw.NET.report()


def fake_api(today, calls, wind=7.0, tide_fails=False, sea_wind=None):
    """Open-Meteo for fetch_spot and fetch_winds: the three wave requests, the tide, the weather and the wind over the
    water (as strong as on land unless `sea_wind` says), for the days around `today`."""
    def get(url, params, waits=None):
        days = [today + timedelta(days=d) for d in range(-params["past_days"], params["forecast_days"])]
        times = [(d + timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M") for d in days for h in range(24)]
        n = len(times)
        if params.get("cell_selection") == "sea":
            calls.append("wind")
            one = {"hourly": {"time": times, **{f"{v}_{model}": [value] * n for model in params["models"].split(",")
                   for v, value in zip(sw.WIND_VARS, (wind if sea_wind is None else sea_wind, 110, wind + 3))}}}
            places = params["latitude"].count(",") + 1
            return [one] * places if places > 1 else one
        if "models" in params:
            on_grid = isinstance(params["latitude"], str)            # fetch_cells: points of one model's grid, for many spots
            calls.append("grid" if on_grid else "waves")
            models = params["models"].split(",")
            hourly = {"time": times}
            for v in params["hourly"].split(","):
                for model in models:
                    value = 1.4 if v.endswith("height") else 300 if v.endswith("direction") else 8.0
                    hourly[v if len(models) == 1 else f"{v}_{model}"] = [value] * n
            places = params["latitude"].count(",") + 1 if on_grid else 1
            return [{"hourly": hourly}] * places if places > 1 else {"hourly": hourly}
        if "sea_level_height_msl" in params["hourly"]:
            calls.append("tide")
            if tide_fails:
                raise TimeoutError("no answer")
            return {"hourly": {"time": times, "sea_level_height_msl": sine_tide(n), "sea_surface_temperature": [9.5] * n}}
        calls.append("weather")
        return {"hourly": {"time": times, "wind_speed_10m": [wind] * n, "wind_direction_10m": [110] * n,
                           "wind_gusts_10m": [wind + 3] * n, "weather_code": [1] * n, "temperature_2m": [6.0] * n},
                "daily": {"sunrise": [d.strftime("%Y-%m-%dT07:30") for d in days],
                          "sunset": [d.strftime("%Y-%m-%dT16:00") for d in days]}}
    return get


class Calls(list):
    serve = None


@pytest.fixture
def sea(monkeypatch):
    """fetch_spot against the fake API: yields the list of calls made, and a function that swaps the API."""
    calls = Calls()
    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    monkeypatch.setattr(sw, "PAST_DAYS", 1)
    monkeypatch.setattr(sw, "fetch_buoys", (lambda real: lambda cfg, now: real(cfg, now) if "near" in cfg["buoys"] else {})(sw.fetch_buoys))

    def serve(today, **how):
        monkeypatch.setattr(sw, "get_json", fake_api(today, calls, **how))
    serve(datetime(2026, 12, 16, tzinfo=UTC))
    calls.serve = serve
    return calls


def test_marine_cache_hit_skips_the_sea_and_gives_the_same_hours(tmp_path, sea):
    now = datetime(2026, 12, 16, 3, tzinfo=UTC)
    plain = sw.fetch_spot(SCHEV, 3)
    assert sea == ["waves"] * 3 + ["tide", "weather"] and not list(tmp_path.iterdir())     # no directory, no cache
    sea.clear()
    first = sw.fetch_spot(SCHEV, 3, cache=tmp_path / "sea", now=now)
    assert sorted(sea) == ["tide", "waves", "waves", "waves", "weather"] and first == plain
    # the cache is written after a fetch: compact JSON with what it was asked for and when
    text = (tmp_path / "sea" / "scheveningen.json").read_text(encoding="utf-8")
    kept = json.loads(text)
    assert ", " not in text and kept["fetched"] == now.timestamp() and kept["tide"]["hourly"]["sea_surface_temperature"]
    assert kept["key"] == {"v": 2, "cells": None, "lat": SCHEV["marine"]["lat"], "lon": SCHEV["marine"]["lon"], "forecast_days": 3,
                           "past_days": 1, "models": {m: sw.MODEL_VARS[m] for m in sw.MARINE_MODELS}}
    assert "wave_height_ewam" in kept["marine"]["hourly"]
    # three hours later: only the weather is asked for, and the hours are the same
    sea.clear()
    again = sw.fetch_spot(SCHEV, 3, cache=tmp_path / "sea", now=now + timedelta(hours=3))
    assert sea == ["weather"] and again == plain
    # with the wind of that hour, on the waves and the tide that were kept
    sea.clear()
    sea.serve(datetime(2026, 12, 16, tzinfo=UTC), wind=22.0)
    windy = sw.fetch_spot(SCHEV, 3, cache=tmp_path / "sea", now=now + timedelta(hours=3))
    assert sea == ["weather"] and {h.wind_kn for h in windy} == {22.0}
    assert [(h.time, h.wave_h, h.surf_h, h.wave_t, h.tide, h.sst) for h in windy] == \
           [(h.time, h.wave_h, h.surf_h, h.wave_t, h.tide, h.sst) for h in plain]


def test_marine_cache_that_is_old_different_or_broken_means_fetching(tmp_path, sea, monkeypatch):
    now = datetime(2026, 12, 16, 9, tzinfo=UTC)
    cache = tmp_path / "sea"
    full = ["waves"] * 3 + ["tide", "weather"]

    def asked(spot=SCHEV, days=3, at=now, **more):
        sea.clear()
        sw.fetch_spot(spot, days, cache=cache, now=at, **more)
        return list(sea)

    assert asked() == full and asked() == ["weather"]
    # younger than marine_hours is kept, at marine_hours it is fetched again
    assert asked(at=now + timedelta(hours=5)) == ["weather"]
    assert asked(at=now + timedelta(hours=6)) == full
    assert asked(at=now + timedelta(hours=9), marine_hours=4) == ["weather"]       # (written at +6)
    assert asked(at=now + timedelta(hours=10), marine_hours=4) == full
    assert asked(at=now) == full                                  # a copy from the future is not trusted either
    # another point at sea, another number of days, other models or fields
    assert asked() == ["weather"]
    moved = dict(SCHEV, marine={"lat": SCHEV["marine"]["lat"] + 0.1, "lon": SCHEV["marine"]["lon"]})
    assert asked(moved) == full and asked(moved) == ["weather"] and asked() == full
    assert asked(days=4) == full and asked(days=4) == ["weather"] and asked() == full
    monkeypatch.setattr(sw, "ACTIVE_MODELS", ["ncep_gfswave025"])
    assert asked() == ["waves", "tide", "weather"] and asked() == ["weather"]
    monkeypatch.setattr(sw, "ACTIVE_MODELS", sw.MARINE_MODELS)
    assert asked() == full and asked() == ["weather"]
    monkeypatch.setitem(sw.MODEL_VARS, "ecmwf_wam025", sw.MODEL_VARS["ecmwf_wam025"] + ["wave_period"])
    assert asked() == full and asked() == ["weather"]
    # a file that cannot be read, and one that is not a cache file
    path = cache / "scheveningen.json"
    path.write_text(path.read_text(encoding="utf-8")[:500], encoding="utf-8")
    assert asked() == full and asked() == ["weather"]
    path.write_text("[]", encoding="utf-8")
    assert asked() == full and asked() == ["weather"]
    path.unlink()
    assert asked() == full
    # past midnight the kept hours end a day short of what the weather covers: fetch, although the copy is young
    late = datetime(2026, 12, 16, 22, tzinfo=UTC)
    assert asked(at=late) == full and asked(at=late) == ["weather"]
    sea.serve(datetime(2026, 12, 17, tzinfo=UTC))
    assert asked(at=late + timedelta(hours=3)) == full
    assert sw.fetch_spot(SCHEV, 3, cache=cache, now=late + timedelta(hours=3))[-1].time == datetime(2026, 12, 19, 23, tzinfo=UTC)


def test_a_tide_that_failed_is_asked_for_again_and_the_waves_are_kept(tmp_path, sea):
    now, today = datetime(2026, 12, 16, 9, tzinfo=UTC), datetime(2026, 12, 16, tzinfo=UTC)
    sea.serve(today, tide_fails=True)
    dry = sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=now)
    assert sea == ["waves"] * 3 + ["tide", "weather"] and all(h.tide is None for h in dry)
    sea.clear()
    sea.serve(today)
    wet = sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=now + timedelta(hours=3))
    assert sea == ["tide", "weather"] and all(h.tide is not None for h in wet)
    sea.clear()
    sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=now + timedelta(hours=5))
    assert sea == ["weather"]
    sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=now + timedelta(hours=6))      # the copy kept the age of its waves
    assert sea == ["weather"] + ["waves"] * 3 + ["tide", "weather"]


def test_a_run_with_a_marine_cache_fetches_the_sea_every_six_hours(tmp_path, sea):
    cfg = dict(CFG, spots=[SCHEV, SPOTS["zandvoort"], SPOTS["mareta"]], forecast_days=3, past_days=1, fetch_workers=1,
               marine_share=1)
    assert CFG["marine_hours"] == 6
    now = datetime(2026, 12, 16, 9, tzinfo=UTC)
    (tmp_path / "plain").mkdir()
    (tmp_path / "kept").mkdir()
    # without a cache directory a run is what it always was: everything is asked for, every time, and nothing is kept
    first = None
    for _ in range(2):
        sea.clear()
        sw.run(cfg, now, out_dir=tmp_path / "plain")
        assert sorted(sea) == ["grid"] * 3 + ["tide"] * 3 + ["waves"] * 7 + ["weather"] * 3 + ["wind"]
        first = first or (tmp_path / "plain" / "docs" / "data.js").read_bytes()       # (the second run tells its news beside the first's call)
    assert sorted(p.name for p in (tmp_path / "plain").iterdir()) == ["FORECAST.md", "data", "docs"]
    # with one: the first run fetches and keeps, the run three hours later asks for the weather only
    cache = tmp_path / "cache"
    sea.clear()
    sw.run(cfg, now, out_dir=tmp_path / "kept", marine_cache=cache)
    assert sorted(sea) == ["grid"] * 3 + ["tide"] * 3 + ["waves"] * 7 + ["weather"] * 3 + ["wind"]
    assert sorted(p.name for p in cache.iterdir()) == ["mareta.json", "scheveningen.json", "zandvoort.json"]
    assert (tmp_path / "kept" / "docs" / "data.js").read_bytes() == first
    for hours, expected in ((3, ["weather"] * 3 + ["wind"]), (6, ["grid"] * 3 + ["tide"] * 3 + ["waves"] * 7 + ["weather"] * 3 + ["wind"]), (9, ["weather"] * 3 + ["wind"])):
        sea.clear()
        if hours == 9:                    # from the same files as the run with the cache: since the morning the day keeps its call
            shutil.copytree(tmp_path / "kept", tmp_path / "plain", dirs_exist_ok=True)
        sw.run(cfg, now + timedelta(hours=hours), out_dir=tmp_path / "kept", marine_cache=cache)
        assert sorted(sea) == expected
    # and the forecast is the one a run without a cache writes at that hour
    sw.run(cfg, now + timedelta(hours=9), out_dir=tmp_path / "plain")
    for name in ("docs/data.js", "docs/cal/mareta.ics", "docs/cal/6/zandvoort.ics", "docs/today.json"):     # (the main feed has a memory)
        assert (tmp_path / "kept" / name).read_bytes() == (tmp_path / "plain" / name).read_bytes(), name


def test_a_run_fetches_the_sea_of_half_the_spots_and_the_other_half_the_next_time(tmp_path, sea):
    """The bot's runs did not finish: on a runner whose address Open-Meteo answers badly a quarter of the
    requests time out, and a run that asked every spot for its sea (778 requests) got through 60 of 143 spots
    (17 and 18 December 2026). Every run is now the same size: everybody's weather, and the sea in turns."""
    assert CFG["marine_share"] == 0.5 and CFG["marine_hours"] == 6
    ids = ["scheveningen", "zandvoort", "mareta", "ribeira-dilhas"]
    cfg = dict(CFG, spots=[SPOTS[i] for i in ids], forecast_days=3, past_days=1, fetch_workers=1)
    start = datetime(2026, 12, 16, 9, tzinfo=UTC)
    cache, out = tmp_path / "cache", tmp_path / "out"
    out.mkdir()

    def run(hours):
        """The ids whose sea a run `hours` after the first one fetched, and how many requests it made."""
        now = start + timedelta(hours=hours)
        sea.clear()
        sea.serve(now.replace(hour=0))
        sw.run(cfg, now, out_dir=out, marine_cache=cache)
        assert sea.count("weather") == 4 and sea.count("waves") == 2 * sea.count("tide") and ("grid" in sea) == ("tide" in sea)
        return [i for i in ids if json.loads((cache / f"{i}.json").read_text(encoding="utf-8"))["fetched"] == now.timestamp()]

    def last_hour(spot_id):
        entry = next(s for s in sw._read_previous(out / "docs" / "data.js", "window.SURF=").values() if s["id"] == spot_id)
        return datetime.fromtimestamp(entry["t0"], UTC) + timedelta(hours=entry["off"][-1] if "off" in entry else len(entry["score"]) - 1)

    assert run(0) == ids                        # nothing kept yet: everybody
    assert run(3) == []
    assert run(6) == ids[:2]                    # all four are six hours old: half now,
    assert run(9) == ids[2:]                    # the other half three hours later, at nine hours
    assert run(12) == ids[:2] and run(15) == ids[2:]        # and from then on each every six hours (15 h is midnight)
    # past midnight every copy ends a day short. The older half was fetched; the other goes on with its copy
    # and is a day short at the far end until its turn, three hours later
    assert last_hour("mareta") == datetime(2026, 12, 19, 23, tzinfo=UTC)
    assert last_hour("scheveningen") == datetime(2026, 12, 18, 23, tzinfo=UTC)
    assert run(18) == ids[:2] and last_hour("scheveningen") == datetime(2026, 12, 19, 23, tzinfo=UTC)
    assert run(21) == ids[2:]
    assert run(24) == ids[:2]                   # 09:00 on the 17th
    # runs that did not happen: a copy twice marine_hours old does not wait, whatever the share
    assert run(24 + 12) == ids


def test_the_wind_is_the_one_over_the_water(tmp_path, sea, monkeypatch):
    """At a beach's own point Open-Meteo answers for the land behind it, 3 to 5 knots under what the stations at
    IJmuiden and Hoek van Holland measured from October to December 2026."""
    today = datetime(2026, 12, 16, tzinfo=UTC)
    ids = ["scheveningen", "zandvoort", "mareta"]
    cfg = dict(CFG, spots=[SPOTS[i] for i in ids], forecast_days=3, past_days=1, fetch_workers=1)
    sea.serve(today, wind=7.0, sea_wind=12.0)
    sw.run(cfg, today, out_dir=tmp_path)
    assert sea.count("wind") == 1 and sea.count("weather") == 3              # one request for all of them
    assert {v for s in read_data(tmp_path)["spots"] for v in s["ws"]} == {12.0}
    # when that request fails, the spots go by the wind of their weather request
    fine = sw.get_json

    def no_wind(url, params, waits=None):
        if params.get("cell_selection") == "sea":
            raise TimeoutError("no answer")
        return fine(url, params)
    monkeypatch.setattr(sw, "get_json", no_wind)
    (tmp_path / "land").mkdir()                     # a folder of its own: hours that are over would keep their wind
    sw.run(cfg, today, out_dir=tmp_path / "land")
    assert {v for s in read_data(tmp_path / "land")["spots"] for v in s["ws"]} == {7.0}


def test_the_calendar_looks_less_far_ahead_on_a_short_sea(tmp_path):
    """From 23 November to 21 December 2026 one in five of the Dutch hours called good four days ahead came true, and one
    in nine at a week, no more than any hour picked blindly; at Ribeira d'Ilhas nine in ten did at a week."""
    assert SCHEV["sure_days"] == 4 and SPOTS["barceloneta"]["sure_days"] == 4 and "sure_days" not in SPOTS["mareta"]
    assert "sure_days" not in SPOTS["sopelana"]
    now = datetime(2026, 11, 23, tzinfo=UTC)
    cfg = dict(CFG, spots=[SPOTS["zandvoort"]])

    def days(sure):
        """The days ahead of the events in the spot's feed and in its stricter copy, with a good day every day."""
        spot = {k: v for k, v in SPOTS["zandvoort"].items() if k != "sure_days"} | sure
        seen = []

        def fetch(spot, n):
            return [h for d in range(n) for h in fake_fetch_factory(now + timedelta(days=d - 1))(spot, 2)[24:]]
        sw.run(dict(cfg, spots=[spot]), now, fetch=fetch, out_dir=tmp_path)
        for path in ("zandvoort.ics", "6/zandvoort.ics"):
            text = (tmp_path / "docs" / "cal" / path).read_text(encoding="utf-8")
            starts = re.findall(r"DTSTART:(\d{8})", text)
            seen.append((datetime.strptime(max(starts), "%Y%m%d").replace(tzinfo=UTC) - now).days)
        return seen
    assert days({"sure_days": 4}) == [3, 3] and days({}) == [6, 6]
    assert read_data(tmp_path)["spots"][0].get("sure") is None


def test_the_nearest_buoy_with_a_fresh_value_goes_along(tmp_path, sea, monkeypatch):
    now = datetime(2026, 12, 16, 9, tzinfo=UTC)

    def series(code, what, *values):
        return {"Locatie": {"Code": code}, "AquoMetadata": {"Grootheid": {"Code": what}},
                "MetingenLijst": [{"Tijdstip": t, "Meetwaarde": {"Waarde_Numeriek": v}} for t, v in values]}
    answer = {"WaarnemingenLijst": [
        series("near", "Hm0", ("2026-12-16T10:00:00.000+01:00", 130.0), ("2026-12-16T10:10:00.000+01:00", 141.0)),
        series("near", "Hm0", ("2011-04-06T10:00:00.000+01:00", 10.0)),             # an old series of the same buoy
        series("near", "Tm-10", ("2026-12-16T10:10:00.000+01:00", 6.0)),
        series("nearer", "Hm0", ("2026-12-15T10:10:00.000+01:00", 90.0)),           # silent since yesterday
        series("far", "Hm0", ("2026-12-16T10:10:00.000+01:00", 200.0))]}
    cfg = dict(CFG, spots=[SPOTS["scheveningen"], SPOTS["mareta"]], forecast_days=3, past_days=1, fetch_workers=1,
               buoys={"near": [52.2, 4.1], "nearer": [52.12, 4.25], "far": [53.5, 5.0]})
    monkeypatch.setattr(sw.urllib.request, "urlopen", lambda *a, **k: Answer(answer))
    sw.run(cfg, now, out_dir=tmp_path)
    schev, mareta = read_data(tmp_path)["spots"]
    assert schev["buoy"] == {"km": 15, "h": 1.4, "t": 6.7, "at": int(datetime(2026, 12, 16, 9, 10, tzinfo=UTC).timestamp())}
    assert "buoy" not in mareta
    assert schev["sure"] == 4 and "sure" not in mareta

    def silent(*a, **k):
        raise TimeoutError("no answer")
    monkeypatch.setattr(sw.urllib.request, "urlopen", silent)
    sw.run(cfg, now, out_dir=tmp_path)                          # a run does without
    assert "buoy" not in read_data(tmp_path)["spots"][0]


def test_winds_are_blended_as_arrows_and_a_model_may_end_early():
    block = {"time": ["a", "b", "c"],
             "wind_speed_10m_x": [10.0, 8.0, None], "wind_direction_10m_x": [350, 100, None], "wind_gusts_10m_x": [15, None, None],
             "wind_speed_10m_y": [14.0, None, None], "wind_direction_10m_y": [10, None, None], "wind_gusts_10m_y": [21, None, None]}
    assert sw.blend_wind(block) == {"a": (12.0, 0, 18), "b": (8.0, 100, 0.0)}          # north, not south; nothing for c


def test_weighted_median():
    assert sw.weighted_median([(3, 1), (1, 1), (2, 1)]) == 2 and sw.weighted_median([(1, 1), (2, 1), (3, 1), (9, 1)]) == 2.5
    assert sw.weighted_median([(1.0, 1), (1.1, 1), (1.2, 1), (1.6, 3)]) == pytest.approx(1.4)
    assert sw.weighted_median([(1.0, 1), (1.1, 1), (1.6, 3)]) == 1.6


def test_past_midnight_a_waiting_spot_goes_on_with_a_copy_that_ends_a_day_short(tmp_path, sea):
    late = datetime(2026, 12, 16, 22, tzinfo=UTC)
    sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=late)
    sea.clear()
    sea.serve(datetime(2026, 12, 17, tzinfo=UTC))
    hours = sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=late + timedelta(hours=3), wait=True)
    assert sea == ["weather"] and hours[-1].time == datetime(2026, 12, 18, 23, tzinfo=UTC)
    # its turn, or a copy twice marine_hours old: the sea is fetched and the last day is back
    sea.clear()
    assert sw.fetch_spot(SCHEV, 3, cache=tmp_path, now=late + timedelta(hours=12), wait=True)[-1].time \
        == datetime(2026, 12, 19, 23, tzinfo=UTC)
    assert sorted(sea) == ["tide"] + ["waves"] * 3 + ["weather"]


def test_the_places_that_waited_longest_are_fetched_first(tmp_path):
    ids = ["zandvoort", "scheveningen", "ribeira-dilhas", "wijk-aan-zee", "mareta", "imsouane-bay"]
    cfg = dict(CFG, spots=[SPOTS[i] for i in ids], fetch_workers=1)
    assert cfg["calendar_spots"] == ["scheveningen", "wijk-aan-zee"]
    start = datetime(2026, 11, 23, tzinfo=UTC)
    good = fake_fetch_factory(start)
    asked = []

    def fetch_but(*lost, stop_after=99):
        def fetch(spot, days):
            asked.append(spot["id"])
            if len(asked) > stop_after:
                raise sw.QuotaExhausted("Hourly API request limit exceeded")
            if spot["id"] in lost:
                raise OSError("no answer")
            return good(spot, days)
        asked.clear()
        return fetch

    # nothing is known yet: the owner's spots, then the file's order
    sw.run(cfg, start + timedelta(hours=3), fetch=fetch_but("mareta", stop_after=4), out_dir=tmp_path)
    assert asked == ["scheveningen", "wijk-aan-zee", "zandvoort", "ribeira-dilhas", "mareta"]
    # next run: the owner's spots again, then the two that have nothing yet, then the others
    sw.run(cfg, start + timedelta(hours=6), fetch=fetch_but("ribeira-dilhas"), out_dir=tmp_path)
    assert asked == ["scheveningen", "wijk-aan-zee", "mareta", "imsouane-bay", "zandvoort", "ribeira-dilhas"]
    # then the one whose forecast is from the first run, and the rest in the file's order
    sw.run(cfg, start + timedelta(hours=9), fetch=fetch_but(stop_after=4), out_dir=tmp_path)
    assert asked == ["scheveningen", "wijk-aan-zee", "ribeira-dilhas", "zandvoort", "mareta"]
    data = read_data(tmp_path)
    assert [s["id"] for s in data["spots"]] == ids                      # the page keeps the file's order
    at = {s["id"]: (s["at"] - int(start.timestamp())) // 3600 for s in data["spots"]}
    assert at == {"scheveningen": 9, "wijk-aan-zee": 9, "ribeira-dilhas": 9, "zandvoort": 9, "mareta": 6, "imsouane-bay": 6}
    sw.run(cfg, start + timedelta(hours=12), fetch=fetch_but(), out_dir=tmp_path)
    assert asked == ["scheveningen", "wijk-aan-zee", "mareta", "imsouane-bay", "zandvoort", "ribeira-dilhas"]
    # an entry written before the data file said when: by its first day, and before any that does say
    old = {"a": {"t0": 5}, "b": {"t0": 3}, "c": {"at": 2, "t0": 1}}
    assert [i["id"] for i in sw.oldest_first([{"id": x} for x in "dcabe"], dict(old, c={"at": 9, "t0": 1}), ("e",))] == list("edbac")
    # the mountains go by the same rule
    resorts = [RESORTS["uludag"], RESORTS["st-anton"]]
    ski_cfg = dict(CFG, resorts=resorts, fetch_workers=1)
    snow = fake_ski_factory(start)

    def ski_fetch(resort, days):
        asked.append(resort["id"])
        if resort["id"] == "uludag" and len(asked) == 1:
            raise OSError("no answer")
        return snow(resort, days)
    asked.clear()
    sw.run_ski(ski_cfg, start + timedelta(hours=3), fetch=ski_fetch, out_dir=tmp_path)
    sw.run_ski(ski_cfg, start + timedelta(hours=6), fetch=ski_fetch, out_dir=tmp_path)
    sw.run_ski(ski_cfg, start + timedelta(hours=9), fetch=lambda r, d: (_ for _ in ()).throw(OSError("x")) if r["id"] == "uludag" else ski_fetch(r, d), out_dir=tmp_path)
    sw.run_ski(ski_cfg, start + timedelta(hours=12), fetch=ski_fetch, out_dir=tmp_path)
    assert asked == ["uludag", "st-anton", "uludag", "st-anton", "st-anton", "uludag", "st-anton"]


def test_score_uses_the_surf_at_the_beach():
    passing_by = hr(2.0, 8, 310, 6, 110)
    passing_by.surf_h = 0.3                              # 2 m at sea, but hardly any of it gets in
    assert sw.score_hour(passing_by, SCHEV) <= 2.5
    arriving = hr(0.5, 8, 310, 6, 110)
    arriving.surf_h = 1.3
    assert sw.score_hour(arriving, SCHEV) >= 8


def test_small_long_period_swell_counts():
    # 0.9 m at 17 s is a fun day on an Atlantic reef; 0.9 m at 9 s is barely worth the paddle
    spot = SPOTS["ribeira-dilhas"]
    long, short = sw.score_hour(hr(0.9, 17, 300, 5, 110), spot), sw.score_hour(hr(0.9, 9, 300, 5, 110), spot)
    assert long >= short + 2


def test_small_clean_ocean_surf_is_mild_not_good():
    # knee to waist high on an ocean coast is worth a longboard session, however clean and well spaced it is:
    # just enough for the calendar, never "good". The same rule as mild surf at Scheveningen.
    spot = SPOTS["ribeira-dilhas"]
    assert 4 <= sw.score_hour(hr(0.7, 12, 300, 3, 110), spot) <= 6
    assert sw.score_hour(hr(1.3, 12, 300, 3, 110), spot) >= 7


def test_score_fills_in_the_surf_size_of_a_plain_hour():
    hour = hr(1.3, 8, 310, 6, 110)
    sw.score_hour(hour, SCHEV)
    assert hour.surf_h == 1.3                            # 8 s is this coast's reference period; 310 is wide open
    weak = hr(1.3, 5, 310, 6, 110)
    sw.score_hour(weak, SCHEV)
    assert weak.surf_h == pytest.approx(1.3 * (5 / 8) ** 0.5, abs=0.01)


# --------------------------------------------------------------------------- ski and snowboard

RESORTS = {r["id"]: r for r in CFG["resorts"]}


def ski(depth=80, fresh=0, temp=-6, wind=8, gust=20, cloud=10, weather=0, vis=40000, snow=0.0, rain=0.0, feels=None):
    return sw.SkiHour(time=datetime(2026, 12, 10, 10, tzinfo=UTC), temp_c=temp, feels_c=temp - 4 if feels is None else feels,
                      snow_cm=snow, rain_mm=rain, fresh_cm=fresh, depth_cm=depth, wind_kmh=wind, gust_kmh=gust,
                      wind_dir=270, lifts=True, weather=weather, cloud=cloud, vis_m=vis)


def test_ski_scores():
    bluebird = ski(fresh=25)                                   # a night of snow, then sun and no wind
    assert sw.score_ski(bluebird) >= 9 and bluebird.kind == "powder"
    sunny = sw.score_ski(ski())
    assert CFG["min_score"] <= sunny < 8                       # a sunny day on a good base: worth going, not a powder day
    assert sw.score_ski(ski(cloud=95, weather=3)) < CFG["min_score"]          # grey, nothing new: not for the calendar
    fog = ski(cloud=100, weather=45, vis=300)
    assert sw.score_ski(fog) <= 3 and fog.kind == "fog"
    assert sw.score_ski(ski(fresh=15, snow=1.5, cloud=100, weather=73, vis=600)) >= 6   # snowing hard: powder, poor light


def test_ski_vetoes():
    rain = ski(fresh=12, temp=3, rain=1.4, cloud=100, weather=63)
    assert sw.score_ski(rain) <= 1.5 and rain.kind == "rain"
    storm = ski(fresh=25, wind=50, gust=95)
    assert sw.score_ski(storm) <= 1 and storm.kind == "storm"
    assert sw.score_ski(ski(fresh=25, wind=35, gust=75)) <= 3             # the upper lifts are on hold
    thin = ski(depth=4)
    assert sw.score_ski(thin) <= 3.5 and thin.kind == "thin"
    assert sw.score_ski(ski(feels=-30)) < sunny_score() - 1               # bitter cold


def sunny_score():
    return sw.score_ski(ski())


def test_merge_ski_splits_snow_and_rain_and_counts_new_snow():
    times = [f"2026-12-10T{h:02d}:00" for h in range(0, 12)]
    n = len(times)
    weather = {"hourly": {
        "time": times, "temperature_2m": [-5] * 6 + [1.5] * 3 + [4] * 3, "apparent_temperature": [-9] * n,
        "precipitation": [1.0] * 9 + [2.0, None, 0.0], "wind_speed_10m": [10] * n, "wind_gusts_10m": [20] * n,
        "wind_direction_10m": [270] * n, "snow_depth": [0.5] * n, "weather_code": [73] * n,
    }, "daily": {"sunrise": ["2026-12-10T06:40"], "sunset": ["2026-12-10T15:50"]}}
    hours = sw.merge_ski(weather, RESORTS["st-anton"])
    assert len(hours) == 11                                     # the hour without precipitation data is skipped
    assert hours[0].snow_cm == 1.0 and hours[0].rain_mm == 0    # -5 °C: all snow
    assert hours[6].snow_cm == 0.4 and hours[6].rain_mm == 0.5  # 1.5 °C: half and half
    assert hours[9].snow_cm == 0 and hours[9].rain_mm == 2.0    # 4 °C: rain
    assert hours[5].fresh_cm == 6.0 and hours[8].fresh_cm == 7.2   # new snow adds up over the day
    assert hours[0].depth_cm == 50 and hours[8].depth_cm == 50     # the model's 50 cm, more than 60 % of 7.2
    weather['hourly']['snow_depth'] = [0.0] * n                      # the model sees bare ground...
    assert sw.merge_ski(weather, RESORTS['st-anton'])[8].depth_cm == 4   # ...but 7.2 cm fell up here
    # St. Anton is UTC+1: the lifts run 08:00 to 15:00 UTC here
    assert [h.time.hour for h in hours if h.lifts] == [8, 9, 11]


def test_the_snow_on_the_ground_does_not_jump_where_one_model_takes_over_from_another(monkeypatch):
    # Zermatt, 26 December 2026: 105 cm, then 243 when the next model began, with no snow in between
    monkeypatch.setattr(sw, "PAST_DAYS", 1)
    start = datetime(2026, 12, 25, tzinfo=UTC)
    times = [(start + timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M") for h in range(120)]
    # yesterday 80; the measurement of six in the morning makes it 95; the next model comes in over four hours on the fourth
    # day and then loses 6 cm; it snows 10 cm in the last ten hours
    model = [80] * 30 + [95] * 50 + [130, 165, 200, 235] + [235 - k for k in range(1, 7)] + [229] * 20 + [229 + k for k in range(1, 11)]
    n = len(times)
    snow = [0.0] * 110 + [1.0] * 10
    weather = {"hourly": {"time": times, "temperature_2m": [-8] * n, "precipitation": snow, "wind_speed_10m": [5] * n,
                          "snow_depth": [cm / 100 for cm in model]}}
    assert n == len(model)
    depth = [h.depth_cm for h in sw.merge_ski(weather, RESORTS["zermatt"])]
    assert depth[29] == 80 and depth[30] == 95                   # what was measured counts
    assert depth[80:84] == [95] * 4 and depth[95] == 89           # another model's level does not, its thaw does
    assert depth[-1] == 99                                        # and so does what falls


def test_resorts_file_is_valid():
    ids = list(RESORTS)
    assert len(CFG["resorts"]) == len(ids) > 30
    assert not set(ids) & set(SPOTS)          # feeds share docs/cal/, so a resort may not take a surf spot's id
    for r in CFG["resorts"]:
        assert r["country"] in sw.SKI_COUNTRIES and r["tz"].count("/") == 1, r["id"]
        assert r["base"] < r["elev"] < r["top"] or r["base"] < r["top"] <= 900, r["id"]
        assert 35 < r["lat"] < 55 and -10 < r["lon"] < 45, r["id"]
        assert r.get("webcam", "https://").startswith("https://"), r["id"]
        if "cam" in r:                         # the same rule as for surf spots: a player next to the link to its own page
            assert r["cam"].startswith("https://") and "webcam" in r, r["id"]


def fake_ski_factory(start):
    def fetch(resort, days):
        out = []
        for i in range(days * 24):
            t = start + timedelta(hours=i)
            good = i // 24 == 1                    # tomorrow: fresh snow and sun
            out.append(sw.SkiHour(time=t, temp_c=-6, feels_c=-10, snow_cm=0, rain_mm=0, fresh_cm=20 if good else 0,
                                  depth_cm=90, wind_kmh=8, gust_kmh=15, wind_dir=270, lifts=8 <= t.hour < 15,
                                  weather=0 if good else 3, cloud=5 if good else 95, vis_m=40000))
        return out
    return fetch


def test_ski_end_to_end(tmp_path):
    now = datetime(2026, 12, 9, 4, tzinfo=UTC)
    anton = dict(RESORTS["st-anton"], webcam="https://example.org/webcams", cam="https://example.org/player")
    cfg = dict(CFG, spots=[SCHEV], resorts=[RESORTS["uludag"], anton], calendar_scores=[7, 10])
    by = sw.run_ski(cfg, now, fetch=fake_ski_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert [len(by[r]) for r in ("uludag", "st-anton")] == [1, 1]
    w = by["st-anton"][0]
    assert w.start.startswith("2026-12-10T08") and "20 cm new snow" in w.summary and w.best >= 9
    cal = tmp_path / "docs" / "cal"
    assert events(cal / "st-anton.ics") == 1 and "Ski: St. Anton" in (cal / "st-anton.ics").read_text(encoding="utf-8")
    text = (tmp_path / "docs" / "ski.js").read_text(encoding="utf-8")
    data = json.loads(text[len("window.SKI="):].rstrip().rstrip(";"))
    assert [s["id"] for s in data["spots"]] == ["uludag", "st-anton"] and set(data["countries"]) == set(sw.SKI_COUNTRIES)
    s = data["spots"][1]
    assert s["cam"] == "https://example.org/player" and s["webcam"].endswith("/webcams") and data["spots"][0].get("cam") is None
    assert len(s["score"]) == len(s["sf"]) == len(s["kind"]) == len(s["day"]) and s["windows"][0]["cond"].startswith("20 cm")

    # the surf run leaves the ski feeds alone; a resort that fails keeps its feed and its place on the page
    sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert (cal / "st-anton.ics").exists() and (cal / "uludag.ics").exists()
    assert events(cal / "7" / "st-anton.ics") == 1 and events(cal / "10" / "st-anton.ics") == 0      # stricter ski feeds
    assert json.loads(text[len("window.SKI="):].rstrip().rstrip(";"))["cal_scores"] == [5, 7, 10]

    def flaky(resort, days):
        if resort["id"] == "uludag":
            raise OSError("api down")
        return fake_ski_factory(now.replace(hour=0))(resort, days)
    sw.run_ski(cfg, now, fetch=flaky, out_dir=tmp_path)
    data = json.loads((tmp_path / "docs" / "ski.js").read_text(encoding="utf-8")[len("window.SKI="):].rstrip().rstrip(";"))
    assert [s["id"] for s in data["spots"]] == ["uludag", "st-anton"] and events(cal / "uludag.ics") == 1


# --------------------------------------------------------------------------- calendar alarms

def window(place, start, hours=3, summary=None):
    end = start + timedelta(hours=hours)
    return sw.Window(uid=f"{place['id']}-{start:%Y%m%dT%H}@test", spot_id=place["id"], spot_name=place["name"],
                     start=start.isoformat(), end=end.isoformat(), best=7.0,
                     summary=summary or f"👍 {place['name']} 7/10 · 1.3m 8s NW · 6kn ESE", description="Best 7/10.")


def alarms(ics):
    return [l.split(":", 1)[1] for l in ics.replace("\r\n ", "").split("\r\n") if l.startswith("TRIGGER")]


def test_every_event_rings_in_the_morning_by_the_places_own_clock():
    now = datetime(2026, 12, 1, 4, tzinfo=UTC)
    kilyos = SPOTS["kilyos"]
    # 06:00 on the day of the window. In winter that is 05:00 UTC in the Netherlands and 03:00 UTC in Türkiye;
    # in summer the Dutch clock has moved an hour and the Turkish one has not
    winter, summer = datetime(2026, 12, 10, 9, tzinfo=UTC), datetime(2027, 6, 10, 9, tzinfo=UTC)
    for place, when, rings in ((SCHEV, winter, "20261210T050000Z"), (kilyos, winter, "20261210T030000Z"),
                               (SCHEV, summer, "20270610T040000Z"), (kilyos, summer, "20270610T030000Z")):
        ics = sw.to_ics([window(place, when)], now, tz=place["tz"], alarm="06:00")
        assert alarms(ics) == [rings], (place["id"], when)
        flat = ics.replace("\r\n ", "")
        assert "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:👍 " + place["name"] in flat
        assert flat.index("BEGIN:VALARM") < flat.index("END:VALARM") < flat.index("END:VEVENT")
        assert "TRIGGER;VALUE=DATE-TIME:" + rings in flat
    # a window at first light, 06:30 on the Dutch clock in June: an hour before it, not half an hour
    assert alarms(sw.to_ics([window(SCHEV, datetime(2027, 6, 10, 4, 30, tzinfo=UTC))], now, alarm="06:00")) == ["20270610T033000Z"]
    assert alarms(sw.to_ics([window(SCHEV, datetime(2027, 6, 10, 5, tzinfo=UTC))], now, alarm="06:00")) == ["20270610T040000Z"]
    # the main feed can hold places in two time zones: each event goes by its own
    both = sw.to_ics([window(SCHEV, winter), window(kilyos, winter)], now, alarm="06:00",
                     zones={"scheveningen": "Europe/Amsterdam", "kilyos": "Europe/Istanbul"})
    assert sorted(alarms(both)) == ["20261210T030000Z", "20261210T050000Z"]
    # another hour from config.json, and none when it is switched off
    assert alarms(sw.to_ics([window(SCHEV, winter)], now, alarm="07:30")) == ["20261210T063000Z"]
    for off in (None, ""):
        assert "VALARM" not in sw.to_ics([window(SCHEV, winter)], now, alarm=off)
    # the alarm's text is the summary, escaped and folded like every other line
    long = "🔥 Şile, İğneada; Kıyıköy 9/10 · " + "çok uzun bir özet, " * 8
    ics = sw.to_ics([window(kilyos, winter, summary=long)], now, tz="Europe/Istanbul", alarm="06:00")
    assert all(len(l.encode()) <= 75 for l in ics.split("\r\n")) and ics.endswith("END:VCALENDAR\r\n")
    assert ics.replace("\r\n ", "").count(sw.ics_escape(long)) == 2 and "\n" not in ics.replace("\r\n", "")


def test_all_feeds_carry_the_alarm_and_config_switches_it_off(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    assert CFG["calendar_alarm"] == "06:00"
    cfg = dict(CFG, spots=[SCHEV], resorts=[RESORTS["uludag"]], calendar_scores=[7])
    sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    sw.run_ski(cfg, now, fetch=fake_ski_factory(now.replace(hour=0)), out_dir=tmp_path)
    docs = tmp_path / "docs"
    feeds = [docs / "surf.ics", docs / "cal" / "scheveningen.ics", docs / "cal" / "7" / "scheveningen.ics",
             docs / "cal" / "uludag.ics", docs / "cal" / "7" / "uludag.ics"]
    for feed in feeds:
        ics = feed.read_bytes().decode()
        assert events(feed) == 1 and len(alarms(ics)) == 1, feed
        assert all(len(l.encode()) <= 75 for l in ics.split("\r\n")), feed
    # the window starts at 08:00 in Scheveningen: 06:00 there is 05:00 UTC. On Uludağ it starts at 11:00: 06:00 is 03:00 UTC
    assert alarms(feeds[0].read_bytes().decode()) == alarms(feeds[2].read_bytes().decode()) == ["20261124T050000Z"]
    assert alarms(feeds[3].read_bytes().decode()) == ["20261124T030000Z"]
    assert read_data(tmp_path)["cal_alarm"] == "06:00"        # the subscribe pop-up says when it rings
    uid = lambda feed: [l for l in feed.read_bytes().decode().split("\r\n") if l.startswith("UID:")]
    before = uid(feeds[0])
    off = dict(cfg, calendar_alarm=None)
    sw.run(off, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    sw.run_ski(off, now, fetch=fake_ski_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert all("VALARM" not in feed.read_bytes().decode() and events(feed) == 1 for feed in feeds)
    assert uid(feeds[0]) == before                       # the alarm is no part of what an event is
    assert read_data(tmp_path)["cal_alarm"] is None


# --------------------------------------------------------------------------- avalanche bulletins

def test_resorts_carry_their_regions_avalanche_bulletin(tmp_path):
    cfg = sw.load_config()
    table = cfg["avalanche"]
    assert all(url.startswith("https://") for url in table.values())
    for r in cfg["resorts"]:
        region = f'{r["country"]}/{r["region"]}'
        want = table.get(region, table.get(r["country"]))
        assert r.get("avalanche") == want, r["id"]
        # every resort of the Alps and of Romania has one; no service publishes a bulletin for Türkiye or Bulgaria
        assert bool(want) == (r["country"] in ("CH", "AT", "FR", "IT", "RO") or region == "DE/Bavaria"), r["id"]
    by = {r["id"]: r for r in cfg["resorts"]}
    assert by["val-gardena"]["avalanche"] == table["IT/South Tyrol"] != table["IT"] == by["cervinia"]["avalanche"]     # a region wins
    # a resort can carry its own, and the file for the page has it, or nothing
    bare = lambda rid: {k: v for k, v in RESORTS[rid].items() if k != "avalanche"}       # as it stands in resorts.json
    (tmp_path / "config.json").write_text(json.dumps({"avalanche": {"AT": "https://example.org/at"}, "spots": [], "resorts": [
        dict(bare("st-anton"), avalanche="https://example.org/own"), bare("lech"), bare("uludag")]}), encoding="utf-8")
    own = sw.load_config(tmp_path)["resorts"]
    assert [r.get("avalanche") for r in own] == ["https://example.org/own", "https://example.org/at", None]
    now = datetime(2026, 12, 9, 4, tzinfo=UTC)
    run_cfg = dict(CFG, spots=[SCHEV], resorts=own)
    sw.run_ski(run_cfg, now, fetch=fake_ski_factory(now.replace(hour=0)), out_dir=tmp_path)
    text = (tmp_path / "docs" / "ski.js").read_text(encoding="utf-8")
    spots = json.loads(text[len("window.SKI="):].rstrip().rstrip(";"))["spots"]
    assert [s.get("avalanche") for s in spots] == ["https://example.org/own", "https://example.org/at", None]
    assert "avalanche" not in spots[2]


# --------------------------------------------------------------------------- today.json, for the app's widget

def read_today(tmp_path):
    return json.loads((tmp_path / "docs" / "today.json").read_text(encoding="utf-8"))


def test_today_file_has_the_next_days_of_both_sides(tmp_path):
    now = datetime(2026, 11, 23, 4, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV, SPOTS["zandvoort"]], resorts=[RESORTS["uludag"], RESORTS["st-anton"]],
               calendar_spots=["scheveningen"])
    surf, snow = fake_fetch_factory(now.replace(hour=0)), fake_ski_factory(now.replace(hour=0))
    wins = sw.run(cfg, now, fetch=surf, out_dir=tmp_path)
    today = read_today(tmp_path)
    assert list(today) == ["generated", "min_score", "defaults", "places"]
    assert today["generated"] == int(now.timestamp()) and today["min_score"] == CFG["min_score"]
    assert today["defaults"] == {"surf": ["scheveningen"], "ski": []}
    assert [(p["id"], p["world"]) for p in today["places"]] == [("scheveningen", "surf"), ("zandvoort", "surf")]
    schev = today["places"][0]
    assert list(schev) == ["id", "name", "world", "country", "tz", "days"]
    assert (schev["name"], schev["country"], schev["tz"]) == ("Scheveningen", "NL", "Europe/Amsterdam")
    assert [d["d"] for d in schev["days"]] == [f"2026-11-{n}" for n in range(23, 31)]         # eight days, today first
    # tomorrow has the window: its start, end and best, and the words the calendar and the page use for it
    w, day = wins[0], schev["days"][1]
    start, end = (int(datetime.fromisoformat(x).timestamp()) for x in (w.start, w.end))
    assert day["win"] == [start, end, w.best] and day["best"] == w.best and start <= day["at"] < end
    assert day["say"] == sw.conditions(w) == read_data(tmp_path)["spots"][0]["windows"][0]["cond"]
    # a day without one: its best daylight hour, in the same words
    quiet = schev["days"][0]
    assert "win" not in quiet and 0 <= quiet["best"] < CFG["min_score"] and quiet["say"] == "0.6m 4s NW, 7kn ESE"
    assert datetime.fromtimestamp(quiet["at"], UTC) == datetime(2026, 11, 23, 7, tzinfo=UTC)
    text = (tmp_path / "docs" / "today.json").read_text(encoding="utf-8")
    assert ", " not in text.replace("NW, 7kn", "") and '": ' not in text and text.endswith("}\n")      # compact

    # the ski side runs after the surf side and adds its places to the same file
    by = sw.run_ski(cfg, now, fetch=snow, out_dir=tmp_path)
    today = read_today(tmp_path)
    assert [(p["id"], p["world"]) for p in today["places"]] == [
        ("scheveningen", "surf"), ("zandvoort", "surf"), ("uludag", "ski"), ("st-anton", "ski")]
    assert today["places"][0] == schev
    anton, w = today["places"][3], by["st-anton"][0]
    assert anton["tz"] == "Europe/Vienna" and anton["days"][1]["win"][2] == w.best
    assert anton["days"][1]["say"] == sw.conditions(w) and anton["days"][1]["say"].startswith("20 cm new snow, sunny")
    assert "win" not in anton["days"][0] and anton["days"][0]["say"] == "90 cm of snow, cloudy, -6°C"

    # the next morning one spot and one resort cannot be fetched: they keep their entry, without the day that is over
    later = now + timedelta(days=1)

    def flaky(place, days):
        if place["id"] in ("zandvoort", "uludag"):
            raise OSError("api down")
        return (snow if "elev" in place else surf)(place, days)
    sw.run(cfg, later, fetch=flaky, out_dir=tmp_path)
    sw.run_ski(cfg, later, fetch=flaky, out_dir=tmp_path)
    today = read_today(tmp_path)
    places = {p["id"]: p for p in today["places"]}
    assert list(places) == ["scheveningen", "zandvoort", "uludag", "st-anton"] and today["generated"] == int(later.timestamp())
    assert [len(places[i]["days"]) for i in places] == [8, 7, 7, 8]
    assert all(p["days"][0]["d"] == "2026-11-24" for p in today["places"])
    assert "win" in places["zandvoort"]["days"][0] and "win" in places["uludag"]["days"][0]

    # the surf side gives up altogether: the ski side still writes, and the surf places stay in the file
    def down(place, days):
        raise OSError("api down")
    with pytest.raises(SystemExit):
        sw.run(cfg, later, fetch=down, out_dir=tmp_path)
    sw.run_ski(cfg, later, fetch=snow, out_dir=tmp_path)
    today = read_today(tmp_path)
    assert [p["id"] for p in today["places"]] == ["scheveningen", "zandvoort", "uludag", "st-anton"]
    assert len({p["id"]: p for p in today["places"]}["uludag"]["days"]) == 8
    # an entry whose days are all over is dropped, and so is a place that left the config
    much_later = now + timedelta(days=12)
    sw.run_ski(dict(cfg, resorts=[RESORTS["st-anton"]]), much_later, fetch=snow, out_dir=tmp_path)
    assert [p["id"] for p in read_today(tmp_path)["places"]] == ["st-anton"]


def test_today_file_starts_from_nothing_on_either_side(tmp_path):
    now = datetime(2026, 12, 9, 4, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV], resorts=[RESORTS["uludag"]])
    sw.run_ski(cfg, now, fetch=fake_ski_factory(now.replace(hour=0)), out_dir=tmp_path)      # no file yet, and no surf
    assert [(p["id"], p["world"]) for p in read_today(tmp_path)["places"]] == [("uludag", "ski")]
    (tmp_path / "docs" / "today.json").write_text("not json", encoding="utf-8")              # a broken file is started again
    sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    assert [p["id"] for p in read_today(tmp_path)["places"]] == ["scheveningen"]


def test_today_names_the_best_window_that_is_not_over():
    # Killer Point, 25 December 2026: at four in the afternoon the widget still said 08:00 to 13:00
    now = datetime(2026, 12, 9, 6, tzinfo=UTC)
    hours = fake_ski_factory(datetime(2026, 12, 9, tzinfo=UTC))(RESORTS["st-anton"], 2)
    for h in hours:
        h.lifts, h.score = 7 <= h.time.hour < 15, 7.0 if h.time.hour < 9 else 8.0 if 11 <= h.time.hour < 13 else 4.0
    morning, noon = (window(RESORTS["st-anton"], datetime(2026, 12, 9, start, tzinfo=UTC)) for start in (7, 11))
    morning.end, morning.best, noon.end, noon.best = "2026-12-09T09:00:00+00:00", 7.0, "2026-12-09T13:00:00+00:00", 8.0
    at = lambda hour: int(datetime(2026, 12, 9, hour, tzinfo=UTC).timestamp())
    day = lambda hour, *wins: sw.today_days(RESORTS["st-anton"], hours, list(wins), now.replace(hour=hour))[0]
    assert day(6, morning, noon)["win"] == [at(11), at(13), 8.0]            # the better one, not the first
    assert day(8, morning)["win"] == [at(7), at(9), 7.0]                    # one that has begun
    assert "win" not in day(9, morning) and day(9, morning)["at"] == at(11)
    after = day(13, morning, noon)
    assert "win" not in after and (after["best"], after["at"]) == (4.0, at(13))
    assert day(15, morning, noon)["win"][2] == 8.0                          # nothing is left of the day: what it was


def test_today_days_are_the_places_own_days():
    # 22:00 UTC on the 9th is one in the morning of the 10th on Uludağ and 23:00 on the 9th in St. Anton
    now = datetime(2026, 12, 9, 22, tzinfo=UTC)
    hours = fake_ski_factory(datetime(2026, 12, 9, tzinfo=UTC))(RESORTS["uludag"], 2)
    for h in hours:
        h.lifts = h.time.hour in (5, 21)             # 08:00 and midnight on Uludağ; 06:00 and 22:00 in St. Anton
        h.score = 3.0 if h.time.hour == 5 else 6.0
    east = sw.today_days(RESORTS["uludag"], hours, [], now)
    west = sw.today_days(RESORTS["st-anton"], hours, [], now)
    assert [d["d"] for d in east[:2]] == ["2026-12-10", "2026-12-11"] and [d["d"] for d in west[:2]] == ["2026-12-09", "2026-12-10"]
    at = lambda day, hour: int(datetime(2026, 12, day, hour, tzinfo=UTC).timestamp())
    # the hour at 21:00 UTC belongs to the next day in Türkiye, where it is over and the morning is still to come, and to
    # the same day in Austria, where nothing is left of today and its best hour stays
    assert (east[0]["best"], east[0]["at"]) == (3.0, at(10, 5)) and (east[1]["best"], east[1]["at"]) == (6.0, at(10, 21))
    assert (west[0]["best"], west[0]["at"]) == (6.0, at(9, 21)) and (west[1]["best"], west[1]["at"]) == (6.0, at(10, 21))
    # a window belongs to the day it starts on there
    late = window(RESORTS["uludag"], datetime(2026, 12, 10, 21, tzinfo=UTC))
    assert "win" in sw.today_days(RESORTS["uludag"], hours, [late], now)[1]
    assert "win" in sw.today_days(RESORTS["st-anton"], hours, [late], now)[1] and "win" not in west[1]
    # past the end of the forecast a day is there with nothing in it
    assert len(east) == 8 and east[4] == {"d": "2026-12-14", "best": None, "at": None}


def test_hours_that_are_over_keep_the_score_they_were_given(tmp_path):
    """30 December 2026: Scheveningen was called a 4 the day before, and a run after noon made its noon a 5."""
    start = datetime(2026, 12, 29, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV], resorts=[RESORTS["st-anton"]], forecast_days=3, past_days=1)
    read = lambda name, prefix: sw._read_previous(tmp_path / "docs" / name, prefix)      # noqa: E731

    def sea(wind):
        return lambda spot, days: [sw.Hour(start + timedelta(hours=i), 1.4, 8.0, 310, wind, 300 if wind > 20 else 120, wind + 3, 8 <= i % 24 <= 15)
                                   for i in range(72)]

    def snow(fresh):
        return lambda resort, days: [sw.SkiHour(start + timedelta(hours=i), -4.0, -8.0, 0.0, 0.0, fresh, 90.0, 10.0, 20.0, 200,
                                                8 <= i % 24 <= 15, weather=0, cloud=0, vis_m=20000.0) for i in range(72)]

    # eleven in the morning at Scheveningen on the 29th: what is over stays; the next day, not called yet, moves
    before, now = start + timedelta(hours=1), start + timedelta(hours=28)
    sw.run(cfg, before, fetch=sea(25), out_dir=tmp_path)
    sw.run_ski(cfg, before, fetch=snow(0), out_dir=tmp_path)
    old, old_ski = read("data.js", "window.SURF=")["scheveningen"], read("ski.js", "window.SKI=")["st-anton"]
    for _ in range(2):          # and the run after that keeps them too
        sw.run(cfg, now, fetch=sea(6), out_dir=tmp_path)
        sw.run_ski(cfg, now, fetch=snow(25), out_dir=tmp_path)
        new, new_ski = read("data.js", "window.SURF=")["scheveningen"], read("ski.js", "window.SKI=")["st-anton"]
        for column in ("score", "ws", "wg", "kind", "sf"):
            assert new[column][:28] == old[column][:28], column
        for column in ("score", "fr", "kind", "vis"):
            assert new_ski[column][:28] == old_ski[column][:28], column
        assert new["score"][36] > old["score"][36] and new["ws"][28] == 6       # five in the morning: today is not called yet
        assert new_ski["score"][36] > old_ski["score"][36]
        assert "live" not in new and "live" not in new_ski
        assert all(w["s"] >= now.timestamp() for w in new["windows"])          # no window is found afterwards


def test_a_day_is_called_at_six_and_the_newest_forecast_stands_beside_it(tmp_path):
    """1 January 2027: Scheveningen's four o'clock went 5, 1, 5 within the day, and who had looked in the morning found
    another forecast at noon."""
    start = datetime(2027, 1, 1, tzinfo=UTC)
    cfg = dict(CFG, spots=[SCHEV], resorts=[RESORTS["st-anton"]], forecast_days=3, past_days=1)
    read = lambda: sw._read_previous(tmp_path / "docs" / "data.js", "window.SURF=")["scheveningen"]      # noqa: E731

    def sea(wind, size=1.4):
        return lambda spot, days: [sw.Hour(start + timedelta(hours=i), size, 8.0, 310, wind, 300 if wind > 9 else 120, wind + 3, 8 <= i % 24 <= 15)
                                   for i in range(72)]
    said = lambda h: start + timedelta(hours=h)      # noqa: E731
    sw.run(cfg, said(3), fetch=sea(6), out_dir=tmp_path)                 # 4:00 in the Netherlands: still a forecast
    called = read()
    assert "live" not in called and len(called["windows"]) == 3
    sw.run(cfg, said(6), fetch=sea(6), out_dir=tmp_path)                 # 7:00, nothing new
    assert read()["score"] == called["score"] and not any(read()["live"]["why"])
    for hour in (9, 12):                                                 # the wind comes up: the call stays, the news stands beside it
        sw.run(cfg, said(hour), fetch=sea(16), out_dir=tmp_path)
        d = read()
        assert d["score"][:23] == called["score"][:23] and d["ws"][12] == 6 and d["windows"][0] == called["windows"][0]
        assert d["score"][36] < called["score"][36] and d["ws"][36] == 16          # tomorrow goes on moving
        live = d["live"]
        assert live["t"] == int(said(0).timestamp()) and len(live["score"]) == len(live["why"])
        assert live["score"][13] <= called["score"][13] - 3 and live["why"][13] == "windier"
        assert live["score"][8] == called["score"][8]                    # over before the wind came up: as it was last said
    assert live["score"][10] < called["score"][10]                       # over by now, and told at nine
    ics = (tmp_path / "docs" / "cal" / "scheveningen.ics").read_text(encoding="utf-8").replace("\n ", "")
    assert "in the morning. The newest forecast has it at" in ics
    day = json.loads((tmp_path / "docs" / "today.json").read_text(encoding="utf-8"))["places"][0]["days"][0]
    assert day["best"] == called["score"][13] and day["now"] == live["score"][13]
    # smaller waves are named as such, and better news too
    sw.run(cfg, said(12), fetch=sea(6, 0.6), out_dir=tmp_path)
    assert read()["live"]["why"][14] == "smaller"
    small, big = hr(0.7, 8, 310, 6, 110), hr(1.2, 8, 310, 6, 110)
    small.kept, big.live = sw.score_hour(small, SCHEV), sw.score_hour(big, SCHEV)
    small.live = big.live
    assert sw.what_moved(small, big, sw.WHY_SURF, lambda h: sw.score_hour(h, SCHEV)) == "bigger"
    sw.run(cfg, said(24), fetch=sea(16), out_dir=tmp_path)               # one in the morning: the day is over, the next one open
    assert "live" not in read() and read()["score"][8:16] == called["score"][8:16] and read()["ws"][36] == 16


def test_the_lock_goes_by_the_clock_of_the_place():
    now = datetime(2026, 7, 1, 4, tzinfo=UTC)            # 6:00 in the Netherlands, 5:00 in Portugal and Morocco, 7:00 in Türkiye
    until = lambda name, at=now: sw.called_until(sw.zone(name), at)      # noqa: E731
    assert until("Europe/Amsterdam") == datetime(2026, 7, 1, 22, tzinfo=UTC) and until("Europe/Istanbul") == datetime(2026, 7, 1, 21, tzinfo=UTC)
    assert until("Europe/Lisbon") == until("Africa/Casablanca") == now
    # the nights the clocks change
    assert until("Europe/Amsterdam", datetime(2027, 3, 28, 9, tzinfo=UTC)) == datetime(2027, 3, 28, 22, tzinfo=UTC)
    assert until("Europe/Amsterdam", datetime(2026, 10, 25, 9, tzinfo=UTC)) == datetime(2026, 10, 25, 23, tzinfo=UTC)
