# The photograph and the words about a spot

Every spot page opens with a photograph of that very beach (or mountain, in snow) and has a short "About" part: two or three facts, the
best months for surf, the busiest months, and the year month by month. It is all in four places:

| File | Who writes it | What is in it |
|---|---|---|
| `docs/about/<id>.json` | by hand | the photograph's credit and focus, a hook, the facts in eight languages, the busy months, the sources |
| `docs/about/<id>.webp` | `tools/about.py photo` | the photograph, 1600 by 1000, under 260 kB |
| `year.json` | `tools/year.py` | per spot and month: days with good hours, height at sea, water temperature; and the best months; for a resort the days and the best months |
| `docs/about/index.js` | `tools/about.py` | `window.ABOUT`, everything but the facts, for all spots: the page and the app read it with the forecast |

The page and the app fetch `<id>.json` and `<id>.webp` when a spot is opened. A spot without a photograph keeps the
plain header; a spot without a file has no facts.

## A spot's file

```json
{
 "photo": {"x": 50, "y": 62, "tint": "#626772", "alt": "The pier of Scheveningen …", "by": "Paul van de Velde",
           "lic": "CC BY 2.0", "licurl": "https://…", "src": "https://commons.wikimedia.org/wiki/File:…"},
 "hook": "This pier is the second one. The first burned in 1943.",
 "facts": {"en": [["This is the second pier.", "The first was made of wood …"], …], "tr": […], … all eight},
 "busy": [7, 8],
 "sources": ["https://…"]
}
```

`x` and `y` are the point of the picture, in per cent, that stays in view when it is cropped (CSS `object-position`).
`tint` is its average colour, shown until it has loaded. `alt` says in English what is to be seen. `hook` is one
English sentence for the wide banner, at most 80 characters.

## Choosing the photograph

- It shows **this** beach, and somebody who has been there knows it at once: the pier, the lighthouse, the cliff, the
  green roofs. Then the sea, then light. No portraits, no car parks, no close-ups of birds, no street.
- Only CC0, public domain, CC BY or CC BY-SA. Never NC or ND. The credit is shown on the page and in the app.
- No watermark, frame or date in the picture; crop it away (`--crop x,y,w,h`, in shares of the picture) or take another.
  No person who could be recognised in the foreground.
- It is shown in three shapes: very wide (2.6 to 1) on a computer, nearly square on phones, always with the name over the
  lower left. `tools/about.py preview <id>` draws all three. The landmark has to be in all of them, above the name.
- No honest picture? Leave `photo` out. A picture of another beach is worse than none.

## Writing the facts

- Two or three. Each is a short sentence of its own (at most 52 characters) and one to three plain sentences after it
  (at most 200). Something you would tell a friend on the way there: where the name comes from, what that building is,
  a wreck, a record, who surfed here first, where the locals sit, what the bottom is like, when it is packed.
- At least one is about the surf there, at least one is not.
- True, and found in a source you list. Two sources that disagree: say so ("Some say … Others say …"). Nothing found:
  write two facts instead of three. Never fill in from memory.
- Written like a person talks. No dashes (– or —), no exclamation marks, no "hidden gem", "paradise", "vibrant", "boasts",
  "nestled", "must-visit", "whether you're", no lists of three adjectives, no summing up at the end. Kind about the
  place and positive, but a spot that is dangerous or for experts only is said to be.
- Do not repeat what the page works out itself: the direction it faces, the best months, today's forecast.
- The other seven languages are told again, not translated word for word: simple, informal (sen, je, du, tu, tú, tu),
  European Portuguese. Turkish with real Turkish letters.
- `busy`: the months the place is fullest, as a source or its climate says. For most of Europe 7 and 8; in Morocco and on
  the Canaries the surfers come in winter.

After a change: `python tools/about.py` (checks everything and writes `index.js`).
