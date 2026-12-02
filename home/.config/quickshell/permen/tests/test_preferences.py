"""Offline tests; temporary paths only, never real user preferences."""
import importlib.util
import json
from pathlib import Path
import stat
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("preferences", ROOT / "scripts/preferences.py")
prefs = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(prefs)


class PreferenceTests(unittest.TestCase):
    def test_defaults(self):
        self.assertEqual(prefs.validate({}), prefs.DEFAULTS)

    def test_bounds(self):
        for changes in ({"accent":"red"},{"gap":100},{"gap":True},{"widgetScale":float("nan")},
                        {"widgetScale":2},{"historyDays":0},{"dnd":"yes"},{"version":2}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                prefs.validate(changes)

    def test_bar_migration_preserves_existing_gap(self):
        old = prefs.validate({"version": 1, "gap": 28, "music": False})
        self.assertEqual(old["barLocation"], "top")
        self.assertEqual(old["barType"], "floating")
        self.assertEqual(old["barGap"], 28)
        self.assertFalse(old["music"])

    def test_all_bar_combinations_roundtrip(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "settings.json"
            for location in ("top", "bottom", "left", "right"):
                for kind in ("floating", "docked", "compact"):
                    for gap in (8, 20, 36):
                        with self.subTest(location=location, kind=kind, gap=gap):
                            saved = prefs.save(path, dict(barLocation=location, barType=kind, barGap=gap))
                            self.assertEqual(prefs.load(path), saved)
                            self.assertEqual(saved["barGap"], gap)
                            self.assertEqual(saved["gap"], 20)

    def test_malformed_bar_options(self):
        for key, invalid in {
            "barLocation": ("center", "TOP", None, [], {}, True, 1),
            "barType": ("full", "Floating", None, [], {}, True, 1),
            "barGap": (0, 7, 37, True, 20.5, "20", None),
        }.items():
            for value in invalid:
                with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                    prefs.validate({key: value})

    def test_unknown_values_not_persisted(self):
        self.assertNotIn("command",prefs.validate({"command":"rm"}))

    def test_valid_values(self):
        result=prefs.validate({"accent":"#8FF0E0","gap":36,"widgetScale":.8,"dnd":True})
        self.assertEqual(result["gap"],36)
        self.assertTrue(result["dnd"])

    def test_atomic_roundtrip_permissions(self):
        with tempfile.TemporaryDirectory() as folder:
            p=Path(folder)/"permen/settings.json"
            self.assertEqual(prefs.load(p),prefs.DEFAULTS)
            prefs.save(p,{"gap":24})
            self.assertEqual(prefs.load(p)["gap"],24)
            self.assertEqual(stat.S_IMODE(p.stat().st_mode),0o600)
            self.assertEqual(list(p.parent.glob(".settings-*")),[])

    def test_corrupt_file_preserved(self):
        with tempfile.TemporaryDirectory() as folder:
            p=Path(folder)/"settings.json";p.write_text("not json")
            prefs.save(p,{})
            backups=list(p.parent.glob("settings.invalid-*.json"))
            self.assertEqual(len(backups),1)
            self.assertEqual(backups[0].read_text(),"not json")

    def test_oversize_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            p=Path(folder)/"settings.json";p.write_text(" "*16385)
            with self.assertRaises(ValueError):prefs.load(p)

    def test_not_object(self):
        for value in (None,[],"hello"):
            with self.assertRaises(ValueError):prefs.validate(value)


if __name__ == "__main__":unittest.main()
