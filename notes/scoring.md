# How the score works

Every hour gets a score from 0 to 10. This is how, for anyone who wants to check it or change it. The code is in [`surfwindows.py`](../surfwindows.py), the settings in [`config.json`](../config.json).

## Surf

The height of the sea a few kilometres out says little about the surf, so the score is built on **what breaks at the beach**:

1. **Wave trains, not one sea.** Each wave model is asked for the swell, a second swell and the wind sea separately (ECMWF only publishes the whole sea). A 1.2 m swell at 13 s with 1.5 m of 5 s wind chop running past is scored as that swell, not as "1.9 m of chop".
2. **How much gets in.** Each train is multiplied by the spot's `exposure` and by its *reach* for the direction the train comes from. Reach comes from `coast.json`: for every spot, `tools/coast.py` looks out from just off the beach along the OpenStreetMap coastline (breakwaters included) and notes which bearings are open water. Land closer than 8 km blocks a bearing, land beyond 25 km is left to the wave models, and a swell spreads and bends about 35° to either side. An open straight coast lets in everything straight on, 90 % at 60° and 71 % from along the coast; a beach behind a headland gets less from that side. That is one half; the other comes from the **sea floor**: `tools/depth.py` follows the swell's rays over EMODnet's depth chart of Europe for four periods, so a shoal that gathers a long swell (Supertubos) or a cape that turns it away (Carcavelos) counts. Against five Dutch buoys behind sandbanks this brought the error down from 0.28 to 0.17 of the swell's height. The chart is too coarse for sandbars and reefs.
3. **Period.** A train counts as `height × √(period / reference period)`: long-period swell breaks bigger than its height at sea, short-period chop smaller (the Komar–Gaughan breaker height, written so that sizes stay "metres at sea at the reference period": 8 s on wind-swell coasts, 12 s on the ocean).
4. The trains are added up per model (the biggest one names the period and the direction) and the **median of the models** is the size at the beach, with ECMWF counting three times (never more than all the others together): against the Dutch and Spanish buoys its heights are the closest. The page shows it next to the height at sea.

That size, the period, the swell direction and the wind at the beach then go through one of two sets of thresholds (`PROFILES` in `surfwindows.py`):

| Factor | Wind swell (Netherlands, Türkiye, Barcelona) | Groundswell (Portugal, Morocco, Atlantic Spain) |
|---|---|---|
| Size at the beach | <0.5 m flat · 0.5–0.7 m mild (capped at 5, the lowest score that makes a calendar window) · 1–1.5 m decent · 1.5–2.5 m best | <0.5 m nothing · 0.5–0.8 m mild (capped at 5) · 1.6–2.3 m best · 3 m+ too big |
| Period | peak period: <6 s worthless · 7 s+ needed · 8–10 s+ good | <7 s chop · 11 s+ needed · 13 s+ good |
| Swell dir | +1 inside the directions the spot works on; spots can list blocked directions (SW at Scheveningen, behind the harbour jetty) | same |
| Wind | offshore or <5 kn glassy is best · cross-shore is so-so · strong onshore kills it | same |
| Vetoes | <0.5 m, or <6 s and <1.2 m → capped at 1–2 (flat at the beach) | <0.5 m, or <7 s and <2 m → capped · 3 m+ → capped at 3 |

The wind-swell numbers come from real sessions in the Netherlands. The groundswell numbers are a first guess and have not been checked against real sessions yet.

A spot can still say more than the coastline knows: `swell_from` or `good_swell_dir` (a point or bay the swell wraps into; these win over `coast.json`, and such a spot uses "within 60° is full, fading to nothing at 120°" plus a veto for waves heading away), `blocked_swell_dir`, and `exposure` (under 1 for a spot that gets less than its neighbours, over 1 for a swell magnet). After adding or moving a spot, run `python tools/coast.py <spot-id>`; a spot without an entry falls back to "the way it faces ± 60°".

A **window** is 2+ consecutive daylight hours scoring ≥ `min_score` (default 5). The page shows windows for all 14 days; calendars only get those starting within `calendar_days` (7), because beyond a week only two or three coarse models are left. On a short sea, whose waves are made by the wind of the day, that is fewer: 4 days for the Netherlands, Türkiye and Catalonia (`sure_days`). Of the Dutch hours called good a week ahead one in nine came true, in Portugal and Morocco some nine in ten. Events are labelled 🔥 ≥8, 👍 ≥6.5, 🤏 otherwise, and the description lists every hour plus a confidence note (forecasts beyond about 3 days are rough, and confidence drops when the wave models disagree).

