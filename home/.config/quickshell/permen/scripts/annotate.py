#!/usr/bin/env python3
"""One bounded JSON line on stdin; one JSON result on stdout. No shell/clipboard.

inspect: {action, source}; save: {action, source, operations}.
Coordinates, stroke widths and text sizes are in original image pixels. Undo is
client-side: save receives ONLY the current operation snapshot, never history.
Outputs are always new private PNGs beside the source; no destination is accepted.
"""
import json
import math
import os
from pathlib import Path
import re
import stat
import sys
import tempfile
import unicodedata
import warnings

from PIL import Image, ImageDraw, ImageFont

MAX_INPUT = 2 * 1024 * 1024
MAX_BYTES = 64 * 1024 * 1024
MAX_PIXELS = 16_000_000
MAX_SIDE = 8192
MAX_OPS = 500
MAX_POINTS = 20_000
FONT = "/usr/share/fonts/google-noto/NotoSans-Regular.ttf"
Image.MAX_IMAGE_PIXELS = MAX_PIXELS


def fields(value, expected):
    if not isinstance(value, dict) or set(value) != set(expected):
        raise ValueError("Invalid document fields")


def number(value, low, high):
    if type(value) not in (int, float) or not math.isfinite(value) or not low <= value <= high:
        raise ValueError("Number outside image or tool limits")
    return value


def point(value, width, height):
    if not isinstance(value, list) or len(value) != 2:
        raise ValueError("Invalid point")
    return (number(value[0], 0, width - 1), number(value[1], 0, height - 1))


def validate_operations(operations, width, height):
    if not isinstance(operations, list) or len(operations) > MAX_OPS:
        raise ValueError("Too many drawing operations (maximum 500)")
    count = 0
    for op in operations:
        if not isinstance(op, dict):
            raise ValueError("Invalid drawing operation")
        kind = op.get("type")
        extra = {"pen": {"points", "width"}, "rectangle": {"start", "end", "width"},
                 "text": {"at", "text", "size"}}.get(kind) if isinstance(kind, str) else None
        if extra is None:
            raise ValueError("Unknown drawing operation")
        fields(op, {"type", "color"} | extra)
        if not isinstance(op["color"], str) or not re.fullmatch(r"#[0-9a-fA-F]{6}", op["color"]):
            raise ValueError("Color must be #RRGGBB")
        if kind in ("pen", "rectangle"):
            number(op["width"], 1, 64)
        if kind == "pen":
            if not isinstance(op["points"], list) or not 1 <= len(op["points"]) <= 4096:
                raise ValueError("Pen requires 1–4096 points")
            count += len(op["points"])
            if count > MAX_POINTS:
                raise ValueError("Too many pen points (maximum 20000)")
            for p in op["points"]:
                point(p, width, height)
        elif kind == "rectangle":
            point(op["start"], width, height)
            point(op["end"], width, height)
        else:
            point(op["at"], width, height)
            number(op["size"], 8, 128)
            text = op["text"]
            if (not isinstance(text, str) or not 1 <= len(text) <= 160 or not text.strip()
                    or any(unicodedata.category(c).startswith("C") or c in "\u2028\u2029" for c in text)):
                raise ValueError("Text must be 1–160 characters, single line, without controls")
    return operations


def load_source(source):
    if (not isinstance(source, str) or len(source) > 4096 or "\0" in source
            or not Path(source).is_absolute() or Path(source).suffix.lower() != ".png"):
        raise ValueError("Source must be an absolute PNG path")
    # Nonblocking and fstat prevent FIFO/device reads; NOFOLLOW rejects final symlinks.
    fd = os.open(source, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= MAX_BYTES:
            raise ValueError("Source must be a regular PNG up to 64 MiB")
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(stream, formats=["PNG"]) as image:
                w, h = image.size
                if not (1 <= w <= MAX_SIDE and 1 <= h <= MAX_SIDE and w * h <= MAX_PIXELS):
                    raise ValueError("Image limit: 8192 per side and 16 million pixels")
                if getattr(image, "n_frames", 1) != 1:
                    raise ValueError("Animated PNG is not supported")
                image.load()
                return image.convert("RGBA")



def draw_operations(image, operations):
    draw = ImageDraw.Draw(image)
    for op in operations:
        color = op["color"]
        if op["type"] == "pen":
            pts = [tuple(p) for p in op["points"]]
            if len(pts) > 1:
                draw.line(pts, fill=color, width=round(op["width"]), joint="curve")
            r = op["width"] / 2
            for x, y in (pts[0], pts[-1]):
                draw.ellipse((x-r, y-r, x+r, y+r), fill=color)
        elif op["type"] == "rectangle":
            x1, y1 = op["start"]
            x2, y2 = op["end"]
            draw.rectangle((min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2)),
                           outline=color, width=round(op["width"]))
        else:
            # Fixed local font, never a request-supplied path. Match QML's Noto Sans.
            font = ImageFont.truetype(FONT, round(op["size"]))
            draw.text(tuple(op["at"]), op["text"], fill=color, font=font, anchor="lt")


def main(payload):
    if not isinstance(payload, dict) or payload.get("action") not in ("inspect", "save"):
        raise ValueError("Action must be inspect or save")
    action = payload["action"]
    fields(payload, {"action", "source"} | ({"operations"} if action == "save" else set()))
    source = payload["source"]
    with load_source(source) as image:
        if action == "inspect":
            return {"ok": True, "width": image.width, "height": image.height,
                    "message": "PNG siap diberi anotasi."}
        operations = validate_operations(payload["operations"], image.width, image.height)
        draw_operations(image, operations)
        # Exclusive creation, no caller-selected output, descriptor held through save.
        fd, destination = tempfile.mkstemp(prefix=Path(source).stem[:120] + "-annotated-",
                                           suffix=".png", dir=Path(source).parent)
        try:
            with os.fdopen(fd, "wb") as stream:
                os.fchmod(stream.fileno(), 0o600)
                image.save(stream, format="PNG")
                stream.flush()
                os.fsync(stream.fileno())
        except Exception:
            os.unlink(destination)
            raise
        return {"ok": True, "file": destination, "message": "Salinan anotasi tersimpan."}


def run():
    try:
        raw = sys.stdin.buffer.readline(MAX_INPUT + 1)
        if len(raw) > MAX_INPUT:
            raise ValueError("Request too large")
        response = main(json.loads(raw.decode("utf-8")))
    except Exception as error:
        response = {"ok": False, "message": str(error)[:400]}
    print(json.dumps(response, ensure_ascii=False), flush=True)
    return 0 if response["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(run())
