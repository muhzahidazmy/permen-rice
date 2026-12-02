#!/usr/bin/env python3
"""Safe screenshot and recording adapter for the Permen capture page.

Screenshots are delegated to niri's own screenshot UI/actions. Recording is
offered only when the compositor advertises zwlr_screencopy_manager_v1.
"""
from __future__ import annotations

import ctypes as C
import ctypes.util
import importlib
import json
import os
from pathlib import Path
import re
import signal
import select
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Callable, Iterable

KINDS = {"region", "full", "window"}
def _capture_root() -> Path:
    pictures = os.environ.get("XDG_PICTURES_DIR")
    return Path(pictures).expanduser() if pictures else Path.home() / "Pictures"


def _private_directory(directory: Path) -> None:
    # mkdir(parents=True) uses default permissions for intermediate parents.
    # Create only missing directories privately; never chmod existing Pictures.
    if not directory.is_dir():
        _private_directory(directory.parent)
        directory.mkdir(mode=0o700, exist_ok=True)


def _new_path(kind: str, recording: bool = False, root: Path | None = None) -> Path:
    if kind not in (KINDS if not recording else {"recording"}):
        raise ValueError("Jenis capture tidak dikenal.")
    directory = (root or _capture_root()) / ("Recordings" if recording else "Screenshots")
    _private_directory(directory)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    suffix = ".webm" if recording else ".png"
    return directory / f"permen-{kind}-{stamp}-{time.time_ns() % 1000000:06d}{suffix}"


def _wayland_protocols() -> set[str]:
    """Read the registry only; this creates no capture or surface request."""
    if not os.environ.get("WAYLAND_DISPLAY"):
        return set()
    library = ctypes.util.find_library("wayland-client")
    if not library:
        return set()
    try:
        wayland = C.CDLL(library)
        Interface = type("Interface", (C.Structure,), {
            "_fields_": [("name", C.c_char_p), ("version", C.c_int),
                         ("method_count", C.c_int), ("methods", C.c_void_p),
                         ("event_count", C.c_int), ("events", C.c_void_p)]})
        wayland.wl_display_connect.argtypes = [C.c_char_p]
        wayland.wl_display_connect.restype = C.c_void_p
        wayland.wl_proxy_marshal_flags.argtypes = [C.c_void_p, C.c_uint,
            C.POINTER(Interface), C.c_uint, C.c_uint]
        wayland.wl_proxy_marshal_flags.restype = C.c_void_p
        wayland.wl_proxy_add_listener.argtypes = [C.c_void_p, C.c_void_p, C.c_void_p]
        wayland.wl_proxy_add_listener.restype = C.c_int
        wayland.wl_display_roundtrip.argtypes = [C.c_void_p]
        wayland.wl_display_roundtrip.restype = C.c_int
        wayland.wl_proxy_destroy.argtypes = [C.c_void_p]
        wayland.wl_display_disconnect.argtypes = [C.c_void_p]
        display = wayland.wl_display_connect(None)
        if not display:
            return set()
        protocols: set[str] = set()
        global_cb = C.CFUNCTYPE(None, C.c_void_p, C.c_void_p, C.c_uint,
                                C.c_char_p, C.c_uint)
        remove_cb = C.CFUNCTYPE(None, C.c_void_p, C.c_void_p, C.c_uint)

        @global_cb
        def on_global(_data, _registry, _name, interface, _version):
            if interface:
                protocols.add(interface.decode("utf-8", "replace"))

        @remove_cb
        def on_remove(_data, _registry, _name):
            return None

        registry_interface = Interface.in_dll(wayland, "wl_registry_interface")
        marshal = wayland.wl_proxy_marshal_flags
        marshal.restype = C.c_void_p
        registry = marshal(display, 1, C.byref(registry_interface), 1, 0)
        if not registry:
            wayland.wl_display_disconnect(display)
            return set()
        listeners = (C.c_void_p * 2)(C.cast(on_global, C.c_void_p),
                                     C.cast(on_remove, C.c_void_p))
        wayland.wl_proxy_add_listener(registry, listeners, None)
        if wayland.wl_display_roundtrip(display) < 0:
            protocols.clear()
        wayland.wl_proxy_destroy(registry)
        wayland.wl_display_disconnect(display)
        return protocols
    except (AttributeError, OSError, C.ArgumentError):
        return set()


