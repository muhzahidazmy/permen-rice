#!/usr/bin/env python3
"""Seven-second, no-auth preview using an isolated cache and no greetd socket."""
import os
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_login_qml import LoginQmlTests, SOURCE


def main():
    if not os.environ.get("WAYLAND_DISPLAY"):
        raise SystemExit("Preview requires an existing Wayland session.")
    harness = LoginQmlTests()
    harness.setUp()
    try:
        harness.prepare()
        text = (SOURCE / "shell.qml").read_text().replace(
            "import QtQuick\n", "import QtQuick\nimport Quickshell.Wayland\n", 1)
        text = text.replace("    GreeterSurface {}", '''    PanelWindow {
        screen: Quickshell.screens[0]
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "permen-login-preview"
        GreeterContent { anchors.fill:parent; screen:Quickshell.screens[0] }
        // Preview is visual only: no login, power action or dropdown activation.
        MouseArea { anchors.fill:parent }
    }
    Timer { running:true; interval:7000; onTriggered:Qt.quit() }''')
        (harness.folder / "shell.qml").write_text(text)
        env = harness.env.copy()
        env["QT_QPA_PLATFORM"] = "wayland"
        env["WAYLAND_DISPLAY"] = os.path.join(
            os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"])
        return subprocess.run(["qs", "--no-color", "-p", str(harness.folder)],
                              env=env, timeout=12, check=False).returncode
    finally:
        harness.doCleanups()


if __name__ == "__main__":
    raise SystemExit(main())