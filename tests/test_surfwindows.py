import json
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import pytest  # noqa: E402

import surfwindows as sw  # noqa: E402

UTC = timezone.utc
CFG = sw.load_config()
HOME = {s["id"]: s["bias"] for s in CFG["spots"]}       # the home-water points of config.json, as loaded
for _spot in CFG["spots"] + CFG["resorts"]:             # the tests below are about the rules themselves:
    _spot["bias"] = 0.0                                 # home water and the home mountain are judged in tests of their own
SPOTS = {s["id"]: s for s in CFG["spots"]}
SCHEV = SPOTS["scheveningen"]


def hr(h, t, d, wind, wdir, daylight=True, time=None):
    return sw.Hour(time=time or datetime(2026, 11, 24, 10, tzinfo=UTC), wave_h=h, wave_t=t,
                   wave_dir=d, wind_kn=wind, wind_dir=wdir, gust_kn=wind * 1.3, daylight=daylight)


def test_short_period_small_swell_is_flat():
    # the Nov 2026 miss: ~0.8-1 m at 5 s looked fine on the model, was flat
    assert sw.score_hour(hr(0.9, 5, 300, 6, 100), SCHEV) <= 2


def test_home_water_lifts_a_coast_without_sending_anyone_to_a_flat_sea():
    cfg = sw.load_config()
    spots = {s["id"]: s for s in cfg["spots"]}
    # a country's points reach its spots, an ocean coast gets none, and every spot says why in a sentence or not at all
    assert HOME["scheveningen"] == cfg["bias"]["NL"] > 0 and HOME["ribeira-dilhas"] == 0
    # every spot says why in every language the app speaks, also the ones that get nothing
    for spot in cfg["spots"] + cfg["resorts"]:
        assert set(spot["bias_why"]) == {"en", "tr", "nl", "pt", "es", "de", "fr"} and all(spot["bias_why"].values()), spot["id"]
        assert spot["name"] in spot["bias_why"]["en"]
    home = spots["scheveningen"]
    # the Nov 2026 miss again (0.9 m at 5 s, flat at the beach): rated a little higher at home, still far from the calendar
    plain, lifted = sw.score_hour(hr(0.9, 5, 300, 6, 100), SCHEV), sw.score_hour(hr(0.9, 5, 300, 6, 100), home)
    assert plain <= 2 and lifted == plain + home["bias"] and lifted < CFG["min_score"]
    # a flat sea and mild surf stay what they are, whatever the coast
    assert sw.score_hour(hr(0.45, 8, 310, 4, 110), home) <= 1
    assert sw.score_hour(hr(0.6, 8, 310, 4, 110), home) == 5
    # a region can differ from its country, and a spot from its region
    assert sw.load_config()["spots"][0].get("bias") is not None
    own = dict(home, bias=-0.5)
    assert sw.score_hour(hr(1.3, 8, 310, 6, 110), own) == pytest.approx(sw.score_hour(hr(1.3, 8, 310, 6, 110), SCHEV) - 0.5, abs=0.01) \
        or sw.score_hour(hr(1.3, 8, 310, 6, 110), SCHEV) == 10


def test_home_water_helps_a_modest_hour_and_leaves_a_good_one_alone():
    # an hour that comes to the calendar's line by itself gets nothing; a lifted one stops at that line, so it
    # never passes an hour that needed no lift; points taken off always count
    assert sw._home(6.5, 1.0) == 6.5 and sw._home(5.0, 1.0) == 5.0
    assert sw._home(3.0, 1.0) == 4.0 and sw._home(4.5, 1.0) == 5.0 == sw.HOME_UP_TO
    assert sw._home(6.5, -0.5) == 6.0 and sw._home(3.0, 0.0) == 3.0
    scores = [sw._home(x / 4, 1.0) for x in range(0, 41)]
    assert scores == sorted(scores)
    home = {s["id"]: s for s in sw.load_config()["spots"]}["scheveningen"]
    good = hr(1.3, 8, 310, 6, 110)
    assert sw.score_hour(good, home) == sw.score_hour(hr(1.3, 8, 310, 6, 110), SCHEV) >= 8


def test_every_short_period_coast_has_home_water_and_the_ocean_has_none():
    cfg = sw.load_config()
    for spot in cfg["spots"]:
        ocean = spot.get("profile", "windswell") == "groundswell"
        assert (spot["bias"] == 0) == ocean, spot["id"]
        assert ocean or spot["bias_why"], spot["id"]        # a coast that is lifted says why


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
    mild = sw.score_hour(hr(0.6, 8, 310, 4, 110), SCHEV)
    assert mild == CFG["min_score"] == 5                # just enough to go in the calendar, never more
    assert sw.score_hour(hr(0.45, 8, 310, 4, 110), SCHEV) <= 1


