# Handoff

Where the work stands, for picking it up on another computer. Written 18 December 2026, last changed 25 December. The rules for the code are in `CLAUDE.md`; this file is only the state of the work. Update it when something here is done or changes; delete it when it is no longer needed.

## State right now

- Everything is on `main`, the page included. The build on the owner's phone is a Release build of 22 December and holds all of it.
- `infra/trigger.yml` lies untracked on the Windows computer, with a stash there with old `CLAUDE.md` and `README.md` lines about it.
- The bot publishes 160 surf spots (NL 32, PT 65, MA 26, TR 11, ES 26) and 63 resorts.
- App version 1.0; `docs/app.json` has `minimum` 1.0 and no notes.

## Done in the last days (newest first)

- **25 December, night.** A scene of its own behind the waves of the day card at Scheveningen, Praia do Sul (Ericeira) and Kartalkaya (`docs/scenes`, `tools/scenes.mjs`), on the page and in the app. The home page's new opening (four seconds a turn, twenty sentences, a sky) waits on the local branch `opening-preview` for the owner's word. Store pictures are English only.
- **25 December.** The site has its own address, https://fishforecast.app (Porkbun, renews on 25 December 2027; certificate from Netlify, renews itself). The calendars, `feed_base` and the app's data stay on GitHub's addresses.
- **24 and 25 December.** Every surf spot and resort has a photograph (a few have none that is free and honest), two or three facts in eight languages and the year month by month (`docs/about/`, `year.json`, `notes/about.md`), on the page and in the app; the Release build of 25 December on the owner's phone has it. Seventeen more spots at Ericeira. Almagreira's point was 2 km off and is right now. Open from it: Kartepe's text says its lifts have no operator (December 2026), change it when they reopen; the model sees little snow at Sarıkamış and Sestriere, so their scores and years come out low; Turkish resorts worth adding, best first: Ergan, Konaklı, Nemrut, Yıldız Dağı, Mergabütan.

- **22 December.** App: how far each place is, lists sorted by distance, places open in Apple Maps or Google Maps; the wind and swell arrows in a light casing on every ground (page too), apart when they come from one way. Store pictures: nine, English for every language, made by `ios/Store/pictures/index.html`; the calendar icons in them are drawn. The long store description is still to be rewritten in plainer words. Camera picture: a CC0 photograph.
- **Accuracy (21 December).** The forecast was measured for the first time, against six Dutch buoys and two coastal stations over eleven weeks (`tools/verify.py`), and its past forecasts in the git history against what came. Found and changed:
  - The wind was the land's, 3 to 5 knots low. It is now the median of four models over the water. Of the hours called 5 or more at Wijk aan Zee and Scheveningen 71 % are right by the measurements instead of 51 %, false alarms 32 instead of 82. Scores fell by half a point to a point almost everywhere.
  - ECMWF counts three times in the wave median. Smoothing the step tables was tried and brought nothing.
  - Dutch forecasts are worth little from the fourth day on and nothing at a week, so calendars on short seas stop at four days (`sure_days`).
  - What gets in at a spot is the mean of the coastline's table and rays over EMODnet's depths, by period (`tools/depth.py`). At five sheltered Dutch buoys that is off by 0.17 instead of 0.28. The hand-set windows of Scheveningen, Wijk aan Zee and Imsouane's bay were left alone.
- **The page only, from a Windows computer (19 December).** The app was not touched and does not have any of this.
  - **Wave map.** On the surf map moving lines show the hour's swell bending towards the shore and wrapping around breakwaters and headlands, fading where less arrives and where the waves break. This took the place of the fan that was open as item 1: the owner saw three mocks and chose this one. `tools/coast.py` writes `docs/sea/<spot>.json` (sea, land and walls on a grid, plus the coastline and the walls as lines) for every spot in the same run as `coast.json`, so a new spot gets its wave map from the command that is run for it anyway; all 143 are in. The page works out the rest for the hour shown (`seaSolve`, `seaEdge`, `seaPaint`, `seaDraw`; see "The wave map" in `CLAUDE.md`). The depth is a guess from the distance to land, the guide card says so, and the score does not use any of it.
  - **The map** can be dragged and zoomed inside a fixed field around the spot (about 21 by 11 km; nearer in there is more room to move): drag, double-click, wheel (once the map was touched, or with Ctrl), two fingers, and the buttons. Map / Satellite on the surf side. The wind arrow is as heavy as the swell arrow.
  - **Fixed:** the left column jumped up when a picker opened while the page was scrolled (the open menu took its `sticky` away).
