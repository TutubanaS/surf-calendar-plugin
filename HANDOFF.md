# Handoff

Where the work stands, for picking it up on another computer or in a new session. Written 18 December 2026, last changed 21 December. `CLAUDE.md` is the rulebook for the code; this file is only the state of the work. Update it when something here is done or changes; delete it when it is no longer needed.

## State right now

- Pushed to `main` on 21 December: the app's wave map, movable map, day lines and seven stretches; then the bot's new wind, sea floor, buoys and shorter calendar horizon.
- **Waiting for the owner's look:** the page's visible half of this, on the branch `page-sea-floor` (one commit, `docs/index.html`): the buoy line and the "Early look" line on the day card, the wave map over real depths, the sources in the footer. `README.md` and `CLAUDE.md` on `main` already describe it. Merge it once they have seen it.
- The app's half is on `main` and on the owner's phone (a Release build of 21 December). The store pictures are of that build; 06 and 08 are the older ones, whose screens did not change.
- `infra/trigger.yml` lies untracked on the Windows computer, with a stash there with old `CLAUDE.md` and `README.md` lines about it.
- The bot publishes 143 surf spots (NL 32, PT 48, MA 26, TR 11, ES 26) and 63 resorts.
- App version 1.0; `docs/app.json` has `minimum` 1.0 and no notes.

## Done in the last days (newest first)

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

- **Developer account.** The app is signed with a company team ("Vista Technologies BV", from the git-ignored `ios/Config/Local.xcconfig`) and a wildcard profile. Publishing under the owner's own name needs their own paid account, explicit App IDs for the app and the widget, and distribution signing.
- **Background refresh** for the morning note has never been seen working: a simulator refuses it. It needs a real phone over a night.
- **Native readers.** Both passes over the translations were machine work. The iOS label for "Remove Alarms" could not be confirmed in any language and is described instead of quoted.
- **Still English in every language:** a spot's own `notes` from `spots.json`, and the bot's short surf window summary.

## Worth knowing

- The owner's e-mail address is in the repository (`ForecastSource.mail`) and on the privacy page, by their choice.
- An installed copy of the app that predates a scoring change tells the old sum beside the new score. Raise `MARKETING_VERSION` in `ios/Config/Shared.xcconfig`, ship, then raise `minimum` in `docs/app.json` to move old copies on.
- The 3-hourly runs are triggered from outside by the owner (`workflow_dispatch` at minute 17); GitHub's own schedule fires only now and then.
- Open-Meteo's free tier is for non-commercial use. A paid plan would lift the limits; the owner does not want to pay yet.

## Setting up on another computer

- `git clone`, then for the bot: Python 3.10 or newer with `pytest` (`python -m venv … && pip install pytest`); `node` for the two parity scripts. Earlier sessions used a venv at `/tmp/ffvenv` and a `python` shim at `/tmp/ffbin`: those are per machine and not in the repository.
- For the app: Xcode 26 or newer. For a real phone create `ios/Config/Local.xcconfig` with `DEVELOPMENT_TEAM = <team id>` (git-ignored, so it does not come with the clone).
- Working rules the owner has set, which live in the assistant's memory on the first computer and not in the repository:
  - Answer in Turkish; everything in the repository stays English.
  - Commits and pull requests carry no assistant attribution lines.
  - Commit and push when asked; pull first, the bot commits every few hours. Show a page change locally first.
  - Look at page changes at phone width too (390 and 320 px).
  - On Windows: tests run with `PYTHONUTF8=1` (two fail on the encoding without it); a local preview of the page shows the forecast of the last `git pull`.
  - "Island" is the owner's word for the big top card: `SceneCard` on a place, `HeroCard` at home.
  - Every change in the app is animated; judge motion with the trace, not with screenshots.
  - After any change to a screen, look at a screenshot of it on the surf side and on the ski side before calling it done.
  - Words shown to the reader stay positive.
  - A batch of jobs is done completely, by background agents one after another, each built, tested and looked at.
  - Use a temporary simulator for tests and delete it; the owner's simulators and phone only get installs and launches.