def test_real_day_scores_high():
    assert sw.score_hour(hr(1.3, 8, 310, 6, 110), SCHEV) >= 8


def test_sw_swell_blocked_and_sw_wind_cross():
    good = sw.score_hour(hr(1.3, 8, 300, 10, 120), SCHEV)
    sw_case = sw.score_hour(hr(1.3, 8, 220, 10, 220), SCHEV)
    assert sw_case < good - 3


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
    assert sw.score_hour(hr(0.7, 12, 300, 5, offshore), bay) <= 1       # flat inside the bay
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
        assert s["name"] and s["tz"].count("/") == 1, s["id"]
        assert s.get("webcam", "https://").startswith("https://"), s["id"]
        if "cam" in s:                         # a player the page can show itself; the webcam link stays next to it
            assert s["cam"].startswith("https://") and "webcam" in s, s["id"]
        if "coast" in s:                       # from coast.json: reach for swell from 0, 10, ... 350 degrees
            assert len(s["coast"]["reach"]) == 36 and all(0 <= v <= 1 for v in s["coast"]["reach"]), s["id"]
            assert len(s["coast"]["window"]) == 2 and 0 <= s["coast"]["from"] < 360, s["id"]
    assert set(CFG["calendar_spots"]) <= set(ids)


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
                h.wind_kn, h.wind_dir, h.gust_kn = 10, 210, 13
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
    sheltered = dict(SPOTS["zandvoort"], coast={"reach": [0.5] * 36, "window": [240, 330], "from": 285})
    cfg = dict(CFG, spots=[SCHEV, sheltered], calendar_spots=["scheveningen"])
    wins = sw.run(cfg, now, fetch=fake_fetch_factory(now.replace(hour=0)), out_dir=tmp_path)
    data = read_data(tmp_path)
    schev, zand = data["spots"]
    assert len(schev["sf"]) == len(schev["score"]) and max(schev["sf"]) == 1.4      # 1.4 m at 8 s, wide open: all of it
    assert "rt" not in schev                                    # its swell window is set by hand
    assert zand["rt"] == [0.5] * 36 and zand["good"] == [240, 330] and zand["from"] == 285
    assert max(zand["sf"]) == 0.7                               # half of it gets in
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
    assert (a.wave_h, a.wave_lo, a.wave_hi, a.n_models) == (0.7, 0.6, 1.3, 3)   # median, not the outlier
    assert a.wave_t == 6.0          # median of peak periods: swell 7 (ewam), wind sea 4 (gwam), 6 (ecmwf)
    assert a.wave_dir == 300        # direction from the finest model that has data
    assert (b.wave_h, b.n_models, b.wave_dir) == (1.0, 2, 320)   # ewam has run out
    assert b.wave_t == 4.5
    assert a.weather is None and a.tide is None      # weather and tide are optional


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
    assert sw.score_hour(hr(1.5, 14, 320, 3, 0), spot) <= 1      # an ordinary swell: flat in here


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
    assert long / short == pytest.approx(2 ** 0.5, rel=0.01)
    assert sw.surf_of([(1.0, 300, 12)], spot)[0] == pytest.approx(sw.swell_reach(spot, 300), rel=0.01)   # 12 s is this coast's reference


def test_wind_sea_no_longer_hides_the_swell():
    # Portugal in summer: a clean 13 s swell with a higher 5 s wind sea running down the coast from the north.
    # Judged as one sea this was "1.9 m of 5 s chop" and vetoed; the swell is what breaks on the reef.
    spot = SPOTS["ribeira-dilhas"]
    marine = {"hourly": {"time": ["2026-11-24T10:00"], **cols(
        "gwam", wave_height=1.9, wave_direction=340, swell_wave_height=1.2, swell_wave_direction=300,
        swell_wave_peak_period=13.0, wind_wave_height=1.5, wind_wave_direction=0, wind_wave_peak_period=5.0)}}
    (hour,) = sw.merge(marine, WEATHER_1H, spot=spot)
    assert (hour.wave_h, hour.wave_t, hour.wave_dir) == (1.9, 13.0, 300)
    assert 1.2 < hour.surf_h < 1.9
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


def test_score_uses_the_surf_at_the_beach():
    passing_by = hr(2.0, 8, 310, 6, 110)
    passing_by.surf_h = 0.3                              # 2 m at sea, but hardly any of it gets in
    assert sw.score_hour(passing_by, SCHEV) <= 1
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
    assert sw.score_hour(hr(0.7, 12, 300, 3, 110), spot) == CFG["min_score"]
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