- **Fetching (18 December).** A request waits 10 s instead of 30, a run has 40 minutes, and the sea is fetched for half the spots a run (`marine_share`), so every run is about 500 requests. The four runs since, the first after midnight UTC among them, all finished green and ran both sides, with a fifth to a quarter of the requests timing out and tried again (the first was checked to have all 143 spots and 63 resorts; the others were not counted).
- The bot's commit step rebases onto a push that landed during its run, so a push no longer wastes a run.
- Spain: 26 spots, with coast tables, tide preferences from surf guides and cameras where the owner offers one.
- Fetching: waiting is counted once on the clock (it was counted per worker and ended most runs after a third of the list), requests are paced by weight, the place that waited longest goes first. Wave models, tide and water temperature are reused for 6 hours from a cache kept by the workflow (`marine_hours`); weather every 3 hours. About 5,700 weighted calls a day of 10,000.
- App, place screen: charts ease to the day's own scale half a second after the days rest; the notes come up over the map on a tap; a small map stays pinned above the forecast and follows a finger held on a chart; the place's name is leading-aligned for every place.
- App, home: the list has a dark title bar (mark, stretch, scope name, dates); one spacing between the card, the chips, the picker and the list.
- Tide and thunderstorms are in the score (bot, page, and the app's score sum). 90 of the 106 older tidal spots and 16 of the Spanish ones name a tide.
- Calendar events carry a 06:00 reminder; resorts link their region's avalanche bulletin; `docs/today.json` feeds the widget; `docs/privacy.html`.
- App: session log, widget (small, medium, lock screen), large text up to xxxLarge, morning note at 06:00, eight languages read twice, store listing and screenshots in `ios/Store/`.
- Home water (bias) only lifts an hour that does not reach 5 by itself, and no further than 5.

## Open, in the order I would take them

1. **The ocean coasts are not measured.** Everything above was proven on the North Sea. For Portugal, Spain and Morocco there are only two stormy days of Spanish buoys behind the ECMWF weight, and nothing behind the size and period tables. The owner's logged sessions in the app are the way to learn more. Spots that fell most with the new sea floor and wind, worth a word from someone who knows them: Mareta, Agadir, Hash Point, Praia da Rocha, Panoramas, Essaouira.
   Also: the thresholds of the wind in the score were set while the wind read too low.
2. **Spacing on the place screen.** The home screen has one spacing value now (`HomeList.gap`); the place screen (day card, camera, what to take, map, forecast) was asked for in the same breath and is not done.
3. **The bot's runs** finish now (see above). Still open: GitHub's own schedule starts some runs hours late, and two overlapping runs once failed on the push. `infra/trigger.yml` lies untracked on the Windows computer and was not looked at.
4. **One ski hour whose sum does not add up**: Kitzbühel, the retold sum was 2.0 against the bot's 0.5 (one of 7,497 lift hours on 16 December). Not looked into.
5. **France and Belgium** were dropped for now by the owner. There is room: about 50 more spots fit with a reserve. Research notes from the dropped survey were scratch files and are gone.
6. **Scale ease after a swipe** starts about 1.4 s after the finger lifts (0.9 s until the track calls it rest, plus the asked-for 0.5 s). Shorten if it feels late on the phone.
7. **Kartalkaya memorial note**: the mechanism exists (`notes` in `docs/app.json`, `kind: "memory"`); the text is the owner's to write.

## Cannot be done from a session

- **Publishing.** Before the app can go out: App IDs for the app and the widget and the app's record in App Store Connect, the publisher's contact details there (shown in the EU), and Open-Meteo's agreement or a paid plan (see below).
- **Background refresh** for the morning note has never been seen working: a simulator refuses it. It needs a real phone over a night.
- **Native readers.** Both passes over the translations were machine work. The iOS label for "Remove Alarms" could not be confirmed in any language and is described instead of quoted.
- **Still English in every language:** a spot's own `notes` from `spots.json`, and the bot's short surf window summary.

## Worth knowing

- The owner's e-mail address is in the repository (`ForecastSource.mail`) and on the privacy page, by their choice.
- An installed copy of the app that predates a scoring change tells the old sum beside the new score. Raise `MARKETING_VERSION` in `ios/Config/Shared.xcconfig`, ship, then raise `minimum` in `docs/app.json` to move old copies on.
- The 3-hourly runs are triggered from outside by the owner (`workflow_dispatch` at minute 17); GitHub's own schedule fires only now and then.
- Open-Meteo's free service is for non-commercial use (private or non-profit). A company's app needs their agreement or a paid plan.

## Setting up on another computer

- `git clone`, then for the bot: Python 3.10 or newer with `pytest` (`python -m venv … && pip install pytest`); `node` for the two parity scripts. Earlier sessions used a venv at `/tmp/ffvenv` and a `python` shim at `/tmp/ffbin`: those are per machine and not in the repository.
- For the app: Xcode 26 or newer. For a real phone create `ios/Config/Local.xcconfig` with `DEVELOPMENT_TEAM = <team id>` (git-ignored, so it does not come with the clone).
- How we work:
  - Everything in the repository is in English.
  - Pull first: the bot commits every few hours. Show a page change locally before it is pushed, at 390 and 320 pixels too.
  - On Windows, tests run with `PYTHONUTF8=1`.
  - Every change in the app is animated; judge motion with the trace. After a change to a screen, look at it on the surf side and on the ski side.
  - Words shown to the reader stay positive.
  - Test on a temporary simulator and delete it.
