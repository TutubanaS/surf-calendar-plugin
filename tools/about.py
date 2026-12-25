"""What a spot's page says about the beach itself: its photograph, a few facts, and what the year is like there.

    python tools/about.py photo <spot-id> "File:Name on Commons.jpg" [--crop x,y,w,h]   # needs Pillow and the network
    python tools/about.py photo <spot-id> <address of a picture> --by … --lic … --src … [--licurl …] [--crop x,y,w,h]
    python tools/about.py preview <spot-id> [out.jpg]     # the photograph in the three shapes it is shown in (needs Pillow)
    python tools/about.py --check [spot-id ...]           # what is wrong with the files, if anything
    python tools/about.py                                 # check, then write docs/about/index.js

A spot, and a ski resort in the same way, has two files in docs/about/: <id>.json, written by hand (see notes/about.md), and <id>.webp, the photograph.
index.js is made from all of them and from year.json (tools/year.py): the page and the app read it with the
forecast, so they know at once which spots have a photograph and in which colour to hold its place.
"""
import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ABOUT = ROOT / "docs" / "about"
YEAR = ROOT / "year.json"
SCENES = ROOT / "docs" / "scenes"         # the drawings behind the waves of a few day cards, written by tools/scenes.mjs
LANGS = ["en", "tr", "nl", "de", "fr", "es", "pt", "ar"]
SIZE = (1600, 1000)
MOST_BYTES = 260_000
FREE = re.compile(r"^(CC0|CC BY(-SA)? \d\.\d( [a-z]{2,3})?|Public domain)")       # never NC or ND: the app is a product
HEAD, BODY = 52, 200                     # the most characters of a fact's first words and of what follows them
UA = {"User-Agent": "photo-research/1.0 (generic script)"}


def places() -> list[dict]:
    """The surf spots, then the ski resorts: their ids never clash."""
    out = []
    for name in ("spots", "resorts"):
        data = json.loads((ROOT / f"{name}.json").read_text(encoding="utf-8"))
        out += data[name] if isinstance(data, dict) else data
    return out


def problems(sid: str, data: dict, photo: Path) -> list[str]:
    """Everything wrong with one spot's file, in words."""
    bad = []
    for extra in set(data) - {"photo", "hook", "facts", "busy", "sources"}:
        bad.append(f"unknown field {extra}")
    pic = data.get("photo")
    if pic:
        for need in ("x", "y", "tint", "alt", "by", "lic", "src"):
            if pic.get(need) in (None, ""):
                bad.append(f"photo.{need} is missing")
        if not FREE.match(pic.get("lic") or ""):
            bad.append(f"photo.lic {pic.get('lic')!r} is not a free licence we use")
        if not photo.exists():
            bad.append(f"{photo.name} is missing")
        elif photo.stat().st_size > MOST_BYTES:
            bad.append(f"{photo.name} weighs {photo.stat().st_size} bytes, more than {MOST_BYTES}")
    elif photo.exists():
        bad.append(f"{photo.name} has no photo entry")
    facts = data.get("facts") or {}
    if set(facts) != set(LANGS):
        bad.append(f"facts are in {sorted(facts)}, not in all of {LANGS}")
    count = len(facts.get("en", []))
    if not 2 <= count <= 3:
        bad.append(f"{count} facts: two or three")
    for lang, rows in facts.items():
        if len(rows) != count:
            bad.append(f"{lang} has {len(rows)} facts, English {count}")
        for row in rows:
            if len(row) != 2 or not all(isinstance(x, str) and x.strip() == x and x for x in row):
                bad.append(f"{lang}: a fact is [first words, the rest]: {row}")
                continue
            head, body = row
            slack = 1.0 if lang == "en" else 1.35
            if len(head) > HEAD * slack or len(body) > BODY * slack:
                bad.append(f"{lang}: too long ({len(head)} and {len(body)} characters): {head}")
            if head[-1] not in ".?!؟":
                bad.append(f"{lang}: the first words are a sentence of their own: {head}")
    for text in [data.get("hook") or ""] + [t for rows in facts.values() for row in rows for t in row]:
        if re.search(r"[–—]| - ", text):
            bad.append(f"a dash in {text!r}")
    if len(data.get("hook") or "") > 80:
        bad.append("the hook is longer than 80 characters")
    busy = data.get("busy")
    if not isinstance(busy, list) or not all(isinstance(m, int) and 1 <= m <= 12 for m in busy):
        bad.append("busy is a list of months, 1 to 12")
    if not data.get("sources") or not all(str(u).startswith("http") for u in data["sources"]):
        bad.append("sources: the addresses the facts come from")
    return bad


