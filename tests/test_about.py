"""What the spots' pages say about the beaches: the files by hand, and the index made from them (tools/about.py)."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import about  # noqa: E402


def test_every_file_keeps_the_rules():
    known = {s["id"] for s in about.places()}
    for path in sorted(about.ABOUT.glob("*.json")):
        assert path.stem in known, path.name
        assert about.problems(path.stem, json.loads(path.read_text(encoding="utf-8")), path.with_suffix(".webp")) == []


def test_index_is_current():
    assert (about.ABOUT / "index.js").read_text(encoding="utf-8") == about.build(), "run python tools/about.py"


def test_no_two_spots_share_a_photograph():
    seen = {}
    for path in about.ABOUT.glob("*.json"):
        photo = json.loads(path.read_text(encoding="utf-8")).get("photo")
        if photo:
            assert seen.setdefault(photo["src"], path.stem) == path.stem, f"{path.stem} and {seen[photo['src']]}"


def test_what_is_refused():
    good = about.read("scheveningen")
    photo = about.ABOUT / "scheveningen.webp"
    wrong = json.loads(json.dumps(good))
    wrong["photo"]["lic"] = "CC BY-NC 2.0"
    wrong["facts"]["en"][0][1] = "A pier – and a wheel."
    del wrong["facts"]["tr"]
    said = " ".join(about.problems("scheveningen", wrong, photo))
    assert "free licence" in said and "a dash" in said and "not in all of" in said
