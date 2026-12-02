"""Run isolated live-QML timing assertions without changing real playback."""
from pathlib import Path
import os
import json
import shutil
import subprocess
import tempfile


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="permen-lyrics-test-") as directory:
        target = Path(directory)
        fixture = target / "fixture.lrc"
        fixture.write_text("[00:02.00]Fixture alpha\n[00:05.00]Fixture beta\n[00:09.00]Fixture gamma\n")
        timing = target / "offsets.json"
        timing.write_text('{"offsets":{}}\n')
        shutil.copy2(root / "LyricsService.qml", target / "LyricsService.qml")
        shutil.copy2(root / "lyrics.py", target / "lyrics.py")
        source = (root / "tests/Timing.qml").read_text()
        source = source.replace('import ".." as Notch', 'import "."').replace("Notch.LyricsService", "LyricsService")
        source = source.replace("file:///tmp/permen-lyrics-timing-fixture.wav", (target / "fixture.wav").as_uri())
        source = source.replace("/tmp/permen-lyrics-test-offsets.json", str(timing))
        source = source.replace("/tmp/permen-lyrics-test-report.json", str(target / "report.json"))
        (target / "shell.qml").write_text(source)
        # Fixture lookups need no network and should leave no user cache entries.
        environment = dict(os.environ, XDG_CACHE_HOME=str(target / "cache"))
        result = subprocess.run(["qs", "--no-color", "-p", str(target / "shell.qml")],
                                capture_output=True, text=True, timeout=14, env=environment)
        output = result.stdout + result.stderr
        print(output, end="")
        report_path = target / "report.json"
        if result.returncode or not report_path.exists():
            raise SystemExit(1)
        report = json.loads(report_path.read_text())
        for check in report["results"]:
            print(("PASS: " if check["passed"] else "FAIL: ") + check["name"])
        if report["failed"] or len(report["results"]) < 10:
            raise SystemExit(1)
        print("ALL TIMING TESTS PASSED")


if __name__ == "__main__":
    main()