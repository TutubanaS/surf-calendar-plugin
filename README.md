# Fish Forecast

Finds surfable windows at wave-surfing spots, and good days at ski resorts, for the next two weeks and publishes them as calendar feeds you can subscribe to, plus a forecast page. It updates every 3 hours through GitHub Actions: the wind and the weather every time, the waves and the tide every 6 hours, because the wave models themselves only run two to four times a day.

- **Spots:** 143 in the Netherlands, Portugal, Morocco, Türkiye and Spain (edit `spots.json`). Coordinates and beach orientation are approximate; fix a spot there if it looks off.
- **Data:** [Open-Meteo](https://open-meteo.com) Marine API (waves, tide, water temperature) and Forecast API (wind, weather, sunrise/sunset). Free, no API key needed. Wave height is the median of five wave models (DWD EWAM and GWAM, Météo-France, NOAA GFS-Wave, ECMWF), because a single model can be far off this close to the coast. One run asks Open-Meteo for about 930 calls, some 7,400 a day against the 10,000 the free tier allows; `marine_hours` in `config.json` sets how old the kept wave data may get. If a run cannot finish, the spots that have waited longest come first in the next one.
- **Ski resorts:** 63 in Türkiye, Austria, Switzerland, France, Italy, Germany, Romania and Bulgaria (edit `resorts.json`). The page has a **Surf / Ski & snowboard** switch at the top.
- **Sea floor and buoys:** depths from the [EMODnet Bathymetry](https://emodnet.ec.europa.eu/en/bathymetry) Consortium's Digital Bathymetric Model, coastlines from [OpenStreetMap](https://www.openstreetmap.org/copyright), measured waves off the Dutch coast from [Rijkswaterstaat](https://rijkswaterstaatdata.nl).
- **Output:** `docs/index.html` + `docs/data.js` (forecast page), `docs/ski.js` (the ski side of the page), `docs/today.json` (the next 8 days of every place in a few words, for the iPhone app's widget), `docs/cal/<id>.ics` (one calendar per spot and per resort), `docs/surf.ics` (one calendar for your own spots), `FORECAST.md` (plain table for your own spots), `data/windows.json` (history of what was forecast for them)

👉 **[Current forecast](https://tutubanas.github.io/surf-calendar-plugin/)** (needs GitHub Pages on `main` / `docs`) · [plain table](FORECAST.md)

## What to take, and the camera lines

The arrow on a day's card turns it over to **What to take**: a board, wetsuit and wax for the surf of that day, or skis, snowboard, goggle lens and layers for the mountain. Every option is scored on the hours you would be out: how big the waves break, how far apart they come and how hard they push, how much of the wind blows from the sea, along the beach or from the land, and how cold the water, the air and the wind make it feel together. The best one is on the card, and a tap on it lists all of them from best to worst, each with what is wrong with it that day. The forecast's score is not part of it; on a day the forecast calls poor the panel is simply headed "If you go anyway".

The rules are plain numbers in [`docs/design/gear.js`](docs/design/gear.js): rules of thumb for an average surfer or skier, reasoned out rather than measured, so change them where your own days say otherwise. The lines the camera shows on a day that is not today are in [`docs/design/jokes.js`](docs/design/jokes.js). [`docs/design/index.html`](docs/design/index.html) has sliders to try any day against the rules, and shows every tile and every line on one page; `node tests/gear_check.mjs` checks that known days still get sensible answers.

Live cameras are only shown in the page where their owner offers a player for embedding, with a link to the camera's own site everywhere else.

## The map and the wave lines

Every spot's page has a small map with two arrows: where the swell and where the wind of the hour come from. On the sea, white streaks follow that hour's swell on its way to the shore. They turn towards the shore as the water gets shallow and wrap around a breakwater or a headland; where less of the swell arrives they are fewer and fainter, behind a wall there are none, and they die away where the waves break. `tools/coast.py` writes the sea, the land and the walls around each spot from OpenStreetMap into `docs/sea/<spot-id>.json`, and the page works out the rest in the browser for the hour it shows.

The depth under those waves is a guess: that of a sandy beach in balance, growing with the distance from the shore and no deeper than 20 m, because there is no chart of the sea floor fine enough for every coast. Sandbanks, reefs and river mouths are not in it. It is a picture to read the hour with. The score does not use it: that still comes from `coast.json`, as described under "How it scores".

The map can be moved and zoomed in a field around the spot (about 21 by 11 km in the Netherlands, wider further south), as a map or as a satellite picture. With a mouse: drag it, and zoom with a double click, the + and − buttons, or the wheel after a click on the map. On a phone a finger going up or down scrolls the page, as it does everywhere else; a finger that sets off sideways moves the map, two fingers move it any way and zoom it, and two taps bring it a step nearer. A resort's page has the same map without the waves.

## Subscribe

Every spot and every ski resort has its own feed, so you only get the ones you want. On the forecast page open a spot and press **Subscribe to calendar** next to its name. A pop-up asks from which score you want events (5 and up is every window the page shows; 6, 7 or 8 and up gives fewer, better ones) and has buttons for Google Calendar, Apple or Outlook, and Copy link. The feed addresses are:

```
https://tutubanas.github.io/surf-calendar-plugin/cal/<spot-id>.ics        every window (5 and up)
https://tutubanas.github.io/surf-calendar-plugin/cal/7/<spot-id>.ics      only stretches scoring 7 or more (also 6 and 8; `calendar_scores` in config.json)
```

There is also one combined feed with only the spots listed under `calendar_spots` in `config.json` (Scheveningen and Wijk aan Zee by default):

```
https://tutubanas.github.io/surf-calendar-plugin/surf.ics
```

Google Calendar → *Other calendars* → **+** → *From URL*. Apple Calendar: *File → New Calendar Subscription*.

Every event carries a reminder, so the calendar itself tells you on the morning of a window: at 06:00 on the spot's own clock, or an hour before the window when it starts before 07:00 (`calendar_alarm` in `config.json`; `null` leaves the reminders out). iPhone and Mac take reminders out of a subscribed calendar unless you switch off **Remove Alarms** for that calendar.

Google re-reads subscribed feeds on its own schedule (usually every 8–24 h), so the feed in the repo is always fresher than your calendar. Check the forecast page before a session.

## How it scores (0–10)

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

**Tide.** Some spots only work at a certain tide, and no wave model knows which. A spot in `spots.json` can say so: `"tide"` is `low`, `low-mid`, `mid`, `mid-high` or `high`, and `"tide_flow"` (`rising` or `falling`) adds the way the water has to run. Every hour is placed between low water (0) and high water (1): its sea level between the lowest and the highest one within seven hours either side, from Open-Meteo. An hour at the spot's tide gets half a point (none when the water runs the other way). An hour outside it loses points, more the further the tide is from what the spot likes, up to one and a half when it is a third of the tide or more away (`TIDE` in `surfwindows.py`). A good day stays a good day at any tide; a modest one is cut down to the hours when the tide is right. The tide plays no part at a spot that names none, on a sea with less than half a metre between low and high water (the Mediterranean, the Black Sea), and beyond the ten days or so the sea level forecast reaches. The preferences are estimates taken from surf guides and the points are a first guess: if a spot works at another tide than it says, [open an issue](https://github.com/TutubanaS/surf-calendar-plugin/issues/new/choose).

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

## iPhone app

`ios/` holds Fish Forecast as a native iPhone app (SwiftUI, iOS 26 or newer). It shows the same forecast as the page, surf and ski: the headline for your own spots, lists ranked for today, the next three, five or seven days, this weekend, this week or the next two weeks, the day as a headline and a few short lines (when to go, the waves or the snow, the wind, the tide where a spot has one it works at, what to wear), what to take (the same ranking as the page, with the next best a swipe away), the live camera where the owner offers a player, the map with wind and swell, the table and the charts, and calendar subscriptions from a score of your choice. The days are a wheel under the title: turn it, swipe the charts or swipe the screen, and everything goes to that day together. On a surf spot's map moving lines show the crests of the hour's swell bending towards the shore and wrapping around breakwaters and headlands, as on the page (the depth under them is a guess, and the score does not use them). The map can be moved with a sideways stroke or two fingers, pinched nearer and further, shown as a map or from a satellite, and brought back with one button; a stroke up or down across it scrolls the page as anywhere else. A tap on the map brings the notes of its hour up over it: what the wind, the swell and the rest are doing, in words. Scrolled down to the table or the charts, a small map stays at the top and follows the hour under your finger. The charts fill their height with the day they rest on, so a day of small waves is not a flat line under the room a big day needs. Under "My gear" you can list the boards, wetsuits, skis and snowboards you own: the app then says which of yours to take, and marks the days at your spots that are made for one of them. At the foot of a place you can log how a session really was, from 0 to 10: it is kept on the phone beside the score the forecast gave that hour, "My gear" shows what your sessions add up to, and you can send them to help tune the scoring.

It reads `docs/data.js`, `docs/ski.js` and the gear rules in `docs/design/` straight from this repository, so it is as fresh as the last bot run, and it keeps the last copy for when you are offline. The wave map's ground (`docs/sea/<spot>.json`) is fetched for a spot when its map is first opened, and kept too. The app speaks English, Turkish, Dutch, German, French, Spanish, Portuguese and Arabic: it follows the phone, or the language picked in its menu. A camera plays in its owner's own player, once it is in view on today's forecast. A tap on the day's card plays out how its score came about, step by step: what the waves, the wind, the tide (at a spot that names the tide it works at) or the snow added, and which rule held it down, a thunderstorm among them. A widget for the home screen and the lock screen shows which of your places is best today, with its score and its window, and the next three days in its medium size; pick the sport and the places in the widget's own settings (it starts with the forecast's own spots), and tap it to open that place. A resort with an official avalanche bulletin for its region links to it, and on a day with new snow the app asks you to read it before leaving the piste. The calendar menu says when the events' reminder rings, and that iPhone only rings it once "Remove Alarms" is switched off for that calendar.

Open `ios/FishForecast.xcodeproj` in Xcode 26 or newer, pick a simulator or your connected iPhone, and press Run. For a real device, choose your team under Signing & Capabilities first, or put `DEVELOPMENT_TEAM = <your team id>` in `ios/Config/Local.xcconfig`. A fork should also change the owner in `ios/FishForecast/Data/ForecastService.swift`, or the app keeps reading this repository's forecast.

The app has no account, no analytics and no ads, and what you do in it stays on the phone. [`docs/privacy.html`](https://tutubanas.github.io/surf-calendar-plugin/privacy.html) says so in full.

## Run locally

```bash
python surfwindows.py            # stdlib only; fetches every spot, takes about 12 minutes
python surfwindows.py --marine-cache .cache/marine   # keeps the wave data there: a second run within 6 hours takes 3 minutes
pytest -q
node tests/page_parity.mjs       # the page's own scoring, held to surfwindows.py
node tests/gear_check.mjs        # the hand-edited recommendations in docs/design/
python tools/coast.py [spot-id]  # after adding or moving spots: rebuilds coast.json and docs/sea/ from OpenStreetMap
```

Open `docs/index.html` in a browser to see the page; it reads `docs/data.js` from the last run.

## Ideas

- Log actual conditions (webcam, own sessions) next to `data/windows.json` and tune the thresholds from that
- Telegram push for 🔥 windows
