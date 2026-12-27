# Data, feeds and running it yourself

## Where everything comes from

- **Spots:** 160 in the Netherlands, Portugal, Morocco, Türkiye and Spain (edit `spots.json`). Coordinates and beach orientation are approximate; fix a spot there if it looks off.
- **Data:** [Open-Meteo](https://open-meteo.com) Marine API (waves, tide, water temperature) and Forecast API (wind, weather, sunrise/sunset). Free, no API key needed. Wave height is the median of five wave models (DWD EWAM and GWAM, Météo-France, NOAA GFS-Wave, ECMWF), because a single model can be far off this close to the coast; the three coarse ones are read at the grid points around a spot that are sea (`cells.json`). One run asks Open-Meteo for about 990 calls, some 7,900 a day against the 10,000 the free tier allows; `marine_hours` in `config.json` sets how old the kept wave data may get. If a run cannot finish, the spots that have waited longest come first in the next one.
- **Ski resorts:** 63 in Türkiye, Austria, Switzerland, France, Italy, Germany, Romania and Bulgaria (edit `resorts.json`). The page has a **Surf / Ski & snowboard** switch at the top.
- **Sea floor and buoys:** depths from the [EMODnet Bathymetry](https://emodnet.ec.europa.eu/en/bathymetry) Consortium's Digital Bathymetric Model, coastlines from [OpenStreetMap](https://www.openstreetmap.org/copyright), measured waves off the Dutch coast from [Rijkswaterstaat](https://rijkswaterstaatdata.nl).
- **Output:** `docs/index.html` + `docs/data.js` (forecast page), `docs/ski.js` (the ski side of the page), `docs/today.json` (the next 8 days of every place in a few words, for the iPhone app's widget), `docs/cal/<id>.ics` (one calendar per spot and per resort), `docs/surf.ics` (one calendar for your own spots), `FORECAST.md` (plain table for your own spots), `data/windows.json` (history of what was forecast for them)

## The map and the wave lines

Every spot's page has a small map with two arrows: where the swell and where the wind of the hour come from. On the sea, white streaks follow that hour's swell on its way to the shore. They turn towards the shore as the water gets shallow and wrap around a breakwater or a headland; where less of the swell arrives they are fewer and fainter, behind a wall there are none, and they die away where the waves break. `tools/coast.py` writes the sea, the land and the walls around each spot from OpenStreetMap into `docs/sea/<spot-id>.json`, and the page works out the rest in the browser for the hour it shows.

The depth under those waves is EMODnet's chart of Europe, about one depth every hundred metres, and beside the shore that of a sandy beach. Headlands, shoals and canyons are in it, so a swell bends round Imsouane's point into the bay; sandbanks and reefs are too small for it. The score reckons with the same sea floor, seen from the spot itself.

The map can be moved and zoomed in a field around the spot (about 21 by 11 km in the Netherlands, wider further south), as a map or as a satellite picture. With a mouse: drag it, and zoom with a double click, the + and − buttons, or the wheel after a click on the map. On a phone a finger going up or down scrolls the page, as it does everywhere else; a finger that sets off sideways moves the map, two fingers move it any way and zoom it, and two taps bring it a step nearer. A resort's page has the same map without the waves.

## What to take, and the camera lines

The arrow on a day's card turns it over to **What to take**: a board, wetsuit and wax for the surf of that day, or skis, snowboard, goggle lens and layers for the mountain. Every option is scored on the hours you would be out: how big the waves break, how far apart they come and how hard they push, how much of the wind blows from the sea, along the beach or from the land, and how cold the water, the air and the wind make it feel together. The best one is on the card, and a tap on it lists all of them from best to worst, each with what is wrong with it that day. The forecast's score is not part of it; on a day the forecast calls poor the panel is simply headed "If you go anyway".

The rules are plain numbers in [`docs/design/gear.js`](../docs/design/gear.js): rules of thumb for an average surfer or skier, reasoned out rather than measured, so change them where your own days say otherwise. The lines the camera shows on a day that is not today are in [`docs/design/jokes.js`](../docs/design/jokes.js). [`docs/design/index.html`](../docs/design/index.html) has sliders to try any day against the rules, and shows every tile and every line on one page; `node tests/gear_check.mjs` checks that known days still get sensible answers.

Live cameras are only shown in the page where their owner offers a player for embedding, with a link to the camera's own site everywhere else.

## Calendar feeds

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

## The iPhone app

`ios/` holds Fish Forecast as a native iPhone app (SwiftUI, iOS 26 or newer). It shows the same forecast as the page, surf and ski: the headline for your own spots, lists ranked for today, the next three, five or seven days, this weekend, this week or the next two weeks, the day as a headline and a few short lines (when to go, the waves or the snow, the wind, the tide where a spot has one it works at, what to wear), what to take (the same ranking as the page, with the next best a swipe away), the live camera where the owner offers a player, the map with wind and swell, the table and the charts, and calendar subscriptions from a score of your choice. The days are a wheel under the title: turn it, swipe the charts or swipe the screen, and everything goes to that day together. On a surf spot's map moving lines show the crests of the hour's swell bending towards the shore and wrapping around breakwaters and headlands, as on the page (the depth under them is a guess, and the score does not use them). The map can be moved with a sideways stroke or two fingers, pinched nearer and further, shown as a map or from a satellite, and brought back with one button; a stroke up or down across it scrolls the page as anywhere else. A tap on the map brings the notes of its hour up over it: what the wind, the swell and the rest are doing, in words. Scrolled down to the table or the charts, a small map stays at the top and follows the hour under your finger. The charts fill their height with the day they rest on, so a day of small waves is not a flat line under the room a big day needs. Under "My gear" you can list the boards, wetsuits, skis and snowboards you own: the app then says which of yours to take, and marks the days at your spots that are made for one of them. At the foot of a place you can log how a session really was, from 0 to 10: it is kept on the phone beside the score the forecast gave that hour, "My gear" shows what your sessions add up to, and you can send them to help tune the scoring.

It reads `docs/data.js`, `docs/ski.js` and the gear rules in `docs/design/` straight from this repository, so it is as fresh as the last bot run, and it keeps the last copy for when you are offline. The wave map's ground (`docs/sea/<spot>.json`) is fetched for a spot when its map is first opened, and kept too. The app speaks English, Turkish, Dutch, German, French, Spanish, Portuguese and Arabic: it follows the phone, or the language picked in its menu. A camera plays in its owner's own player, once it is in view on today's forecast. A tap on the day's card plays out how its score came about, step by step: what the waves, the wind, the tide (at a spot that names the tide it works at) or the snow added, and which rule held it down, a thunderstorm among them. A widget for the home screen and the lock screen shows which of your places is best today, with its score and its window, and the next three days in its medium size; pick the sport and the places in the widget's own settings (it starts with the forecast's own spots), and tap it to open that place. A resort with an official avalanche bulletin for its region links to it, and on a day with new snow the app asks you to read it before leaving the piste. The calendar menu says when the events' reminder rings, and that iPhone only rings it once "Remove Alarms" is switched off for that calendar.

Open `ios/FishForecast.xcodeproj` in Xcode 26 or newer, pick a simulator or your connected iPhone, and press Run. For a real device, choose your team under Signing & Capabilities first, or put `DEVELOPMENT_TEAM = <your team id>` in `ios/Config/Local.xcconfig`. A fork should also change the owner in `ios/FishForecast/Data/ForecastService.swift`, or the app keeps reading this repository's forecast.

The app has no account, no analytics and no ads, and what you do in it stays on the phone. [`docs/privacy.html`](https://tutubanas.github.io/surf-calendar-plugin/privacy.html) says so in full.

## Running it

```bash
python surfwindows.py            # stdlib only; fetches every spot, takes about 12 minutes
python surfwindows.py --marine-cache .cache/marine   # keeps the wave data there: a second run within 6 hours takes 3 minutes
pytest -q
node tests/page_parity.mjs       # the page's own scoring, held to surfwindows.py
node tests/gear_check.mjs        # the hand-edited recommendations in docs/design/
python tools/coast.py [spot-id]  # after adding or moving spots: rebuilds coast.json and docs/sea/ from OpenStreetMap
python tools/cells.py [spot-id]  # after that too: the grid points the coarse wave models are read at (cells.json)
```

Open `docs/index.html` in a browser to see the page; it reads `docs/data.js` from the last run.