def read(sid: str) -> dict | None:
    path = ABOUT / f"{sid}.json"
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else None


def check(only: list[str]) -> int:
    known, wrong = {s["id"] for s in places()}, 0
    for path in sorted(ABOUT.glob("*.json")):
        if only and path.stem not in only:
            continue
        bad = problems(path.stem, json.loads(path.read_text(encoding="utf-8")), path.with_suffix(".webp"))
        if path.stem not in known:
            bad.append("no such place in spots.json or resorts.json")
        for line in bad:
            print(f"{path.stem}: {line}")
        wrong += len(bad)
    if not only:
        for line in scene_problems():
            print(line)
            wrong += 1
    return wrong


def scene_of(place: str) -> dict | None:
    """What the page and the app have to know of a place's scene before its file has come: its size, the line in it
    that lies on the water, the edge of a wider card it keeps to, and the room the card makes for it."""
    path = SCENES / f"{place}.svg"
    if not path.exists():
        return None
    head = path.read_text(encoding="utf-8")[:400]
    box = re.search(r'viewBox="0 0 (\d+) (\d+)"', head)
    said = {k: re.search(rf'data-{k}="([^"]+)"', head) for k in ("line", "at", "room")}
    if not box or not all(said.values()):
        raise SystemExit(f"docs/scenes/{place}.svg: no viewBox, data-line, data-at or data-room: made by tools/scenes.mjs?")
    return {"w": int(box[1]), "h": int(box[2]), "line": int(said["line"][1]), "at": said["at"][1], "room": int(said["room"][1])}


def scene_problems() -> list[str]:
    """A scene is laid into the page as it is, so it may hold a drawing and its CSS and nothing else."""
    known, bad = {s["id"] for s in places()}, []
    for path in sorted(SCENES.glob("*.svg")):
        text = path.read_text(encoding="utf-8")
        if path.stem not in known:
            bad.append(f"scenes/{path.name}: no such place in spots.json or resorts.json")
        for no in ("<script", "href", "url(http", "@import", "<image", "<foreignObject", "filter"):
            if no in text:
                bad.append(f"scenes/{path.name}: has {no.strip()!r} in it")
        for name in set(re.findall(r'class="([^"]+)"', text)):
            if any(not c.startswith("e-") for c in name.split()):
                bad.append(f"scenes/{path.name}: the class {name!r} does not begin with e-")
        if re.search(r"\son[a-z]+=", text):
            bad.append(f"scenes/{path.name}: has an event handler in it")
        scene_of(path.stem)
    return bad


def build() -> str:
    """index.js: per spot what is needed before its own file has come."""
    years = json.loads(YEAR.read_text(encoding="utf-8")) if YEAR.exists() else {}
    out = {}
    for s in places():
        data = read(s["id"])
        entry = {}
        if data:
            if data.get("photo"):
                entry["photo"] = {k: data["photo"][k] for k in ("x", "y", "tint", "alt", "by", "lic", "licurl", "src") if data["photo"].get(k) not in (None, "")}
            if data.get("hook"):
                entry["hook"] = data["hook"]
            entry["busy"] = data["busy"]
        if s["id"] in years:
            entry["year"] = years[s["id"]]
        if scene_of(s["id"]):
            entry["scene"] = scene_of(s["id"])
        if entry:
            out[s["id"]] = entry
    return "window.ABOUT=" + json.dumps(out, ensure_ascii=False, separators=(",", ":")) + ";\n"


def get(url: str) -> bytes:
    """Commons answers a burst with a 429 and says how many seconds to wait: that is waited out."""
    for turn in range(8):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90).read()
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or turn == 7:
                raise
            time.sleep(int(e.headers.get("Retry-After") or 10) + 2 * turn)
    raise AssertionError