def _probe_protocols() -> set[str]:
    # A compositor that stalls its registry cannot freeze the shell's controls.
    try:
        result = subprocess.run([sys.executable, str(Path(__file__).resolve()),
                                 "protocols"], capture_output=True, text=True,
                                check=True, timeout=3)
        return set(json.loads(result.stdout))
    except (OSError, ValueError, subprocess.SubprocessError):
        return set()


def _probe_encoders(which: Callable[[str], str | None] = shutil.which) -> set[str]:
    if not which("ffmpeg"):
        return set()
    try:
        result = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"],
                                capture_output=True, text=True, check=False, timeout=3)
        if result.returncode != 0:
            return set()
        names = {line.split()[1] for line in result.stdout.splitlines()
                 if re.match(r"^\s*[VAS][A-Z.]{5}\s+\S+", line)}
        return names & {"libvpx", "libopus"}
    except (OSError, subprocess.SubprocessError):
        return set()


def _annotation_available() -> bool:
    helper = Path(__file__).with_name("annotate.py")
    if not helper.is_file():
        return False
    try:
        for name in ("PIL.Image", "PIL.ImageDraw", "PIL.ImageFont"):
            importlib.import_module(name)
        return True
    except (ImportError, OSError):
        return False


def availability(which: Callable[[str], str | None] = shutil.which,
                 protocols: Iterable[str] | None = None,
                 encoders: Iterable[str] | None = None) -> dict:
    niri = bool(which("niri"))
    recorder = bool(which("wf-recorder"))
    advertised = set(protocols) if protocols is not None else _probe_protocols()
    available_encoders = set(encoders) if encoders is not None else _probe_encoders(which)
    screencopy = "zwlr_screencopy_manager_v1" in advertised
    recording = recorder and screencopy and "libvpx" in available_encoders
    audio = recording and "libopus" in available_encoders
    missing = []
    if not recorder:
        missing.append("wf-recorder")
    if not screencopy:
        missing.append("zwlr_screencopy_manager_v1")
    if "libvpx" not in available_encoders:
        missing.append("ffmpeg/libvpx")
    if "libopus" not in available_encoders:
        missing.append("ffmpeg/libopus")
    return {"region": niri, "full": niri, "window": niri,
            "annotation": _annotation_available(), "recording": recording,
            "audio": audio, "screencopy": screencopy,
            "reason": "" if not missing else "Prasyarat tidak tersedia: " + ", ".join(missing)}


def screenshot_command(kind: str, path: Path) -> list[str]:
    if kind not in KINDS:
        raise ValueError("Jenis capture tidak dikenal.")
    action = {"region": "screenshot", "full": "screenshot-screen",
              "window": "screenshot-window"}[kind]
    command = ["niri", "msg", "action", action, "--show-pointer", "false",
               "--path", str(path)]
    if kind != "region":
        command[4:4] = ["--write-to-disk", "true"]
    return command


def emit(result):
    print(json.dumps(result, ensure_ascii=False), flush=True)


