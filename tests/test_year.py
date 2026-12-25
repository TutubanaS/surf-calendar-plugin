"""tools/year.py without the network: the counting of days, the tide of the past, the best months."""
import math
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import surfwindows as sw  # noqa: E402
import year  # noqa: E402

UTC = timezone.utc


@pytest.fixture(scope="module")
def cfg():
    return sw.load_config()


def spot(cfg, sid):
    return next(s for s in cfg["spots"] if s["id"] == sid)


def a_month(good_on, sid, cfg):
    """October 2024 at a spot: a clean swell from its best side on the days in `good_on`, flat water on the others."""
    s = {k: v for k, v in spot(cfg, sid).items() if k != "tide"}
    times = [(datetime(2024, 10, 1) + timedelta(hours=i)).strftime("%Y-%m-%dT%H:%M") for i in range(31 * 24)]
    on = [int(t[8:10]) in good_on for t in times]
    n = len(times)
    waves = year.whole_sea({
        "time": times, "swell_wave_height": [2.0 if x else 0.1 for x in on], "swell_wave_direction": [sw.swell_from(s)] * n,
        "swell_wave_peak_period": [12.0] * n, "wind_wave_height": [0.0] * n, "wind_wave_direction": [None] * n,
        "wind_wave_peak_period": [None] * n}, "ewam")
    wind = {"time": times, "wind_speed_10m": [5.0] * n, "wind_direction_10m": [(s["facing_deg"] + 180) % 360] * n}
    return year.good_days(year.hours_of(s, waves, wind), s, cfg)


def test_days_are_counted_by_the_bots_own_windows(cfg):
    good, seen = a_month({3, 4, 20}, "ribeira-dilhas", cfg)
    assert good == {date(2024, 10, 3), date(2024, 10, 4), date(2024, 10, 20)}
    assert len(seen) == 31


def test_a_month_is_the_mean_of_its_years_and_days_without_data_do_not_count():
    seen = {date(y, 10, d) for y in (2023, 2024, 2025) for d in range(1, 32)}
    good = {date(2023, 10, d) for d in range(1, 11)} | {date(2024, 10, d) for d in range(1, 6)}
    assert year.by_month(good, seen)[9] == pytest.approx(5)
    half = {d for d in seen if d.day <= 15 and d.year == 2023}          # 10 of the 15 known days
    assert year.by_month(good, half)[9] == pytest.approx(31 * 10 / 15)
    assert year.by_month(good, seen)[0] == 0


def test_the_whole_sea_is_made_from_its_trains():
    sea = year.whole_sea({"time": ["2024-01-01T00:00"] * 2, "swell_wave_height": [1.2, None], "swell_wave_direction": [300, None],
                          "wind_wave_height": [0.9, None], "wind_wave_direction": [200, None]}, "ewam")
    assert sea["wave_height_ewam"] == [1.5, None] and sea["wave_direction_ewam"] == [300, None]


def test_sunrise_and_sunset():
    rise, set_ = (datetime.fromisoformat(t) for t in year.sun(date(2024, 12, 21), 52.1, 4.27))      # The Hague: 8:47 and 16:32
    assert abs(rise - datetime(2024, 12, 21, 7, 47)) < timedelta(minutes=5)
    assert abs(set_ - datetime(2024, 12, 21, 15, 32)) < timedelta(minutes=5)


def test_the_tide_is_carried_back_from_a_later_half_year():
    def sea(at):
        h = (at - datetime(2023, 1, 1, tzinfo=UTC)).total_seconds() / 3600
        return 0.3 + 1.1 * math.cos(math.radians(28.9841042 * h - 40)) + 0.4 * math.cos(math.radians(30 * h + 10))
    later = [datetime(2026, 1, 1, tzinfo=UTC) + timedelta(hours=i) for i in range(24 * 196)]
    past = [datetime(2023, 5, 1, tzinfo=UTC) + timedelta(hours=i) for i in range(48)]
    name = lambda t: t.strftime("%Y-%m-%dT%H:%M")  # noqa: E731
    level = {"time": [name(t) for t in later], "sea_level_height_msl": [sea(t) for t in later]}
    for ours, real in zip(year.past_tide(level, [name(t) for t in past]), map(sea, past)):
        assert ours == pytest.approx(real, abs=0.01)


