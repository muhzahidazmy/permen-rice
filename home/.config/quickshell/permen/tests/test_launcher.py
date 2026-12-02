"""Offline regressions; all clipboard values are synthetic and tools are fakes.

Never invokes the user's wl-paste/wl-copy, IPC targets, apps or file opener.
"""
import importlib.util
import json
import os
from pathlib import Path
import socket
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


search = load("launcher_search", "launcher-search.py")
clips = load("clipboard_history", "clipboard-history.py")


class CalculatorTests(unittest.TestCase):
    def test_arithmetic(self):
        for expr, expected in [("(24+8)/2", "16"), ("-4 + +6", "2"), ("2**8", "256"),
                               ("17//5", "3"), ("17%5", "2"), ("1.5*2", "3"), ("2**-2", "0.25")]:
            with self.subTest(expr=expr):
                self.assertEqual(search.calculate(expr), expected)

    def test_whitelist_rejects_code(self):
        for expr in ["__import__('os').system('true')", "abs(-2)", "(1).__class__", "[1][0]",
                     "True+1", "1<<2", "'a'*4", "[x for x in range(9)]", "1j", "1<2"]:
            with self.subTest(expr=expr), self.assertRaises(ValueError):
                search.calculate(expr)

    def test_limits(self):
        for expr in ["2**999999999", "9**9**9", "1e101", "1e999", "0**-1", "1/0", "1+" * 200,
                     "-" * 100 + "1", "2**0.5 + 1e101", "(-1)**0.5"]:
            with self.subTest(expr=expr), self.assertRaises(ValueError):
                search.calculate(expr)

    def test_incomplete(self):
        for expr in ["", "(", "1+", "1\n2"]:
            with self.assertRaises(ValueError):
                search.calculate(expr)

    def test_cli_unknown_error_visible(self):
        output = subprocess.check_output([sys.executable, str(ROOT / "scripts/launcher-search.py"), "unknown", "x"])
        self.assertIn("error", json.loads(output))


