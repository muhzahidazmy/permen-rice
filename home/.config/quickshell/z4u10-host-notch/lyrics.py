#!/usr/bin/env python3
"""One JSON request on stdin, one JSON state on stdout; Python stdlib only.

LRCLIB v1 contract: https://lrclib.net/docs.txt (get, then bounded search).
Untimed backup: https://github.com/NTag/lyrics.ovh (GET /v1/artist/title).
No file URL is transmitted. Local lyrics always precede the shared disk cache.
LRC offset is milliseconds: positive values advance lyrics. Returned times have
the offset applied already; the optional offset field is informational seconds.
The CLI has a 14s wall deadline (including stdin, DNS and lock acquisition).
"""

import contextlib
import datetime
import email.utils
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import signal
import socket
import stat
import sys
import tempfile
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request


BASE = "https://lrclib.net"
PLAIN_BASE = "https://api.lyrics.ovh"
USER_AGENT = "PermenLyrics/1.0 (local Quickshell client; https://lrclib.net)"
MAX_INPUT = 16384
MAX_FILE = 512 * 1024
MAX_HTTP = 2 * 1024 * 1024
MAX_OUTPUT = 512 * 1024
MAX_TEXT = 48000
MAX_LINES = 1000
POSITIVE_TTL = 7 * 86400
NEGATIVE_TTL = 15 * 60
NETWORK_BUDGET = 12.0
WALL_LIMIT = 14.0
STATUSES = {"ready", "instrumental", "not_found", "no_metadata", "offline",
            "rate_limited", "error"}
PROMO = (r"(?:(?:official\s+)?(?:music\s+)?(?:audio|video|lyric(?:s)?(?:\s+video)?)"
         r"|official|visuali[sz]er|hd|hq|4k)(?:\s+(?:hd|hq|4k))?")
VERSION = re.compile(r"\b(live|remix|cover|acoustic|instrumental|karaoke|demo|"
                     r"remaster(?:ed)?|sped\s+up|slowed|nightcore|radio\s+edit)\b", re.I)
CJK = r"\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af"
LOCAL_VERSIONS = {"ドラマバージョン": "drama", "ドラマver": "drama", "ドラマ": "drama",
                  "ライブ": "live", "リミックス": "remix", "カバー": "cover",
                  "インストゥルメンタル": "instrumental", "カラオケ": "karaoke"}
RECORDING_LABEL = re.compile(
    r"^(?:live\b|remix\b|cover\b|acoustic\b|instrumental\b|karaoke\b|demo\b|"
    r"remaster(?:ed)?\b|sped\s+up\b|slowed\b|nightcore\b|radio\s+edit\b|"
    r"(?:drama|album|single|original|studio|full|short|tv|movie)\s*(?:version|ver\.?|edit)\b|"
    r"ドラマ(?:バージョン|ver\.?)?|ライブ|リミックス|カバー|インストゥルメンタル|カラオケ)$", re.I)
STAMP = re.compile(r"\[(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?\]")
OFFSET = re.compile(r"\[offset\s*:\s*([+-]?\d+)\s*\]", re.I)


def state(status, *, lines=None, plain="", synced=False, source="", **extra):
    result = {"status": status, "lines": lines or [], "plain": plain[:MAX_TEXT],
              "synced": bool(synced), "source": source}
    result.update(extra)
    return result


def text(value, limit=512):
    if not isinstance(value, str):
        return ""
    return " ".join("".join(c for c in value if c.isprintable() or c.isspace()).split())[:limit]


def number(value):
    if isinstance(value, bool):
        return 0.0
    try:
        value = float(value)
        return value if math.isfinite(value) and 0 < value <= 86400 else 0.0
    except (ValueError, TypeError, OverflowError):
        return 0.0


def norm(value):
    value = unicodedata.normalize("NFKD", value).casefold()
    # Remove Latin accents but retain kana voicing marks: か and が are not aliases.
    value = unicodedata.normalize("NFC", "".join(
        c for c in value if not unicodedata.combining(c) or c in "\u3099\u309a"))
    return " ".join(re.findall(r"[^\W_]+", value, re.UNICODE))