def photo(a) -> None:
    import io
    from PIL import Image, ImageOps
    if a.what.startswith("File:"):
        q = {"action": "query", "format": "json", "titles": a.what, "prop": "imageinfo", "iiprop": "url|extmetadata|size", "iiurlwidth": 1920}
        page = next(iter(json.loads(get("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(q)))["query"]["pages"].values()))
        info = page["imageinfo"][0]
        meta = lambda k: re.sub(r"\s+", " ", re.sub("<[^>]+>", "", (info["extmetadata"].get(k) or {}).get("value") or "")).strip()
        by, lic, licurl, src = a.by or re.sub(r" from .*", "", meta("Artist")), meta("LicenseShortName"), meta("LicenseUrl"), info["descriptionurl"]
        # a crop is given in shares of the picture, so the size it is fetched in does not matter; a tight one gets the original
        url = info["url"] if a.crop and float(a.crop.split(",")[2]) < .8 or info["width"] <= 1920 else info["thumburl"]
    else:
        by, lic, licurl, src, url = a.by, a.lic, a.licurl, a.src, a.what
    if not FREE.match(lic or ""):
        sys.exit(f"{lic!r} is not a free licence we use")
    im = ImageOps.exif_transpose(Image.open(io.BytesIO(get(url)))).convert("RGB")
    if a.crop:
        x, y, w, h = (float(v) for v in a.crop.split(","))
        im = im.crop((round(x * im.width), round(y * im.height), round((x + w) * im.width), round((y + h) * im.height)))
    if im.width < 1100:
        print(f"only {im.width} points wide: it will look soft on a large screen")
    im = ImageOps.fit(im, SIZE if im.width >= SIZE[0] else (im.width, round(im.width * SIZE[1] / SIZE[0])), Image.LANCZOS)
    path = ABOUT / f"{a.id}.webp"
    for quality in (80, 74, 68, 60, 52, 44):
        im.save(path, quality=quality, method=6)
        if path.stat().st_size <= MOST_BYTES * .9:
            break
    tint = "#%02x%02x%02x" % im.resize((1, 1), Image.BOX).getpixel((0, 0))
    data = read(a.id) or {}
    old = data.get("photo") or {}
    data["photo"] = {"x": old.get("x", 50), "y": old.get("y", 50), "tint": tint, "alt": old.get("alt", ""), "by": by, "lic": lic, "licurl": licurl or "", "src": src}
    write(a.id, data)
    print(f"{path.relative_to(ROOT)}: {im.width} x {im.height}, {path.stat().st_size // 1000} kB, quality {quality}, {lic}, {by}")


def write(sid: str, data: dict) -> None:
    """One fact a line, so that a change to a sentence is a change to a line."""
    order = ["photo", "hook", "facts", "busy", "sources"]
    lines = []
    for key in [k for k in order if k in data]:
        if key == "facts":
            rows = ",\n".join(f'  "{lang}": [\n' + ",\n".join("   " + json.dumps(row, ensure_ascii=False) for row in data["facts"][lang]) + "\n  ]" for lang in LANGS if lang in data["facts"])
            lines.append(f' "facts": {{\n{rows}\n }}')
        else:
            lines.append(f' "{key}": ' + json.dumps(data[key], ensure_ascii=False))
    (ABOUT / f"{sid}.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8", newline="\n")


def preview(sid: str, out: str) -> None:
    """The photograph as the page on a computer, the page on a phone and the app crop it, darkened where the name stands."""
    from PIL import Image, ImageDraw, ImageFont
    pic = (read(sid) or {}).get("photo") or {}
    im, name = Image.open(ABOUT / f"{sid}.webp").convert("RGB"), next(s["name"] for s in places() if s["id"] == sid)
    sheet, left = Image.new("RGB", (1008 + 390 + 402 + 40, 410), "#dde4e2"), 10
    for w, h, size in ((1008, 390, 54), (390, 290, 31), (402, 318, 33)):
        k = max(w / im.width, h / im.height)
        big = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        x, y = round((big.width - w) * pic.get("x", 50) / 100), round((big.height - h) * pic.get("y", 50) / 100)
        part = big.crop((x, y, x + w, y + h))
        shade = Image.linear_gradient("L").resize((w, h)).point(lambda v: max(0, round((v - 90) * 1.1)))
        part.paste(Image.new("RGB", (w, h), "#0e1e26"), (0, 0), shade)
        draw = ImageDraw.Draw(part)
        draw.text((80 if w > 500 else 20, h - (62 if w > 500 else 46) - 30), name, fill="white", font=ImageFont.load_default(size), anchor="ls")
        draw.rectangle((0, h - 26, w, h), fill="#18343f")
        sheet.paste(part, (left, 10))
        left += w + 10
    sheet.save(out, quality=88)
    print(out)


def main() -> None:
    if sys.argv[1:2] == ["photo"]:
        p = argparse.ArgumentParser()
        p.add_argument("id"), p.add_argument("what")
        for name in ("by", "lic", "licurl", "src", "crop"):
            p.add_argument("--" + name)
        return photo(p.parse_args(sys.argv[2:]))
    if sys.argv[1:2] == ["preview"]:
        return preview(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else f"/tmp/about-{sys.argv[2]}.jpg")
    if sys.argv[1:2] == ["--check"]:
        sys.exit(1 if check(sys.argv[2:]) else 0)
    if check([]):
        sys.exit(1)
    (ABOUT / "index.js").write_text(build(), encoding="utf-8", newline="\n")
    print(f"docs/about/index.js: {len(build()) // 1000} kB")


if __name__ == "__main__":
    main()
