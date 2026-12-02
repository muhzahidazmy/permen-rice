"""Offline deterministic tests. All lyric strings below are synthetic fixtures.

Run: python3 -m unittest discover -s ~/.config/quickshell/z4u10-host-notch/tests -v
No real LRCLIB requests are made by this suite.
"""

import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from email.message import Message
from unittest.mock import patch
import urllib.error


BACKEND = Path(__file__).resolve().parents[1] / "lyrics.py"
SPEC = importlib.util.spec_from_file_location("permen_lyrics", BACKEND)
lyrics = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lyrics)
REQUEST = {"title": "Test Track", "artist": "Test Artist", "album": "Test Album",
           "duration": 200, "url": ""}


def record(**changes):
    result = {"trackName": "Test Track", "artistName": "Test Artist",
              "albumName": "Test Album", "duration": 200,
              "instrumental": False, "plainLyrics": "Synthetic fixture alpha",
              "syncedLyrics": "[00:01.00]Synthetic fixture alpha"}
    result.update(changes)
    return result


class Response:
    status = 200

    def __init__(self, payload=None, body=None, content_type="application/json"):
        self.body = body if body is not None else json.dumps(payload).encode()
        self.headers = Message()
        self.headers["Content-Type"] = content_type

    def read(self, size):
        return self.body[:size]

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class BackendTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.cache = self.root / "cache"
        self.overrides = self.root / "overrides"
        self.overrides.mkdir()
        # Fail closed: every test is offline unless it supplies a fake transport.
        self.transport = patch.object(lyrics.urllib.request, "urlopen",
                                      side_effect=AssertionError("Unexpected network"))
        self.transport.start()
        self.addCleanup(self.transport.stop)
        self.secondary = patch.object(lyrics.PlainClient, "fetch", return_value=None)
        self.secondary_fetch = self.secondary.start()
        self.addCleanup(self.secondary.stop)

    def lookup(self, request=None):
        return lyrics.lookup(dict(REQUEST) if request is None else request,
                             cache_dir=self.cache, override_dir=self.overrides)

    def remote(self, responses, request=None):
        with patch.object(lyrics.Client, "fetch", side_effect=responses) as fetch:
            result = self.lookup(request)
        return result, fetch

    def test_json_contract(self):
        result, _ = self.remote([record()])
        self.assertEqual(set(result), {"status", "lines", "plain", "synced", "source"})
        self.assertEqual(result["status"], "ready")
        self.assertEqual(result["source"], "LRCLIB")
        self.assertEqual(result["lines"][0]["time"], 1.0)
        json.dumps(result, allow_nan=False)

    def test_missing_metadata(self):
        self.assertEqual(self.lookup({})["status"], "no_metadata")
        self.assertEqual(self.lookup({"title": "Only title"})["status"], "no_metadata")

    def test_bad_object(self):
        self.assertEqual(self.lookup([])["status"], "error")

    def test_youtube_title_artist_extraction(self):
        request = dict(REQUEST, title="Daun Jatuh - Antara Pagi Dan Kau (Official Audio)",
                       artist="daunjatuh music")
        raw, clean, _ = lyrics.metadata(request)
        self.assertEqual(clean["title"], "Antara Pagi Dan Kau")
        self.assertEqual(clean["artist"], "Daun Jatuh")
        self.assertIn("Official Audio", raw["title"])

    def test_channel_normalization(self):
        for artist in ("Test Artist - Topic", "Test ArtistVEVO", "Test Artist Official Channel"):
            self.assertEqual(lyrics.clean_artist(artist), "Test Artist")

    def test_do_not_split_unrelated_artist(self):
        _, clean, _ = lyrics.metadata(dict(REQUEST, title="Other - Test Track"))
        self.assertEqual(clean["title"], "Other - Test Track")
        self.assertEqual(clean["artist"], "Test Artist")

    def test_live_and_remix_not_stripped(self):
        for name in ("Test Track (Live)", "Test Track (Remix)", "Test Track - Cover"):
            self.assertEqual(lyrics.clean_title(name), name)

    def test_exact_then_clean_then_search(self):
        request = dict(REQUEST, title="Test Artist - Test Track (Official Audio)",
                       artist="Test Artist - Topic", url="file:///private/music.mp3")
        result, fetch = self.remote([None, None, [], [record()]], request)
        self.assertEqual(result["status"], "ready")
        self.assertEqual([call.args[0] for call in fetch.call_args_list],
                         ["/api/get", "/api/get", "/api/search", "/api/search"])
        first = fetch.call_args_list[0].args[1]
        self.assertEqual(first["track_name"], request["title"])
        self.assertEqual(first["album_name"], "Test Album")
        self.assertEqual(first["duration"], 200)
        self.assertNotIn("url", first)
        self.assertNotIn("duration", fetch.call_args_list[-1].args[1])

    def test_duplicate_query_plans_removed(self):
        result, fetch = self.remote([None, [], [], []])
        self.assertEqual(result["status"], "not_found")
        self.assertEqual(fetch.call_count, 4)

    def test_instrumental_distinct(self):
        result, fetch = self.remote([record(instrumental=True, plainLyrics=None, syncedLyrics=None)])
        self.assertEqual(result["status"], "instrumental")
        self.assertFalse(result["synced"])
        self.assertEqual(result["lines"], [])
        self.assertEqual(fetch.call_count, 1)

    def test_plain_has_no_fake_timestamps(self):
        result, _ = self.remote([record(syncedLyrics=None), [], [], []])
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["synced"])
        self.assertEqual(result["lines"], [])

    def test_compatible_timed_beats_plain(self):
        result, _ = self.remote([record(syncedLyrics=None), [record(duration=202)], []])
        self.assertTrue(result["synced"])

    def test_wrong_recordings_cannot_displace_plain(self):
        bad = [record(artistName="Cover Artist"), record(trackName="Test Track (Live)"),
               record(albumName="Live in Somewhere"), record(duration=250),
               record(trackName="Test Track Remix"), record(trackName="Different Track")]
        result, _ = self.remote([record(syncedLyrics=None), bad, bad, []])
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["synced"])

    def test_duration_tolerance(self):
        wanted = lyrics.metadata(REQUEST)[1]
        self.assertTrue(lyrics.compatible(record(duration=203), wanted, 200))
        self.assertFalse(lyrics.compatible(record(duration=204), wanted, 200))
        self.assertFalse(lyrics.compatible(record(duration=None), wanted, 200))

    def test_search_limited_to_twenty_records(self):
        result, _ = self.remote([None, [None] * 20 + [record()], [], []])
        self.assertEqual(result["status"], "not_found")

    def test_search_no_usable_content(self):
        result, _ = self.remote([{}, [None, {}, "bad", record(syncedLyrics=None, plainLyrics=None)], [], []])
        self.assertEqual(result["status"], "not_found")

    def test_plain_survives_search_outage(self):
        result, _ = self.remote([record(syncedLyrics=None), lyrics.FetchFailure()])
        self.assertEqual(result["status"], "ready")

    def test_network_errors_distinct(self):
        for status in ("offline", "rate_limited"):
            with self.subTest(status=status):
                result, fetch = self.remote([lyrics.FetchFailure(status, 45)], dict(REQUEST, refresh=True))
                self.assertEqual(result["status"], status)
                self.assertEqual(result["retryAfter"], 45)
                self.assertEqual(fetch.call_count, 1)

    def test_lrc_multitag_sort_fraction_offset(self):
        result = lyrics.parse_lyrics("[ar:Fixture]\n[offset:+500]\n[00:03.50][00:01.250]Alpha\n[00:00.10]Beta", "Fixture")
        self.assertEqual([row["time"] for row in result["lines"]], [0, 0.75, 3])
        self.assertEqual(result["offset"], 0.5)
        self.assertNotIn("[ar:", result["plain"])

    def test_negative_offset(self):
        result = lyrics.parse_lyrics("[offset:-1500]\n[00:01]Synthetic", "Fixture")
        self.assertEqual(result["offset"], -1.5)
        self.assertEqual(result["lines"][0]["time"], 2.5)

    def test_bom_metadata_and_unsynced(self):
        result = lyrics.parse_lyrics("\ufeff[ti:Fixture]\nSynthetic plain", "Fixture")
        self.assertFalse(result["synced"])
        self.assertEqual(result["lines"], [])
        self.assertEqual(result["plain"], "Synthetic plain")
        self.assertIsNone(lyrics.parse_lyrics("[ar:Fixture]", "Fixture"))

    def test_limits(self):
        result = lyrics.parse_lyrics("[00:01]" * 100 + "x" * 100000, "Fixture")
        self.assertLessEqual(len(result["lines"]), lyrics.MAX_LINES)
        self.assertLessEqual(len(result["plain"]), lyrics.MAX_TEXT)
        self.assertLessEqual(len(result["lines"][0]["text"]), 512)
        self.assertEqual(lyrics.number(float("nan")), 0)
        self.assertEqual(lyrics.number(float("inf")), 0)
        self.assertEqual(lyrics.number(True), 0)
        self.assertEqual(len(lyrics.metadata({"title": "x" * 10000})[0]["title"]), 512)

    def test_file_sidecars_prefer_lrc(self):
        audio = self.root / "synthetic space.mp3"
        audio.with_suffix(".lrc").write_text("[00:02]Synthetic timed")
        audio.with_suffix(".txt").write_text("Synthetic plain")
        result = self.lookup({"url": audio.as_uri()})
        self.assertEqual(result["source"], "Local sidecar")
        self.assertTrue(result["synced"])
        self.assertEqual(result["lines"][0]["time"], 2)

    def test_txt_sidecar_never_parses_timestamps(self):
        audio = self.root / "synthetic.mp3"
        audio.with_suffix(".txt").write_text("[00:02]Synthetic plain")
        result = self.lookup({"url": audio.as_uri()})
        self.assertFalse(result["synced"])
        self.assertEqual(result["lines"], [])

    def test_override_wins_over_sidecar_and_cache(self):
        self.remote([record()])
        audio = self.root / "synthetic.mp3"
        audio.with_suffix(".lrc").write_text("[00:03]Synthetic sidecar")
        (self.overrides / "Test Artist - Test Track.lrc").write_text("[00:07]Synthetic override")
        result = self.lookup(dict(REQUEST, url=audio.as_uri()))
        self.assertEqual(result["source"], "Local override")
        self.assertEqual(result["lines"][0]["time"], 7)

    def test_clean_override(self):
        (self.overrides / "Test Artist - Test Track.lrc").write_text("[00:07]Synthetic")
        result = self.lookup(dict(REQUEST, title="Test Artist - Test Track (Official Audio)",
                                  artist="Test Artist - Topic"))
        self.assertEqual(result["source"], "Local override")

    def test_reject_remote_file_hosts_and_non_file_urls(self):
        for url in ("file://evil.invalid/tmp/music.mp3", "https://example.invalid/music.mp3"):
            self.assertEqual(self.lookup({"url": url})["status"], "no_metadata")

    def test_bounded_local_files_and_fifo(self):
        path = self.root / "synthetic.lrc"
        path.write_bytes(b"x" * (lyrics.MAX_FILE + 1))
        self.assertEqual(self.lookup({"url": path.as_uri()})["status"], "no_metadata")
        path.unlink()
        os.mkfifo(path)
        self.assertEqual(self.lookup({"url": path.as_uri()})["status"], "no_metadata")

    def test_cache_positive_no_duplicate_queries(self):
        first, _ = self.remote([record()])
        self.assertEqual(self.lookup(), first)
        paths = list(self.cache.glob("*.json"))
        self.assertEqual(len(paths), 1)
        self.assertRegex(paths[0].stem, r"^[a-f0-9]{64}$")
        entry = json.loads(paths[0].read_text())
        self.assertAlmostEqual(entry["expires"] - time.time(), lyrics.POSITIVE_TTL, delta=3)

    def test_negative_cache_and_refresh(self):
        first, _ = self.remote([None, [], [], []])
        self.assertEqual(self.lookup(), first)
        entry = json.loads(next(self.cache.glob("*.json")).read_text())
        self.assertAlmostEqual(entry["expires"] - time.time(), lyrics.NEGATIVE_TTL, delta=3)
        refreshed, fetch = self.remote([record()], dict(REQUEST, refresh=True))
        self.assertEqual(refreshed["status"], "ready")
        self.assertEqual(fetch.call_count, 1)

    def test_expired_and_corrupt_cache(self):
        self.remote([record()])
        path = next(self.cache.glob("*.json"))
        entry = json.loads(path.read_text())
        entry["expires"] = time.time() - 1
        path.write_text(json.dumps(entry))
        result, fetch = self.remote([record()])
        self.assertEqual(fetch.call_count, 1)
        for bad in ("not json", "[]", '{"expires": 1, "state": null}'):
            path.write_text(bad)
            result, fetch = self.remote([record()])
            self.assertEqual(fetch.call_count, 1)

    def test_cache_unavailable_still_works(self):
        self.cache.write_text("not a directory")
        result, _ = self.remote([record()])
        self.assertEqual(result["status"], "ready")

    def test_cache_key_duration_and_recording_sensitive(self):
        wanted = lyrics.metadata(REQUEST)[1]
        first = lyrics.cache_key(wanted, 200)
        self.assertNotEqual(first, lyrics.cache_key(wanted, 250))
        self.assertNotEqual(first, lyrics.cache_key(dict(wanted, title="Test Track Live"), 200))

    def test_corrupt_cached_rows_rejected(self):
        self.remote([record()])
        path = next(self.cache.glob("*.json"))
        for changes in ({"lines": [{"time": -1, "text": "Synthetic"}]},
                        {"lines": [{"time": float("nan"), "text": "Synthetic"}]},
                        {"synced": False}, {"plain": None}):
            entry = json.loads(path.read_text())
            entry["state"].update(changes)
            path.write_text(json.dumps(entry))
            result, fetch = self.remote([record()])
            self.assertEqual(fetch.call_count, 1)

    def test_held_cache_lock_has_deadline(self):
        lock = self.root / "held.lock"
        with lock.open("w") as handle:
            lyrics.fcntl.flock(handle, lyrics.fcntl.LOCK_EX)
            with self.assertRaises(lyrics.FetchFailure):
                with lyrics.cache_lock(lock, time.monotonic() - 1):
                    self.fail("Must not enter held lock")

    def test_cli_output_cap(self):
        data = "[00:01]" * 32 + ("\"\\" * 256)
        path = self.root / "large.lrc"
        path.write_text((data + "\n") * 300)
        completed = subprocess.run([sys.executable, str(BACKEND)],
                                   input=json.dumps({"url": path.as_uri()}).encode(),
                                   capture_output=True, timeout=3)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "ready")
        self.assertLessEqual(len(completed.stdout) - 1, lyrics.MAX_OUTPUT)

    def test_concurrent_lookups_coalesce(self):
        # Forked workers inherit the fake transport, never use the live network.
        counter = self.root / "queries"
        output = self.root / "worker.json"

        def fake_fetch(*args):
            with counter.open("a") as handle:
                handle.write("query\n")
            time.sleep(0.15)
            return record()

        with patch.object(lyrics.Client, "fetch", side_effect=fake_fetch):
            pid = os.fork()
            if pid == 0:
                try:
                    output.write_text(json.dumps(self.lookup()))
                    os._exit(0)
                except BaseException:
                    os._exit(1)
            try:
                result = self.lookup()
            finally:
                _, status = os.waitpid(pid, 0)
        self.assertEqual(status, 0)
        self.assertEqual(result, json.loads(output.read_text()))
        self.assertEqual(counter.read_text().splitlines(), ["query"])

    def test_transport_success_headers_and_bounded_timeout(self):
        with patch.object(lyrics.urllib.request, "urlopen", return_value=Response(record())) as opener:
            client = lyrics.Client(time.monotonic() + 12)
            payload = client.fetch("/api/get", {"track_name": "Test Track", "artist_name": "Test Artist"})
        self.assertEqual(payload["trackName"], "Test Track")
        request = opener.call_args.args[0]
        self.assertIn("PermenLyrics", request.get_header("User-agent"))
        self.assertEqual(request.get_header("Accept"), "application/json")
        self.assertLessEqual(opener.call_args.kwargs["timeout"], 3)

    def test_transport_404(self):
        error = urllib.error.HTTPError("https://lrclib.net", 404, "Missing", {}, None)
        with patch.object(lyrics.urllib.request, "urlopen", side_effect=error):
            self.assertIsNone(lyrics.Client(time.monotonic() + 12).fetch("/api/get", {}))

    def test_transport_429_503_retry_after_no_retry(self):
        for code, status in ((429, "rate_limited"), (503, "offline")):
            error = urllib.error.HTTPError("https://lrclib.net", code, "Busy", {"Retry-After": "120"}, None)
            with patch.object(lyrics.urllib.request, "urlopen", side_effect=error) as opener:
                with self.assertRaises(lyrics.FetchFailure) as raised:
                    lyrics.Client(time.monotonic() + 12).fetch("/api/get", {})
                self.assertEqual(raised.exception.status, status)
                self.assertEqual(raised.exception.retry_after, 120)
                self.assertEqual(opener.call_count, 1)

    def test_transport_one_transient_retry_total(self):
        with patch.object(lyrics.urllib.request, "urlopen", side_effect=TimeoutError) as opener:
            client = lyrics.Client(time.monotonic() + 12)
            with self.assertRaises(lyrics.FetchFailure):
                client.fetch("/api/get", {})
            self.assertEqual(opener.call_count, 2)
            self.assertEqual(client.retries, 0)

    def test_transport_invalid_responses(self):
        for response in (Response(body=b"not json"), Response(body=b"{}", content_type="text/html"),
                         Response(body=b"x" * (lyrics.MAX_HTTP + 1))):
            with patch.object(lyrics.urllib.request, "urlopen", return_value=response):
                with self.assertRaises(lyrics.FetchFailure):
                    lyrics.Client(time.monotonic() + 12).fetch("/api/get", {})

    def test_transport_deadline_and_call_cap(self):
        client = lyrics.Client(time.monotonic() - 1)
        with self.assertRaises(lyrics.FetchFailure):
            client.fetch("/api/get", {})
        client.deadline = time.monotonic() + 12
        client.calls = 6
        with self.assertRaises(lyrics.FetchFailure):
            client.fetch("/api/get", {})

    def test_retry_after_numeric_date_and_invalid(self):
        self.assertEqual(lyrics.retry_seconds("120"), 120)
        self.assertEqual(lyrics.retry_seconds("NaN"), 60)
        self.assertEqual(lyrics.retry_seconds("not a date"), 60)
        self.assertEqual(lyrics.retry_seconds("Thu, 01 Jan 1970 00:00:00 GMT"), 1)

    def test_cli_json_stdout_only(self):
        for payload, status in ((b"{}\n", "no_metadata"), (b"bad\n", "error"),
                                (b"[]\n", "error"), (b"x" * (lyrics.MAX_INPUT + 1), "error")):
            completed = subprocess.run([sys.executable, str(BACKEND)], input=payload,
                                       capture_output=True, timeout=3)
            self.assertEqual(completed.returncode, 0)
            self.assertEqual(completed.stderr, b"")
            self.assertEqual(len(completed.stdout.splitlines()), 1)
            self.assertEqual(json.loads(completed.stdout)["status"], status)

    def test_cli_no_offset_option(self):
        completed = subprocess.run([sys.executable, str(BACKEND), "--offset", "1"],
                                   input=b"{}\n", capture_output=True, timeout=3)
        self.assertEqual(json.loads(completed.stdout)["status"], "error")

    def test_cli_hard_deadline_on_stalled_stdin(self):
        # Test the real SIGALRM mechanism with a reduced test-only deadline.
        script = ("import runpy; m=runpy.run_path(" + repr(str(BACKEND)) + "); "
                  "m['main'].__globals__['WALL_LIMIT']=0.15; m['main']()")
        started = time.monotonic()
        process = subprocess.Popen([sys.executable, "-c", script], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            process.wait(timeout=2)
            result = json.loads(process.stdout.read())
            self.assertEqual(result["status"], "offline")
            self.assertEqual(process.stderr.read(), b"")
            self.assertLess(time.monotonic() - started, 2)
        finally:
            process.kill() if process.poll() is None else None
            process.communicate()

    def test_japanese_youtube_metadata(self):
        _, clean, duration = lyrics.metadata({"title": "手嶌葵｢明日への手紙（ドラマバージョン）｣",
                                               "artist": "手嶌葵", "duration": 331})
        self.assertEqual(clean["title"], "明日への手紙(ドラマバージョン)")
        self.assertEqual(clean["artist"], "手嶌葵")
        self.assertEqual(lyrics.song_title(clean["title"]), "明日への手紙")
        self.assertEqual(duration, 331)
        self.assertIn("drama", lyrics.version(clean["title"]))

    def test_cjk_spacing_but_not_latin_word_boundaries(self):
        self.assertEqual(lyrics.identity("手嶌 葵"), lyrics.identity("手嶌葵"))
        self.assertNotEqual(lyrics.identity("The Rapist"), lyrics.identity("Therapist"))
        self.assertNotEqual(lyrics.identity("か"), lyrics.identity("が"))
        self.assertEqual(lyrics.identity("が"), lyrics.identity("か\u3099"))

    def test_unrelated_quoted_artist_not_rewritten(self):
        _, clean, _ = lyrics.metadata(dict(REQUEST, title="Other「Test Track」"))
        self.assertEqual(clean["title"], "Other「Test Track」")

    def test_fullwidth_promo_normalized(self):
        self.assertEqual(lyrics.clean_title("Test Track（Official Audio）"), "Test Track")
        self.assertEqual(lyrics.clean_title("Test Track【Official Video】"), "Test Track")

    def test_meaningful_parentheses_preserved(self):
        self.assertEqual(lyrics.song_title("Song (For You)"), "Song (For You)")
        self.assertEqual(lyrics.song_title("Song (Live)"), "Song")
        self.assertEqual(lyrics.song_title("Song - Radio Edit"), "Song")

    def test_duration_mismatch_gives_plain_never_wrong_sync(self):
        result, _ = self.remote([record(duration=250), [], [], []])
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["synced"])
        self.assertEqual(result["lines"], [])
        self.assertEqual(result["match"], "song")

    def test_japanese_drama_fallback_end_to_end(self):
        request = {"title": "手嶌葵｢明日への手紙（ドラマバージョン）｣", "artist": "手嶌葵", "duration": 331}
        row = record(trackName="明日への手紙", artistName="手嶌 葵", duration=319)
        result, fetch = self.remote([None, None, [], [row], []], request)
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["synced"])
        self.assertTrue(result["plain"])
        self.assertIn({"track_name": "明日への手紙"}, [c.args[1] for c in fetch.call_args_list])

    def test_title_only_search_still_requires_artist(self):
        result, _ = self.remote([None, [], [], [record(artistName="Other Artist")]])
        self.assertEqual(result["status"], "not_found")

    def test_title_only_cjk_search_can_sync_correct_recording(self):
        request = {"title": "架空の歌", "artist": "架空歌手", "duration": 200}
        row = record(trackName="架空の歌", artistName="架空 歌手")
        result, _ = self.remote([None, [], [row]], request)
        self.assertTrue(result["synced"])

    def test_plain_extracted_from_lrc_if_provider_plain_missing(self):
        result, _ = self.remote([record(duration=250, plainLyrics=None), [], [], []])
        self.assertEqual(result["plain"], "Synthetic fixture alpha")
        self.assertFalse(result["synced"])

    def test_artist_suffix_variants_still_sync(self):
        # "Alee Sgf" on the player, LRCLIB only has "Alee": same song, sync it.
        request = dict(REQUEST, artist="Test Artist Sgf", duration=0)
        result, _ = self.remote([[], [], [record(artistName="Test Artist")], []], request)
        self.assertTrue(result["synced"])

    def test_cover_and_other_artists_never_sync(self):
        request = dict(REQUEST, duration=0)
        result, _ = self.remote([record(syncedLyrics=None), [record(artistName="Cover Band")], [], []], request)
        self.assertFalse(result["synced"])

    def test_vevo_channel_title_splits_artist_and_song(self):
        _, wanted, _ = lyrics.metadata({"title": "Conan Gray - Heather (Official Lyric Video)",
                                        "artist": "ConanGrayVEVO", "album": ""})
        self.assertEqual(wanted["title"], "Heather")
        self.assertEqual(wanted["artist"], "Conan Gray")

    def test_compact_channel_name_matches_spaced_artist(self):
        _, wanted, _ = lyrics.metadata({"title": "Some Artist - Song", "artist": "SomeArtist", "album": ""})
        self.assertEqual((wanted["artist"], wanted["title"]), ("Some Artist", "Song"))

    def test_unknown_duration_single_match_syncs_as_approximate(self):
        # No player length: still sync automatically, labelled approximate.
        result, _ = self.remote([record(), [], [], []], dict(REQUEST, duration=0))
        self.assertEqual(result["status"], "ready")
        self.assertTrue(result["synced"])
        self.assertIn("perkiraan", result["message"])

    def test_unknown_duration_single_match_from_official_catalog_syncs(self):
        # Apple Music/Spotify give release metadata; one exact synced record is that release.
        request = dict(REQUEST, duration=0, url="https://music.apple.com/id/album/x/1?i=2")
        result, _ = self.remote([record(), [], [], []], request)
        self.assertTrue(result["synced"])

    def test_unknown_duration_single_match_from_video_is_labelled_approximate(self):
        request = dict(REQUEST, duration=0, url="https://www.youtube.com/watch?v=abc")
        result, _ = self.remote([record(), [], [], []], request)
        self.assertTrue(result["synced"])
        self.assertIn("perkiraan", result["message"])

    def test_length_mismatch_uses_closest_synced_as_approximate(self):
        # Player says 230 s; LRCLIB only has the song at 214 s: approximate, clearly labelled.
        result, _ = self.remote([record(duration=214), [record(duration=214)], [], []], dict(REQUEST, duration=230))
        self.assertTrue(result["synced"])
        self.assertIn("perkiraan", result["message"])

    def test_stale_player_length_loses_to_strong_consensus(self):
        # Player still reports the previous song's 265 s; four versions agree on ~318 s.
        versions = [record(id=i, duration=d) for i, d in enumerate((316, 318, 320, 321), 1)]
        result, _ = self.remote([[], [], versions, []], dict(REQUEST, duration=265))
        self.assertTrue(result["synced"])
        self.assertIn("perkiraan", result["message"])

    def test_length_far_off_stays_plain(self):
        result, _ = self.remote([record(duration=120), [record(duration=120)], [], []], dict(REQUEST, duration=230))
        self.assertFalse(result["synced"])

    def test_unknown_duration_majority_length_syncs(self):
        # 3 of 4 plausible matches agree (the 5 s entry is broken): use that recording.
        result, _ = self.remote([record(id=1, duration=332), [record(id=1, duration=332), record(id=2, duration=339), record(id=3, duration=339), record(id=4, duration=339), record(id=5, duration=5)], [], []], dict(REQUEST, duration=0))
        self.assertTrue(result["synced"])
        self.assertIn("LRCLIB", result["message"])

    def test_unknown_duration_ambiguous_lengths_sync_as_approximate(self):
        # Two versions disagree on length: still sync (closest guess), labelled approximate.
        result, _ = self.remote([record(id=1, duration=200), [record(id=1, duration=200), record(id=2, duration=240)], [], []], dict(REQUEST, duration=0))
        self.assertTrue(result["synced"])
        self.assertIn("perkiraan", result["message"])

    def test_compatible_sync_beats_fallback(self):
        result, _ = self.remote([record(duration=250), [record()], []])
        self.assertTrue(result["synced"])

    def test_instrumental_request_cannot_get_vocal_fallback(self):
        result, _ = self.remote([record(), [], [], [], [], []],
                                dict(REQUEST, title="Test Track (Instrumental)"))
        self.assertEqual(result["status"], "not_found")
        self.secondary_fetch.assert_not_called()

    def test_instrumental_candidate_cannot_supply_plain(self):
        wanted = lyrics.metadata(REQUEST)[1]
        self.assertIsNone(lyrics.plain_record(record(instrumental=True), wanted))
        self.assertIsNone(lyrics.plain_record(record(albumName="Karaoke"), wanted))

    def test_fallback_survives_later_provider_failure(self):
        result, _ = self.remote([record(duration=250), lyrics.FetchFailure()])
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["synced"])

    def test_second_provider_plain_only_and_encoded_path(self):
        self.secondary_fetch.return_value = {"lyrics": "Synthetic secondary text"}
        result, _ = self.remote([None, [], [], []])
        self.assertEqual(result["source"], "lyrics.ovh")
        self.assertEqual(result["lines"], [])
        self.assertFalse(result["synced"])
        endpoint, params = self.secondary_fetch.call_args.args
        self.assertEqual(endpoint, "/v1/Test%20Artist/Test%20Track")
        self.assertEqual(params, {})

    def test_second_provider_failures_explicit(self):
        self.secondary_fetch.side_effect = lyrics.FetchFailure()
        result, _ = self.remote([None, [], [], []])
        self.assertEqual(result["status"], "offline")

    def test_no_secondary_after_rate_limit_or_cooldown(self):
        for error in (lyrics.FetchFailure("rate_limited", 60), lyrics.FetchFailure("offline", 120)):
            with self.subTest(error=error.status):
                self.remote([error], dict(REQUEST, refresh=True))
        self.secondary_fetch.assert_not_called()

    def test_secondary_not_used_when_primary_has_text(self):
        self.remote([record(duration=250), [], [], []])
        self.secondary_fetch.assert_not_called()

    def test_secondary_output_bounded(self):
        self.secondary_fetch.return_value = {"lyrics": "x" * (lyrics.MAX_TEXT + 100)}
        result, _ = self.remote([None, [], [], []])
        self.assertEqual(len(result["plain"]), lyrics.MAX_TEXT)


if __name__ == "__main__":
    unittest.main()