class FilesTests(unittest.TestCase):
    def test_no_hidden_or_symlink_traversal(self):
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as outside:
            root = Path(tmp)
            (root / "Docs").mkdir()
            (root / "Docs/needle.txt").write_text("synthetic")
            (root / ".private").mkdir()
            (root / ".private/needle-secret").touch()
            (root / ".needle-hidden").touch()
            (Path(outside) / "needle-outside").touch()
            (root / "linked").symlink_to(outside, target_is_directory=True)
            (root / "needle-link").symlink_to(root / "Docs/needle.txt")
            value = search.file_search("NEEDLE", root, seconds=1)
            self.assertEqual([x["title"] for x in value["items"]], ["needle.txt"])

    def test_uri_and_no_execution(self):
        with tempfile.TemporaryDirectory() as tmp:
            name = "a;$(echo nope) #.txt"
            path = Path(tmp) / name
            path.touch()
            entry = search.file_search("nope", tmp, seconds=1)["items"][0]
            self.assertEqual(entry["argv"], ["xdg-open", path.as_uri()])
            self.assertNotIn(" ", entry["argv"][1])

    def test_entry_depth_time_and_result_bounds(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for i in range(30):
                (root / ("match" + str(i))).touch()
            self.assertLessEqual(len(search.file_search("match", root, seconds=1)["items"]), 8)
            limited = search.file_search("match", root, max_entries=3, seconds=1)
            self.assertLessEqual(limited["scanned"], 3)
            self.assertTrue(limited["limited"])
            self.assertTrue(search.file_search("match", root, seconds=0)["limited"])
            (root / "deep").mkdir()
            (root / "deep/match-inside").touch()
            self.assertNotIn("match-inside", [x["title"] for x in search.file_search("inside", root, max_depth=0)["items"]])

    def test_empty_no_scan(self):
        with mock.patch.object(search.os, "scandir", side_effect=AssertionError("must not scan")):
            self.assertEqual(search.file_search("")["items"], [])


class CommandTests(unittest.TestCase):
    def test_desktop_exact_contract(self):
        for page in ["settings", "help", "capture", "workflows"]:
            entry = search.commands(page)["items"][0]
            self.assertEqual(entry["argv"], ["qs", "-c", "permen", "ipc", "call", "desktop", "open", page])

    def test_no_query_execution(self):
        for query in ["; rm -rf ~", "$(id)", "sh -c true", "not-a-command"]:
            self.assertEqual(search.commands(query)["items"], [])
        for query, target, method in [("caffeine", "idle", "caffeine"), ("lock", "idle", "lock"),
                                      ("notifications", "notifs", "toggle"), ("bluetooth", "control", "page")]:
            argv = search.commands(query)["items"][0]["argv"]
            self.assertEqual(argv[5:7], [target, method])


class ClipboardTests(unittest.TestCase):
    def test_sensitive_hints_and_patterns(self):
        for hint in ["sensitive", "nil", "clear", "unknown"]:
            self.assertFalse(clips.acceptable("synthetic ordinary text", hint))
        for text in ["password=synthetic", "API_KEY: synthetic", "Bearer synthetic", "123456",
                     "-----BEGIN PRIVATE KEY-----", "A" * 40, "\x00test", "x" * (clips.MAX_BYTES + 1)]:
            self.assertFalse(clips.acceptable(text))
        self.assertTrue(clips.acceptable("Synthetic grocery list: bread, oranges"))

    def test_ram_bounds_dedup_and_expiry(self):
        now = [0]
        history = clips.History(clock=lambda: now[0])
        for i in range(60):
            history.add("synthetic entry " + str(i))
        self.assertEqual(len(history.entries), clips.MAX_ENTRIES)
        history.add("synthetic entry 59")
        self.assertEqual(len(history.entries), clips.MAX_ENTRIES)
        self.assertLessEqual(len(history.listing()), 8)
        self.assertEqual(history.get(history.entries[0]["id"]), "synthetic entry 59")
        now[0] = clips.TTL + 1
        self.assertEqual(history.listing(), [])

    def test_listing_only_previews_and_ids(self):
        history = clips.History()
        history.add("synthetic line\nsecond line")
        entry = history.listing("SECOND")[0]
        self.assertNotIn("text", entry)
        self.assertNotIn("\n", entry["title"])
        self.assertRegex(entry["id"], r"^[a-f0-9]{32}$")

    def test_private_runtime_permissions(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": tmp}):
            path = clips.runtime_path()
            self.assertEqual(stat.S_IMODE(path.parent.stat().st_mode), 0o700)
            path.parent.rmdir()
            path.parent.symlink_to(tmp, target_is_directory=True)
            with self.assertRaises(RuntimeError):
                clips.runtime_path()

    def test_watcher_with_fake_tools_only(self):
        # Fake executables replace PATH entirely: no real clipboard access is possible.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            tools = root / "bin"
            tools.mkdir()
            paste = tools / "wl-paste"
            paste.write_text("#!" + sys.executable + "\nimport time\ntime.sleep(30)\n")
            copy = tools / "wl-copy"
            copy.write_text("#!" + sys.executable + "\nimport sys\nfrom pathlib import Path\nPath(" + repr(str(root / "fake-copy")) + ").write_bytes(sys.stdin.buffer.read())\n")
            paste.chmod(0o700)
            copy.chmod(0o700)
            env = dict(os.environ, PATH=str(tools), XDG_RUNTIME_DIR=tmp)
            process = subprocess.Popen([sys.executable, str(ROOT / "scripts/clipboard-history.py"), "watch"],
                                       env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            try:
                path = root / "permen-clipboard/history.sock"
                deadline = time.monotonic() + 3
                while not path.exists() and process.poll() is None and time.monotonic() < deadline:
                    time.sleep(0.02)
                self.assertTrue(path.exists())
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
                with mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": tmp}):
                    clips.request({"op": "ingest", "text": "synthetic test payload"})
                    items = clips.request({"op": "list"})["items"]
                    self.assertEqual(len(items), 1)
                    self.assertTrue(clips.request({"op": "copy", "id": items[0]["id"]})["ok"])
                    self.assertEqual((root / "fake-copy").read_text(), "synthetic test payload")
                    self.assertIn("error", clips.request({"op": "unknown"}))
                    clips.request({"op": "clear"})
                    self.assertEqual(clips.request({"op": "list"})["items"], [])
                self.assertEqual({p.name for p in path.parent.iterdir()}, {"history.sock", "history.lock"})
            finally:
                process.terminate()
                out, err = process.communicate(timeout=4)
                self.assertEqual(out, b"")
                self.assertEqual(err, b"")
            self.assertFalse(path.exists())


if __name__ == "__main__":
    unittest.main()