def test_spots_close_together_share_an_answer():
    def at(sid, lat):
        return {"id": sid, "marine": {"lat": lat, "lon": -9.5}, "beach": {"lat": lat, "lon": -9.4}}
    points = year.shared([at("a", 39.0), at("b", 39.05), at("c", 39.5)], "waves")
    assert points["b"] == points["a"] != points["c"]


def test_what_a_request_for_three_years_costs():
    ask = {"start_date": "2023-01-01", "end_date": "2025-12-31", "hourly": "a,b,c,d", "models": "ewam"}
    assert year.weight(ask) == pytest.approx(31.3, abs=0.1)


#     J   F   M   A   M   J   J   A   S   O   N   D
@pytest.mark.parametrize("good, best", [
    ([18, 17, 17, 12, 9, 7, 6, 7, 11, 15, 17, 18], [10, 11, 12, 1, 2, 3]),          # over New Year
    ([9, 5, 9, 5, 2, 1, 1, 1, 3, 6, 8, 9], [11, 12, 1, 2, 3]),                      # a chance dip inside the season
    ([6, 5, 12, 14, 9, 4, 3, 5, 12, 13, 8, 6], [9, 10, 3, 4]),                      # too big in midwinter: autumn and spring
    ([1, 1, 1, 1, 2, 12, 4, 1, 1, 1, 1, 1], [6, 7]),                                # a lone month takes its better neighbour
    ([20, 21, 22, 23, 24, 23, 22, 21, 20, 19, 18, 19], [2, 3, 4, 5, 6, 7, 8]),      # much the same all year: the best stretch
    ([1.7, 0.3, 1.3, 0.3, 0, 0, 0, 0, 0, 0.3, 0.7, 1.3], [12, 1]),                  # hardly any: one lucky March is no second season
    ([0.3, 0.7, 0, 0, 0, 0, 0, 0, 0, 0, 0.3, 0.3], []),                             # nothing to count on
    ([5, 5, 7, 6, 4, 3, 4, 2, 4, 5, 7, 4], [10, 11, 12, 1, 2, 3, 4]),               # January beats December: no gap at New Year
    ([3, 3.4, 5.6, 3.1, 2.6, 1.8, 1.6, 1.9, 2.8, 5.2, 3.4, 2.6], [10, 11, 12, 1, 2, 3, 4]),   # December counts 3 like January
    ([0] * 12, []),
])
def test_best_months(good, best):
    assert year.best_months(good) == best


def test_never_more_than_two_runs_nor_eight_months():
    import random
    rnd = random.Random(4)
    for _ in range(3000):
        good = [rnd.uniform(0, rnd.choice([3, 12, 25])) for _ in range(12)]
        best = year.best_months(good)
        assert len(best) == len(set(best)) <= 8 and (len(best) >= 2 or max(good) < 2)
        runs = sum((m - 2) % 12 + 1 not in best for m in best)
        assert runs <= 2
        for m in best if len(best) > 2 else []:                 # no grey bar higher than the orange one beside it
            for beside in ((m - 2) % 12, m % 12):
                assert beside + 1 in best or round(good[beside]) <= round(good[m - 1])


def test_a_winter_at_a_resort():
    """Two clear days on a metre of snow, one in the rain: two good days, and the summer is never counted."""
    resort = {"id": "x", "name": "X", "country": "AT", "tz": "Europe/Vienna", "lat": 47.1, "lon": 10.3, "elev": 2200}
    times = [datetime(2024, 1, 10) + timedelta(hours=i) for i in range(72)]
    rain = [t.day == 12 for t in times]
    winter = {"time": [t.strftime("%Y-%m-%dT%H:%M") for t in times], "temperature_2m": [4.0 if r else -6.0 for r in rain],
              "precipitation": [2.0 if r else 0.0 for r in rain], "weather_code": [63 if r else 0 for r in rain],
              "cloud_cover": [100 if r else 0 for r in rain], "wind_speed_10m": [5.0] * 72, "snow_depth": [1.0] * 72}
    good, seen = year.good_ski_days(resort, [winter], {"min_score": 5.0, "min_window_hours": 2})
    assert {d.day for d in good} == {10, 11} and {d.day for d in seen} == {10, 11, 12}
    months = year.by_month(good, seen)
    assert months[0] == pytest.approx(31 * 2 / 3) and months[1:] == [0.0] * 11
    assert all(m in (11, 12, 1, 2, 3, 4) for days in year.WINTERS for m in (days[0].month, days[1].month))
