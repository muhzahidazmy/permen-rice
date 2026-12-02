"""Offline synthetic notification tests. Only temporary paths/HOME; no D-Bus."""
import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/notification-history.py"
SPEC = importlib.util.spec_from_file_location("notification_history", SCRIPT)
history = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(history)
NOW = 1800000000000


def row(key="synthetic", **updates):
    value = dict(key=key, timestamp=NOW, appName="Synthetic app", summary="Test", body="Text", urgency=1)
    value.update(updates)
    return value


class NotificationTests(unittest.TestCase):
    def test_missing_and_roundtrip(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "archive/notifications.json"
            self.assertEqual(history.load(path), [])
            history.save(path, [row()], now=NOW)
            self.assertEqual(history.load(path, now=NOW), [row()])
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(path.parent.stat().st_mode), 0o700)
            self.assertFalse(list(path.parent.glob(".notifications-*")))

    def test_bounded_newest_first_and_dedup(self):
        rows = [row(str(i), timestamp=NOW-i) for i in range(150)]
        result = history.normalize(rows + [row("0", summary="replacement")], now=NOW)
        self.assertEqual(len(result), 100)
        self.assertEqual(result[0]["summary"], "replacement")
        self.assertEqual(result[-1]["key"], "99")

    def test_default_seven_days_and_custom_retention(self):
        rows = [row("now"), row("boundary", timestamp=NOW-7*86400000),
                row("old", timestamp=NOW-7*86400000-1), row("future", timestamp=NOW+1)]
        self.assertEqual([r["key"] for r in history.normalize(rows, now=NOW)], ["now", "boundary"])
        self.assertEqual(len(history.normalize(rows, days=1, now=NOW)), 1)
        self.assertEqual(len(history.normalize(rows, days=30, now=NOW)), 3)

    def test_private_secret_transient_hints(self):
        for hint in ("private", "secret", "transient", "x-private", "x-kde-private", "x-gnome-secret"):
            for value in (True, 1, "true", "yes", "private", "secret"):
                with self.subTest(hint=hint, value=value):
                    self.assertEqual(history.normalize([row(hints={hint: value})], now=NOW), [])
        self.assertEqual(history.normalize([row(transient=True)], now=NOW), [])
        for hint in ("privacy", "visibility", "x-kde-privacy", "x-visibility"):
            for value in ("private", "secret", 1, 2):
                with self.subTest(hint=hint, value=value):
                    self.assertEqual(history.normalize([row(hints={hint: value})], now=NOW), [])

    def test_false_privacy_hints_allowed(self):
        for value in (False, 0, "false", "no", "0", ""):
            self.assertEqual(len(history.normalize([row(hints={"private": value})], now=NOW)), 1)

    def test_allowlist_no_actions_images_hints_or_bus_ids(self):
        value = row(actions=[{"identifier": "default"}], image="sensitive.png", appIcon="icon",
                    id=1234, hints={"unrelated": "secret payload"}, command="not executable")
        self.assertEqual(history.normalize([value], now=NOW), [row()])

    def test_text_bounds_and_plain_content(self):
        value = row(appName="a"*1000, summary="s"*1000, body="<img src='file:///synthetic'>" + "b"*9000)
        result = history.normalize([value], now=NOW)[0]
        for key, limit in history.TEXT_LIMITS.items():
            self.assertLessEqual(len(result[key]), limit)
        self.assertTrue(result["body"].startswith("<img"))

    def test_maximum_unicode_archive_is_readable(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "notifications.json"
            rows = [row(str(i), appName="😀"*128, summary="😀"*256, body="😀"*2048) for i in range(100)]
            history.save(path, rows, now=NOW)
            self.assertLessEqual(path.stat().st_size, history.MAX_BYTES)
            self.assertEqual(len(history.load(path, now=NOW)), 100)

    def test_invalid_records_are_dropped(self):
        values = (None, [], "text", {}, row(timestamp=True), row(timestamp=float("nan")),
                  row(timestamp=float("inf")), row(key=""), row(body={}), row(hints=[]))
        for value in values:
            with self.subTest(value=value):
                self.assertEqual(history.normalize([value], now=NOW), [])

    def test_invalid_days_and_root_rejected(self):
        for days in (0, 31, True, 1.5, "7"):
            with self.assertRaises(ValueError):
                history.normalize([], days=days)
        with self.assertRaises(ValueError):
            history.normalize({})

    def test_invalid_urgency_is_normal(self):
        for urgency in (True, 99, -1, "critical"):
            self.assertEqual(history.normalize([row(urgency=urgency)], now=NOW)[0]["urgency"], 1)


    def test_atomic_failure_keeps_old_file_and_cleans_temp(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "notifications.json"
            history.save(path, [row()], now=NOW)
            old = path.read_bytes()
            with mock.patch.object(history.os, "replace", side_effect=OSError("synthetic failure")):
                with self.assertRaises(OSError):
                    history.save(path, [row("new")], now=NOW)
            self.assertEqual(path.read_bytes(), old)
            self.assertFalse(list(path.parent.glob(".notifications-*")))

    def test_clear_persists_empty_without_resurrection(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "notifications.json"
            history.save(path, [row()], now=NOW)
            history.save(path, [], now=NOW)
            self.assertEqual(history.load(path, now=NOW), [])

    def test_existing_permissions_hardened(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "archive/notifications.json"
            history.save(path, [row()], now=NOW)
            path.chmod(0o644)
            history.load(path, now=NOW)
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)

    def test_corrupt_oversized_and_wrong_version(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "notifications.json"
            for content in ("not json", "[]", '{"version":2}', " "*(history.MAX_BYTES+1)):
                path.write_text(content)
                with self.assertRaises(ValueError):
                    history.load(path)

    def test_symlink_refused_without_touching_target(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "target.json"
            target.write_text("untouched")
            path = Path(folder) / "notifications.json"
            path.symlink_to(target)
            with self.assertRaises(OSError):
                history.load(path)
            with self.assertRaises(ValueError):
                history.save(path, [])
            self.assertEqual(target.read_text(), "untouched")

    def cli(self, home, action, payload="", *args):
        return subprocess.run([sys.executable, str(SCRIPT), action, *args], input=payload,
                              text=True, capture_output=True, env={**os.environ, "HOME": home}, check=False)

    def test_cli_temporary_home_save_read_prune_disable(self):
        with tempfile.TemporaryDirectory() as folder:
            now = int(time.time()*1000)
            payload = [row(timestamp=now, actions=["not stored"], image="not stored"),
                       row("expired", timestamp=now-8*86400000)]
            result = self.cli(folder, "save", json.dumps(payload))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(result.stdout)["historyCount"], 1)
            result = self.cli(folder, "read")
            self.assertEqual(json.loads(result.stdout)["historyCount"], 1)
            self.assertNotIn("actions", result.stdout)
            self.assertTrue(json.loads(self.cli(folder, "save", "[]").stdout)["ok"])
            self.assertEqual(json.loads(self.cli(folder, "read").stdout)["history"], [])

    def test_cli_bad_input_error_does_not_echo_content(self):
        with tempfile.TemporaryDirectory() as folder:
            result = self.cli(folder, "save", "SENSITIVE-SYNTHETIC-NOT-JSON")
            self.assertEqual(result.returncode, 1)
            data = json.loads(result.stdout)
            self.assertFalse(data["ok"])
            self.assertTrue(data["error"])
            self.assertNotIn("SENSITIVE", result.stdout + result.stderr)

    def test_qml_privacy_readiness_and_replacement_contract(self):
        import re
        service = (ROOT / "Notifs.qml").read_text()
        popups = (ROOT / "NotifPopups.qml").read_text()
        hints_text = re.search(r"extraHints:\s*\[([^]]+)\]", service).group(1)
        hints = set(re.findall(r'"([^"]+)"', hints_text))
        for prefix in ("", "x-", "x-kde-", "x-gnome-", "x-canonical-", "x-permen-"):
            for name in ("private", "secret", "privacy", "visibility"):
                self.assertIn(prefix + name, hints)
        self.assertIn("if (!Settings.ready) return", service)
        self.assertIn("if (Settings.ready && !ns.dnd)", service)
        self.assertIn("visible: Settings.ready &&", popups)
        for signal in ("onHintsChanged", "onTransientChanged", "onSummaryChanged", "onBodyChanged"):
            self.assertIn(signal + "()", service)
        self.assertIn("id: retryTimer", service)
        self.assertIn("Math.min(30000, ns.retryDelay * 2)", service)
        self.assertIn("retryTimer.restart()", service)

    def test_qml_integration_contract(self):
        # Static contracts only: never load QML or create a notification server in tests.
        service = (ROOT / "Notifs.qml").read_text()
        center = (ROOT / "NotifCenter.qml").read_text()
        card = (ROOT / "NotifCard.qml").read_text()
        popups = (ROOT / "NotifPopups.qml").read_text()
        self.assertIn("property bool dnd: Settings.dnd", service)
        self.assertIn("if (Settings.dnd !== dnd) Settings.dnd = dnd", service)
        self.assertIn("if (ns.dnd !== Settings.dnd) ns.dnd = Settings.dnd", service)
        self.assertIn("keepOnReload: true", service)
        self.assertIn("n.tracked = true", service)
        self.assertIn("privateHint(n.hints)", service)
        self.assertIn("extraHints:", service)
        self.assertIn("Settings.notificationHistory", service)
        self.assertIn("Settings.historyDays", service)
        for name in ("summary", "historyCount", "liveCount", "error"):
            self.assertRegex(service, r"property \w+ " + name + r"\b")
        self.assertIn("Settings.dnd = !Settings.dnd", center)
        self.assertNotIn("Notifs.dnd =", center)
        self.assertIn("WlrLayershell.keyboardFocus:", center)
        self.assertIn("Keys.onEscapePressed", center)
        self.assertIn("activeFocusOnTab: true", center)
        self.assertIn("Accessible.role: Accessible.Dialog", center)
        self.assertIn("!Settings.dnd", popups)
        self.assertIn("liveNotif ? liveNotif.actions", card)
        self.assertIn("if (!card.liveNotif) return", card)
        self.assertIn("Text.PlainText", card)
        self.assertNotIn("record.actions", card)
        self.assertNotIn("record.image", card)


if __name__ == "__main__":
    unittest.main()