**Tide.** Some spots only work at a certain tide, and no wave model knows which. A spot in `spots.json` can say so: `"tide"` is `low`, `low-mid`, `mid`, `mid-high` or `high`, and `"tide_flow"` (`rising` or `falling`) adds the way the water has to run. Every hour is placed between low water (0) and high water (1): its sea level between the lowest and the highest one within seven hours either side, from Open-Meteo. An hour at the spot's tide gets half a point (none when the water runs the other way). An hour outside it loses points, more the further the tide is from what the spot likes, up to one and a half when it is a third of the tide or more away (`TIDE` in `surfwindows.py`). On the Dutch coast it is half a point at most (`tide_out` in `config.json`): the surf guides call it a preference there, the sandbanks shift, and people were surfing Scheveningen at dead low water in an hour that the full points had marked down. A good day stays a good day at any tide; a modest one is cut down to the hours when the tide is right. The tide plays no part at a spot that names none, on a sea with less than half a metre between low and high water (the Mediterranean, the Black Sea), and beyond the ten days or so the sea level forecast reaches. The preferences are estimates taken from surf guides and the points are a first guess: if a spot works at another tide than it says, [open an issue](https://github.com/TutubanaS/surf-calendar-plugin/issues/new/choose).

**Wind.** The wind is the one over the water beside the beach: the median of four weather models (ECMWF, GFS, Météo-France, ICON) in their grid cell at sea. Asked for the beach itself, Open-Meteo answers for the land behind it, which read 3 to 5 knots too low against the stations at IJmuiden and Hoek van Holland. `python tools/verify.py` measures all of this against Dutch buoys and stations for any stretch of days; from October to December 2026, of the hours the rules called 5 or more at Wijk aan Zee and Scheveningen, 71 % were right by the measurements, against 51 % with the old wind and the plain median.

**Thunderstorms.** An hour with a thunderstorm in the forecast scores 2 at most, however good the waves are, so it never becomes a window. Lightning is a reason to stay out of the water.

**Home water.** Scheveningen will never be Portugal, and a day that is good for the North Sea should read as good there. `bias` in `config.json` adds points to the modest hours of a country (`"NL": 1.0`) or of one region of it (`"ES/Catalonia"`, which wins: Spain's ocean coasts get nothing, its Mediterranean one does); a spot in `spots.json` can carry its own `bias`. They are help for a modest day: an hour that reaches 5 by itself is a good one already and gets nothing, and a lifted hour stops at 5. The points also lift the ceiling on short-period surf, which is what such a coast mostly gets; a flat sea, mild surf and waves going the other way stay what they are. `bias_why` holds a sentence on why, shown with the score. The values are first guesses: if a score was not what the day was like, [open an issue](https://github.com/TutubanaS/surf-calendar-plugin/issues/new/choose) with what it was really like.

## Ski and snowboard

Each resort in `resorts.json` has a point in the ski area, its bottom and top lift (`base`, `top`) and `elev`, the height the weather is taken at: two thirds of the way up. One Open-Meteo call per resort; Open-Meteo scales the temperature to that height.

- **Snow or rain** is worked out from that temperature, not taken from the model, whose smoothed mountains sit hundreds of metres too low: all snow at 0.5 °C and below, all rain from 2.5 °C, 1 cm of snow per mm of water when it is −5 °C or colder, 0.8 cm otherwise.
- **Snow on the ground** is the larger of the model's snow depth and 60 % of the snow that fell at the resort's height over the last week. It is an estimate, not the resort's snow report: runs on machine-made snow can be open while it shows next to nothing.
- **Score** per lift hour (09:00 to 16:00): new snow over 24 h (up to +4, 10 cm+ is a powder day), snow on the ground (up to +2), sky (sun +2, fog −1.5), wind (light +1.5, 45 km/h+ −2.5) and temperature (−12 to −2 °C +1, bitter cold −1.5). Vetoes: under 10 cm on the ground → at most 3.5, rain → at most 3, gusts of 70 km/h+ (upper lifts stop) → at most 3, 90 km/h+ → at most 1, a thunderstorm → at most 2. A sunny day on a good base lands around 6, a powder day with sun 9 to 10. These are first guesses, not tuned on real days yet.
- A **good stretch** is 2+ lift hours in a row at `min_score` or more; it goes into that resort's feed, `cal/<resort-id>.ics`, if it starts within `calendar_days`. There is no combined ski feed.
- **Avalanche bulletin.** The score is about the pistes. A day of new snow is also the day people leave them, so each resort's page links the official avalanche bulletin of its region (`avalanche` in `config.json`, by country or `"CC/Region"`; a resort in `resorts.json` can carry its own): SLF for Switzerland, the warning services of Tirol, Salzburg, Styria and Vorarlberg, Météo-France, AINEVA, the Euregio bulletin for South Tyrol and Trentino, Lawinenwarndienst Bayern and Romania's ANM. Türkiye, Bulgaria and the German low ranges have no link: no service publishes a current bulletin there.

## Looking back

The page also shows the last 3 days (`past_days`), scored with the current rules. Use it to check the score against a day you were in the water, and tune the thresholds from that.

## Wave source

By default every number is the blend (median) of five wave models. On the page, **Wave source** lets a reader switch the open spot and their own spots to a single model, fetched live from Open-Meteo: GFS-Wave (the model behind Windguru's standard wave forecast), EWAM, GWAM, ECMWF WAM or Météo-France MFWAM. The calendars always use what the bot computed. To make the bot itself follow one model, add `"wave_models": ["ncep_gfswave025"]` to `config.json`.
