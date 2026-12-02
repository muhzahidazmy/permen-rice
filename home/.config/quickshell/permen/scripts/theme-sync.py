#!/usr/bin/env python3
"""Explicit, whitelist-only GTK/fuzzel sync. No reloads, shell, or browser writes.

Every changed file is backed up and replaced atomically; the three-file set is
not a filesystem transaction. All inputs are rendered and backed up before writes.
"""
import argparse
import configparser
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile

ACCENTS = ("#D4FF3F", "#8FB3D1", "#8FF0E0", "#FFD15C")
INK = "#0E1620"
DEFINES = ("accent_color", "accent_bg_color", "theme_selected_bg_color")
VARIABLES = ("accent-color", "accent-bg-color")
TARGETS = ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css", "fuzzel/fuzzel.ini")


def validate_accent(accent):
    if accent not in ACCENTS:
        raise ValueError("Unsupported accent; use one of: " + ", ".join(ACCENTS))
    return accent


def css_mask(text):
    """Hide comments without changing offsets, so commented tokens never match."""
    if text.count("/*") != text.count("*/"):
        raise ValueError("Unbalanced CSS comments")
    return re.sub(r"/\*.*?\*/", lambda m: re.sub(r"[^\r\n]", " ", m[0]), text, flags=re.S)


def color_edits(text, mask, names, prefix, suffix, offset=0):
    edits = []
    for name in names:
        pattern = prefix + re.escape(name) + suffix
        matches = list(re.finditer(pattern, mask, re.M))
        if len(matches) != 1:
            raise ValueError(f"Expected exactly one active color: {name}")
        match = matches[0]
        edits.append((offset + match.start("color"), offset + match.end("color")))
    return edits


def render_gtk(text, accent, gtk4=False):
    validate_accent(accent)
    mask = css_mask(text)
    edits = color_edits(text, mask, DEFINES, r"^[ \t]*@define-color[ \t]+",
                        r"[ \t]+(?P<color>#[0-9a-fA-F]{6})[ \t]*;")
    if gtk4:
        roots = list(re.finditer(r":root\s*\{([^{}]*)\}", mask))
        if len(roots) != 1:
            raise ValueError("Expected exactly one flat GTK4 :root block")
        root = roots[0]
        edits += color_edits(text, root[1], VARIABLES, r"^[ \t]*--",
                             r"[ \t]*:[ \t]*(?P<color>#[0-9a-fA-F]{6})[ \t]*;", root.start(1))
    for start, end in sorted(edits, reverse=True):
        text = text[:start] + accent + text[end:]
    return text


def render_fuzzel(text, accent):
    validate_accent(accent)
    parser = configparser.ConfigParser(interpolation=None, strict=True)
    parser.read_string(text)
    if not parser.has_section("colors"):
        raise ValueError("Missing fuzzel [colors]")
    values = {key: accent[1:].lower() + "ff" for key in ("match", "selection", "border")}
    values.update({key: INK[1:].lower() + "ff" for key in ("selection-text", "selection-match")})
    seen = set()
    section = None
    result = []
    for line in text.splitlines(keepends=True):
        header = re.fullmatch(r"\s*\[([^\]]+)\]\s*(?:[#;].*)?", line)
        if header:
            section = header[1]
        if section == "colors":
            match = re.fullmatch(r"([ \t]*([\w-]+)[ \t]*=[ \t]*)([0-9a-fA-F]{8})([ \t]*(?:[#;][^\r\n]*)?)(\r?\n)?", line)
            if match and match[2] in values:
                key = match[2]
                if key in seen:
                    raise ValueError("Duplicate fuzzel color: " + key)
                seen.add(key)
                line = match[1] + values[key] + match[4] + (match[5] or "")
    
        result.append(line)
    expected = set(values)
    if seen != expected:
        raise ValueError("Missing or malformed fuzzel colors: " + ", ".join(sorted(expected - seen)))
    return "".join(result)


def _backup(path):
    stamp = f"{os.getpid()}-{os.urandom(8).hex()}"
    backup = path.with_name(path.name + ".bak-theme-" + stamp)
    # Exclusive creation and private permissions even before copying metadata.
    fd = os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as destination, path.open("rb") as source:
        shutil.copyfileobj(source, destination)
        destination.flush()
        os.fsync(destination.fileno())
    shutil.copystat(path, backup)
    return backup


def _read(path):
    return path.read_bytes().decode("utf-8")


def _atomic_replace(path, content):
    mode = stat.S_IMODE(path.stat().st_mode)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile("w", encoding="utf-8", newline="", dir=path.parent,
                                        prefix=".theme-sync-", delete=False) as handle:
            temporary = Path(handle.name)
            os.chmod(handle.fileno(), mode)
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        directory = os.open(path.parent, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        if temporary and temporary.exists():
            temporary.unlink()


def sync(accent, config_root=None):
    """Synchronize only the three owned files below config_root."""
    validate_accent(accent)
    root = Path(config_root) if config_root is not None else Path.home() / ".config"
    paths = [root / relative for relative in TARGETS]
    # Lock the existing config directory: no lock file or session-side effects.
    lock = os.open(root, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if any(not path.is_file() or path.is_symlink() or
               any(parent.is_symlink() for parent in path.parents if parent != root)
               for path in paths):
            raise OSError("Theme targets must already exist as regular, non-symlink files")
        original = {path: _read(path) for path in paths}
        rendered = {
            paths[0]: render_gtk(original[paths[0]], accent),
            paths[1]: render_gtk(original[paths[1]], accent, gtk4=True),
            paths[2]: render_fuzzel(original[paths[2]], accent),
        }
        changed = [path for path in paths if rendered[path] != original[path]]
        if any(_read(path) != original[path] for path in paths):
            raise OSError("Theme files changed during sync; retry after other edits finish")
        # Finish every backup before replacing even the first target.
        backups = [_backup(path) for path in changed]
        for path in changed:
            if _read(path) != original[path]:
                raise OSError("Theme file changed during sync: " + str(path))
            _atomic_replace(path, rendered[path])
    finally:
        os.close(lock)
    return {"changed": [str(path) for path in changed],
            "backups": [str(path) for path in backups]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--accent", required=True, choices=ACCENTS)
    parser.add_argument("--config-root", type=Path, default=None,
                        help=argparse.SUPPRESS)
    args = parser.parse_args()
    try:
        print(json.dumps(sync(args.accent, args.config_root), sort_keys=True))
    except (OSError, ValueError, configparser.Error) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
