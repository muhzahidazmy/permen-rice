"""Real qs/QML persistence tests; all files, runtime and subprocesses are isolated.

Run: python3 -B -m unittest discover -s tests -p test_settings_qml.py -v
Requires an existing qs with Qt's offscreen plugin; installs nothing. Missing qs
is skipped, but a broken QML load, early exit or absent RESULT is a failure.
"""
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
QS = shutil.which("qs")

ROUNDTRIP_QML = """import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    // Force singleton construction before the first timer, not at mutation time.
    property bool settingsReady: Settings.ready
    property bool mutate: __MUTATE__
    property int stage: 0
    property int quietTicks: 0
    property bool sawSaving: false
    Window { visible: true; width: 1; height: 1 }
    function snapshot() {
        return {ready: Settings.ready, saving: Settings.saving,
                error: Settings.error, values: Settings.values,
                sawSaving: root.sawSaving};
    }
    Timer {
        running: true; interval: 8000
        onTriggered: { console.error("TIMEOUT", JSON.stringify(root.snapshot())); Qt.quit(); }
    }
    Timer {
        running: true; repeat: true; interval: 50
        onTriggered: {
            if (!root.settingsReady) return;
            if (Settings.error !== "") {
                console.error("FAILED", JSON.stringify(root.snapshot())); Qt.quit(); return;
            }
            if (root.stage === 0) {
                console.warn("LOADED", JSON.stringify(root.snapshot()));
                root.stage = 1;
                if (root.mutate) {
                    const before = JSON.stringify(Settings.values);
                    if (Settings.configureBar("middle","floating",20)
                        || Settings.configureBar("left","unknown",20)
                        || Settings.configureBar("left","floating",7)
                        || Settings.configureBar("left","floating",true)
                        || JSON.stringify(Settings.values) !== before) {
                        console.warn("FAILED", "invalid bar request changed preferences"); Qt.quit(); return;
                    }
                    Settings.gap = 26;
                    Settings.music = false;
                    Settings.dnd = true;
                    Settings.accent = "#8FF0E0";
                    Settings.configureBar("left","docked",36);
                    Settings.resetBar();
                    if (Settings.barLocation !== "top" || Settings.barType !== "floating" || Settings.barGap !== 20
                        || Settings.gap !== 26 || Settings.music || !Settings.dnd || String(Settings.accent).toUpperCase() !== "#8FF0E0") {
                        console.warn("FAILED", "scoped bar reset changed unrelated preferences"); Qt.quit(); return;
                    }
                    if (!Settings.configureBar("right","compact",8)) {
                        console.warn("FAILED", "valid bar request rejected"); Qt.quit(); return;
                    }
                }
            }
            if (Settings.saving) {
                root.sawSaving = true;
                root.quietTicks = 0;
                return;
            }
            // Do not mistake pre-save idle for completion. Allow result collection
            // to settle after Process.running transitions back to false.
            if (root.mutate && !root.sawSaving) return;
            if (++root.quietTicks < 5) return;
            console.warn("RESULT", JSON.stringify(root.snapshot()));
            Qt.quit();
        }
    }
}
"""