def identity(value):
    # Japanese/Korean names are often published both with and without spaces.
    # Do not collapse Latin word boundaries ("The Rapist" != "Therapist").
    return re.sub("([" + CJK + r"])\s+(?=[" + CJK + "])", r"\1", norm(value))


def clean_artist(value):
    value = unicodedata.normalize("NFKC", value)
    value = re.sub(r"\s*[-–—]?\s*Topi[ck]$", "", value, flags=re.I)
    value = re.sub(r"VEVO$", "", value, flags=re.I)
    return re.sub(r"\s*[-–—]?\s+Official(?:\s+(?:Music|Channel))?$", "", value,
                  flags=re.I).strip()


def clean_title(value):
    # Strip only presentation labels, never recording qualifiers such as live.
    value = unicodedata.normalize("NFKC", value)
    value = re.sub(r"[\[(【]\s*" + PROMO + r"\s*[\])】]", "", value, flags=re.I)
    value = re.sub(r"\s*[-|–—]\s*" + PROMO + r"\s*$", "", value, flags=re.I)
    return " ".join(value.split()).strip()


def metadata(request):
    raw = {key: text(request.get(key)) for key in ("title", "artist", "album")}
    clean = dict(raw, title=clean_title(raw["title"]), artist=clean_artist(raw["artist"]))
    quoted = re.fullmatch(r"\s*(.*?)\s*[「『](.+)[」』]\s*", clean["title"])
    if quoted and (not clean["artist"] or identity(quoted[1]) == identity(clean["artist"])):
        clean.update(artist=clean["artist"] or clean_artist(quoted[1]), title=clean_title(quoted[2]))
    parts = re.split(r"\s+[-–—]\s+", clean["title"], maxsplit=1)
    if len(parts) == 2:
        left, right = parts
        channel = (not clean["artist"] or bool(re.search(
            r"\b(topic|official|channel|records|music|lyrics|youtube|unknown)\b|vevo$", raw["artist"], re.I)))
        # "ConanGrayVEVO" -> "ConanGray" must still match the title's "Conan Gray".
        compact = lambda value: re.sub(r"[\W_]+", "", norm(value))
        same_artist = identity(left) == identity(clean["artist"]) or (
            compact(left) and compact(left) == compact(clean["artist"]))
        if (same_artist or channel) and not VERSION.match(right):
            clean.update(artist=clean_artist(left), title=clean_title(right))
    return raw, clean, number(request.get("duration"))


def song_title(value):
    """Work-level title, used only for untimed fallback, never timestamp matching."""
    value = clean_title(value)
    value = re.sub(r"\(([^()]*)\)|\[([^\[\]]*)\]", lambda match: "" if
                   RECORDING_LABEL.fullmatch((match[1] or match[2]).strip()) else match[0], value)
    parts = re.split(r"\s+[-–—|]\s+", value)
    if len(parts) > 1 and RECORDING_LABEL.fullmatch(parts[-1].strip()):
        value = " - ".join(parts[:-1])
    return " ".join(value.split()).strip()


def parse_lyrics(content, source, *, lrc=True):
    content = content.lstrip("\ufeff")[:MAX_FILE]
    offset = 0.0
    offsets = OFFSET.findall(content) if lrc else []
    if offsets:
        # Keep maliciously large offsets bounded as well as timestamps.
        offset = max(-86400.0, min(86400.0, int(offsets[-1][:12]) / 1000.0))
    rows, plain, remaining = [], [], MAX_TEXT
    for line in content.splitlines()[:MAX_LINES * 2]:
        if lrc and OFFSET.fullmatch(line.strip()):
            continue
        tags = list(STAMP.finditer(line)) if lrc else []
        if tags:
            body = STAMP.sub("", line).strip()[:512]
            body = body[:remaining]
            remaining -= len(body)
            plain.append(body)
            for tag in tags[:32]:
                if len(rows) >= MAX_LINES:
                    break
                minute, second, fraction = tag.groups()
                at = int(minute) * 60 + int(second) + float("0." + (fraction or "0"))
                if at <= 86400:
                    rows.append({"time": round(max(0.0, at - offset), 3), "text": body})
        elif not (lrc and re.match(r"^\s*\[[a-z]+\s*:", line, re.I)):
            plain.append(line.strip()[:512])
        if remaining <= 0:
            break
    rows.sort(key=lambda row: row["time"])
    plain_text = "\n".join(plain).strip()[:MAX_TEXT]
    if not any(row["text"] for row in rows) and not plain_text:
        return None
    return state("ready", lines=rows, plain=plain_text, synced=bool(rows), source=source,
                 **({"offset": offset} if offsets else {}))


