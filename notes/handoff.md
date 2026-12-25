# Handoff

Where the work stands, for picking it up on another computer. Written 18 December 2026, rewritten 25 December 2026. The rules for the code are in `CLAUDE.md`; this file is only the state of the work. Update it when something here is done or changes; delete it when it is no longer needed.

## State right now

- Everything is on `main` and pushed. Nothing is stashed, there is no other branch.
- The bot publishes 160 surf spots (NL 32, PT 65, MA 26, TR 11, ES 26) and 63 resorts, every three hours.
- **The site** is https://fishforecast.app (bought at Porkbun on 25 December 2026, renews 25 December 2027; DNS at Porkbun: ALIAS to `apex-loadbalancer.netlify.com`, `www` CNAME to `fish-forecast-app.netlify.app`; certificate from Netlify). GitHub Pages stays as it is for the calendars and the data.
- **The last push was not deployed to the site on purpose** (`[skip netlify]`): about 19 deploys since 24 December are some 285 of the month's 300 Netlify credits, and the site goes offline when they are used up. Waiting on GitHub for the next deploy: the home page's new opening (the words turn every four seconds, twenty sentences under them, a sky with sun, clouds, gulls and waves, and mountains with snow and no sun while it says snow). Look at Netlify's usage page first; in January, or with credits left, "Trigger deploy" publishes it. From now on `netlify.toml` only deploys when something the site is made of has changed.
- **The app**: version 1.0, build 1. Build 1 was uploaded to App Store Connect on 24 December (internal TestFlight works; the external group still says "No Builds Available", not solved). The owner's phone has a newer Release build, installed by cable on 25 December 13:33, with everything below. That newer state has not been uploaded: it needs build 2.
- `docs/app.json` has `minimum` 1.0 and no notes.

## Where the owner wants to go next (said on 25 December, nothing built yet)

The repository stays open source on GitHub. The data moves to a server of the owner's own: a cheap AWS machine fetches and serves the forecast, and the app talks to it, so that users can be followed there ("kullanıcıları takip ederiz"). ArtVista, the owner's other product, already has a good database that can be used for it.

Nothing of this is decided in detail. What it touches, so that the first session on it does not find out the hard way:

- **Who fetches.** Today a GitHub Action runs `surfwindows.py` and commits the outputs; the page, the app (`ForecastSource`, `RepoFile`) and the widget (`TodayStore`) read them from GitHub. A server can run the same script by cron and serve the same files, which keeps the app's reading code nearly as it is. Open-Meteo counts calls per address, so a server of one's own no longer shares a quota with other people's jobs.
- **Calendars.** People have subscribed to `https://tutubanas.github.io/surf-calendar-plugin/cal/…`. Those addresses must go on answering, whatever else moves (`feed_base`).
- **Installed apps** read `docs/data.js` and `docs/ski.js` from `main`. They must keep getting them until `minimum` in `docs/app.json` has moved everyone on.
- **Following users changes what the app promises.** Today it says in four places that nothing is collected: `docs/privacy.html`, `ios/Store/review.txt` (App Privacy: "No, we do not collect data"), `ios/FishForecast/PrivacyInfo.xcprivacy` and the store listing ("NO ACCOUNT, NO ADS, NO TRACKING"), and the README. All of them, and the App Privacy answers in App Store Connect, have to change before a build that sends anything goes out; in the EU it also needs a lawful ground or consent. Decide first what is followed (anonymous counts of opens and places, or accounts) and write that down here.
- **Open-Meteo** is free for non-commercial use only. The app is published by Vista Technologies BV: ask them or take a paid plan before the store (still open, see below).
- Ask the owner which ArtVista database is meant and how to reach it; nothing about it is in this repository.

## Done on 24 and 25 December (newest first)

- **A scene of its own behind the waves of the day card** at Scheveningen (the pier, the wheel, a bungee jumper), Praia do Sul in Ericeira (the hotel with the green roofs, palms, a boat) and Kartalkaya (a crag, an eagle, a chairlift). `docs/scenes/<id>.svg` from `node tools/scenes.mjs`, announced in `docs/about/index.js`; the page lays it into the card, the app shows it in a web view without script. What stands in the water goes on under it (`DEEP`): the owner saw the pier's legs in the air on a small day. Rules in `notes/about.md`.
- **The site's own address**, see above. Store listings and README point to it.
- **Store pictures**: English only (`ios/Store/screenshots/en/`, nine); pictures 5 and 6 show the place screen with its photograph. The Dutch ones were deleted on the owner's word.
- **The photograph and the words about a place** (`docs/about/`, `notes/about.md`): every surf spot and resort has two or three facts in eight languages and the year month by month (`year.json`, `tools/year.py`); 157 of 160 spots and 62 of 63 resorts have a photograph. On the page and in the app ("See more" opens in the photograph). On the ski side the photograph ends in mountains, not in waves.
- **Seventeen more spots at Ericeira.** Almagreira's point was 2 km off and is right now.
- **The home page**: the fish's way down the side without labels; the new opening (waiting for a deploy).

