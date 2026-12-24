<h1 align="center">Fish Forecast</h1>

<p align="center">Is it worth the trip? Every hour at 160 surf spots and 63 ski resorts, scored from 0 to 10.</p>

<p align="center">
  <a href="https://tutubanas.github.io/surf-calendar-plugin/"><b>Open the forecast</b></a> ·
  <a href="notes/scoring.md">How the score works</a> ·
  <a href="notes/running.md">Run it yourself</a>
</p>

<p align="center"><img src=".github/images/app.jpg" alt="Five screens of the iPhone app: the best window of the week, the swell bending round a point on the map, the day in a few lines, the score step by step, and winter sports" width="100%"></p>

I wanted to know one thing before driving to the beach: is it any good, and when? Most forecasts tell you how high the sea is a few kilometres out. That says little about the beach you are driving to, so this works out what actually gets there.

- **Behind headlands and harbour walls.** Our own algorithm follows the swell over the real sea floor to each spot, instead of stopping at the open sea.
- **A score you can check.** Size, period, direction, wind and tide each add or take points, and the app shows the sum.
- **Your calendar.** Subscribe to a spot and only the good hours turn up, in Google Calendar, Apple Calendar or Outlook.
- **Winter too.** The same for the slopes: new snow, what is on the ground, sun, wind on the lifts.

Surf in the Netherlands, Portugal, Spain, Morocco and Türkiye. Snow in the Alps, Germany, Türkiye, Romania and Bulgaria.

## How good is it?

Measured against Dutch buoys and weather stations from October to December 2026: of the hours it called 5 or better at Wijk aan Zee and Scheveningen, 71 % were. The Atlantic spots and the ski scores have not been measured like that yet. If a score was off on a day you were there, [tell us](https://github.com/TutubanaS/surf-calendar-plugin/issues/new/choose). That is how it gets better.

## What is in here

| | |
|---|---|
| [`surfwindows.py`](surfwindows.py) | Fetches the forecast, scores it and writes everything else. Plain Python, nothing to install. |
| [`spots.json`](spots.json), [`resorts.json`](resorts.json), [`config.json`](config.json) | The places and the settings. |
| [`docs/`](docs) | The website, and the files the site, the app and the calendars read. Rebuilt every three hours. |
| [`ios/`](ios) | The iPhone app, in SwiftUI. |
| [`site/`](site) | The home page for the site's own domain. |
| [`tools/`](tools) | Coastlines, sea floor, and the check against buoys. |
| [`tests/`](tests) | `pytest -q`, and two Node scripts that hold the website to the Python. |
| [`notes/`](notes) | How it works, in more detail. |

Try it: `python surfwindows.py` (Python 3.10 or newer, about 12 minutes), then open `docs/index.html`. A spot is missing? [Suggest one](https://github.com/TutubanaS/surf-calendar-plugin/issues/new/choose), or add a line to `spots.json`.

## Thanks to

Weather and waves from [Open-Meteo](https://open-meteo.com), depths from [EMODnet Bathymetry](https://emodnet.ec.europa.eu/en/bathymetry), coastlines and maps from [OpenStreetMap](https://www.openstreetmap.org/copyright), buoys from [Rijkswaterstaat](https://rijkswaterstaatdata.nl). The live cameras belong to their owners.

A forecast is a guess. Look at the sea before you get in, and read the avalanche bulletin before you leave the piste. [Privacy](https://tutubanas.github.io/surf-calendar-plugin/privacy.html) · [Terms of use](https://tutubanas.github.io/surf-calendar-plugin/terms.html)
