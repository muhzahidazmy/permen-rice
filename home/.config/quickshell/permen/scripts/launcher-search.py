#!/usr/bin/env python3
"""Bounded launcher providers. Queries are data, never executable shell text."""
import ast
import json
import math
import operator
import os
from pathlib import Path
import sys
import time

MAX_QUERY = 256
MAX_NUMBER = 10 ** 100
OPS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
       ast.Div: operator.truediv, ast.FloorDiv: operator.floordiv,
       ast.Mod: operator.mod, ast.Pow: operator.pow}


def calculate(expression):
    if not expression.strip():
        raise ValueError("Tulis perhitungan, misalnya = (24 + 8) / 2")
    if len(expression) > MAX_QUERY:
        raise ValueError("Perhitungan terlalu panjang (maksimal 256 karakter).")
    try:
        tree = ast.parse(expression.strip(), mode="eval")
    except (SyntaxError, RecursionError):
        raise ValueError("Gunakan angka, kurung dan + − * / // % ** saja.") from None
    if sum(1 for _ in ast.walk(tree)) > 80:
        raise ValueError("Perhitungan terlalu rumit.")

    def bounded(value):
        if type(value) not in (int, float) or not math.isfinite(value) or abs(value) > MAX_NUMBER:
            raise ValueError("Hasil melampaui batas angka aman (1e100).")
        return value

    def visit(node, depth=0):
        if depth > 16:
            raise ValueError("Terlalu banyak operasi bertingkat.")
        if isinstance(node, ast.Constant) and type(node.value) in (int, float):
            return bounded(node.value)
        if isinstance(node, ast.UnaryOp) and type(node.op) in (ast.UAdd, ast.USub):
            value = visit(node.operand, depth + 1)
            return bounded(value if isinstance(node.op, ast.UAdd) else -value)
        if isinstance(node, ast.BinOp) and type(node.op) in OPS:
            left, right = visit(node.left, depth + 1), visit(node.right, depth + 1)
            if isinstance(node.op, ast.Pow) and abs(right) > 100:
                raise ValueError("Pangkat harus antara −100 dan 100.")
            try:
                return bounded(OPS[type(node.op)](left, right))
            except (ZeroDivisionError, OverflowError):
                raise ValueError("Hasil tidak terdefinisi: pembagian nol atau angka terlalu besar.") from None
        raise ValueError("Hanya angka dan operasi aritmetika yang diizinkan.")

    result = visit(tree.body)
    return str(result) if isinstance(result, int) else format(result, ".12g")


def file_search(query, home=None, max_entries=12000, seconds=0.25, max_depth=6):
    """Search names under home; never descend hidden trees or symbolic links."""
    query = query.strip().casefold()
    if not query:
        return {"items": [], "message": "Cari nama file di Home · folder tersembunyi dan tautan dilewati"}
    if len(query) > MAX_QUERY:
        raise ValueError("Pencarian terlalu panjang (maksimal 256 karakter).")
    root = Path(home or Path.home()).absolute()
    found, seen, limited = [], 0, False
    deadline = time.monotonic() + seconds

    def walk(fd, relative, depth):
        nonlocal seen, limited
        with os.scandir(fd) as entries:
            for entry in entries:
                if seen >= max_entries or time.monotonic() >= deadline:
                    limited = True
                    return
                seen += 1
                if entry.name.startswith(".") or entry.is_symlink():
                    continue
                rel = relative / entry.name
                try:
                    is_dir = entry.is_dir(follow_symlinks=False)
                    if query in str(rel).casefold() and len(found) < 80:
                        found.append({"kind": "file", "title": entry.name,
                                      "subtitle": "~/" + str(rel),
                                      "icon": "folder" if is_dir else "text-x-generic",
                                      "argv": ["xdg-open", (root / rel).as_uri()]})
                    if is_dir and depth < max_depth:
                        # Relative fds prevent ancestor-symlink races too, not only final links.
                        child = os.open(entry.name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
                        try:
                            walk(child, rel, depth + 1)
                        finally:
                            os.close(child)
                        if limited:
                            return
                except OSError:
                    continue

    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        walk(fd, Path(), 0)
    finally:
        os.close(fd)
    found.sort(key=lambda item: (not item["title"].casefold().startswith(query), item["subtitle"].casefold()))
    return {"items": found[:8], "message": ("Batas pencarian Home tercapai · gunakan kata lebih spesifik" if limited else "Home · hanya nama file"),
            "scanned": seen, "limited": limited}


def commands(query):
    if len(query) > MAX_QUERY:
        raise ValueError("Pencarian terlalu panjang (maksimal 256 karakter).")
    def ipc(target, method, *args):
        return ["qs", "-c", "permen", "ipc", "call", target, method, *args]
    entries = [
        ("Pengaturan", "Settings · preferensi desktop", ipc("desktop", "open", "settings")),
        ("Bantuan", "Help · pintasan keyboard dan panduan launcher", ipc("desktop", "open", "help")),
        ("Tangkapan layar", "Capture · buka alat tangkapan layar", ipc("desktop", "open", "capture")),
        ("Alur kerja", "Workflows · buka alur kerja pilihan", ipc("desktop", "open", "workflows")),
        ("Pusat kontrol", "Control center · suara dan kecerahan", ipc("control", "page", "main")),
        ("Wi-Fi", "Pengaturan jaringan", ipc("control", "page", "wifi")),
        ("Bluetooth", "Pengaturan Bluetooth", ipc("control", "page", "bt")),
        ("Output audio", "Audio output · pilih speaker atau headphone", ipc("control", "page", "audio")),
        ("Input audio", "Audio input · pilih mikrofon", ipc("control", "page", "input")),
        ("Notifikasi", "Notifications · buka atau tutup riwayat", ipc("notifs", "toggle")),
        ("Jangan ganggu", "Do not disturb · aktifkan atau nonaktifkan", ipc("notifs", "dnd")),
        ("Tetap terjaga", "Caffeine · cegah tidur otomatis", ipc("idle", "caffeine")),
        ("Kunci layar", "Lock · kunci sesi sekarang", ipc("idle", "lock")),
    ]
    q = query.strip().casefold()
    return {"items": [{"kind": "command", "title": title, "subtitle": subtitle,
                       "icon": "preferences-system", "argv": argv}
                      for title, subtitle, argv in entries if q in (title + " " + subtitle).casefold()][:8],
            "message": "Hanya aksi bawaan · tidak menjalankan perintah shell"}


def main():
    try:
        if len(sys.argv) != 3:
            raise ValueError("Provider dan pencarian diperlukan.")
        mode, query = sys.argv[1:]
        if mode == "calc":
            result = calculate(query)
            value = {"items": [{"kind": "calc", "title": result, "subtitle": "Enter untuk menyalin hasil",
                                "icon": "accessories-calculator", "argv": ["wl-copy", "--", result]}],
                     "message": "Aritmetika aman · + − * / // % **"}
        elif mode == "files":
            value = file_search(query)
        elif mode == "commands":
            value = commands(query)
        else:
            raise ValueError("Provider launcher tidak dikenal.")
    except ValueError as error:
        value = {"items": [], "error": str(error)}
    except Exception:
        value = {"items": [], "error": "Provider launcher gagal. Coba lagi."}
    print(json.dumps(value, ensure_ascii=True))


if __name__ == "__main__":
    main()