def read_small(path, limit=MAX_FILE):
    # Nonblocking open + regular-file check avoids hanging on a FIFO/device.
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as handle:
        info = os.fstat(handle.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit:
            raise ValueError("File is not a bounded regular file")
        data = handle.read(limit + 1)
    if len(data) > limit:
        raise ValueError("File too large")
    return data.decode("utf-8-sig")


def filename(value):
    return re.sub(r"[/\\\x00-\x1f\x7f]", "_", value).strip(" .")[:100]


def local_lyrics(request, raw, clean, override_dir):
    paths = []
    for meta in (raw, clean):
        if meta["artist"] and meta["title"]:
            name = filename(meta["artist"]) + " - " + filename(meta["title"])
            paths.append((override_dir / (name + ".lrc"), "Local override"))
    url = request.get("url", "")
    if isinstance(url, str) and len(url) <= 4096:
        try:
            parsed = urllib.parse.urlsplit(url)
            if (parsed.scheme == "file" and parsed.netloc in ("", "localhost")
                    and not parsed.query and not parsed.fragment):
                path = Path(urllib.parse.unquote(parsed.path))
                if path.is_absolute():
                    for suffix in (".lrc", ".txt"):
                        paths.append((path.with_suffix(suffix), "Local sidecar"))
        except ValueError:
            pass
    seen = set()
    for path, source in paths:
        if path in seen:
            continue
        seen.add(path)
        try:
            found = parse_lyrics(read_small(path), source, lrc=path.suffix.lower() == ".lrc")
            if found:
                return found
        except (OSError, ValueError, UnicodeError):
            continue
    return None


class FetchFailure(Exception):
    def __init__(self, status="offline", retry_after=None):
        self.status = status
        self.retry_after = retry_after


def retry_seconds(value):
    try:
        seconds = float(value)
        if not math.isfinite(seconds):
            raise ValueError
    except (ValueError, TypeError):
        try:
            seconds = (email.utils.parsedate_to_datetime(value) -
                       datetime.datetime.now(datetime.timezone.utc)).total_seconds()
        except (ValueError, TypeError, OverflowError):
            seconds = 60
    return max(1, min(86400, math.ceil(seconds)))


class Client:
    base = BASE
    def __init__(self, deadline):
        self.deadline = deadline
        self.calls = 0
        self.retries = 1  # One transient retry across the whole lookup, not per URL.

    def fetch(self, endpoint, params):
        while True:
            remaining = self.deadline - time.monotonic()
            if remaining < 0.15 or self.calls >= 6:
                raise FetchFailure()
            self.calls += 1
            request = urllib.request.Request(self.base + endpoint + ("?" + urllib.parse.urlencode(params) if params else ""),
                                             headers={"User-Agent": USER_AGENT,
                                                      "Accept": "application/json"})
            transient = False
            try:
                with urllib.request.urlopen(request, timeout=min(3.0, remaining)) as response:
                    if response.status != 200:
                        raise FetchFailure()
                    if response.headers.get_content_type() != "application/json":
                        raise FetchFailure()
                    data = response.read(MAX_HTTP + 1)
                    if len(data) > MAX_HTTP:
                        raise FetchFailure()
                    return json.loads(data)
            except urllib.error.HTTPError as error:
                code = error.code
                retry_after = error.headers.get("Retry-After")
                error.close()
                if code == 404:
                    return None
                if code == 429:
                    raise FetchFailure("rate_limited", retry_seconds(retry_after))
                if code == 503:
                    # Do not make another query before Retry-After has elapsed.
                    raise FetchFailure("offline", retry_seconds(retry_after))
                transient = code in (500, 502, 504)
            except (urllib.error.URLError, TimeoutError, socket.timeout, OSError):
                transient = True
            except (ValueError, UnicodeError):
                raise FetchFailure() from None
            if not transient or not self.retries:
                raise FetchFailure()
            self.retries -= 1


def version(value):
    result = {re.sub(r"remastered", "remaster", norm(word)) for word in VERSION.findall(value)}
    normalized = unicodedata.normalize("NFKC", value).casefold()
    for label, canonical in LOCAL_VERSIONS.items():
        if label in normalized:
            result.add(canonical)
    if re.search(r"\bdrama\s*(?:version|ver\.?|edit)\b", normalized):
        result.add("drama")
    return result


def compatible(record, wanted, duration):
    if not isinstance(record, dict):
        return False
    title = text(record.get("trackName"))
    artist = text(record.get("artistName"))
    album = text(record.get("albumName"))
    if identity(clean_title(title)) != identity(wanted["title"]) or identity(clean_artist(artist)) != identity(wanted["artist"]):
        return False
    if version(title + " " + album) != version(wanted["title"] + " " + wanted["album"]):
        return False
    if duration:
        actual = number(record.get("duration"))
        tolerance = max(2.0, min(6.0, duration * 0.015))
        if not actual or abs(actual - duration) > tolerance:
            return False
    return True


def _compact(value):
    return re.sub(r"[\W_]+", "", norm(value))


def _words(value):
    return [word for word in re.split(r"[\W_]+", norm(value)) if word]


def same_song(record, wanted):
    """Same song, looser than compatible(): ignores length, punctuation and artist
    suffixes ("Alee" vs "Alee Sgf", "ConanGray" vs "Conan Gray"). Version still counts."""
    if not isinstance(record, dict):
        return False
    title = text(record.get("trackName"))
    artist = clean_artist(text(record.get("artistName")))
    album = text(record.get("albumName"))
    if not _compact(wanted["title"]) or _compact(clean_title(title)) != _compact(wanted["title"]):
        return False
    mine, theirs = _words(wanted["artist"]), _words(artist)
    if not mine or not theirs:
        return False
    if _compact(artist) != _compact(wanted["artist"]):
        short, long = (mine, theirs) if len(mine) <= len(theirs) else (theirs, mine)
        if long[:len(short)] != short:
            return False
    return version(title + " " + album) == version(wanted["title"] + " " + wanted["album"])


def record_state(record):
    if record.get("instrumental") is True:
        return state("instrumental", source="LRCLIB")
    synced = record.get("syncedLyrics")
    plain = record.get("plainLyrics")
    found = parse_lyrics(synced, "LRCLIB") if isinstance(synced, str) else None
    if found and found["synced"]:
        if isinstance(plain, str) and plain.strip():
            found["plain"] = plain.strip()[:MAX_TEXT]
        return found
    if isinstance(plain, str) and plain.strip():
        return state("ready", plain=plain.strip(), source="LRCLIB")
    return found


def plain_record(record, wanted):
    if not isinstance(record, dict) or record.get("instrumental") is True:
        return None
    if version(wanted["title"] + " " + wanted["album"]) & {"instrumental", "karaoke"}:
        return None
    title = song_title(text(record.get("trackName")))
    if (not title or identity(title) != identity(song_title(wanted["title"]))
            or identity(clean_artist(text(record.get("artistName")))) != identity(wanted["artist"])):
        return None
    if version(text(record.get("trackName")) + " " + text(record.get("albumName"))) & {"instrumental", "karaoke"}:
        return None
    found = record_state(record)
    if not found or not found["plain"].strip():
        return None
    # A related recording is useful as text, not evidence of matching timestamps.
    return state("ready", plain=found["plain"], source="LRCLIB", match="song",
                 message="Teks lagu tersedia; timing rekaman ini belum cocok.")


class PlainClient(Client):
    base = PLAIN_BASE


def secondary_lyrics(wanted, deadline):
    if version(wanted["title"] + " " + wanted["album"]) & {"instrumental", "karaoke"}:
        return None
    title = song_title(wanted["title"])
    if not title or not wanted["artist"] or deadline - time.monotonic() < 0.2:
        return None
    client = PlainClient(deadline)
    client.retries = 0
    path = "/v1/" + "/".join(urllib.parse.quote(value, safe="") for value in (wanted["artist"], title))
    payload = client.fetch(path, {})
    if isinstance(payload, dict) and isinstance(payload.get("lyrics"), str) and payload["lyrics"].strip():
        return state("ready", plain=payload["lyrics"].strip(), source="lyrics.ovh", match="song",
                     message="Teks lagu tersedia tanpa timestamp.")
    return None


# Official streaming catalogs publish release metadata (title, artist): a single exact
# synced match there is the released recording, unlike user video uploads.
OFFICIAL_HOSTS = ("music.apple.com", "open.spotify.com", "music.youtube.com", "tidal.com",
                  "listen.tidal.com", "deezer.com", "www.deezer.com", "music.amazon.com")


def official_release(request):
    url = request.get("url", "") if isinstance(request, dict) else ""
    if not isinstance(url, str) or len(url) > 4096:
        return False
    host = urllib.parse.urlsplit(url).hostname or ""
    return host in OFFICIAL_HOSTS


def remote_lyrics(raw, wanted, duration, deadline, official=False):
    # Leave the backup provider a bounded opportunity, even after slow misses.
    client = Client(deadline - min(3.0, max(0, (deadline - time.monotonic()) / 3)))
    plans = []
    for meta in (raw, wanted):
        params = {"track_name": meta["title"], "artist_name": meta["artist"]}
        if meta["album"]:
            params["album_name"] = meta["album"]
        if duration:
            params["duration"] = duration
        if params["track_name"] and params["artist_name"]:
            plans.append(("/api/get", params))
    search = {"track_name": wanted["title"], "artist_name": wanted["artist"]}
    if wanted["album"]:
        plans.append(("/api/search", dict(search, album_name=wanted["album"])))
    plans.append(("/api/search", search))
    # Relax the query, not verification. Title-only search also finds spaced CJK
    # artist names, but every returned candidate still has to match the artist.
    base_title = song_title(wanted["title"])
    if base_title != wanted["title"]:
        plans.append(("/api/search", {"track_name": base_title, "artist_name": wanted["artist"]}))
    plans.append(("/api/search", {"track_name": base_title}))
    candidates, plain_candidates, seen = [], [], set()
    # Synced records we could not check against the player's length (it gave none).
    unverified_synced = []
    # Every synced record of the same song (loose match), keyed by LRCLIB id.
    loose_synced = {}
    failure = None
    for endpoint, params in plans:
        signature = (endpoint, tuple(sorted(params.items())))
        if signature in seen:
            continue
        seen.add(signature)
        try:
            payload = client.fetch(endpoint, params)
        except FetchFailure as error:
            failure = error
            # In particular, never continue searching after rate limiting/503.
            break
        records = payload[:20] if isinstance(payload, list) else [payload]
        for record in records:
            alternate = plain_record(record, wanted)
            if alternate:
                delta = abs(number(record.get("duration")) - duration) if duration else 0
                plain_candidates.append((-delta, alternate))
            if same_song(record, wanted):
                loose = record_state(record)
                if loose and loose.get("synced"):
                    ident = record.get("id") or (text(record.get("trackName")), text(record.get("artistName")),
                                                 text(record.get("albumName")), number(record.get("duration")))
                    exact = _compact(clean_artist(text(record.get("artistName")))) == _compact(wanted["artist"])
                    loose_synced.setdefault(ident, (number(record.get("duration")), exact, loose))
            if not compatible(record, wanted, duration):
                continue
            found = record_state(record)
            if not found:
                continue
            if found["synced"] and not duration:
                # The same LRCLIB record comes back from several queries: count it once.
                ident = record.get("id") or (text(record.get("trackName")), text(record.get("artistName")),
                                             text(record.get("albumName")), number(record.get("duration")))
                if ident not in {key for key, _, _ in unverified_synced}:
                    unverified_synced.append((ident, number(record.get("duration")), found))
                found = state("ready", plain=found["plain"], source="LRCLIB",
                              message="Durasi pemutar belum tersedia; timing belum diverifikasi.")
            album_match = norm(text(record.get("albumName"))) == norm(wanted["album"])
            delta = abs(number(record.get("duration")) - duration) if duration else 0
            rank = (found["synced"], album_match, -delta)
            candidates.append((rank, found))
            if endpoint == "/api/get" and (found["synced"] or found["status"] == "instrumental"):
                return found
        if any(found["synced"] for _, found in candidates):
            return max(candidates, key=lambda item: item[0])[1]
    # Lyrics should sync automatically whenever the song exists synced on LRCLIB.
    # Verified matches returned above; otherwise pick the best synced version of the same
    # song and label the timing as approximate (Timing → Sinkron fixes any offset).
    if loose_synced and not any(found["synced"] for _, found in candidates):
        pool = [(length, exact, found) for length, exact, found in loose_synced.values() if not length or length >= 30]
        pool = pool or list(loose_synced.values())
        if duration:
            length, exact, chosen = min(pool, key=lambda item: (abs((item[0] or 0) - duration), not item[1]))
            gap = abs((length or 0) - duration)
            # A much longer/shorter recording is another edit: its timing would be badly off.
            if length and gap > max(25.0, duration * 0.12):
                chosen = None
                # ...unless several versions agree with each other and none with the player:
                # then the player's length is the odd one out (stale after a track change).
                def agree(item):
                    tol = max(2.0, min(6.0, (item[0] or 0) * 0.015))
                    return [o for o in pool if item[0] and o[0] and abs(o[0] - item[0]) <= tol * 2]
                consensus = max(pool, key=lambda item: (len(agree(item)), item[1]))
                members = agree(consensus)
                if len(members) >= 3 and len(members) * 3 >= len(pool) * 2:
                    length, exact, chosen = consensus
                    gap = abs(length - duration)
            note = "Timing perkiraan (rekaman beda %d dtk). Meleset? Timing → Sinkron." % round(gap) if length else \
                   "Timing perkiraan. Meleset? Timing → Sinkron."
        else:
            def cluster(item):
                tolerance = max(2.0, min(6.0, (item[0] or 0) * 0.015))
                return sum(1 for other in pool if item[0] and other[0] and abs(other[0] - item[0]) <= tolerance)
            length, exact, chosen = max(pool, key=lambda item: (cluster(item), item[1]))
            agreed = cluster((length, exact, chosen))
            if (agreed >= 2 and agreed * 3 >= len(pool) * 2) or (official and len(pool) == 1 and exact):
                note = "Durasi dari LRCLIB; pemutar tidak memberi durasi."
            else:
                note = "Timing perkiraan (pemutar tidak memberi durasi). Meleset? Timing → Sinkron."
        if chosen is not None:
            chosen = dict(chosen)
            chosen["message"] = note
            return chosen
    if candidates:
        return max(candidates, key=lambda item: item[0])[1]
    if plain_candidates:
        return max(plain_candidates, key=lambda item: item[0])[1]
    # Never continue after a rate-limit/server cooldown; one total wall budget.
    if not failure or not failure.retry_after:
        try:
            alternate = secondary_lyrics(wanted, deadline)
            if alternate:
                return alternate
        except FetchFailure as error:
            # LRCLIB answered (no failure) and just lacks this song: a slow backup provider
            # must not turn that into "service unavailable".
            if failure is None and not error.retry_after:
                # Stay retryable ("offline"), but say what actually happened.
                return state("offline", source="LRCLIB",
                             message="Lagu ini belum ada di LRCLIB; sumber cadangan tidak merespons.")
            failure = failure or error
    if failure:
        extra = {"retryAfter": failure.retry_after} if failure.retry_after else {}
        return state(failure.status, source="LRCLIB", message="Lyrics service unavailable. Try again later.", **extra)
    return state("not_found", source="LRCLIB", message="No compatible recording found.")


def cache_key(wanted, duration):
    signature = [7, *(norm(wanted[key]) for key in ("title", "artist", "album")), duration]
    return hashlib.sha256(json.dumps(signature, ensure_ascii=False).encode()).hexdigest()


def cache_read(path, now):
    try:
        entry = json.loads(read_small(path, MAX_OUTPUT))
        found = entry["state"]
        expiry = entry["expires"]
        if (not isinstance(expiry, (int, float)) or not now < expiry <= now + POSITIVE_TTL
                or found["status"] not in STATUSES or not isinstance(found["plain"], str)
                or not isinstance(found["lines"], list) or len(found["lines"]) > MAX_LINES
                or not isinstance(found["synced"], bool) or not isinstance(found["source"], str)):
            return None
        for row in found["lines"]:
            if (not isinstance(row["text"], str) or not isinstance(row["time"], (int, float))
                    or not math.isfinite(row["time"]) or not 0 <= row["time"] <= 172800):
                return None
        if not found["synced"] and found["lines"]:
            return None
        return found
    except (OSError, ValueError, KeyError, TypeError, UnicodeError):
        return None


def cache_write(path, found, now):
    if found["status"] in ("ready", "instrumental"):
        ttl = POSITIVE_TTL
    elif found["status"] == "not_found":
        ttl = NEGATIVE_TTL
    else:
        ttl = found.get("retryAfter", 30)
    data = json.dumps({"expires": now + ttl, "state": found}, ensure_ascii=False, allow_nan=False)
    if len(data.encode()) > MAX_OUTPUT:
        return
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix=".lyrics-", delete=False) as handle:
            temporary = handle.name
            handle.write(data)
        os.replace(temporary, path)
    except OSError:
        pass
    finally:
        if temporary:
            with contextlib.suppress(OSError):
                os.unlink(temporary)


