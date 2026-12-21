import math
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import coast  # noqa: E402
import depth  # noqa: E402

# a straight coast along the y axis, drawn north to south: OpenStreetMap keeps the sea on the right, so it is to the west
STRAIGHT = [[(0.0, 60.0), (0.0, -60.0)]]
START = (-0.25, 0.0)


def table(lines):
    return coast.reach_table(coast.open_km(START, lines))


def at(tab, deg):
    return tab[deg // 10]


def test_straight_coast():
    tab = table(STRAIGHT)
    assert len(tab) == 36
    assert at(tab, 270) >= 0.99                                   # straight on: all of it
    assert at(tab, 210) == pytest.approx(0.90, abs=0.02)          # 60 degrees to the side: most of it
    assert at(tab, 330) == pytest.approx(0.90, abs=0.02)
    assert at(tab, 180) == pytest.approx(0.71, abs=0.03)          # running along the coast: half the energy
    assert at(tab, 0) == pytest.approx(0.71, abs=0.03)
    assert at(tab, 90) <= 0.12                                    # from the land: next to nothing


def test_headland_shelters_one_side():
    headland = [(0.0, 3.0), (-12.0, 3.0), (-12.0, 4.0), (0.0, 4.0)]     # 12 km long, 3 km north of the beach
    tab = table(STRAIGHT + [headland])
    assert at(tab, 330) < at(tab, 210) - 0.2
    assert at(tab, 210) == pytest.approx(at(table(STRAIGHT), 210), abs=0.03)   # the other side is untouched


def test_far_land_does_not_count():
    # land 28 km out is already in the wave models; counting it again would shelter the spot twice
    wall = [(-28.0, -60.0), (-28.0, 60.0)]
    assert table(STRAIGHT + [wall]) == pytest.approx(table(STRAIGHT), abs=0.01)


def test_window_wraps_north():
    tab = [1.0 if (d >= 300 or d <= 40) else 0.2 for d in range(0, 360, 10)]
    window, middle = coast.window_of(tab)
    assert window == [300, 40] and middle == 350


def test_seaward_normal():
    point, bearing = coast.seaward((0.1, 0.0), STRAIGHT)
    assert point == pytest.approx((0.0, 0.0), abs=1e-6)
    assert bearing == pytest.approx(270, abs=1)


def way(points, **tags):
    # the tool measures from the spot's beach point; these fake ways are given in km around it
    lat0, lon0 = 40.0, -9.0
    geometry = [{"lat": lat0 + y / 110.57, "lon": lon0 + x / (111.32 * 0.7660444431)} for x, y in points]
    return {"type": "way", "tags": tags, "geometry": geometry}


SPOT = {"id": "x", "beach": {"lat": 40.0, "lon": -9.0}, "facing_deg": 270}


def test_analyse_a_straight_coast():
    got = coast.analyse(SPOT, [way(STRAIGHT[0], natural="coastline")])
    assert got["reach"] == pytest.approx(table(STRAIGHT), abs=0.01)
    assert got["normal"] == 270 and got["from"] == pytest.approx(270, abs=5)
    assert coast.ang(got["window"][0], 270) >= 55 and coast.ang(got["window"][1], 270) >= 55


def test_small_islet_is_ignored():
    # swell bends around a rock 100 m across; it does not shelter a beach 2 km behind it
    islet = [(-2.0, 0.0), (-2.1, 0.0), (-2.1, 0.1), (-2.0, 0.1), (-2.0, 0.0)]
    ways = [way(STRAIGHT[0], natural="coastline"), way(islet, natural="coastline")]
    assert coast.analyse(SPOT, ways)["reach"] == pytest.approx(table(STRAIGHT), abs=0.01)


def test_breakwater_shelters():
    wall = [(0.0, 0.6), (-2.5, 0.6)]                    # a 2.5 km harbour mole just north of the beach
    ways = [way(STRAIGHT[0], natural="coastline"), way(wall, man_made="breakwater")]
    got = coast.analyse(SPOT, ways)["reach"]
    assert at(got, 330) < at(table(STRAIGHT), 330) - 0.2


def test_no_coast_nearby_is_an_error():
    far = [(40.0, 60.0), (40.0, -60.0)]
    with pytest.raises(ValueError):
        coast.analyse(SPOT, [way(far, natural="coastline")])


def test_beach_point_in_a_river_mouth_looks_from_the_open_coast():
    # spot coordinates are rough: this one fell into an inlet 300 m wide, whose near bank faces north.
    # The spot says the beach faces west, so the look-out goes west until it is 250 m clear of the land.
    inlet = [(0.0, 60.0), (0.0, 0.3), (2.0, 0.3), (2.0, 0.0), (0.0, 0.0), (0.0, -60.0)]
    spot = {"id": "x", "beach": {"lat": 40.0 + 0.05 / 110.57, "lon": -9.0 + 1.0 / (111.32 * 0.7660444431)},
            "facing_deg": 270}
    got = coast.analyse(spot, [way(inlet, natural="coastline")])
    assert got["start"] == "facing"
    assert at(got["reach"], 270) >= 0.95 and at(got["reach"], 90) <= 0.15
    assert at(got["reach"], 210) == pytest.approx(0.90, abs=0.04)


def test_a_good_beach_point_keeps_the_nearest_coast():
    assert coast.analyse(SPOT, [way(STRAIGHT[0], natural="coastline")])["start"] == "coast"


def test_a_sheltered_beach_is_not_moved_out_of_its_bay():
    # little gets into this bay from any direction, and that is the truth about it, not a misplaced point
    north = [(0.0, 1.5), (-12.0, 1.5), (-12.0, 2.5), (0.0, 2.5)]
    south = [(0.0, -2.5), (-12.0, -2.5), (-12.0, -1.5), (0.0, -1.5)]
    got = coast.analyse(SPOT, [way(line, natural="coastline") for line in (STRAIGHT[0], north, south)])
    assert max(got["reach"]) < 0.85 and got["start"] == "coast"


def test_sea_side_at_a_sharp_corner():
    # the tip of a spit: the coast runs east to the origin and doubles back. Everything around the tip is sea,
    # also where the nearest point is the tip itself and the first of its two segments alone would say "land"
    spit = [[(-5.0, 0.0), (0.0, 0.0), (-1.0, 0.2), (-5.0, 0.2)]]
    assert coast._at_sea((1.0, 1.0), spit) and coast._at_sea((1.0, -1.0), spit) and coast._at_sea((0.5, 0.0), spit)
    assert not coast._at_sea((-3.0, 0.1), spit)
    # the inside of a bay corner: land on both sides of the corner stays land
    corner = [[(0.0, 5.0), (0.0, 0.0), (-5.0, 0.0)]]                 # sea to the north-west... of neither: to the right
    assert coast._at_sea((-1.0, 1.0), corner) and not coast._at_sea((1.0, -1.0), corner)


def unpack(field):
    import re
    return "".join(kind * int(n, 36) for kind, n in re.findall(r"([.#=])([0-9a-z]+)", field["runs"]))


def test_sea_field_is_sea_west_of_a_straight_coast_and_knows_the_wall():
    wall = [(0.0, 0.6), (-1.0, 0.6)]                    # a 1 km mole, 600 m north of the beach
    field = coast.sea_field(SPOT, [way(STRAIGHT[0], natural="coastline"), way(wall, man_made="breakwater")], 270)
    w, h = field["w"], field["h"]
    cells = unpack(field)
    assert (field["z"], field["cell"], w, h, len(cells)) == (14, 4, 900, 480, 900 * 480)
    km = 156543.03392 * 0.7660444431 / 2 ** 14 * 4 / 1000            # one cell at 40 degrees north

    def at_km(east, north):
        return cells[int(h / 2 - north / km) * w + int(w / 2 + east / km)]

    assert at_km(-1.0, 0.0) == "." and at_km(-3.0, -2.0) == "." and at_km(-0.5, 1.0) == "."      # the sea, also beyond the wall
    assert at_km(1.0, 0.0) == "#" and at_km(2.0, 3.0) == "#"                                    # the land
    assert at_km(-0.5, 0.6) == "=" and at_km(-1.3, 0.6) == "."                                  # the wall and its end
    assert 0.45 < cells.count(".") / len(cells) < 0.55
    # the lines themselves, for the edge the page draws: the coast runs down the middle from north to south
    (coastline,), (mole,) = field["shore"], field["walls"]
    assert len(coastline) == 4 and coastline[0] == coastline[2] == pytest.approx(w / 2) and coastline[1] < 0 and coastline[3] > h
    assert mole[0] == pytest.approx(w / 2) and mole[2] == pytest.approx(w / 2 - 1.0 / km, abs=0.1) and mole[1] == mole[3] == pytest.approx(h / 2 - 0.6 / km, abs=0.3)


def test_sea_field_joins_the_ways_of_a_coast_into_one_line():
    north, south = [(0.0, 60.0), (0.0, 0.0)], [(0.0, 0.0), (0.3, -60.0)]
    field = coast.sea_field(SPOT, [way(south, natural="coastline"), way(north, natural="coastline")], 270)
    (line,) = field["shore"]
    assert len(line) == 6 and line[2:4] == [450.0, 240.0] and line[1] < 0 and line[5] > 480


def test_sea_field_needs_open_water():
    pond = [(-1.0, 1.0), (1.0, 1.0), (1.0, -1.0), (-1.0, -1.0), (-1.0, 1.0)]         # water 2 km across, shut in on all sides
    with pytest.raises(ValueError, match="harbour or a pond"):
        coast.sea_field(SPOT, [way(pond, natural="coastline")], 0)


def test_the_tool_writes_a_wave_map_per_spot_and_removes_those_of_spots_that_are_gone(tmp_path, monkeypatch):
    import json
    (tmp_path / "spots.json").write_text(json.dumps([dict(SPOT, id="a")]), encoding="utf-8")
    (tmp_path / "docs" / "sea").mkdir(parents=True)
    (tmp_path / "docs" / "sea" / "gone.json").write_text("{}", encoding="utf-8")
    monkeypatch.setattr(coast, "ROOT", tmp_path)
    monkeypatch.setattr(coast, "fetch_ways", lambda spot, refresh=False: [way(STRAIGHT[0], natural="coastline")])
    assert coast.main([]) == 0
    assert [p.name for p in (tmp_path / "docs" / "sea").iterdir()] == ["a.json"]
    assert json.loads((tmp_path / "docs" / "sea" / "a.json").read_text(encoding="utf-8"))["w"] == 900


def test_a_failed_download_keeps_the_old_entry(tmp_path, monkeypatch):
    import json
    (tmp_path / "spots.json").write_text(json.dumps([dict(SPOT, id="a"), dict(SPOT, id="b")]), encoding="utf-8")
    (tmp_path / "coast.json").write_text(json.dumps({"a": {"reach": [1.0] * 36}, "b": {"reach": [0.5] * 36}}), encoding="utf-8")
    monkeypatch.setattr(coast, "ROOT", tmp_path)

    def fetch(spot, refresh=False):
        if spot["id"] == "a":
            raise RuntimeError("no Overpass server answered")
        return [way([(40.0, 60.0), (40.0, -60.0)], natural="coastline")]      # b: no coast nearby any more

    monkeypatch.setattr(coast, "fetch_ways", fetch)
    assert coast.main([]) == 1
    got = json.loads((tmp_path / "coast.json").read_text(encoding="utf-8"))
    assert got == {"a": {"reach": [1.0] * 36}}          # the network failed: keep a; the geometry failed: drop b


# --------------------------------------------------------------------------- the sea floor

def slope(x, y):
    """A straight beach that faces west (sea at x < 0): a metre deeper every 100 m, 60 m at most, 30 km of it."""
    return None if x < -20000 or abs(y) > 30000 else 0.0 if x >= 0 else min(60.0, -x / 100)


def test_a_ray_turns_towards_a_straight_beach_as_snell_says():
    out = dict((round(b, 1), g) for b, g in depth.rays_out(slope, -500.0, 0.0, 12.0, step=15))
    # looking out at 285, 15 degrees off the straight way: sin(angle) / speed is the same at sea
    table = depth.speeds(12.0)
    at_sea = math.degrees(math.asin(math.sin(math.radians(15)) * table[120] / table[10]))
    assert at_sea > 35 and any(abs(b - (270 + at_sea)) < 1.5 for b in out), out
    assert any(abs(b - 270) < 0.5 for b in out)                                # straight in stays straight
    assert not any(20 < b < 160 for b in out)                                  # nothing comes from the land


def test_an_open_beach_lets_a_swell_in_and_a_bank_keeps_it_out():
    open_beach = depth.refraction(slope, [(-600.0, 0.0)], 10)
    assert 0.9 < open_beach[27] < 1.05 and open_beach[9] == 0                  # from the west, and from the land
    assert open_beach[27] > open_beach[31] > 0.4                               # turned in from the side, and thinned out
    banked = lambda x, y: 0.3 if -4000 < x < -3000 and abs(y) < 8000 else slope(x, y)       # noqa: E731
    assert depth.refraction(banked, [(-600.0, 0.0)], 10)[27] < 0.3


def test_the_sea_floor_reads_the_chart_and_the_map():
    rows = [[-10.0] * 20 + [None] * 10 + [5.0] * 10 for _ in range(40)]        # sea, no value, land from west to east
    floor = depth.Floor(rows, 2.0, km=2.0)
    assert floor(-1500, 0) == 12.0 and floor(1500, 0) == 0.0 and floor(9000, 0) is None      # two metres over the chart's zero