## Open, in the order I would take them

1. **Build 2 for TestFlight and the store.** Raise `CURRENT_PROJECT_VERSION` in `ios/Config/Shared.xcconfig` to 2, archive, upload. Then the long store description should name the photographs, the facts and the year. The external TestFlight group needs the build added to it and Apple's beta review.
2. **Open-Meteo's agreement or a paid plan**, before the store.
3. **Look at the scenes on the phone**: are they smooth, does the drawing come back without a blank moment after scrolling away, what does it do to the battery. On a big day at Praia do Sul the app's waves cover the hotel's terrace; on a day with seven lines the topmost bird comes close to the last line.
4. **Photographs still missing**: Killer Point, Banana Point (only a banana stall in Aourir was found: `File:MA.SS.Aourir_2018-08-11_(Awrir)_03.jpg` on Commons, not used because it is not the beach), Mechi Chal (no free winter picture). So-so ones, worth replacing with the owner's own: Palandöken, Kartalkaya, Les 2 Alpes, Șureanu, Borșa, Muntele Mic.
5. **Texts to keep an eye on**: Kartepe's says its lifts have no operator (true in December 2026): change it when they reopen. Kartalkaya's says to ask which lifts run.
6. **The ski numbers are low where the model sees little snow**: Sarıkamış (18 good days a year) and Sestriere (13). The year chart says "natural snow only"; the daily scores have the same weakness. In `resorts.json` the `top` of Uludağ (2543) and Palandöken (3176) are summits, the lifts end near 2135 and 3141 m.
7. **Turkish resorts worth adding**, best first: Ergan (Erzincan), Konaklı (Erzurum), Nemrut (Bitlis), Yıldız Dağı (Sivas), Mergabütan (Hakkâri). Coordinates were lift ends from OpenStreetMap: check them.
8. **The ocean coasts are not measured.** Everything was proven on the North Sea. For Portugal, Spain and Morocco there are only two stormy days of Spanish buoys behind the ECMWF weight. The owner's logged sessions in the app are the way to learn more. Also: the wind thresholds of the score were set while the wind read too low.
9. **Smaller**: one flaky UI test (`BannerTests.testTheCardAboutAPlaceWithoutAPhotographIsTheSameOnEveryDay` failed once right after a fresh install, passed alone); spacing on the place screen; one Kitzbühel ski hour whose retold sum does not add up; the scale ease after a swipe starts 1.4 s after the finger lifts; the Kartalkaya memorial note in `docs/app.json` is the owner's to write; France and Belgium were dropped for now.

## Cannot be done from a session

- **Publishing**: the publisher's contact details in App Store Connect (shown in the EU), the listing, the pictures, App Privacy, the age rating (answers in `ios/Store/review.txt`), Submit for Review.
- **Background refresh** for the morning note has never been seen working: it needs a real phone over a night.
- **Native readers**: every translation is machine work, the facts about the places too.

## Worth knowing

- The owner's e-mail address is in the repository (`ForecastSource.mail`) and on the privacy page, by their choice.
- Netlify's free plan: 300 credits a month, 15 a deploy, 20 a gigabyte. `[skip netlify]` in the last commit's message of a push saves a deploy.
- The 3-hourly runs are triggered from outside by the owner (`workflow_dispatch` at minute 17); GitHub's own schedule fires only now and then.
- An installed copy of the app that predates a scoring change tells the old sum beside the new score. Raise `MARKETING_VERSION`, ship, then raise `minimum` in `docs/app.json`.
- The Mac this was written on ran out of memory and killed every process three times in one night with several simulators, builds and agents at once: one simulator, one build, and agents one after another.

## Setting up on another computer

- `git clone`, then for the bot: Python 3.10 or newer with `pytest` and, for `tools/about.py photo`, Pillow (`python -m venv … && pip install pytest pillow`); `node` for the parity scripts, `tools/scenes.mjs` and the store pictures.
- Not in the repository, worth copying from the old computer if it is at hand: `tools/.cache/year/` (47 MB: three years of weather for every place; without it `tools/year.py` asks Open-Meteo for two hours and most of a day's quota) and `tools/.cache/depth/` (690 MB of sea floor for `tools/coast.py`). Both are fetched again when missing.
- For the app: Xcode 26 or newer. For a real phone create `ios/Config/Local.xcconfig` with `DEVELOPMENT_TEAM = <team id>` (git-ignored, so it does not come with the clone). The uploaded archive is on the old Mac only.
- How we work:
  - Everything in the repository is in English; the owner writes Turkish and is answered in Turkish.
  - Pull first: the bot commits every few hours. Show a page change locally before it is pushed, at 390 and 320 pixels too.
  - Every change in the app is animated; judge motion with the trace. After a change to a screen, look at it on the surf side and on the ski side.
  - Words shown to the reader stay positive. Commits carry no "written with Claude" or co-author line (seven commits of 25 December have one by mistake).
  - What is drawn standing in water or snow goes on under the surface.
  - Test on a temporary simulator and delete it. On Windows, tests run with `PYTHONUTF8=1`.
