"""Synthetic-only annotation contract tests.

The suite never reads clipboard data, starts a compositor capture, or invokes a
real desktop screenshot. Every source is generated in a temporary directory.
"""
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "scripts" / "annotate.py"
EDITOR = ROOT / "CaptureEditor.qml"


def call(payload):
    return subprocess.run(
        [sys.executable, str(HELPER)], input=json.dumps(payload) + "\n",
        text=True, capture_output=True, timeout=15,
    )


class AnnotationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.source = Path(self.tmp.name) / "fixture.png"
        image = Image.new("RGBA", (120, 90), (250, 250, 250, 255))
        image.save(self.source)

    def tearDown(self):
        self.tmp.cleanup()

    def test_inspect_and_save_change_pixels_and_keep_source(self):
        inspected = call({"action": "inspect", "source": str(self.source)})
        self.assertEqual(inspected.returncode, 0, inspected.stdout + inspected.stderr)
        self.assertEqual(json.loads(inspected.stdout)["width"], 120)
        before = self.source.read_bytes()
        result = call({
            "action": "save", "source": str(self.source), "operations": [
                {"type": "pen", "points": [[10, 10], [60, 10]], "width": 8, "color": "#FF0000"},
                {"type": "rectangle", "start": [20, 20], "end": [90, 60], "width": 4, "color": "#0000FF"},
                {"type": "text", "at": [30, 65], "text": "Hi", "size": 20, "color": "#000000"},
            ],
        })
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = Path(json.loads(result.stdout)["file"])
        self.assertNotEqual(output, self.source)
        self.assertEqual(self.source.read_bytes(), before)
        self.assertEqual(stat.S_IMODE(output.stat().st_mode), 0o600)
        with Image.open(output) as image:
            self.assertEqual(image.mode, "RGBA")
            self.assertEqual(image.getpixel((30, 10))[:3], (255, 0, 0))
            self.assertEqual(image.getpixel((20, 20))[:3], (0, 0, 255))
            self.assertTrue(any(pixel[:3] != (250, 250, 250)
                                for pixel in image.crop((30, 65, 60, 89)).getdata()))

    def test_undo_contract_is_current_snapshot_not_history(self):
        # QML's undo removes the last operation before this request is sent.
        operations = [{"type": "pen", "points": [[2, 2], [20, 2]], "width": 5, "color": "#FF0000"}]
        result = call({"action": "save", "source": str(self.source), "operations": operations})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = Path(json.loads(result.stdout)["file"])
        with Image.open(output) as image:
            self.assertEqual(image.getpixel((10, 2))[:3], (255, 0, 0))
            self.assertEqual(image.getpixel((60, 40))[:3], (250, 250, 250))
        empty = call({"action": "save", "source": str(self.source), "operations": []})
        self.assertEqual(empty.returncode, 0, empty.stdout + empty.stderr)
        with Image.open(json.loads(empty.stdout)["file"]) as image:
            self.assertEqual(image.getpixel((10, 2))[:3], (250, 250, 250))

    def test_invalid_fields_bounds_text_and_overwrite_are_rejected(self):
        for operation in [
            {"type": "text", "at": [0, 0], "text": "a\nb", "size": 20, "color": "#000000"},
            {"type": "pen", "points": [[-1, 1]], "width": 2, "color": "#000000"},
            {"type": "rectangle", "start": [0, 0], "end": [1, 1], "width": 2, "color": "red"},
        ]:
            result = call({"action": "save", "source": str(self.source), "operations": [operation]})
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(json.loads(result.stdout)["ok"])
        self.assertFalse(call({"action": "save", "source": str(self.source), "operations": [], "destination": "/tmp/x.png"}).returncode == 0)

    def test_qml_lints_and_helper_fixture_runtime_isolated(self):
        lint = subprocess.run(["qmllint", "-s", str(EDITOR)], capture_output=True, text=True, timeout=15)
        self.assertEqual(lint.returncode, 0, lint.stdout + lint.stderr)
        # Runtime proof is the real Pillow process against this generated fixture;
        # no QML shell is launched, and therefore no desktop is captured.
        result = call({"action": "inspect", "source": str(self.source)})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
