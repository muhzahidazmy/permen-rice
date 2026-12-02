"""Offline theme-sync tests; every write stays in a temporary config tree."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("theme_sync", ROOT / "scripts/theme-sync.py")
theme = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(theme)

GTK3 = """@define-color accent_color #B9CDDF;
@define-color accent_bg_color #8FB3D1;
@define-color theme_selected_bg_color #8FB3D1;
"""
GTK4 = GTK3 + """:root {
  --accent-color: #B9CDDF;
  --accent-bg-color: #8FB3D1;
}
"""
FUZZEL = """[main]\nfont=Gabarito:size=11\n\n[colors]\nbackground=1b1330ff\ntext=fff6e8ff\nmatch=b7a4ffff\nselection=b7a4ffff\nselection-text=1b1330ff\nselection-match=1b1330ff\nborder=b7a4ffff\n"""


def make_tree(folder):
    root = Path(folder)
    for relative, content in (("gtk-3.0/gtk.css", GTK3),
                              ("gtk-4.0/gtk.css", GTK4),
                              ("fuzzel/fuzzel.ini", FUZZEL)):
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    return root


class ThemeSyncTests(unittest.TestCase):
    def test_only_whitelisted_accents_are_accepted(self):
        for accent in theme.ACCENTS:
            self.assertEqual(theme.validate_accent(accent), accent)
        for value in ("#d4ff3f", "#D4FF3F; evil", "red", ""):
            with self.subTest(value=value), self.assertRaises(ValueError):
                theme.validate_accent(value)

    def test_css_parser_ignores_comments_and_rejects_duplicate_active_tokens(self):
        source = "/* @define-color accent_color #BADBAD; */\n" + GTK3
        result = theme.render_gtk(source, "#8FF0E0")
        self.assertIn("/* @define-color accent_color #BADBAD; */", result)
        self.assertIn("@define-color accent_color #8FF0E0;", result)
        with self.assertRaises(ValueError):
            theme.render_gtk(GTK3 + "@define-color accent_color #111111;\n", "#8FF0E0")

    def test_fuzzel_parser_updates_accent_fields_without_global_replacement(self):
        source = FUZZEL + "\n[extra]\nvalue=b7a4ffff\n"
        result = theme.render_fuzzel(source, "#FFD15C")
        self.assertIn("background=1b1330ff", result)
        self.assertIn("match=ffd15cff", result)
        self.assertIn("[extra]\nvalue=b7a4ffff", result)

    def test_sync_is_atomic_backed_up_and_idempotent(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            before = {path: path.read_bytes() for path in root.rglob("*") if path.is_file()}
            first = theme.sync("#8FF0E0", root)
            self.assertEqual(len(first["changed"]), 3)
            self.assertEqual(len(first["backups"]), 3)
            for backup in first["backups"]:
                backup_path = Path(backup)
                original = backup_path.name.split(".bak-theme-", 1)[0]
                self.assertEqual(backup_path.read_bytes(), before[root / backup_path.relative_to(root).parent / original])
            backup_count = len(list(root.rglob("*.bak-theme-*")))
            second = theme.sync("#8FF0E0", root)
            self.assertEqual(second, {"changed": [], "backups": []})
            self.assertEqual(len(list(root.rglob("*.bak-theme-*"))), backup_count)
            self.assertEqual(list(root.rglob(".theme-sync-*")), [])

    def test_sync_rejects_missing_or_symlink_targets_before_writing(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            (root / "fuzzel/fuzzel.ini").unlink()
            with self.assertRaises(OSError):
                theme.sync("#D4FF3F", root)
            self.assertEqual(list(root.rglob("*.bak-theme-*")), [])

    def test_symlink_refused_without_touching_destination(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            target = root / "gtk-3.0/gtk.css"
            destination = root / "original.css"
            target.rename(destination)
            target.symlink_to(destination)
            with self.assertRaises(OSError):
                theme.sync("#D4FF3F", root)
            self.assertEqual(destination.read_text(), GTK3)
            self.assertEqual(list(root.rglob("*.bak-theme-*")), [])

    def test_all_backup_failures_precede_replacements(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            with mock.patch.object(theme, "_backup", side_effect=OSError("backup failed")), \
                    mock.patch.object(theme, "_atomic_replace") as replace:
                with self.assertRaises(OSError):
                    theme.sync("#D4FF3F", root)
                replace.assert_not_called()

    def test_replace_failure_preserves_original_and_cleans_staging(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            with mock.patch.object(theme.os, "replace", side_effect=OSError("replace failed")):
                with self.assertRaises(OSError):
                    theme.sync("#D4FF3F", root)
            self.assertEqual((root / "gtk-3.0/gtk.css").read_text(), GTK3)
            self.assertEqual((root / "gtk-4.0/gtk.css").read_text(), GTK4)
            self.assertEqual(len(list(root.rglob("*.bak-theme-*"))), 3)
            self.assertEqual(list(root.rglob(".theme-sync-*")), [])

    def test_cli_rejects_unlisted_accent_without_touching_live_config(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            command = [sys.executable, str(ROOT / "scripts/theme-sync.py"),
                       "--accent", "#FFFFFF", "--config-root", str(root)]
            result = subprocess.run(command, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(list(root.rglob("*.bak-theme-*")), [])

    def test_repeat_sync_does_not_rewrite_or_backup(self):
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            theme.sync("#FFD15C", root)
            mtimes = {path: path.stat().st_mtime_ns for path in root.rglob("*.css")}
            time.sleep(0.01)
            theme.sync("#FFD15C", root)
            self.assertEqual(mtimes, {path: path.stat().st_mtime_ns for path in root.rglob("*.css")})

    def test_gtk_parser_when_installed(self):
        try:
            import gi  # noqa: F401
        except ImportError:
            self.skipTest("PyGObject is unavailable")
        with tempfile.TemporaryDirectory() as folder:
            root = make_tree(folder)
            for version, relative in (("3.0", "gtk-3.0/gtk.css"), ("4.0", "gtk-4.0/gtk.css")):
                # Parse temporary copies of the complete stylesheets, including selectors.
                source = ROOT.parents[1] / relative
                if source.is_file():
                    (root / relative).write_bytes(source.read_bytes())
                probe = subprocess.run(
                    [sys.executable, "-B", "-c", (
                        "import gi, sys; gi.require_version('Gtk', sys.argv[1]); "
                        "from gi.repository import Gtk; p = Gtk.CssProvider(); errors = []; "
                        "p.connect('parsing-error', lambda p, section, error: errors.append(str(error))); "
                        "p.load_from_path(sys.argv[2]); print(errors); sys.exit(bool(errors))"
                    ), version, str(root / relative)], capture_output=True, text=True)
                if probe.returncode != 0 and ("Namespace Gtk not available" in probe.stderr or
                                             "not available" in probe.stderr):
                    self.skipTest(f"GTK {version} is unavailable")
                self.assertEqual(probe.returncode, 0, probe.stdout + probe.stderr)


if __name__ == "__main__":
    unittest.main()
