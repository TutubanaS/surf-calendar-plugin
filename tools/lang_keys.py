"""The texts of the iPhone app that need a translation.

Every text the reader sees is written in English in the Swift code, inside `tr("…")` (translated on the spot)
or `key("…")` (kept in English there, translated later), and looked up by that English text in
`ios/FishForecast/Lang/<code>.json`. This lists those texts, with `%@` where a value goes in, and checks the
language files against them.

    python tools/lang_keys.py            # print the keys as JSON: {key: ["File.swift:12", …]}
    python tools/lang_keys.py --check    # every language file has every key, with the same values in it
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "ios" / "FishForecast"
LANG = APP / "Lang"
CODES = ["tr", "nl", "de", "fr", "es", "pt", "ar"]
EXTRA = LANG / "extra.json"      # texts that arrive from outside the Swift code: gear.js, jokes.js


def literal(src: str, i: int) -> tuple[str, int] | None:
    """The Swift string literal that opens at src[i] == '"', as a key, and the index after it. None for a
    multi-line literal or one that is not closed on its line."""
    if src.startswith('"""', i):
        return None
    out, i = [], i + 1
    while i < len(src):
        c = src[i]
        if c == "\n":
            return None
        if c == '"':
            return "".join(out), i + 1
        if c == "\\":
            n = src[i + 1]
            if n == "(":                      # a value: skip to its closing bracket, strings inside included
                depth, i = 1, i + 2
                while depth:
                    if src[i] == '"':
                        inner = literal(src, i)
                        if inner is None:
                            return None
                        i = inner[1]
                        continue
                    depth += {"(": 1, ")": -1}.get(src[i], 0)
                    i += 1
                out.append("%@")
                continue
            if n == "u":                      # \u{2026}
                end = src.index("}", i)
                out.append(chr(int(src[i + 3:end], 16)))
                i = end + 1
                continue
            out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'"}.get(n, n))
            i += 2
            continue
        out.append("%%" if c == "%" else c)
        i += 1
    return None


def keys() -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    for path in sorted(APP.rglob("*.swift")):
        if path.name == "Lang.swift":
            continue
        src = path.read_text()
        for m in re.finditer(r'\b(?:tr|key)\((?:word: )?"', src):
            got = literal(src, m.end() - 1)
            if got is None:
                raise SystemExit(f"{path.name}: cannot read the text at offset {m.start()}")
            line = src.count("\n", 0, m.start()) + 1
            found.setdefault(got[0], []).append(f"{path.relative_to(APP)}:{line}")
    if EXTRA.exists():
        for text in json.loads(EXTRA.read_text()):
            found.setdefault(text, []).append("extra.json")      # already in key form
    return found


def values(text: str) -> int:
    return len(re.findall(r"%(?:\d+\$)?@", text))


def check() -> list[str]:
    wanted, problems = keys(), []
    for code in CODES:
        path = LANG / f"{code}.json"
        if not path.exists():
            problems.append(f"{code}: no file")
            continue
        table = json.loads(path.read_text())
        missing = [k for k in wanted if k not in table]
        problems += [f"{code}: {len(missing)} texts without a translation, e.g. {missing[:3]}"] if missing else []
        for k, v in table.items():
            if k in wanted and values(k) != values(v):
                problems.append(f"{code}: {k!r} has {values(k)} values, its translation {values(v)}")
            if k in wanted and not v.strip():
                problems.append(f"{code}: {k!r} is empty")
    return problems


if __name__ == "__main__":
    if "--check" in sys.argv:
        bad = check()
        print("\n".join(bad) if bad else f"{len(keys())} texts, {len(CODES)} languages: all there")
        sys.exit(1 if bad else 0)
    json.dump(keys(), sys.stdout, ensure_ascii=False, indent=1)
