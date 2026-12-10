# Realistic Surf Scoring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Score the surf that actually breaks at each beach instead of the sea state a few kilometres out: separate swell from wind sea, let each wave train in by the real shape of the coast, and let long-period swell break bigger.

**Architecture:** `surfwindows.py` asks each wave model for its wave trains (swell, second swell, wind sea), turns every train into a size at the beach (`height × exposure × reach(direction) × √(period / reference period)`), adds the trains up per model and takes the median across models. `reach(direction)` comes from a per-spot table in `coast.json`, computed once by `tools/coast.py` from the OpenStreetMap coastline around the spot; spots with hand-set swell windows keep them. The page gets the size at the beach as a new hourly array and its own port of the same rules for single-model sources.

**Tech Stack:** Python 3.12 standard library only (also for the tool), pytest, vanilla JS in `docs/index.html`, Open-Meteo Marine API, Overpass API (tool only, one-time).

**Spec:** the conversation of 2026-12-10 (owner: "daha realistik ve gerçekçi; swell datası; kıyıya dalgalar nereden vuracak; bütün kıyılar için; çok accurate"), plus the findings below.

## Findings the design rests on (measured 2026-12-10)

- Open-Meteo, per model: `ewam`/`gwam` give total swell and wind sea with **peak** periods; `ncep_gfswave025` gives primary swell, secondary swell and wind sea, and its `*_period` behaves like a peak period (ratio to GWAM's swell peak 0.97–1.03); `meteofrance_wave` gives the same three with **mean** periods (ratio 0.71–0.91); `ecmwf_wam025` gives only the total sea plus `wave_peak_period`.
- Example hours: Scheveningen 2.08 m total, all of it 6 s wind sea (swell 0.02 m); Ericeira 1.3 m at 15 s from 291° plus 0.5 m from 338°.
- 96 of 117 spots have no hand-set swell window: today they all use "facing ± 60°".
- Overpass returns the coastline and breakwaters around a spot in one small request (about 100 kB).

## Global Constraints

- `surfwindows.py` and `tools/coast.py`: Python standard library only. Tests: pytest only, no network.
- Do **not** commit or push. The owner previews first and commits on an explicit go-ahead.
- Do not hand-edit bot outputs (`docs/data.js`, `docs/ski.js`, `docs/cal/`, `docs/surf.ics`, `FORECAST.md`, `data/windows.json`). Preview runs write to a temp dir with `run(load_config(), now, out_dir=<temp>)`.
- Every existing real-session test keeps its assertions unchanged (`test_short_period_small_swell_is_flat`, `test_half_a_metre_is_mild_surf_not_flat`, `test_real_day_scores_high`, `test_sw_swell_blocked_and_sw_wind_cross`, `test_strong_onshore_kills_it`, `test_waves_heading_out_to_sea_are_flat`). Every size threshold in `PROFILES` keeps its number: sizes stay in "metres at sea at the reference period".
- API cost per spot must not grow: one marine request per group of models that share a variable list (41 variable-models in total, 40 today).
- `score_hour` (Python) and `scoreHour` (page) change together and must agree to 0.1.
- Page text in English, explanations in guide cards and plain sentences, no new legends.
- README.md and CLAUDE.md are updated in the same change.

## Decisions

1. **Size at the beach.** For one train: `size = H × exposure × reach(dir) × sqrt(T / ref_t)`. This is the Komar–Gaughan breaker height (`H_b ∝ T^0.4 H^0.8`) written as the at-sea height that would break equally big at the reference period, so existing thresholds stay valid at `ref_t`: 8 s for `windswell` (the period of the Dutch sessions), 12 s for `groundswell`.
2. **Several trains.** Per model: `size = (Σ size_i^1.6)^(1/1.6)` (breaker energies add), and the period and direction are those of the train with the largest `size_i`.
3. **Blend.** `Hour.surf_h` = median of the models' sizes, rounded to 0.01. `Hour.wave_t` = median of the models' dominant periods. `Hour.wave_dir` = dominant direction of the finest model whose dominant period is within 20 % of that median. `Hour.wave_h`, `wave_lo`, `wave_hi` stay the total height at sea.
4. **Mean periods.** A model in `MEAN_PERIOD_MODELS = {"meteofrance_wave"}` has its partition periods multiplied by `MEAN_TO_PEAK = 1.18`.
5. **Reach from the coast.** `tools/coast.py` casts 144 rays from a point 250 m off the beach, measures the distance to the first coastline or breakwater (islets under 300 m across ignored), calls a bearing open with weight 0 below 8 km, 1 from 25 km, linear between (farther land is already in the wave models), spreads that with a Gaussian of 25° and stores `reach = sqrt(open share)` every 10°. On a straight coast this gives 1.0 straight on, 0.94 at 60°, 0.71 at 90°: the same as today's rule up to there.
6. **Precedence.** Hand-set `good_swell_dir` or `swell_from` (21 spots, local knowledge about wrapping) → the old arc rule, unchanged. Otherwise the coast table. Otherwise (no entry) facing ± 60°. In table mode the "travelling away" veto is not applied: the table already says how little arrives. The good arc for the +1 bonus and the page's wording is the arc around the table's maximum where `reach ≥ 0.9 × max`; `swell_from` is its middle.
7. **Not in this change:** tide in the score (needs per-spot knowledge), a chop penalty for leftover wind sea (no real case to tune it on), changing `facing_deg` automatically (the tool only reports where the coastline disagrees with it).

## File Structure

- `tools/coast.py` (new): OSM download with a cache in `tools/.cache/`, geometry, writes `coast.json`, prints an audit.
- `coast.json` (new, generated, checked in): `{"<spot id>": {"reach": [36 numbers], "window": [a, b], "from": deg, "normal": deg}}`, one spot per line.
- `surfwindows.py`: `MODEL_VARS`, `fetch_marine`, `trains_of`, `surf_of`, `merge(..., spot=None)`, `swell_reach`, `good_arc`, `swell_from`, `score_hour`, `to_data`, `load_config`.
- `tests/test_coast.py` (new), `tests/test_surfwindows.py`.
- `docs/index.html`: `reach`, `surfOf`, `scoreHour`, `fetchModel`, `applyValues`, `limits`, `daySummary`, the height chart, the table, the hour box, `GUIDES`.
- `tests/page_parity.mjs` (new): runs the page's scoring functions in node against cases exported from Python.
- `README.md`, `CLAUDE.md`, `.github/workflows/update.yml` (add `coast.json` to the push paths), `.gitignore` (`tools/.cache/`), `spots.json` (webcam links).

## Review Focus

1. A model that publishes partitions but all zero while the total is positive (GFS in the North Sea): the hour must still be scored from the other models, not dropped or scored flat.
2. A spot missing from `coast.json` (new spot added before the tool is rerun): falls back to facing ± 60°, no crash, and the page still renders.
3. An old `data.js` without `sf` (the page is served before the bot's next run): the page must still show and score with the old rule instead of printing `NaN`.
4. A single-model response (keys without the model suffix) mixed with multi-model groups in `fetch_marine`.
5. A wave direction exactly between two table entries across north (355°): interpolation wraps.

---

### Task 1: Coast geometry (`tools/coast.py`)

**Files:** Create `tools/coast.py`, `tests/test_coast.py`.

**Interfaces (produces):**
- `to_xy(lat, lon, lat0, lon0) -> tuple[float, float]` km east, km north.
- `open_km(start: tuple[float, float], lines: list[list[tuple[float, float]]], step=2.5, far=30.0) -> list[float]` distance to the first hit per bearing (0, 2.5, …), capped at `far`.
- `reach_table(dist: list[float], step=2.5, near=8.0, clear=25.0, sigma=25.0) -> list[float]` 36 values for 0, 10, … 350.
- `window_of(table: list[float]) -> tuple[list[float], float]` the good arc `[a, b]` (clockwise) and its middle.
- `seaward(point, coast: list[list[tuple]], radius=0.5) -> tuple[tuple[float, float], float]` nearest coast point and the bearing of the seaward normal (OSM coastlines keep the sea on the right).
- `analyse(spot: dict, ways: list[dict]) -> dict` the `coast.json` entry; `main()` downloads, analyses, writes, prints the audit.

- [ ] Tests first (`tests/test_coast.py`), each watched failing:
  - `test_straight_coast`: coastline along the y axis from (0,-60) to (0,60) running north→south so the sea is to the west; start (-0.25, 0). `reach_table(open_km(...))`: value at 270° ≥ 0.99, at 210° and 330° within 0.02 of 0.94, at 180° and 0° within 0.03 of 0.71, at 90° ≤ 0.05.
  - `test_headland_shelters_one_side`: same coast plus a headland from (0,3) to (-12,3) to (-12,4) to (0,4): reach at 330° < reach at 210° − 0.2.
  - `test_far_land_does_not_count`: same coast plus a wall at x = −28 from y −60 to 60: table equals the straight-coast table within 0.01.
  - `test_window_wraps_north`: a table that is 1 for 300…40 and 0.2 elsewhere gives window `[300, 40]` and middle 350.
  - `test_seaward_normal`: for the straight coast, `seaward((0.1, 0), coast)` returns a point with x = 0 and bearing 270 ± 1.
  - `test_small_islet_is_ignored`: `analyse` on a spot with a closed 100 m square 2 km off the beach gives the straight-coast table.
- [ ] Implement, run `pytest -q tests/test_coast.py`, all pass.

### Task 2: Generate `coast.json` and read the audit

- [ ] `python tools/coast.py` (all spots; Overpass, one request at a time, cached). Expected: 117 entries or a short list of failures.
- [ ] Read the audit: spots whose computed normal is more than 45° from `facing_deg`, spots with no coast within 3 km, hand-mode spots whose hand arc and computed window barely overlap. Check each flagged spot's coordinates; fix clear data errors in `spots.json`, leave `coast.json` without an entry where the geometry cannot be trusted. Write what was found in the final report.
- [ ] Sanity facts that must hold in the generated file (they become tests in Task 3): Guincho takes more north-west swell (320°) than Carcavelos-side spots would; a west-facing open beach (Zandvoort) has reach ≥ 0.9 from 250° to 320°.

### Task 3: Reach tables in `surfwindows.py`

**Interfaces (produces):** `load_config` attaches `spot["coast"]` from `coast.json`; `coast_table(spot) -> list[float] | None` (None for hand-set spots or missing entries); `swell_reach(spot, wave_dir) -> float`; `good_arc(spot)`; `swell_from(spot)`.

- [ ] Tests first:
  - `test_reach_table_is_interpolated_and_wraps`: a fake spot with `coast.reach` = 36 values where index 35 is 0.4 and index 0 is 0.8: `swell_reach(spot, 355) == pytest.approx(0.6)`.
  - `test_hand_set_window_wins_over_the_coast`: Scheveningen (has `good_swell_dir`) gives `swell_reach(SCHEV, 300) == 1` and `good_arc(SCHEV) == [260, 20]` although `coast.json` has an entry.
  - `test_spot_without_coast_entry_falls_back`: a spot dict with only `facing_deg: 270` gives `good_arc == [210, 330]`, reach 1 at 270.
  - `test_coast_shelter_is_real`: with the real `coast.json`: `swell_reach(SPOTS["zandvoort"], d) >= 0.9` for d in 250…320; and the two-spot comparisons chosen in Task 2.
  - `test_spots_file_is_valid` gains: every `coast` entry has 36 numbers in [0, 1].
- [ ] Implement; `score_hour` skips the >100° veto when `coast_table(spot)` is not None. Full suite green.

### Task 4: Wave trains

**Interfaces (produces):**
- `MODEL_VARS: dict[str, list[str]]`, `DEFAULT_VARS`, `MEAN_PERIOD_MODELS`, `MEAN_TO_PEAK = 1.18`.
- `fetch_marine(spot, days) -> dict` (`{"hourly": {...}}`, every key suffixed `_<model>` unless only one model is active).
- `trains_of(m: dict, sfx: str, i: int) -> list[tuple[float, float, float]]` (height, from-direction, peak period).
- `surf_of(trains, spot: dict | None) -> tuple[float, float, float]` (size at the beach, period, direction); `spot=None` means exposure 1, reach 1, `ref_t` 8.
- `merge(marine, weather, tide=None, spot=None)`; `Hour.surf_h: float | None = None`.

- [ ] Tests first:
  - `test_trains_of_reads_each_models_fields`: GFS-style keys (swell 1.3/285/14.6, secondary 0.5/337/6.4, wind 0/0/None) → two trains; MF-style mean period 10 → 11.8; ECMWF-style (total only) → one train from `wave_peak_period`; all-zero partitions with a positive total and no period → `[]`.
  - `test_surf_of_adds_trains_and_names_the_dominant_one`: at Ribeira d'Ilhas, `[(1.2, 300, 13), (1.5, 0, 5)]` → period 13, direction 300, size between the swell alone and swell + 0.5.
  - `test_long_period_swell_breaks_bigger`: same height, 16 s vs 8 s on a groundswell spot: ratio `sqrt(2)` within 1 %.
  - `test_wind_sea_no_longer_hides_the_swell`: merge + score for Ribeira d'Ilhas with a GWAM hour of swell 1.2 m 13 s from 300° and wind sea 1.5 m 5 s from 0°, wind 5 kn offshore: score ≥ 6 (today: chop veto, ≤ 2).
  - `test_fetch_marine_groups_models`: monkeypatched `get_json` records calls: three marine calls (`ewam,gwam` / `meteofrance_wave,ncep_gfswave025` / `ecmwf_wam025`), the single-model answer's keys get suffixed, total variable-models == 41.
  - existing `test_merge_api_shape` and `test_merge_uses_median_of_models` unchanged and green.
- [ ] Implement; full suite green.

### Task 5: Score from the size at the beach

- [ ] Tests first:
  - `test_score_uses_surf_size`: an `Hour` with `surf_h=0.3` and `wave_h=2.0` at Scheveningen scores ≤ 1; with `surf_h=1.3` ≥ 8 (8 s, offshore 6 kn).
  - `test_small_long_period_swell_counts`: Ribeira d'Ilhas 0.9 m at 17 s clean scores higher than 0.9 m at 9 s by at least 1.5.
  - `test_score_fills_surf_size_for_plain_hours`: after `score_hour(hr(1.3, 8, 310, 6, 110), SCHEV)` the hour's `surf_h == 1.3`.
- [ ] Implement `ref_t` in `PROFILES`, `score_hour` reads `hr.surf_h` (filling it from the single total train when None). Full suite green.

### Task 6: Outputs

- [ ] Tests first: `test_end_to_end` gains: every spot in `data.js` has `sf` with the length of `score`; a table-mode spot has `rt` (36 numbers) and a hand-set one does not; `profiles.windswell.ref_t == 8`.
- [ ] Implement in `to_data`; calendar text keeps the at-sea numbers and adds the size at the beach to the hour table. Full suite green.

### Task 7: The page

- [ ] `tests/page_parity.mjs`: loads the script from `docs/index.html` far enough to get `reach`, `surfOf`, `scoreHour` (functions extracted by name), reads cases written by `python tests/export_cases.py` (spots × trains × wind, with Python's size and score), fails on any difference above 0.05 in size or 0.1 in score. Watch it fail before porting.
- [ ] Port: `reach` (table or arc), `surfOf`, `scoreHour` (uses `h.sf`, no veto in table mode), `fetchModel` (asks for the partition fields, returns `[height, period, direction, size]`), `applyValues`, `prepSurf` (`sf` with a fallback when the data file is old).
- [ ] Show it: height chart draws the size at the beach as a second line with the flat line against it; table gets a "Beach m" row; the hour box says how much reaches the beach; `daySummary` uses the size; `limits` no longer divides by exposure; `GUIDES` for height and for wind and swell explain trains, shelter and period in the existing card style.
- [ ] `node tests/page_parity.mjs` passes; headless-Chrome screenshots of one Dutch and one Portuguese spot (charts and table, phone width too) look right.

### Task 8: Live check

- [ ] One live run into a temp dir with the new code and one with the old code (`git stash`-free: import the old module from `git show HEAD:surfwindows.py`) on the same fetched data where possible; table per country of hours ≥ 5 before and after, and the ten spots that moved most. Explain each large move or fix it.
- [ ] Open the preview in Chrome for the owner.

### Task 9: Docs, workflow, webcams

- [ ] README "How it scores", CLAUDE.md architecture and gotchas, workflow push paths, `.gitignore`.
- [ ] Merge the webcam research into `spots.json`: only links that answer HTTP 200 now; `test_spots_file_is_valid` gains "webcam, when set, starts with https://".
- [ ] `pytest -q` and `node tests/page_parity.mjs` green; final report with what was verified and what was not.

---

## Ledger

- Ruling: no worktree and no commits; work stays uncommitted on `main` — the owner's standing rule is "preview first, commit on go-ahead" — cost if wrong: nothing lost, the owner commits later.
- Ruling: the plan lives in `plans/`, not `docs/superpowers/plans/` — `docs/` is the published site — cost if wrong: move one file.
- Environment: no pytest on this machine; tests run with `~/.venvs/surf/Scripts/python -m pytest -q` (Python 3.12 + pytest + tzdata, outside the repo). Baseline: 21 passed.
- Pre-flight: Task 3 consumes `coast.json` from Task 2 (`reach`, `window`, `from`, `normal`) — matches `analyse()`. Task 5 consumes `Hour.surf_h` and `surf_of` from Task 4 — match. Task 7 consumes `sf`, `rt`, `profiles.*.ref_t` from Task 6 — match.
- Task 1: complete (tests: pytest tests/test_coast.py → 9 passed).
- Task 4: complete (tests: pytest tests/test_surfwindows.py → 27 passed). Ruling: `fetch_marine` always suffixes keys with the model, also when one model is active — otherwise a single Météo-France source would miss its mean-period correction — cost if wrong: none seen.
- Webcam research results are kept in `tools/.cache/webcams/*.json` (git-ignored) until Task 9 merges them. PT south: done.
- Webcams PT north: saved to tools/.cache/webcams/pt-north.json.
- Task 5: complete (tests: pytest → see next line).
- Task 3 (code and fake-spot tests): done; the real-coast tests wait for coast.json. Task 6: complete (pytest → 44 passed expected below).
- Task 7: scoring port done; `node tests/page_parity.mjs` → 378 cases + 6 model blocks agree. UI edits applied (height chart: filled = at the beach, line = at sea; table rows "Surf m" / "Sea m"; hour box; day sentence; guides). Screenshots still to do.
- Ruling: the page reads the mean-period models and factor from `data.js` (`trains`), not a second copy in the page — one place to change — cost if wrong: none.
- Overpass: the main server was at capacity; `tools/coast.py` now tries overpass.openstreetmap.fr first.
- Ruling: `groundswell` gets `"mild": 0.8` (surf under 0.8 m is capped at 5, as at Scheveningen) — the live preview showed Carcavelos at 7 to 8.5/10 with 0.6 to 0.9 m at the beach, which no surfer would call good — cost if wrong: small clean Atlantic days show as 5 instead of 6 to 7; one number to revert. Test: test_small_clean_ocean_surf_is_mild_not_good.
- Webcams NL: saved to tools/.cache/webcams/nl.json (26 of 32 found). Still waiting: Morocco + Türkiye.
- Task 9 (docs part): README "How it scores", CLAUDE.md architecture/gotchas, workflow push paths updated. Left: webcams into spots.json, memory note about the pytest venv.
- Task 2 status: `tools/coast.py` now shares one download between neighbouring spots (SHARE_KM); run in progress, audit in /tmp/coast_audit.txt.
- Webcams MA+TR: saved to tools/.cache/webcams/ma-tr.json (others: nothing found). Plan: add only free 'exact' links plus bloemendaal and beliche (same beach / named by the camera); list paywalled Surfline ones for the owner.
- Task 9 webcams: 70 links written to spots.json (72 spots now have one), each answered HTTP 200 on 2026-12-10. Left out: kerpe (unreachable from here), paywalled Surfline cams (safi, killer-point, anchor-point, panoramas, anza), cams that show a different beach (sao-lourenco, coxos, tonel, imsouane-cathedral, devils-rock, hash-point). pytest → 45 passed.
- Task 2: complete — 117 spots in `coast.json`, no failures. Audit: normals within 45° of `facing_deg` except azurara, figueira-cabedelo, baleal-lagide, kerpe (table spots) and baleal-cantinho, molhe-leste (hand-set, table unused).
- Ruling: `tools/coast.py` falls back to "the first clear water towards `facing_deg`" when the nearest coast faces more than 45° off `facing_deg`, or when no direction lets in 85 % and the fallback point is more open (`start: "facing"` in the entry) — beach points are rough and Kıyıköy (best 0.29), Azurara and Mehdia sat in river mouths — cost if wrong: a truly odd-facing cove gets the table of the open coast next to it; such a spot should be hand-set.
- Ruling: spreading `SIGMA` 25° → 35° — with 25° a north-west swell reached São Torpes at 0.20, Matosinhos at 0.10 and Carcavelos at 0.35 of its height, while those beaches are known to take roughly a third to a half; 35° gives 0.32 / 0.22 / 0.45 and costs open beaches 2 to 5 % — cost if wrong: sheltered corners read a little too big. No measured ground truth for this number.
- Ruling: İğneada's beach point moved from 41.900, 27.985 (5.5 km inland of the east-facing coast) to 41.858, 27.979 on the town's long beach, `facing_deg` 70 → 95 (the coastline's own normal there) — cost if wrong: the owner meant another beach; one line in `spots.json`.
- Ruling: `exposure` removed from essaouira (0.7) and arrifana (0.9) — both were hand estimates of shelter that the coast table now measures (0.65 and 0.57 for a 310° swell); keeping them would count the shelter twice. nazare (1.4) and tamri (1.2) keep theirs: that is focusing, not shelter — cost if wrong: those two read about 10 to 30 % bigger than before the table.
- Task 3: complete (tests: pytest -q → 49 passed with the real coast.json; node tests/page_parity.mjs → 378 cases + 6 blocks agree).
- Page (owner's request during the run): today's day button is outlined in orange; the Wave source picker moved from under the spot title into the Table / Charts row.
- Final review: one fresh reviewer, no Critical findings. It replayed real Open-Meteo answers for four spots through old and new `merge`: no hours lost.
- Final: fixed "a failed download deletes a good coast entry" — test_a_failed_download_keeps_the_old_entry RED→GREEN, suite 51/51.
- Final: fixed "`_at_sea` picks the wrong side at a sharp corner" — test_sea_side_at_a_sharp_corner RED→GREEN, suite 51/51; no spot's table changed.
- Final: fixed the coast tables the reviewer questioned by moving two rough beach points onto the beach itself: kilyos 41.253, 29.040 (a nook west of the beach) → 41.2559, 29.0517, window now 310–70 instead of 300–0; viana-cabedelo 41.679, -8.833 (10 m behind the harbour wall) → 41.6744, -8.8275, `facing_deg` 260 → 240, window 190–255. Ruling: kerpe stays — every stretch of coast within 2 km has the same window (285–15, Kefken cape shuts out the north-east), so the table does not depend on the rough point; `facing_deg` 20 is still only used for wind — cost if wrong: offshore/onshore wind is judged about 30° off there.
- Final: CI now also runs `node tests/page_parity.mjs` (the runner has node) so the page's port cannot drift unnoticed.
- Final: Ruling: `SIGMA` 35 without the "travelling away" veto for table spots stands — the reviewer found no absurd score in the replay, but there is no real session for sea running along a Dutch beach (3 m, 7 s from 190° now reads about 1.7 m at Zandvoort, the old rule gave about 1.3 m) — cost if wrong: south-westerly storm days read too good at table spots in NL; the owner's own spots (Scheveningen, Wijk aan Zee) are hand-set and keep the old rule.
- Final: Ruling: with only two models left (far end of the forecast) the "median" is their mean, and the size is averaged too — pre-existing for height, beyond the calendar's 7 days for the Atlantic — cost if wrong: days 11 to 14 can score higher than either model alone.
- Final: minor (deferred): `fetchModel` requests `wave_period` for every model while Python asks only for `MODEL_VARS`.
- Final: minor (deferred): the page rounds period and direction before scoring; threshold hours can differ from Python by one step (pre-existing).
- Final: minor (deferred): GFS hours with all-zero partitions show the blend inside a GFS-only view.
- Final: minor (deferred): `in_arc(359.5, [0, 359])` is false; no spot has such a window.
- Final: minor (deferred): `fetch_ways` does not check that a spot's own cache still covers a moved spot, and does not catch a connection reset while reading.
- Final: minor (deferred): the page footer and height guide say "median of five wave models" although fewer models reach the far days.
- Final: minor (deferred): plan Decision 5 still says 25° and 0.94; the ledger and README have 35° and 0.90.
- After the plan (owner's requests): subscribe pop-up with a score choice, backed by stricter feeds in `docs/cal/<score>/` (`calendar_scores` 6, 7, 8; tests test_stricter_calendar_feeds and test_ski_end_to_end RED→GREEN); live camera player under the day card for the 11 spots whose camera may be embedded (`cam` in spots.json), checked playing from this page's origin in Chrome. netcamviewer (cadzand, wijk-aan-zee) and camsecure (mareta) answer "this website is not allowed", MEO Beachcam and four more sites forbid framing: those keep the link only. Suite 52/52, parity green.
