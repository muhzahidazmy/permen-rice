"""Isolated real-QML regressions: no session lock, PAM, notification bus or media actions.

Run: python3 -B -m unittest discover -s ~/.config/quickshell/permen-lock/tests -v
"""
from pathlib import Path
import shutil
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "permen/tests"))
import test_settings_qml as harness

SOURCE = Path(__file__).resolve().parents[1]
DESKTOP = Path(__file__).resolve().parents[2] / "permen"


def write_png(path, size=64, rgb=(143, 179, 209)):
    """Tiny synthetic avatar, so tests never read a real photo."""
    import struct, zlib
    row = b"\x00" + bytes(rgb) * size
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(row * size)) + chunk(b"IEND", b""))


@unittest.skipUnless(harness.QS, "qs executable is not installed")
class LockQmlTests(unittest.TestCase):
    setUp = harness.SettingsQmlTests.setUp
    run_qml = harness.SettingsQmlTests.run_qml
    result = harness.SettingsQmlTests.result

    def prepare(self, real_history=False):
        for name in ("LockView", "LockMedia", "LockHistory", "Settings"):
            shutil.copy2(SOURCE / (name + ".qml"), self.folder)
        for name in ("Theme", "Tile", "PopIn", "Flower", "RoundKey", "Glyph", "KaraokeLines", "DesktopLyricsState", "DesktopMusic", "BatteryIcon"):
            shutil.copy2(DESKTOP / (name + ".qml"), self.folder)
        # Valid local asset, with missing-image tested independently.
        write_png(self.folder / "avatar.png")
        if real_history:
            path = self.folder / "LockHistory.qml"
            text = path.read_text().replace(
                '["qs", "ipc", "-c", "permen", "call", "notifs", "lockSnapshot"]',
                '["python3", "-c", "print(\'{}\')"]')
            path.write_text(text)
        else:
            (self.folder / "LockHistory.qml").write_text('''pragma Singleton
import Quickshell
import QtQuick
Singleton { property var entries: []; property string status: "Belum ada notifikasi" }
''')

    def clean_output(self, output):
        for warning in ("ReferenceError", "TypeError", "Binding loop", "Cannot assign", "Cannot anchor", "is not a type"):
            self.assertNotIn(warning, output, output)

    def test_password_errors_layout_and_empty_states(self):
        self.prepare()
        output = self.run_qml('''import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    property int step: 0
    property var sizes: [[1920,1080],[1366,768],[1024,600],[800,600],[390,640],[320,480]]
    QtObject {
        id: state
        property string user: "Synthetic user with a very long name"
        property string pass: ""
        property string err: ""
        property bool busy: false
        property bool leaving: false
        function tryUnlock() {}
    }
    Window {
        visible: true; width: 1920; height: 1080
        LockView { id: view; width: 1920; height: 1080; st: state; avatarSource: Qt.resolvedUrl("avatar.png") }
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children) { const found = find(child, name); if (found) return found; }
        return null;
    }
    function check(ok, message) { if (!ok) throw new Error(message); }
    Timer {
        running: true; interval: 150; repeat: true
        onTriggered: {
            try {
                const input = root.find(view, "passwordInput");
                if (root.step === 0) {
                    root.check(root.find(view, "lockAvatar").status === Image.Ready, "local avatar not loaded");
                    input.text = "x".repeat(4096); input.cursorPosition = input.length;
                    state.err = "Autentikasi gagal, silakan coba kembali. ".repeat(8) + "X".repeat(180);
                } else if (root.step <= root.sizes.length) {
                    root.check(input.text.length === 4096 && state.pass.length === 4096, "password truncated");
                    root.check(input.clip && input.autoScroll && input.echoMode === TextInput.Password, "password masking/scrolling");
                    root.check(input.cursorRectangle.x >= -1 && input.cursorRectangle.x <= input.width + 1, "cursor not scrolled into view");
                    const box = root.find(view, "passwordError");
                    const text = root.find(view, "passwordErrorText");
                    const cardWidth = view.compact ? Math.min(460, view.width - 48) : Math.min(840, view.width * 0.44);
                    root.check(box.width <= cardWidth - 56 + 1 && text.width < box.width && text.height > 20, "unbounded error");
                    const scroll = root.find(view, "lockScroll");
                    const pos = scroll.mapToItem(view, 0, 0);
                    root.check(pos.x >= 0 && pos.y >= 0 && pos.x + scroll.width <= view.width + 1 && pos.y + scroll.height <= view.height + 1, "card outside viewport");
                    if (root.step === root.sizes.length) {
                        state.pass = ""; state.err = ""; state.busy = true;
                        view.avatarSource = "";
                    } else {
                        view.width = root.sizes[root.step][0]; view.height = root.sizes[root.step][1];
                    }
                } else if (root.step === root.sizes.length + 1) {
                    root.check(input.text === "" && !input.enabled, "clear/busy contract");
                    root.check(root.find(view, "lockAvatar").status !== Image.Ready, "missing avatar fallback");
                    root.check(root.find(view, "historyEmpty").visible, "empty history");
                    state.busy = false;
                    let entries = [];
                    for (let i = 0; i < 30; i++) entries.push({appName:"<b>App</b>".repeat(20), timestamp:Date.now()-i*60000, body:"NEVER RENDER", summary:"NEVER RENDER"});
                    LockHistory.entries = entries;
                } else {
                    const list = root.find(view, "historyList");
                    root.check(list.count === 30 && list.height === (view.compact ? 4 : 7) * 40 && list.clip, "bounded history");
                    root.check(!root.find(view, "historyEmpty").visible, "history empty state stale");
                    root.check(input.enabled, "input did not recover");
                    console.warn("RESULT", JSON.stringify({sizes:root.sizes.length, passwordLength:4096, states:true})); Qt.quit();
                }
                root.step++;
            } catch (error) { console.warn("FAILED", String(error)); Qt.quit(); }
        }
    }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"sizes": 6, "passwordLength": 4096, "states": True})
        self.clean_output(output)

    def test_media_capabilities_and_transport_only(self):
        self.prepare()
        output = self.run_qml('''import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    property int calls: 0
    QtObject {
        id: player
        property bool isPlaying: true
        property bool canControl: true
        property bool canGoPrevious: true
        property bool canGoNext: false
        property bool canTogglePlaying: true
        property string trackTitle: "<img src='https://invalid'>Long synthetic title"
        property string trackArtist: "Synthetic artist"
        property string identity: "Synthetic player"
        function previous() { root.calls++; }
        function next() { root.calls++; }
        function togglePlaying() { root.calls++; }
    }
    Window { visible:true; width:500; height:300; LockMedia { id:media; width:400; player:null } }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children) { const found=find(child,name); if(found)return found; }
        return null;
    }
    Timer { running:true; interval:200; onTriggered: {
        const prev=root.find(media,"mediaPrevious"), next=root.find(media,"mediaNext"), toggle=root.find(media,"mediaToggle");
        prev.clicked(); next.clicked(); toggle.clicked();
        if(root.calls!==0) {console.warn("FAILED","absent player");Qt.quit();return;}
        media.player=player;
        prev.clicked(); next.clicked(); toggle.clicked();
        if(root.calls!==2 || next.enabled || !toggle.enabled) {console.warn("FAILED","capability guard");Qt.quit();return;}
        player.canControl=false;
        prev.clicked(); toggle.clicked();
        if(root.calls!==2 || prev.enabled || toggle.enabled) {console.warn("FAILED","canControl guard");Qt.quit();return;}
        if(root.find(media,"mediaTitle").textFormat!==Text.PlainText) {console.warn("FAILED","markup");Qt.quit();return;}
        console.warn("RESULT",JSON.stringify({calls:root.calls,capabilities:true}));Qt.quit();
    } }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"calls": 2, "capabilities": True})
        self.clean_output(output)
        source = (SOURCE / "LockMedia.qml").read_text()
        for forbidden in ("execDetached", "openUri", ".raise(", "trackArtUrl", "DesktopEntries"):
            self.assertNotIn(forbidden, source)

    def test_history_parser_allowlist_and_fail_closed(self):
        self.prepare(real_history=True)
        output = self.run_qml('''import Quickshell
import QtQuick
ShellRoot {
    property var history: LockHistory
    Timer { running:true; interval:300; onTriggered: {
        const now=Date.now();
        const payload={version:1,ok:true,enabled:true,loaded:true,entries:[
            {appName:"Synthetic",timestamp:now,body:"SECRET",summary:"SECRET",actions:["launch"]},
            {appName:"Future",timestamp:now+60000},{appName:"Invalid",timestamp:"bad"},
            {appName:"Old",timestamp:now-31*86400000}]};
        LockHistory.accept(JSON.stringify(payload));
        if(JSON.stringify(LockHistory.entries)!==JSON.stringify([{appName:"Synthetic",timestamp:now}])) {console.warn("FAILED","allowlist");Qt.quit();return;}
        for(const value of ["bad", "{}", JSON.stringify(Object.assign({},payload,{loaded:false})),JSON.stringify(Object.assign({},payload,{enabled:false}))]) {
            LockHistory.accept(value);
            if(LockHistory.entries.length!==0) {console.warn("FAILED","fail closed");Qt.quit();return;}
        }
        console.warn("RESULT",JSON.stringify({privacy:true}));Qt.quit();
    } }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"privacy": True})
        self.clean_output(output)

    def test_snapshot_producer_excludes_sensitive_records_and_fields(self):
        shutil.copy2(DESKTOP / "LockSnapshot.js", self.folder)
        output = self.run_qml('''import Quickshell
import QtQuick
import "LockSnapshot.js" as Snapshot
ShellRoot {
    Timer {running:true;interval:50;onTriggered:{
        const now=Date.now();
        const base={appName:"Synthetic",timestamp:now,summary:"SECRET",body:"SECRET",actions:["launch"],image:"SECRET"};
        const rows=[base,Object.assign({},base,{private:true}),Object.assign({},base,{transient:true}),Object.assign({},base,{hints:{"x-kde-visibility":"private"}}),Object.assign({},base,{timestamp:now-8*86400000})];
        const data=Snapshot.snapshot(rows,true,true,7,now);
        if(data.entries.length!==1 || JSON.stringify(data).includes("SECRET") || Object.keys(data.entries[0]).sort().join(",")!=="appName,timestamp") {console.warn("FAILED","snapshot privacy");Qt.quit();return;}
        if(Snapshot.snapshot(rows,false,true,7,now).entries.length || Snapshot.snapshot(rows,true,false,7,now).entries.length) {console.warn("FAILED","snapshot policy");Qt.quit();return;}
        console.warn("RESULT",JSON.stringify({snapshot:true}));Qt.quit();
    }}
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"snapshot": True})
        self.clean_output(output)

    def test_history_process_collects_metadata_and_clears_on_failure(self):
        self.prepare(real_history=True)
        # Replace only the IPC command with an isolated fixture process. Exercise
        # the actual StdioCollector and Process signal ordering, not just accept().
        fixture = self.folder / "snapshot.py"
        fixture.write_text('''import json, pathlib, sys, time
marker = pathlib.Path(__file__).with_suffix(".called")
if marker.exists():
    print("invalid")
    sys.exit(1)
marker.touch()
print(json.dumps({"version":1,"ok":True,"enabled":True,"loaded":True,
                  "entries":[{"appName":"Synthetic","timestamp":int(time.time()*1000),"body":"SECRET"}]}))
''')
        history = self.folder / "LockHistory.qml"
        history.write_text(history.read_text().replace(
            '["python3", "-c", "print(\'{}\')"]',
            '["python3", "' + str(fixture) + '"]')
            .replace("interval: 5000", "interval: 700"))
        output = self.run_qml('''import Quickshell
import QtQuick
ShellRoot {
    id: root
    property var history: LockHistory
    property bool sawMetadata: false
    Timer {running:true;repeat:true;interval:50;onTriggered:{
        if(LockHistory.entries.length===1) {
            if(JSON.stringify(LockHistory.entries).includes("SECRET")) {console.warn("FAILED","process payload");Qt.quit();return;}
            root.sawMetadata=true;
        }
        if(root.sawMetadata && LockHistory.entries.length===0 && LockHistory.status==="Riwayat tidak tersedia") {
            console.warn("RESULT",JSON.stringify({process:true,cleared:true}));Qt.quit();
        }
    }}
    Timer {running:true;interval:3000;onTriggered:{console.warn("FAILED","IPC collector or recovery");Qt.quit();}}
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"process": True, "cleared": True})
        self.clean_output(output)


if __name__ == "__main__":
    unittest.main()