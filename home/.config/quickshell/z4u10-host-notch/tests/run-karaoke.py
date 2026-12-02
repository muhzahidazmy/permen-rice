"""Exercise both real QML lyric reels without touching playback or user offsets."""
from pathlib import Path
import json
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = '''import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: test
    property int tick: 0
    property var results: []
    function check(ok, name) { results = results.concat([{passed: !!ok, name: name}]); }
    FileView { id: report; path: "REPORT"; atomicWrites: true }
    PanelWindow {
        implicitWidth: 1; implicitHeight: 1; color: "transparent"; mask: Region {}
        KaraokeLines {
            id: reel; width: 400; height: 192
            lines: [{time: 1, text: "Alpha"}, {time: 3, text: "Beta"}, {time: 8, text: "Gamma"}]
            currentIndex: 0
        }
    }
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            test.tick++;
            const actual = () => reel.children[0].y;
            if (test.tick === 5) {
                test.check(Math.abs(actual() - reel.targetY) < 0.1, "initial line is centered");
                reel.currentIndex = 1;
            }
            if (test.tick === 6) {
                test.check(reel.moving, "line change is animated, not replaced");
                test.check(actual() > reel.targetY && actual() < reel.targetY + reel.rowHeight, "intermediate position lies between lines");
            }
            if (test.tick === 10) {
                test.check(!reel.moving && Math.abs(actual() - reel.targetY) < 0.1, "motion settles on timestamped line");
                reel.currentIndex = 0;
            }
            if (test.tick === 11) test.check(reel.moving, "backward seek animates in reverse");
            if (test.tick === 15) {
                reel.animated = false; reel.currentIndex = 2;
                test.check(!reel.moving && Math.abs(actual() - reel.targetY) < 0.1, "hidden widget updates without animation");
                reel.reducedMotion = true; reel.animated = true; reel.currentIndex = 0;
                test.check(!reel.moving, "reduced motion skips spatial transition");
                reel.lines = [{time: 0, text: "New track"}];
            }
            if (test.tick === 17) {
                test.check(reel.lines.length === 1 && reel.settled, "track replacement resets cleanly");
                report.setText(JSON.stringify(test.results)); report.waitForJob(); Qt.quit();
            }
        }
    }
}
'''


def main():
    for component in [ROOT / "KaraokeLines.qml", ROOT.parent / "permen/KaraokeLines.qml"]:
        with tempfile.TemporaryDirectory(prefix="permen-karaoke-test-") as directory:
            target = Path(directory)
            shutil.copy2(component, target / component.name)
            report = target / "report.json"
            (target / "shell.qml").write_text(SOURCE.replace("REPORT", str(report)))
            run = subprocess.run(["qs", "--no-color", "-p", str(target / "shell.qml")],
                                 capture_output=True, text=True, timeout=8)
            if run.returncode or not report.exists():
                raise SystemExit(run.stdout + run.stderr)
            results = json.loads(report.read_text())
            for result in results:
                print(f"{'PASS' if result['passed'] else 'FAIL'}: {component.parent.name}: {result['name']}")
            if len(results) != 8 or not all(item["passed"] for item in results):
                raise SystemExit(1)


if __name__ == "__main__":
    main()