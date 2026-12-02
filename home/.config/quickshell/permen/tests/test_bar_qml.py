"""Native visual tests isolated from services; optional invisible Wayland smoke."""
import json
import os
from pathlib import Path
import shutil
import unittest

import test_settings_qml as harness

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(harness.QS, "qs executable is not installed")
class BarQmlTests(unittest.TestCase):
    setUp = harness.SettingsQmlTests.setUp
    run_qml = harness.SettingsQmlTests.run_qml
    result = harness.SettingsQmlTests.result

    def prepare(self):
        for filename in ("BarContent.qml", "ClassicBarContent.qml", "RibbonBarContent.qml", "RibbonGlyph.qml", "BarNotchProbe.qml", "BarSettings.qml", "ActionButton.qml",
                         "Tile.qml", "Flower.qml", "WifiIcon.qml", "SpeakerIcon.qml", "BatteryIcon.qml"):
            shutil.copy2(ROOT / filename, self.folder / filename)
        theme = (ROOT / "Theme.qml").read_text()
        (self.folder / "Theme.qml").write_text(theme)
        (self.folder / "Settings.qml").write_text('''pragma Singleton
import Quickshell
import QtQuick
Singleton {
    property string accent: "#D4FF3F"
    property int gap: 20
    property string barLocation: "top"
    property string barType: "floating"
    property int barGap: 20
    property bool reducedMotion: true
    function resetBar() { barLocation="top";barType="floating";barGap=20; }
}
''')

    def test_all_layouts_responsive_and_controls(self):
        self.prepare()
        output = self.run_qml('''import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    property var cases: []
    property int cursor: 0
    property int viewportWidth: 1920
    property int viewportHeight: 900
    property var results: []
    Window {
        visible: true; width: 1920; height: 1080
        BarContent {
            id: bar
            width: vertical ? 72 : compact ? Math.min(implicitWidth,root.viewportWidth-40) : root.viewportWidth-40
            height: vertical ? compact ? Math.min(implicitHeight,root.viewportHeight-40) : root.viewportHeight-40 : floating ? 62 : 78
            appName: "org.test.VeryLongApplicationName"
            appTitle: "A very long focused window title that should elide, never overflow"
            timeText: "10:24"; volume: 72; hasBattery: true; batteryPct: 86
            trayComponent: Component { Item { implicitWidth:bar.vertical?24:580;implicitHeight:bar.vertical?580:24 } }
            workspaces: [{idx:1,is_active:true,active_window_id:1},{idx:2,is_active:false,active_window_id:null},{idx:3,is_active:false,active_window_id:2}]
        }
        BarSettings { id: settings; width: 700; visible: false }
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (let i=0; i<item.children.length; i++) {
            const found=find(item.children[i],name); if (found) return found;
        }
        return null;
    }
    function fail(message) { console.warn("FAILED", message); Qt.quit(); }
    Component.onCompleted: {
        for (const width of [1920,1440,1024,768,390])
            for (const location of ["top","bottom","left","right"])
                for (const type of ["floating","docked","compact"])
                    for (const recording of [false,true])
                        root.cases.push({width:width,height:900,location:location,type:type,recording:recording,stress:false});
        for (const location of ["top","bottom","left","right"])
            for (const type of ["floating","docked","compact"])
                root.cases.push({width:1440,height:390,location:location,type:type,recording:true,stress:true});
    }
    Timer {
        running: true; repeat: true; interval: 40
        onTriggered: {
            if (root.cursor > 0) {
                const config=root.cases[root.cursor-1];
                for (const name of ["barLauncher","barWorkspaces","barTitle","barTray","barStatus","barClock","barCapture"]) {
                    const tile=root.find(bar,name);
                    if (!tile) {root.fail("missing "+name);return;}
                    if (!tile.visible) continue;
                    const p=tile.mapToItem(bar,0,0);
                    if (p.x < -1 || p.y < -1 || p.x+tile.width > bar.width+1 || p.y+tile.height > bar.height+1) {
                        root.fail(JSON.stringify({config:config,name:name,x:p.x,y:p.y,w:tile.width,h:tile.height,bw:bar.width,bh:bar.height}));return;
                    }
                }
                if (bar.vertical && root.find(bar,"barTitle").visible) {root.fail("vertical title");return;}
                if (bar.compact && (root.find(bar,"barStatus").visible || root.find(bar,"barTray").visible)) {root.fail("compact status");return;}
                root.results.push(config);
            }
            if (root.cursor >= root.cases.length) {
                root.find(settings,"barLocation-left").clicked();
                root.find(settings,"barType-docked").clicked();
                Settings.barGap=26;
                if (Settings.barLocation!=="left" || Settings.barType!=="docked" || root.find(settings,"barGapPlus").enabled) {root.fail("settings choices");return;}
                root.find(settings,"barType-floating").clicked();
                root.find(settings,"barGapPlus").clicked();
                if (Settings.barGap!==28) {root.fail("gap restore");return;}
                Settings.resetBar();
                if (Settings.barLocation!=="top" || Settings.barType!=="floating" || Settings.barGap!==20) {root.fail("reset");return;}
                console.warn("RESULT",JSON.stringify({count:root.results.length,controls:true}));Qt.quit();return;
            }
            const config=root.cases[root.cursor++];
            bar.location=config.location;bar.barType=config.type;
            bar.recording=config.recording;
            root.viewportWidth=config.width;
            root.viewportHeight=config.height;
            let workspaces=[];
            for (let i=0; i<(config.stress?24:3); i++) workspaces.push({idx:i+1,is_active:i===0,active_window_id:i===0?1:null});
            bar.workspaces=workspaces;
        }
    }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"count": 132, "controls": True}, output)
        for warning in ("ReferenceError", "TypeError", "Binding loop", "QML GridLayout", "Cannot assign", "Cannot anchor"):
            self.assertNotIn(warning, output, output)

    def test_panel_anchors_reservation_and_dynamic_switching(self):
        if not os.environ.get("WAYLAND_DISPLAY"):
            self.skipTest("Invisible PanelWindow smoke requires a Wayland backend")
        self.prepare()
        self.env["QT_QPA_PLATFORM"] = "wayland"
        self.env["WAYLAND_DISPLAY"] = os.path.join(
            os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"])
        shutil.copy2(ROOT / "Bar.qml", self.folder / "Bar.qml")
        fixtures = {
            "Niri": 'property string focusedApp: "test"; property string focusedTitle: "test"; function workspacesFor(output) { return [{idx:1,is_active:true,active_window_id:1}]; } function focusWorkspace(index) {}',
            "Status": 'property date now: new Date(); property bool wifiOn:true; property bool muted:false; property int volume:70; property bool hasBattery:true; property int batteryPct:80; property bool charging:false',
            "Capture": 'property bool recording:false; property bool busy:false; property int seconds:0; function stop() {}',
            "Launcher": 'function toggle() {}',
            "Control": 'function toggle() {}',
        }
        for name, properties in fixtures.items():
            (self.folder / (name + ".qml")).write_text(
                'pragma Singleton\nimport Quickshell\nimport QtQuick\nSingleton { ' + properties + ' }\n')
        (self.folder / "Tray.qml").write_text('import QtQuick\nItem {property var window;property bool vertical:false;property string location:"top"}\n')
        output = self.run_qml('''import Quickshell
import QtQuick
ShellRoot {
    id: root
    property int cursor: 0
    property var results: []
    // Never map or reserve a surface on the real compositor.
    Bar { id: panel; visible: false; modelData: Quickshell.screens[0] }
    Timer {
        running:true;repeat:true;interval:50
        onTriggered: {
            if (root.cursor>0) {
                const count=Number(panel.anchors.top)+Number(panel.anchors.bottom)+Number(panel.anchors.left)+Number(panel.anchors.right);
                const expected=(panel.vertical?72:Settings.barType==="floating"?62:78)+(Settings.barType==="docked"?0:Settings.barGap);
                if (count!==3 || panel.exclusiveZone!==expected || panel.reservedSpace!==expected) {console.warn("FAILED","anchors or reservation");Qt.quit();return;}
                if ((panel.vertical && panel.implicitWidth!==expected) || (!panel.vertical && panel.implicitHeight!==expected)) {console.warn("FAILED","surface thickness");Qt.quit();return;}
                root.results.push({location:Settings.barLocation,type:Settings.barType,reserved:expected});
            }
            if (root.cursor===12) { console.warn("RESULT",JSON.stringify({count:root.results.length}));Qt.quit();return; }
            Settings.barLocation=["top","bottom","left","right"][Math.floor(root.cursor/3)];
            Settings.barType=["floating","docked","compact"][root.cursor%3];
            root.cursor++;
        }
    }
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"count": 12}, output)
        for warning in ("ReferenceError", "TypeError", "Binding loop", "Cannot assign", "Cannot anchor"):
            self.assertNotIn(warning, output, output)


if __name__ == "__main__":
    unittest.main()
