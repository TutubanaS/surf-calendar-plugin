"""The iPhone app's language files: every text of the app has a translation in every language, with the
same values in it. The texts are found in the Swift code by tools/lang_keys.py."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("lang_keys", Path(__file__).resolve().parent.parent / "tools" / "lang_keys.py")
lang_keys = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lang_keys)


def test_every_text_is_translated_in_every_language():
    assert len(lang_keys.keys()) > 800
    assert lang_keys.check() == []
