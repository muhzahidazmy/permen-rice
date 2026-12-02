"""Real offscreen QML lifecycle with a fake backend; no Wayland/clipboard access."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
QS = shutil.which("qs")


@unittest.skipUnless(QS, "qs not installed")
class CaptureQmlTests(unittest.TestCase):
    def test_capability_guards_and_owned_start_stop(self):
        with tempfile.TemporaryDirectory(prefix="permen-capture-qml-") as temporary:
            folder = Path(temporary)
            env = {k: v for k, v in os.environ.items()
                   if not k.startswith(("QT_", "QS_")) and k not in
                   ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "DBUS_SESSION_BUS_ADDRESS")}
            for key in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_RUNTIME_DIR"):
                path = folder / key
                path.mkdir(mode=0o700)
                env[key] = str(path)
            env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       QT_QPA_PLATFORMTHEME="basic", QT_STYLE_OVERRIDE="Fusion",
                       DBUS_SESSION_BUS_ADDRESS="unix:path=" + str(folder / "no-bus"))
            backend = folder / "backend.py"
            calls = folder / "calls.jsonl"
            backend.write_text('''import json, sys
from pathlib import Path
with Path(__file__).with_name("calls.jsonl").open("a") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
if sys.argv[1] == "status":
    print(json.dumps({"ok":True,"availability":{"region":True,"full":True,"window":True,"recording":True,"audio":False,"annotation":False}}),flush=True)
elif sys.argv[1:] == ["start-recording","false"]:
    print(json.dumps({"ok":True,"recording":True,"seconds":2}),flush=True)
    command=sys.stdin.readline().strip()
    print(json.dumps({"ok":command=="stop","recording":False,"file":"/synthetic/result.webm","message":"synthetic finalized"}),flush=True)
else:
    raise SystemExit("unexpected backend operation")
''')
            capture = (ROOT / "Capture.qml").read_text().replace(
                'Quickshell.shellDir + "/scripts/capture.py"', json.dumps(str(backend)))
            (folder / "Capture.qml").write_text(capture)
            for name, body in {
                "Desktop": "function close() {}",
                "Control": "property bool open: false",
                "Launcher": "property bool open: false",
                "Notifs": "property bool centerOpen: false",
            }.items():
                (folder / (name + ".qml")).write_text(
                    "pragma Singleton\nimport Quickshell\nSingleton { " + body + " }\n")
            (folder / "shell.qml").write_text('''import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    property var boot: Capture.availability
    property int stage: 0
    property int annotationSignals: 0
    Window { visible: true; width: 1; height: 1 }
    Connections { target: Capture; function onAnnotateRequested(path) { root.annotationSignals++; } }
    Timer { interval: 8000; running: true; onTriggered: { console.warn("TIMEOUT"); Qt.quit(); } }
    Timer {
        interval: 25; running: true; repeat: true
        onTriggered: {
            if (root.stage === 0 && Capture.availability.region && !Capture.busy) {
                Capture.lastFile = "/synthetic/input.png";
                Capture.annotateLast();
                Capture.startRecording(true);
                console.warn("GUARDS", JSON.stringify({annotationSignals:root.annotationSignals,
                    busy:Capture.busy,recording:Capture.recording,message:Capture.message}));
                root.stage = 1;
                Capture.startRecording(false);
            } else if (root.stage === 1 && Capture.recording) {
                console.warn("STARTED", JSON.stringify({recording:Capture.recording,seconds:Capture.seconds}));
                root.stage = 2;
                Capture.stop();
            } else if (root.stage === 2 && !Capture.busy && !Capture.recording) {
                console.warn("RESULT", JSON.stringify({file:Capture.lastFile,message:Capture.message,seconds:Capture.seconds}));
                Qt.quit();
            }
        }
    }
}
''')
            result = subprocess.run([QS, "--no-color", "--path", str(folder)], env=env,
                                    capture_output=True, text=True, timeout=12)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertNotIn("TIMEOUT", output)
            def marker(name):
                rows = [line.split(name + " ", 1)[1] for line in output.splitlines() if name + " " in line]
                self.assertEqual(len(rows), 1, output)
                return json.loads(rows[0])
            guards = marker("GUARDS")
            self.assertEqual(guards["annotationSignals"], 0)
            self.assertFalse(guards["busy"])
            self.assertFalse(guards["recording"])
            self.assertIn("audio tidak tersedia", guards["message"])
            self.assertEqual(marker("STARTED"), {"recording": True, "seconds": 2})
            final = marker("RESULT")
            self.assertEqual(final["file"], "/synthetic/result.webm")
            self.assertEqual(final["message"], "synthetic finalized")
            self.assertEqual(final["seconds"], 0)
            self.assertEqual([json.loads(line) for line in calls.read_text().splitlines()],
                             [["status"], ["start-recording", "false"]])