@contextlib.contextmanager
def cache_lock(path, deadline):
    try:
        fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NONBLOCK, 0o600)
    except OSError:
        yield False
        return
    try:
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.monotonic() >= deadline:
                    raise FetchFailure()
                time.sleep(0.05)
        yield True
    finally:
        os.close(fd)


def lookup(request, *, cache_dir=None, override_dir=None):
    if not isinstance(request, dict):
        return state("error", message="Request must be a JSON object.")
    deadline = time.monotonic() + NETWORK_BUDGET
    raw, wanted, duration = metadata(request)
    override_dir = Path(override_dir) if override_dir is not None else Path.home() / ".local/share/permen/lyrics"
    local = local_lyrics(request, raw, wanted, override_dir)
    if local:
        return local
    if not wanted["title"] or not wanted["artist"]:
        return state("no_metadata", message="A title and artist are required for online lookup.")
    cache_dir = Path(cache_dir) if cache_dir is not None else Path.home() / ".cache/permen/lyrics"
    key = cache_key(wanted, duration)
    path = cache_dir / (key + ".json")
    try:
        cache_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    except OSError:
        return remote_lyrics(raw, wanted, duration, deadline, official_release(request))
    try:
        with cache_lock(cache_dir / (key + ".lock"), deadline):
            # Re-read *after* locking, so concurrent desktop/notch callers share a query.
            if request.get("refresh") is not True:
                cached = cache_read(path, time.time())
                if cached:
                    return cached
            found = remote_lyrics(raw, wanted, duration, deadline, official_release(request))
            cache_write(path, found, time.time())
            return found
    except FetchFailure:
        return state("offline", message="Another lyrics lookup is still running. Try again.")


