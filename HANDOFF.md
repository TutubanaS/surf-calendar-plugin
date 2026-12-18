# Handoff

Where the work stands, for picking it up on another computer or in a new session. Written 18 December 2026. `CLAUDE.md` is the rulebook for the code; this file is only the state of the work. Update it when something here is done or changes; delete it when it is no longer needed.

## State right now

- Everything is committed and pushed to `main`; nothing is waiting in a working tree.
- The bot publishes 143 surf spots (NL 32, PT 48, MA 26, TR 11, ES 26) and 63 resorts.
- The iPhone app on the owner's phone and on the "iPhone 17" simulator is the build of 16 December (the list's title bar without the calendar mark). Nothing newer exists.
- App version 1.0; `docs/app.json` has `minimum` 1.0 and no notes.

## Done in the last days (newest first)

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

1. **Wave window on the map** (asked for, mock shown, waiting for the owner's go-ahead). Draw each spot's coast table (`rt`, 36 values) as a fan from the beach: petals as long as the share of the swell that gets in, under the arrows, faded at the shore; for hand-set spots (no `rt`: Mundaka and the like) the hand-set arc instead. No labels on the map; one sentence in the map's guide. Surf side only. The mock was a throwaway image and is not in the repository.
2. **Spacing on the place screen.** The home screen has one spacing value now (`HomeList.gap`); the place screen (day card, camera, what to take, map, forecast) was asked for in the same breath and is not done.
3. **Check the bot's runs.** On 17 and 18 December 5 of 13 runs did not finish (60 to 133 of 143 spots, no resorts): on some runners a quarter of the requests time out in the TLS handshake, and a run that fetched every spot's sea ran out of its 25 minutes. Since then (19 December) a request waits 10 s instead of 30, a run has 40 minutes, and the sea is fetched for half the spots a run (`marine_share`), so every run is about 500 requests. Read the `Open-Meteo:` line in a few workflow logs (`gh run view <id> --log | grep "Open-Meteo:"`) to see whether runs finish now. If they do not, the next step is fetching from an address of our own (a small server) instead of GitHub's shared ones. A scheduled run that queues behind a dispatched one can still fail at the push ("could not apply … forecast update"): not looked into.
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
  - Commit and push when asked; pull first, the bot commits every few hours.
  - "Island" is the owner's word for the big top card: `SceneCard` on a place, `HeroCard` at home.
  - Every change in the app is animated; judge motion with the trace, not with screenshots.
  - After any change to a screen, look at a screenshot of it on the surf side and on the ski side before calling it done.
  - Words shown to the reader stay positive.
  - A batch of jobs is done completely, by background agents one after another, each built, tested and looked at.
  - Use a temporary simulator for tests and delete it; the owner's simulators and phone only get installs and launches.
