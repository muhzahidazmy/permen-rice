"""Capture tests use fake commands and synthetic files only.

No compositor capture, recording, clipboard read, or real wf-recorder process is
started by this suite.
"""
import importlib.util
import io
import json
import os
from pathlib import Path
import signal
import stat
import subprocess
import sys
import time
import tempfile
import unittest
from unittest.mock import call, patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("capture", ROOT / "scripts/capture.py")
capture = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(capture)


class FakeCompleted:
    returncode = 0
    stdout = ""
    stderr = ""


PROTOCOLS = {"zwlr_screencopy_manager_v1"}
ENCODERS = {"libvpx", "libopus"}
CAPABILITIES = {"recording": True, "audio": True, "reason": ""}


class FakeClock:
    def __init__(self):
        self.now = 0.0
        self.sleeps = []

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.sleeps.append(seconds)
        self.now += seconds


# Executed only through an injected Popen. No recorder/compositor is invoked.
FAKE_RECORDER = '''import json, os, signal, sys, time
from pathlib import Path
args = sys.argv[1:]
path = Path(args[args.index("-f") + 1])
mode = os.environ.get("FAKE_MODE", "normal")
meta = path.with_suffix(".json")
def stop(signum, frame):
    with meta.open("a") as f:
        f.write(json.dumps({"signal": signum, "pid": os.getpid()}) + "\\n")
    if mode != "empty":
        path.write_bytes(b"synthetic webm finalized")
    sys.exit(0)
signal.signal(signal.SIGINT, stop)
meta.write_text(json.dumps({"argv": args, "pid": os.getpid()}) + "\\n")
if mode.startswith("startup"):
    path.write_bytes(b"synthetic invalid startup output")
    print("synthetic startup failed", file=sys.stderr, flush=True)
    sys.exit(0 if mode == "startup-zero" else 7)
path.with_suffix(".ready").write_text("ready")
while True:
    time.sleep(0.01)
'''