class DeadlineExceeded(Exception):
    pass


def alarm_handler(_signum, _frame):
    raise DeadlineExceeded()


def main():
    # Linux/Quickshell target: SIGALRM bounds blocking DNS and slow HTTP bodies,
    # which urllib's per-socket timeout alone cannot bound end-to-end.
    signal.signal(signal.SIGALRM, alarm_handler)
    signal.setitimer(signal.ITIMER_REAL, WALL_LIMIT)
    try:
        if len(sys.argv) != 1:
            found = state("error", message="Use one JSON request on stdin; no command-line options.")
        else:
            data = sys.stdin.buffer.readline(MAX_INPUT + 1)
            if len(data) > MAX_INPUT:
                found = state("error", message="Request exceeds 16384 bytes.")
            else:
                found = lookup(json.loads(data))
    except DeadlineExceeded:
        found = state("offline", message="Lyrics lookup deadline exceeded. Try again.")
    except (ValueError, UnicodeError, RecursionError):
        found = state("error", message="Invalid JSON request.")
    except Exception:
        # No traceback, paths, metadata or lyric content on stdout/stderr.
        found = state("offline", message="Lyrics lookup failed. Try again.")
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
    output = json.dumps(found, ensure_ascii=False, allow_nan=False)
    while len(output.encode("utf-8")) > MAX_OUTPUT:
        found["plain"] = found["plain"][:len(found["plain"]) // 2]
        found["lines"] = found["lines"][:len(found["lines"]) // 2]
        found["synced"] = bool(found["lines"])
        output = json.dumps(found, ensure_ascii=False, allow_nan=False)
    print(output)


if __name__ == "__main__":
    main()