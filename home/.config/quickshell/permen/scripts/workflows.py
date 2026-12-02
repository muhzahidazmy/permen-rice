#!/usr/bin/env python3
"""Opt-in workspace presets; never close or move an existing application window."""
import argparse
import json
import shutil
import subprocess
import time

PRESETS = {
    "kerja": {"label": "Kerja", "apps": [("com.mitchellh.ghostty", "ghostty"), ("org.gnome.Nautilus", "nautilus")]},
    "jelajah": {"label": "Jelajah", "apps": [("firefox", "firefox")]},
    "santai": {"label": "Santai", "apps": []},
}


def execute(argv):
    return subprocess.run(argv, check=True, capture_output=True, text=True, timeout=4).stdout


def activate(name, run=execute, which=shutil.which):
    preset = PRESETS[name]
    spaces = json.loads(run(["niri", "msg", "--json", "workspaces"]))
    windows = json.loads(run(["niri", "msg", "--json", "windows"]))
    target = next((w for w in spaces if w.get("name") == preset["label"]), None)
    if target is None:
        empty = next((w for w in spaces if w.get("active_window_id") is None and not w.get("name")), None)
        if empty is None:
            raise ValueError("Tidak ada workspace kosong. Buat workspace baru lalu coba lagi.")
        run(["niri", "msg", "action", "set-workspace-name", "--workspace", str(empty["idx"]), preset["label"]])
        target = dict(empty, name=preset["label"])
    run(["niri", "msg", "action", "focus-workspace", preset["label"]])
    launched, skipped = [], []
    # If an app is already on another workspace, leave it there instead of stealing
    # its window (Firefox remote activation can otherwise switch workspaces).
    for app_id, executable in preset["apps"]:
        if any(w.get("app_id", "").casefold() == app_id.casefold() for w in windows):
            skipped.append(executable)
        elif which(executable):
            run(["niri", "msg", "action", "spawn", "--", executable])
            launched.append(executable)
        else:
            skipped.append(executable)
    return {"ok": True, "preset": name, "workspace": preset["label"], "launched": launched,
            "skipped": skipped, "message": "Workspace " + preset["label"] + " siap." +
            (" Aplikasi yang sudah terbuka tidak dipindah." if skipped else "")}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("preset", choices=PRESETS)
    args = parser.parse_args()
    try:
        result = activate(args.preset)
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        result = {"ok": False, "message": "Preset belum bisa dibuka: " + str(error)[:200]}
    print(json.dumps(result))


if __name__ == "__main__":
    main()