class CaptureTests(unittest.TestCase):
    def test_availability_requires_screencopy_for_recording(self):
        tools = lambda name: "/fake/" + name
        available = capture.availability(tools, {"wl_compositor"}, ENCODERS)
        self.assertTrue(available["region"])
        self.assertFalse(available["recording"])
        self.assertFalse(available["audio"])

        available = capture.availability(tools, PROTOCOLS, ENCODERS)
        self.assertTrue(available["recording"])
        self.assertTrue(available["audio"])

    def test_niri_commands_have_absolute_synthetic_destination(self):
        path = Path("/tmp/synthetic-capture.png")
        self.assertEqual(capture.screenshot_command("region", path), [
            "niri", "msg", "action", "screenshot", "--show-pointer", "false",
            "--path", str(path)])
        self.assertIn("screenshot-screen", capture.screenshot_command("full", path))
        self.assertIn("screenshot-window", capture.screenshot_command("window", path))
        with self.assertRaises(ValueError):
            capture.screenshot_command("slurp", path)

    def test_screenshot_accepts_only_fake_synthetic_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)

            def fake_run(command, **kwargs):
                Path(command[-1]).write_bytes(b"synthetic png bytes\x00\x00\x00\x00IEND\xaeB`\x82")
                return FakeCompleted()

            result = capture.take_screenshot("full", run=fake_run,
                                             which=lambda name: "/fake/niri",
                                             root=root)
            self.assertTrue(result["ok"])
            self.assertTrue(Path(result["file"]).read_bytes().startswith(b"synthetic"))
            self.assertEqual(Path(result["file"]).suffix, ".png")

    def test_recording_is_not_started_without_protocol(self):
        with patch.object(capture, "availability", return_value={"recording": False, "reason": "missing protocol"}), patch.object(capture.subprocess, "Popen") as launch:
            result = capture.record(False, popen=launch)
        self.assertFalse(result["ok"])
        launch.assert_not_called()

    def test_availability_checks_each_codec_and_reports_missing_prerequisites(self):
        tools = lambda name: "/fake/" + name
        for encoders, video, audio in [(set(), False, False),
                                       ({"libopus"}, False, False),
                                       ({"libvpx"}, True, False),
                                       (ENCODERS, True, True)]:
            with self.subTest(encoders=encoders):
                result = capture.availability(tools, PROTOCOLS, encoders)
                self.assertEqual(result["recording"], video)
                self.assertEqual(result["audio"], audio)
                for missing in ENCODERS - encoders:
                    self.assertIn(missing, result["reason"])
        result = capture.availability(lambda name: None, set(), set())
        for missing in ("wf-recorder", "zwlr_screencopy_manager_v1", "libvpx", "libopus"):
            self.assertIn(missing, result["reason"])

    def test_encoder_probe_parses_exact_names_and_fails_closed(self):
        text = " V....D libvpx VP8\n V....D libvpx-vp9 VP9\n A....D libopus Opus\n"
        with patch.object(capture.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, text, "")) as run:
            self.assertEqual(capture._probe_encoders(lambda name: "/fake/ffmpeg"), ENCODERS)
            self.assertEqual(run.call_args.args[0], ["ffmpeg", "-hide_banner", "-encoders"])
            self.assertEqual(run.call_args.kwargs["timeout"], 3)
            run.return_value = subprocess.CompletedProcess([], 0, " V....D libvpx-vp9 VP9\n", "")
            self.assertEqual(capture._probe_encoders(lambda name: "fake"), set())
            run.return_value = subprocess.CompletedProcess([], 1, text, "failed")
            self.assertEqual(capture._probe_encoders(lambda name: "fake"), set())
            run.side_effect = subprocess.TimeoutExpired("ffmpeg", 3)
            self.assertEqual(capture._probe_encoders(lambda name: "fake"), set())
            run.reset_mock()
            self.assertEqual(capture._probe_encoders(lambda name: None), set())
            run.assert_not_called()

    def test_annotation_requires_helper_and_importable_pillow(self):
        with patch.object(capture.Path, "is_file", return_value=True), patch.object(capture.importlib, "import_module") as load:
            self.assertTrue(capture.availability(lambda name: None, set(), set())["annotation"])
            self.assertEqual([call.args[0] for call in load.call_args_list],
                             ["PIL.Image", "PIL.ImageDraw", "PIL.ImageFont"])
            load.side_effect = ImportError("no Pillow")
            self.assertFalse(capture._annotation_available())
        with patch.object(capture.Path, "is_file", return_value=False), patch.object(capture.importlib, "import_module") as load:
            self.assertFalse(capture._annotation_available())
            load.assert_not_called()

    def test_unknown_kind_does_not_create_directories_or_run(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "absent" / "Pictures"
            with patch.object(capture.subprocess, "run") as run:
                with self.assertRaises(ValueError):
                    capture.take_screenshot("../unknown", run=run, root=root)
                with self.assertRaises(ValueError):
                    capture._new_path("../unknown", root=root)
                run.assert_not_called()
            self.assertFalse(root.parent.exists())

    def test_screenshot_cancellation_timeout_uses_fake_clock(self):
        for kind, timeout in [("region", 120), ("full", 8)]:
            with self.subTest(kind=kind), tempfile.TemporaryDirectory() as directory:
                clock = FakeClock()
                result = capture.take_screenshot(kind, run=lambda *a, **k: FakeCompleted(),
                    which=lambda name: "fake", root=Path(directory),
                    monotonic=clock.monotonic, sleep=clock.sleep)
                self.assertFalse(result["ok"])
                self.assertNotIn("file", result)
                self.assertIn("dibatalkan", result["message"])
                self.assertGreaterEqual(clock.now, timeout)
                self.assertLess(clock.now, timeout + 0.2)
                self.assertTrue(clock.sleeps)
                self.assertFalse(list(Path(directory).rglob("*.png")))

    def _run_fake_recording(self, audio=False, eof=False, mode="normal"):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            executable = root / "synthetic_recorder.py"
            executable.write_text(FAKE_RECORDER)
            children = []
            commands = []
            clock = FakeClock()

            def launch(command, **kwargs):
                commands.append((command, kwargs.copy()))
                child = subprocess.Popen([sys.executable, str(executable), *command[1:]],
                    env={**os.environ, "FAKE_MODE": mode}, **kwargs)
                children.append(child)
                path = Path(command[command.index("-f") + 1])
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    if path.with_suffix(".ready").exists() or child.poll() is not None:
                        break
                    time.sleep(0.005)
                else:
                    self.fail("synthetic recorder startup timed out")
                return child

            # A second synthetic process represents an unrelated user recorder.
            user_path = root / "unrelated.webm"
            unrelated = subprocess.Popen([sys.executable, str(executable), "-f", str(user_path)],
                env={**os.environ, "FAKE_MODE": "normal"}, stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            read_fd, write_fd = os.pipe()
            if not eof:
                os.write(write_fd, b"stop\n")
            os.close(write_fd)
            try:
                deadline = time.monotonic() + 5
                while not user_path.with_suffix(".ready").exists():
                    self.assertIsNone(unrelated.poll(), "unrelated synthetic child failed startup")
                    self.assertLess(time.monotonic(), deadline, "unrelated synthetic child startup timed out")
                    time.sleep(0.005)
                with os.fdopen(read_fd) as stream, patch.object(capture, "_focused_output", return_value="SYNTHETIC-1"), patch.object(capture, "emit") as emit, patch.object(capture.os, "killpg") as killpg:
                    result = capture.record(audio, popen=launch, root=root / "Pictures",
                        input_stream=stream, available=lambda: CAPABILITIES,
                        monotonic=clock.monotonic, sleep=clock.sleep)
                    events = [call.args[0] for call in emit.call_args_list]
                    killpg.assert_not_called()
                self.assertIsNone(unrelated.poll(), "unrelated recorder was signalled")
                self.assertEqual(len(children), 1)
                self.assertIsNotNone(children[0].poll(), "owned child was not reaped")
                command, kwargs = commands[0]
                self.assertEqual(command[:3], ["wf-recorder", "-c", "libvpx"])
                self.assertEqual(command[command.index("-o") + 1], "SYNTHETIC-1")
                self.assertTrue(kwargs["start_new_session"])
                self.assertEqual(kwargs["stdin"], subprocess.DEVNULL)
                path = Path(command[command.index("-f") + 1])
                meta = [json.loads(line) for line in path.with_suffix(".json").read_text().splitlines()]
                self.assertEqual(meta[0]["argv"], command[1:])
                self.assertNotEqual(meta[0]["pid"], unrelated.pid)
                if mode.startswith("startup"):
                    self.assertFalse(result["ok"])
                    self.assertNotIn("file", result)
                    self.assertEqual(events, [])
                    self.assertIn("synthetic startup failed", result["message"])
                else:
                    self.assertEqual(meta[1], {"signal": signal.SIGINT, "pid": children[0].pid})
                    self.assertTrue(events[0]["recording"])
                    self.assertEqual(result["ok"], mode != "empty")
                    if result["ok"]:
                        self.assertEqual(Path(result["file"]).read_bytes(), b"synthetic webm finalized")
                        self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
                        self.assertEqual(stat.S_IMODE(path.parent.stat().st_mode), 0o700)
                        self.assertEqual(stat.S_IMODE(path.parent.parent.stat().st_mode), 0o700)
                self.assertEqual("--audio" in command, audio)
                self.assertEqual("libopus" in command, audio)
                self.assertEqual("-C" in command, audio)
                self.assertEqual(clock.sleeps, [0.3])
            finally:
                for child in [*children, unrelated]:
                    if child.poll() is None:
                        child.kill()
                    child.wait(timeout=5)

    def test_real_synthetic_recorder_stops_gracefully_on_command(self):
        self._run_fake_recording()

    def test_real_synthetic_recorder_eof_stops_only_owned_child(self):
        self._run_fake_recording(eof=True)

    def test_real_synthetic_recorder_audio_is_explicit_opt_in(self):
        self._run_fake_recording(audio=True)

    def test_real_synthetic_recorder_startup_failure_never_reports_success(self):
        for mode in ("startup-error", "startup-zero"):
            with self.subTest(mode=mode):
                self._run_fake_recording(mode=mode)

    def test_real_synthetic_recorder_empty_output_is_failure(self):
        self._run_fake_recording(mode="empty")

    def test_screenshot_outputs_private_preserves_existing_pictures_permissions(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "Pictures"
            root.mkdir(mode=0o755)
            root.chmod(0o755)
            def run(command, **kwargs):
                path = Path(command[-1])
                path.write_bytes(b"synthetic\x00\x00\x00\x00IEND\xaeB`\x82")
                path.chmod(0o644)
                return FakeCompleted()
            result = capture.take_screenshot("full", run=run, which=lambda name: "fake", root=root)
            self.assertTrue(result["ok"])
            self.assertEqual(stat.S_IMODE(Path(result["file"]).stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE((root / "Screenshots").stat().st_mode), 0o700)
            self.assertEqual(stat.S_IMODE(root.stat().st_mode), 0o755)

    def test_recorder_popen_failure_never_emits_success(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(capture, "_focused_output", return_value="FAKE"), patch.object(capture, "emit") as emit, patch.object(capture.subprocess, "Popen", side_effect=OSError("synthetic launch failure")) as launch:
            result = capture.record(False, popen=launch, root=Path(directory), available=lambda: CAPABILITIES)
            self.assertFalse(result["ok"])
            self.assertIn("synthetic launch failure", result["message"])
            emit.assert_not_called()

    def test_audio_unavailable_and_missing_output_never_launch(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(capture.subprocess, "Popen") as launch, patch.object(capture, "_focused_output", return_value=None):
            root = Path(directory) / "absent"
            result = capture.record(True, popen=launch, root=root,
                available=lambda: {"recording": True, "audio": False, "reason": "libopus missing"})
            self.assertFalse(result["ok"])
            self.assertIn("libopus", result["message"])
            result = capture.record(False, popen=launch, root=root, available=lambda: CAPABILITIES)
            self.assertFalse(result["ok"])
            launch.assert_not_called()
            self.assertFalse(root.exists())

    def test_recorder_shutdown_timeouts_escalate_only_owned_child_and_fail(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(capture, "_focused_output", return_value="FAKE"), patch.object(capture, "emit"), patch.object(capture.subprocess, "Popen") as launch:
            child = launch.return_value
            child.poll.return_value = None
            child.returncode = 0
            child.wait.side_effect = [subprocess.TimeoutExpired("synthetic", 12),
                                      subprocess.TimeoutExpired("synthetic", 3), 0]
            def start(command, **kwargs):
                Path(command[command.index("-f") + 1]).write_bytes(b"incomplete synthetic")
                return child
            launch.side_effect = start
            clock = FakeClock()
            stream = io.StringIO("")
            result = capture.record(False, popen=launch, root=Path(directory),
                available=lambda: CAPABILITIES, input_stream=stream,
                monotonic=clock.monotonic, sleep=clock.sleep,
                select_fn=lambda *args: ([stream], [], []))
            self.assertFalse(result["ok"])
            self.assertNotIn("file", result)
            child.send_signal.assert_called_once_with(signal.SIGINT)
            child.terminate.assert_called_once_with()
            child.kill.assert_called_once_with()
            self.assertEqual(child.wait.call_args_list, [call(timeout=12), call(timeout=3), call()])
            self.assertEqual(clock.sleeps, [0.3])

    def test_qml_sources_lint(self):
        files = [ROOT / "Capture.qml", ROOT / "CapturePage.qml"]
        result = subprocess.run(["qmllint", "-s", *map(str, files)],
                                capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
