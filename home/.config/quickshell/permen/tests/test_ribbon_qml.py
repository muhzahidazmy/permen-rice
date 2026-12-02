"""Native isolated Ribbon regression: service-free layout and signal wiring."""
import json
import shutil
import unittest
from pathlib import Path
import test_bar_qml as bar_harness
import test_settings_qml as harness

ROOT = Path(__file__).resolve().parents[1]

@unittest.skipUnless(harness.QS, 'qs executable is not installed')
class RibbonQmlTests(unittest.TestCase):
    setUp = harness.SettingsQmlTests.setUp
    run_qml = harness.SettingsQmlTests.run_qml
    result = harness.SettingsQmlTests.result
    prepare = bar_harness.BarQmlTests.prepare

    def test_notch_clock_fallback_recording_and_extreme_content(self):
        self.prepare()
        output = self.run_qml('''import Quickshell
import QtQuick
import QtQuick.Window
ShellRoot {
    id: root
    property var cases: []
    property int cursor: 0
    property int checked: 0
    property int launched: 0
    property int controlled: 0
    property int stopped: 0
    property int requested: 0
    Window {
        visible:true;width:1920;height:200
        BarContent {
            id: bar; width:1880;height:62
            appName:"Firefox";appTitle:"<b>"+"long title ".repeat(500)
            hasBattery:true;batteryPct:100;volume:100
            trayComponent: Component { Item {implicitWidth:900;implicitHeight:24} }
            onLauncherRequested:root.launched++
            onControlRequested:root.controlled++
            onStopRequested:root.stopped++
            onWorkspaceRequested:index=>root.requested=index
        }
    }
    function fail(message) {console.warn("FAILED",message);Qt.quit();}
    function find(item,name) {if(item.objectName===name)return item;for(const child of item.children){const value=find(child,name);if(value)return value;}return null;}
    Component.onCompleted: {
        for(const width of [350,728,984,1240,1326,1560,1880])
            for(const notch of [false,true])
                for(const notchWidth of [204,306,430])
                    for(const recording of [false,true])
                        cases.push({width:width,notch:notch,notchWidth:notchWidth,recording:recording});
    }
    Timer {running:true;repeat:true;interval:35;onTriggered:{
        if(root.cursor>0){
            const visual=bar.visualItem, config=root.cases[root.cursor-1];
            if(root.find(bar,"barClock").visible===config.notch){root.fail("clock fallback");return;}
            const left=visual.navigationItem,right=visual.systemItem,capture=visual.captureItem;
            if(left.width>visual.wingWidth+1||right.width>visual.wingWidth+1){root.fail("wing overflow "+JSON.stringify(config));return;}
            if(capture.visible && capture.x<bar.width-visual.wingWidth-1){root.fail("capture obscures notch "+JSON.stringify(config));return;}
            if(capture.visible && capture.x+capture.width>right.x-7){root.fail("capture overlap");return;}
            if(visual.titleItem.visible && visual.titleItem.x+visual.titleItem.width>visual.wingWidth+1){root.fail("title overlap");return;}
            root.checked++;
        }
        if(root.cursor===root.cases.length){
            const visual=bar.visualItem;
            visual.launcherRequested();visual.controlRequested();visual.workspaceRequested(9);visual.stopRequested();
            if(root.launched!==1||root.controlled!==1||root.requested!==9||root.stopped!==1){root.fail("signals not forwarded");return;}
            bar.captureBusy=true;bar.recording=false;
            if(root.find(bar,"barCapture").enabled){root.fail("busy stop enabled");return;}
            console.warn("RESULT",JSON.stringify({checked:root.checked,signals:true,busyGuard:true}));Qt.quit();return;
        }
        const config=root.cases[root.cursor++];
        bar.width=config.width;bar.notchPresent=config.notch;bar.notchWidth=config.notchWidth;bar.recording=config.recording;
        const workspaces=[];for(let i=0;i<24;i++)workspaces.push({idx:i+1,name:i===23?"A workspace name ".repeat(80):"",is_active:i===23,active_window_id:i===23?1:null});
        bar.workspaces=workspaces;
    }}
}
''')
        self.assertEqual(self.result(output, 'RESULT'), {'checked': 84, 'signals': True, 'busyGuard': True}, output)
        for warning in ('ReferenceError', 'TypeError', 'Binding loop', 'Cannot assign', 'Cannot anchor'):
            self.assertNotIn(warning, output, output)

    def test_probe_success_failure_timeout_recovery(self):
        self.prepare()
        fake = self.folder / 'notch.py'
        mode = self.folder / 'mode'
        mode.write_text('ok')
        fake.write_text('''import pathlib,time
mode=pathlib.Path(__file__).with_name('mode').read_text()
if mode=='ok': print('{"width":306}')
elif mode=='bad': print('{broken')
elif mode=='hang': time.sleep(10)
else: raise SystemExit(1)
''')
        probe = (ROOT / 'BarNotchProbe.qml').read_text().replace(
            '["/usr/bin/qs", "-c", "z4u10-host-notch", "ipc", "call", "notch-" + probe.outputName, "metrics"]',
            '["python3", "' + str(fake) + '"]')
        (self.folder / 'BarNotchProbe.qml').write_text(probe)
        qml = '''import Quickshell
import Quickshell.Io
import QtQuick
ShellRoot {
    id: root
    property int stage:0
    BarNotchProbe {id:probe;enabled:true;outputName:"test"}
    Process {id:setter;command:["python3","-c","from pathlib import Path;Path('__MODE__').write_text('"+root.nextMode+"')"]}
    property string nextMode:""
    Timer {interval:8000;running:true;onTriggered:{console.warn("TIMEOUT");Qt.quit();}}
    Timer {interval:50;running:true;repeat:true;onTriggered:{
        if(root.stage===0 && probe.available){
            if(probe.notchWidth!==306){console.warn("FAILED","width");Qt.quit();return;}
            root.nextMode="bad";setter.running=true;root.stage=1;
        }else if(root.stage===1 && !setter.running){probe.refresh();root.stage=2;}
        else if(root.stage===2 && !probe.pending && !probe.available){root.nextMode="hang";setter.running=true;root.stage=3;}
        else if(root.stage===3 && !setter.running){probe.refresh();root.stage=4;}
        else if(root.stage===4 && !probe.pending && !probe.available){root.nextMode="ok";setter.running=true;root.stage=5;}
        else if(root.stage===5 && !setter.running){probe.refresh();root.stage=6;}
        else if(root.stage===6 && probe.available){probe.enabled=false;if(probe.available){console.warn("FAILED","disable");Qt.quit();return;}console.warn("RESULT",JSON.stringify({recovered:true,disabled:true}));Qt.quit();}
    }}
}
'''.replace('__MODE__', str(mode))
        output = self.run_qml(qml)
        self.assertEqual(self.result(output,'RESULT'), {'recovered':True,'disabled':True}, output)
        for warning in ('ReferenceError','TypeError','Binding loop','Cannot assign'):
            self.assertNotIn(warning, output, output)

if __name__ == '__main__':
    unittest.main()