@unittest.skipUnless(QS, "qs executable is not installed")
class SettingsQmlTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="permen-settings-qml-")
        self.addCleanup(temporary.cleanup)
        self.folder = Path(temporary.name)
        # Never connect to the compositor, session bus or running shell. Also
        # discard inherited Qt logging/style settings and qs config overrides.
        self.env = {
            key: value for key, value in os.environ.items()
            if not key.startswith(("QT_", "QS_")) and key not in (
                "DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET",
                "DBUS_SESSION_BUS_ADDRESS", "DBUS_STARTER_ADDRESS",
                "DBUS_STARTER_BUS_TYPE",
            )
        }
        for key in ("HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                    "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
            directory = self.folder / key
            directory.mkdir(mode=0o700)
            self.env[key] = str(directory)
        self.env.update(
            QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
            QT_QPA_PLATFORMTHEME="basic", QT_STYLE_OVERRIDE="Fusion",
            DBUS_SESSION_BUS_ADDRESS="unix:path=" + str(self.folder / "no-bus"),
            PYTHONDONTWRITEBYTECODE="1",
        )

    def run_qml(self, text):
        shell = self.folder / "shell.qml"
        shell.write_text(text)
        try:
            process = subprocess.run(
                [QS, "--no-color", "--log-rules", "qml.debug=true;qml.info=true",
                 "--path", str(shell)],
                env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                text=True, timeout=12,
            )
        except subprocess.TimeoutExpired as error:
            self.fail(f"qs exceeded 12s timeout; output: {error.stdout!r}")
        self.assertEqual(process.returncode, 0, process.stdout)
        self.assertNotIn("TIMEOUT", process.stdout, process.stdout)
        self.assertNotIn("FAILED", process.stdout, process.stdout)
        return process.stdout

    def result(self, output, marker):
        lines = [line.split(marker + " ", 1)[1] for line in output.splitlines()
                 if marker + " " in line]
        self.assertEqual(len(lines), 1, output)
        return json.loads(lines[0])

    def test_shellroot_timer_needs_no_window(self):
        output = self.run_qml('''import Quickshell
import QtQuick
ShellRoot {
    Timer { running: true; interval: 100; onTriggered: {
        console.warn('RESULT', JSON.stringify({timerFired: true})); Qt.quit();
    } }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"timerFired": True})


    def test_settings_write_restart_roundtrip(self):
        settings_path = self.folder / "data" / "settings.json"
        helper_path = self.folder / "preferences.py"
        theme_path = self.folder / "theme-disabled.py"
        theme_marker = self.folder / "unexpected-theme-call"
        helper = (ROOT / "scripts/preferences.py").read_text()
        original_path = 'Path.home() / ".local/share/permen/settings.json"'
        self.assertEqual(helper.count(original_path), 1,
                         "Review isolation if the helper's path changes")
        helper_path.write_text(helper.replace(
            original_path, f"Path({str(settings_path)!r})"))
        settings = (ROOT / "Settings.qml").read_text()
        for original, replacement in (
            ('Quickshell.shellDir + "/scripts/preferences.py"', json.dumps(str(helper_path))),
            ('Quickshell.shellDir + "/scripts/theme-sync.py"', json.dumps(str(theme_path))),
        ):
            self.assertIn(original, settings,
                          "Review isolation if Settings process paths change")
            settings = settings.replace(original, replacement)
        self.assertNotIn(str(ROOT / "scripts"), settings)
        (self.folder / "Settings.qml").write_text(settings)
        # Even an accidental theme invocation cannot reach the real helper.
        theme_path.write_text(
            "from pathlib import Path\n"
            f"Path({str(theme_marker)!r}).touch()\n"
            "raise SystemExit('Theme sync forbidden in settings test')\n")
        self.assertFalse(settings_path.exists())
        expected_changes = dict(barLocation="right", barType="compact", barGap=8, gap=26, music=False, dnd=True, accent="#8FF0E0")
        first = self.run_qml(ROUNDTRIP_QML.replace("__MUTATE__", "true"))
        loaded = self.result(first, "LOADED")
        self.assertTrue(loaded["ready"], first)
        for key, value in dict(barLocation="top", barType="floating", barGap=20, gap=20, music=True, dnd=False, accent="#D4FF3F").items():
            self.assertEqual(loaded["values"][key], value, first)
        saved = self.result(first, "RESULT")
        self.assertTrue(saved["sawSaving"], first)
        self.assertTrue(saved["ready"], first)
        self.assertFalse(saved["saving"], first)
        self.assertEqual(saved["error"], "", first)
        for key, value in expected_changes.items():
            self.assertEqual(saved["values"][key], value, first)
        self.assertTrue(settings_path.is_file(), first)
        disk_bytes = settings_path.read_bytes()
        disk = json.loads(disk_bytes)
        self.assertEqual(disk, saved["values"], first)
        self.assertEqual(stat.S_IMODE(settings_path.stat().st_mode), 0o600)
        self.assertEqual(list(settings_path.parent.glob(".settings-*")), [])
        disk_stat = settings_path.stat()
        # A separate qs process, not a QML hot reload or Python helper read.
        second = self.run_qml(ROUNDTRIP_QML.replace("__MUTATE__", "false"))
        reloaded = self.result(second, "LOADED")
        restarted = self.result(second, "RESULT")
        for snapshot in (reloaded, restarted):
            self.assertTrue(snapshot["ready"], second)
            self.assertFalse(snapshot["saving"], second)
            self.assertEqual(snapshot["error"], "", second)
            self.assertEqual(snapshot["values"], disk, second)
        self.assertFalse(restarted["sawSaving"], second)
        self.assertEqual(settings_path.read_bytes(), disk_bytes)
        self.assertEqual(settings_path.stat().st_mtime_ns, disk_stat.st_mtime_ns)
        self.assertEqual(settings_path.stat().st_ino, disk_stat.st_ino)
        self.assertFalse(theme_marker.exists(), "Unexpected theme process execution")
        # Opt-in evidence without making the normal test run noisy.
        if os.environ.get("PERMEN_QML_TEST_VERBOSE") == "1":
            print("\nWRITE PROCESS:\n" + first)
            print("DISK: " + disk_bytes.decode().strip())
            print("RESTART PROCESS:\n" + second)


if __name__ == "__main__":
    unittest.main()