def record(audio: bool, popen=subprocess.Popen, root: Path | None = None,
           input_stream=None, available: Callable[[], dict] | None = None,
           monotonic: Callable[[], float] = time.monotonic,
           sleep: Callable[[float], None] = time.sleep,
           select_fn: Callable = select.select) -> dict:
    """Own and reap exactly one recorder child; EOF means shell exited -> stop."""
    capabilities = (available or availability)()
    if not capabilities["recording"]:
        return {"ok": False, "recording": False,
                "message": "Recording tidak tersedia: " + capabilities["reason"]}
    if audio and not capabilities.get("audio", False):
        return {"ok": False, "recording": False,
                "message": "Audio tidak tersedia: " + capabilities["reason"]}
    output = _focused_output()
    if not output:
        return {"ok": False, "recording": False,
                "message": "Output fokus tidak ditemukan. Pilih layar lalu coba lagi."}
    path = _new_path("recording", recording=True, root=root)
    # Explicit codecs match WebM; audio is never enabled implicitly.
    command = ["wf-recorder", "-c", "libvpx", "-f", str(path), "-o", output]
    if audio:
        command += ["--audio", "-C", "libopus"]
    stream = input_stream or sys.stdin
    with tempfile.TemporaryFile() as log:
        try:
            child = popen(command, stdin=subprocess.DEVNULL, stdout=log,
                          stderr=log, start_new_session=True)
        except OSError as error:
            return {"ok": False, "recording": False, "message": "Recorder gagal: " + str(error)}
        started = monotonic()
        last_second = -1
        timed_out = False
        startup_confirmed = False
        try:
            # Do not claim startup until the child survives its initial setup.
            sleep(0.3)
            while child.poll() is None:
                startup_confirmed = True
                seconds = int(monotonic() - started)
                if seconds != last_second:
                    emit({"ok": True, "recording": True, "seconds": seconds,
                          "message": "Merekam dengan audio." if audio else "Merekam tanpa audio."})
                    last_second = seconds
                readable, _, _ = select_fn([stream], [], [], 0.2)
                if readable:
                    stream.readline()  # 'stop' or EOF, both stop only our child.
                    break
        finally:
            if child.poll() is None:
                child.send_signal(signal.SIGINT)
                try:
                    child.wait(timeout=12)
                except subprocess.TimeoutExpired:
                    timed_out = True
                    child.terminate()
                    try:
                        child.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        child.kill()
                        child.wait()
            else:
                child.wait()
        log.seek(0)
        detail = log.read()[-500:].decode(errors="replace").strip()
        if path.is_file():
            os.chmod(path, 0o600)
        if (not startup_confirmed or timed_out or
                child.returncode not in (0, -signal.SIGINT) or
                not path.is_file() or path.stat().st_size == 0):
            return {"ok": False, "recording": False, "seconds": 0,
                    "message": "Recording gagal atau belum selesai: " + detail[-240:]}
    return {"ok": True, "recording": False, "seconds": 0,
            "file": str(path), "message": "Recording tersimpan."}


def _focused_output() -> str | None:
    try:
        result = subprocess.run(["niri", "msg", "--json", "focused-output"],
                                check=True, capture_output=True, text=True, timeout=3)
        data = json.loads(result.stdout)
        return data.get("name") if isinstance(data, dict) else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def dispatch(argv: list[str]) -> dict:
    if not argv:
        raise ValueError("Perintah capture diperlukan.")
    if argv[0] == "status":
        return {"ok": True, "availability": availability()}
    if argv[0] == "screenshot" and len(argv) == 2:
        return take_screenshot(argv[1])
    if argv[0] == "start-recording" and len(argv) == 2:
        return record(argv[1].lower() in {"1", "true", "yes", "on"})
    raise ValueError("Perintah capture tidak dikenal.")


def main() -> None:
    try:
        result = dispatch(sys.argv[1:])
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        result = {"ok": False, "message": str(error)}
    print(json.dumps(result, ensure_ascii=False))


def take_screenshot(kind: str, run=subprocess.run,
                    which: Callable[[str], str | None] = shutil.which,
                    root: Path | None = None,
                    monotonic: Callable[[], float] = time.monotonic,
                    sleep: Callable[[float], None] = time.sleep) -> dict:
    if kind not in KINDS:
        raise ValueError("Jenis capture tidak dikenal.")
    if not which("niri"):
        return {"ok": False, "message": "niri tidak tersedia; screenshot dimatikan."}
    path = _new_path(kind, root=root)
    try:
        completed = run(screenshot_command(kind, path), check=False,
                        capture_output=True, text=True, timeout=45)
    except (OSError, subprocess.SubprocessError) as error:
        return {"ok": False, "message": f"Screenshot gagal: {error}"}
    if completed.returncode != 0:
        detail = (completed.stderr or completed.stdout or "perintah niri gagal").strip()
        return {"ok": False, "message": "Screenshot gagal: " + detail[:220]}
    # niri acknowledges an action before its async UI / PNG writer completes.
    # Watch only the unique requested destination, never clipboard contents.
    deadline = monotonic() + (120 if kind == "region" else 8)
    while monotonic() < deadline:
        if path.is_file() and path.stat().st_size > 0:
            with path.open("rb") as image:
                image.seek(max(0, path.stat().st_size - 12))
                if image.read() == b"\x00\x00\x00\x00IEND\xaeB`\x82":
                    os.chmod(path, 0o600)
                    return {"ok": True, "file": str(path), "message": "Screenshot tersimpan."}
        sleep(0.1)
    return {"ok": False, "message": "Tidak ada PNG tersimpan; dibatalkan atau waktu tunggu habis. Coba lagi."}


if __name__ == "__main__":
    if sys.argv[1:] == ["protocols"]:
        print(json.dumps(sorted(_wayland_protocols())))
    else:
        main()
