//@ pragma UseQApplication
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick

// Permen lock screen. One process per lock: it locks on start and quits after unlocking.
// Preview (no real lock): PERMEN_LOCK_PREVIEW=1 qs -c permen-lock
ShellRoot {
    id: root
    readonly property bool preview: Quickshell.env("PERMEN_LOCK_PREVIEW") === "1"
    // PERMEN_LOCK_PAMTEST=1 (with preview): submit a wrong password once to prove PAM answers.
    readonly property bool pamTest: Quickshell.env("PERMEN_LOCK_PAMTEST") === "1"
    Timer { running: root.preview && root.pamTest; interval: 1000; onTriggered: { lockState.pass = "permen-wrong-test"; lockState.tryUnlock(); } }

    QtObject {
        id: lockState
        property string user: Quickshell.env("USER")
        property string pass: ""
        property string err: ""
        property bool busy: false
        property bool leaving: false
        function tryUnlock() {
            if (busy || pass === "") return;
            if (root.preview && !root.pamTest) { err = "Mode pratinjau"; pass = ""; return; }
            busy = true; err = "";
            pam.start();
        }
    }

    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "swaylock"
        onPamMessage: { if (this.responseRequired) this.respond(lockState.pass); }
        onCompleted: result => {
            lockState.busy = false;
            console.log("PERMEN-LOCK pam result", result === PamResult.Success ? "success" : "fail");
            if (result === PamResult.Success) {
                lockState.pass = "";
                lockState.leaving = true;
                unlockTimer.start();
            } else {
                lockState.err = result === PamResult.MaxTries ? "Terlalu banyak percobaan, tunggu sebentar" : "Password salah";
                lockState.pass = "";
            }
        }
        onError: err => { console.log("PERMEN-LOCK pam error", err); lockState.busy = false; lockState.err = "Autentikasi gagal"; lockState.pass = ""; }
    }

    Timer { id: quitTimer; interval: 150; onTriggered: Qt.quit() }
    // Let the exit animation play, then release the session lock.
    Timer { id: unlockTimer; interval: 220; onTriggered: { lock.locked = false; quitTimer.start(); } }

    WlSessionLock {
        id: lock
        locked: !root.preview
        property bool wasSecure: false
        onSecureChanged: {
            if (secure) { wasSecure = true; return; }
            if (wasSecure && locked) quitTimer.start();
        }
        WlSessionLockSurface {
            id: surf
            color: Theme.lav
            LockView {
                anchors.fill: parent
                st: lockState
                primary: surf.screen === null || surf.screen === Quickshell.screens[0]
            }
        }
    }

    Variants {
        model: root.preview ? Quickshell.screens : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Theme.lav
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "permen-lock-preview"
            LockView { anchors.fill: parent; st: lockState; primary: modelData === Quickshell.screens[0] }
        }
    }
    Timer { running: root.preview; interval: 7000; onTriggered: Qt.quit() }
}
