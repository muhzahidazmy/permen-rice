#!/usr/bin/env python3
"""Text-only notification archive. No D-Bus access; stdin/stdout JSON protocol."""
import argparse
import json
import math
import os
from pathlib import Path
import stat
import sys
import tempfile
import time

MAX_RECORDS = 100
MAX_BYTES = 4 * 1024 * 1024
TEXT_LIMITS = {"key": 128, "appName": 128, "summary": 256, "body": 2048}


def private(record):
    """Fail closed for recognized transient/privacy hints, including vendor hints."""
    if record.get("transient"):
        return True
    hints = record.get("hints", {})
    if not isinstance(hints, dict):
        return True
    for key, value in hints.items():
        name = str(key).lower().replace("_", "-").split("-")[-1]
        text = str(value).strip().lower()
        if name in ("transient", "private", "secret") and text not in ("", "0", "false", "no", "none"):
            return True
        if name in ("privacy", "visibility") and text in ("private", "secret", "1", "2"):
            return True
    return False


def normalize(records, days=7, now=None):
    if type(days) is not int or not 1 <= days <= 30:
        raise ValueError("historyDays must be between 1 and 30")
    if not isinstance(records, list):
        raise ValueError("history must be a list")
    now = time.time() * 1000 if now is None else now
    clean = {}
    for row in records:
        if not isinstance(row, dict) or private(row):
            continue
        stamp = row.get("timestamp")
        if type(stamp) not in (int, float) or not math.isfinite(stamp):
            continue
        if not now - days * 86400000 <= stamp <= now:
            continue
        if any(not isinstance(row.get(key), str) for key in TEXT_LIMITS):
            continue
        item = {key: row[key][:limit] for key, limit in TEXT_LIMITS.items()}
        if not item["key"]:
            continue
        item["timestamp"] = int(stamp)
        urgency = row.get("urgency", 1)
        item["urgency"] = urgency if type(urgency) is int and 0 <= urgency <= 2 else 1
        # Explicit allowlist: never persist actions, images, raw hints or bus IDs.
        clean[item["key"]] = item
    return sorted(clean.values(), key=lambda row: row["timestamp"], reverse=True)[:MAX_RECORDS]


def load(path, days=7, now=None):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return []
    with os.fdopen(fd, "r", encoding="utf-8") as handle:
        info = os.fstat(handle.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_BYTES:
            raise ValueError("Invalid or oversized notification history")
        os.fchmod(handle.fileno(), 0o600)
        data = json.load(handle)
    if not isinstance(data, dict) or data.get("version") != 1:
        raise ValueError("Invalid notification history version")
    return normalize(data.get("history"), days, now)


def save(path, records, days=7, now=None):
    records = normalize(records, days, now)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    if path.parent.is_symlink() or path.is_symlink():
        raise ValueError("Refusing symlink notification history")
    os.chmod(path.parent, 0o700)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix=".notifications-", delete=False) as handle:
            temporary = handle.name
            os.fchmod(handle.fileno(), 0o600)
            json.dump({"version": 1, "history": records}, handle, ensure_ascii=True)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        temporary = None
        fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        if temporary is not None:
            os.unlink(temporary)
    return records


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("read", "save"))
    parser.add_argument("--days", type=int, default=7)
    args = parser.parse_args()
    path = Path.home() / ".local/share/permen/notifications.json"
    try:
        if args.action == "read":
            records = load(path, args.days)
            # Persist pruning and strip any non-allowlisted fields from older files.
            if path.exists():
                records = save(path, records, args.days)
        else:
            payload = sys.stdin.buffer.read(MAX_BYTES + 1)
            if len(payload) > MAX_BYTES:
                raise ValueError("Notification history payload too large")
            records = save(path, json.loads(payload), args.days)
        print(json.dumps({"ok": True, "history": records, "historyCount": len(records), "error": ""}))
    except (ValueError, OSError, UnicodeError):
        # Do not expose notification content or paths in errors/logs.
        print(json.dumps({"ok": False, "history": [], "historyCount": 0,
                          "error": "Notification history could not be read or saved."}))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
