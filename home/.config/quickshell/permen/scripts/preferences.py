#!/usr/bin/env python3
"""Validated, atomic desktop preferences; no arbitrary paths or shell commands."""
import argparse
import json
import math
import os
from pathlib import Path
import tempfile
import time

ACCENTS = ("#D4FF3F", "#8FB3D1", "#8FF0E0", "#FFD15C")
DEFAULTS = dict(version=1, accent=ACCENTS[0], gap=20, barLocation="top", barType="floating", barGap=20, widgetScale=1.0,
                widgetsShown=True, clock=True, calendar=True, system=True,
                focus=True, music=True, lyrics=True, reducedMotion=False, dnd=False,
                notificationHistory=True, historyDays=7)


def validate(data):
    if not isinstance(data, dict):
        raise ValueError("Pengaturan harus berupa objek JSON.")
    result = dict(DEFAULTS)
    for key, default in DEFAULTS.items():
        if key not in data:
            continue
        value = data[key]
        if isinstance(default, bool):
            if type(value) is not bool:
                raise ValueError("Nilai sakelar tidak valid: " + key)
        elif key == "accent":
            if value not in ACCENTS:
                raise ValueError("Warna aksen tidak didukung.")
        elif key in ("barLocation", "barType"):
            choices = {"barLocation": ("top", "bottom", "left", "right"),
                       "barType": ("floating", "docked", "compact")}
            if type(value) is not str or value not in choices[key]:
                raise ValueError("Pilihan bar tidak didukung: " + key)
        elif key in ("barGap", "gap", "historyDays", "version"):
            ranges = {"barGap": (8, 36), "gap": (12, 36), "historyDays": (1, 30), "version": (1, 1)}
            if type(value) is not int or not ranges[key][0] <= value <= ranges[key][1]:
                raise ValueError("Nilai di luar batas: " + key)
        elif key == "widgetScale":
            if type(value) not in (float, int) or not math.isfinite(value) or not .8 <= value <= 1.1:
                raise ValueError("Ukuran widget harus 80–110%.")
        result[key] = value
    if "barGap" not in data:
        result["barGap"] = result["gap"]
    return result


def load(path):
    try:
        if path.stat().st_size > 16384:
            raise ValueError("Berkas pengaturan terlalu besar.")
        return validate(json.loads(path.read_text()))
    except FileNotFoundError:
        return dict(DEFAULTS)


def save(path, data):
    data = validate(data)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    if path.exists():
        try:
            load(path)
        except (ValueError, OSError):
            # Never silently destroy a malformed user file.
            path.rename(path.with_suffix(".invalid-" + str(time.time_ns()) + ".json"))
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, prefix=".settings-", delete=False) as handle:
            temporary = handle.name
            os.chmod(temporary, 0o600)
            json.dump(data, handle)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        if temporary and os.path.exists(temporary):
            os.unlink(temporary)
    return data


def main():
    import sys
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("read", "save"))
    args = parser.parse_args()
    path = Path.home() / ".local/share/permen/settings.json"
    try:
        if args.action == "read":
            result = load(path)
        else:
            payload = sys.stdin.buffer.read(16385)
            if len(payload) > 16384:
                raise ValueError("Pengaturan terlalu besar.")
            result = save(path, json.loads(payload))
        print(json.dumps({"ok": True, "settings": result}))
    except (ValueError, OSError) as error:
        print(json.dumps({"ok": False, "error": str(error), "settings": DEFAULTS}))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
