"""Actual greeter UI with isolated HOME/cache/bus, no greetd socket or login.

Run: python3 -B -m unittest discover -s ~/.config/quickshell/permen-login/tests -v
"""
from pathlib import Path
import shutil
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "permen/tests"))
import test_settings_qml as harness

SOURCE = Path(__file__).resolve().parents[1]
UPSTREAM = Path("/var/cache/dms-greeter/.cache/dms-greeter-shell/c6f7fbbb488a10ab")


@unittest.skipUnless(harness.QS, "qs executable is not installed")
class LoginQmlTests(unittest.TestCase):
    setUp = harness.SettingsQmlTests.setUp
    run_qml = harness.SettingsQmlTests.run_qml
    result = harness.SettingsQmlTests.result

    def prepare(self):
        for name in ("Common", "DCommon", "Services", "Widgets", "Modules", "assets", "translations"):
            shutil.copytree(SOURCE / name, self.folder / name, ignore=shutil.ignore_patterns("*.jpg"))
        # Synthetic bundled avatar for the test user (never a real photo).
        sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "permen-lock/tests"))
        from test_lock_qml import write_png
        write_png(self.folder / "assets/permen/permen.jpg")
        self.env.pop("GREETD_SOCK", None)
        cache = self.folder / "greeter-cache"
        (cache / ".local/state").mkdir(parents=True)
        (cache / "settings.json").write_text('{"greeterEnableFprint":false,"greeterEnableU2f":false,"greeterRememberLastUser":true,"greeterRememberLastSession":true,"greeterWidgetInstances":[]}')
        (cache / ".local/state/memory.json").write_text('{"lastSuccessfulUser":"permen"}')
        self.env["DMS_GREET_CFG_DIR"] = str(cache)
        self.env["DMS_RUN_GREETER"] = "1"

    def test_password_layout_feedback_avatar_and_session_selection(self):
        self.prepare()
        output = self.run_qml('''import QtQuick
import QtQuick.Window
import Quickshell
import qs.Common
import qs.DCommon.Common as DC
import qs.Modules.Greetd
import qs.Services
ShellRoot {
    id: root
    property int step: 0
    property var sizes: [[1920,1080],[1366,768],[1024,600],[800,600],[390,640],[320,480]]
    Component.onCompleted: {
        DC.Style.theme=Theme; DC.Style.settings=SettingsData; DC.I18n.backend=I18n;
        DC.Paths.backend=Paths; DC.Log.backend=Log; DC.Host.session=SessionService; DC.Host.cache=CacheData;
    }
    Window { visible:true; width:1920; height:1080; GreeterContent { id:host; isPrimaryScreen:true; width:1920; height:1080 } }
    function find(item,name) {
        if(item.objectName===name)return item;
        for(const child of item.children) {const match=find(child,name);if(match)return match;}
        return null;
    }
    function check(value,message) {if(!value)throw new Error(message);}
    Timer {running:true;interval:450;repeat:true;onTriggered:{
        try {
            if(root.step===0) {
                host.submitUsername("permen");
                const input=root.find(host,"loginPasswordInput");
                input.text="x".repeat(4096); input.cursorPosition=4096;
                GreeterState.authFeedbackMessage="Autentikasi gagal. Silakan coba lagi. ".repeat(8)+"X".repeat(180);
            } else if(root.step<=root.sizes.length) {
                const input=root.find(host,"loginPasswordInput");
                root.check(input.text.length===4096 && GreeterState.passwordBuffer.length===4096,"password truncated");
                root.check(input.clip && input.echoMode===TextInput.Password,"password masking/clipping");
                const error=root.find(host,"loginFeedback");
                const auth=root.find(host,"loginAuth");
                root.check(error.textFormat===Text.PlainText && error.width<=auth.width+1 && error.height>30,"bounded wrapped feedback");
                root.check(auth.height>=error.y+error.height-1,"feedback excluded from card height");
                const scroll=root.find(host,"loginScroll");
                root.check(scroll.visible,"primary login card not visible");
                const pos=scroll.mapToItem(host,0,0);
                root.check(pos.x>=0 && pos.y>=0 && pos.x+scroll.width<=host.width+1 && pos.y+scroll.height<=host.height+1,"card viewport");
                root.check(root.find(host,"loginAvatar").status===Image.Ready,"local avatar");
                root.check(root.find(host,"loginSession")!==null && root.find(host,"loginPower")!==null,"session/power controls");
                if(root.step<root.sizes.length) {
                    host.width=root.sizes[root.step][0];host.height=root.sizes[root.step][1];
                } else {
                    GreeterState.passwordBuffer="";GreeterState.authFeedbackMessage="";
                    host.enterManualUsernameEntry();
                }
            } else {
                root.check(root.find(host,"loginPasswordInput").text==="","password clear sync");
                GreeterState.sessionList=["Synthetic A","Synthetic B"];
                GreeterState.sessionExecs=["synthetic-a","synthetic-b"];
                GreeterState.sessionPaths=["/a.desktop","/b.desktop"];
                GreeterState.sessionDesktopIds=["a.desktop","b.desktop"];
                GreeterState.sessionDesktopNames=["A","B"];
                host.sessionDropdownItem.valueChanged("Synthetic B");
                root.check(GreeterState.selectedSession==="synthetic-b" && GreeterState.sessionManuallySelected,"session selection");
                console.warn("RESULT",JSON.stringify({sizes:6,passwordLength:4096,avatar:true,session:true}));Qt.quit();
            }
            root.step++;
        } catch(error) {console.warn("FAILED",String(error));Qt.quit();}
    }}
}
''')
        self.assertEqual(self.result(output, "RESULT"), {"sizes": 6, "passwordLength": 4096, "avatar": True, "session": True})
        for warning in ("ReferenceError", "TypeError", "Binding loop", "Cannot assign", "Cannot anchor", "is not a type"):
            self.assertNotIn(warning, output, output)

    def test_auth_backend_unchanged_and_no_private_session_integration(self):
        before = (UPSTREAM / "Modules/Greetd/GreeterContent.qml").read_text()
        after = (SOURCE / "Modules/Greetd/GreeterContent.qml").read_text()
        expected = before.replace('''    GreeterWidgetLayer {
        anchors.fill: parent
        focus: true
        screenName: root.screen?.name ?? ""
        lockHost: root
    }''', '''    PermenLoginView {
        anchors.fill: parent
        focus: true
        host: root
    }''')
        self.assertEqual(after, expected)
        for name in ("GreeterState.qml", "GreetdMemory.qml", "GreetdSettings.qml", "GreeterSurface.qml"):
            self.assertEqual((SOURCE / "Modules/Greetd" / name).read_bytes(), (UPSTREAM / "Modules/Greetd" / name).read_bytes())
        self.assertEqual((SOURCE / "shell.qml").read_bytes(), (UPSTREAM / "shell.qml").read_bytes())
        view = (SOURCE / "Modules/Greetd/PermenLoginView.qml").read_text()
        for forbidden in ("LockHistory", "LockMedia", "Mpris", "notifications.json", "lockSnapshot", "execDetached"):
            self.assertNotIn(forbidden, view)
        text_field = (SOURCE / "DCommon/Widgets/DTextField.qml").read_text()
        self.assertIn("autoScroll: true", text_field)
        self.assertIn("Qt.ImhSensitiveData", text_field)


if __name__ == "__main__":
    unittest.main()