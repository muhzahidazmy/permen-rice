//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import QtQuick

// Permen shell: lavender wallpaper + giant clock, chunky bar, launcher,
// notifications, OSD. Run with `qs -c permen`.
ShellRoot {
    Variants { model: Quickshell.screens; Wall {} }
    Variants { model: Quickshell.screens; Bar {} }
    NotifPopups {}
    NotifCenter {}
    LauncherWindow {}
    OsdWindow {}
    ControlCenter {}
    DesktopWindow {}
    CaptureEditor {
        id: captureEditor
        onSaved: path => { Capture.lastFile = path; Capture.message = "Salinan anotasi tersimpan."; }
    }
    Connections {
        target: Capture
        function onAnnotateRequested(path) { captureEditor.openFile(path); }
    }
    Process {
        id: clipboardWatcher
        command:["python3",Quickshell.shellDir+"/scripts/clipboard-history.py","watch"]
        running:true
        onExited: clipboardRestart.restart()
    }
    Timer { id:clipboardRestart; interval:3000; onTriggered:clipboardWatcher.running=true }
    PolkitAgent { id: polkit }
    PolkitDialog { agent: polkit }

    // Touch singletons so the notification server and OSD watcher start immediately.
    readonly property var _boot: [Notifs.dnd, Osd.ready, Idle.caffeine, Settings.ready, Capture.availability]

    Connections { target:Launcher; function onOpenChanged() { if (Launcher.open) { Desktop.close(); Control.open=false; Notifs.centerOpen=false; } } }
    Connections { target:Control; function onOpenChanged() { if (Control.open) { Desktop.close(); Launcher.open=false; Notifs.centerOpen=false; } } }
    Connections { target:Notifs; function onCenterOpenChanged() { if (Notifs.centerOpen) { Desktop.close(); Launcher.open=false; Control.open=false; } } }

    IpcHandler {
        target: "desktop"
        function open(page: string): void { Desktop.open(page); }
        function close(): void { Desktop.close(); }
        function configureBar(location: string, type: string, spacing: int): bool { return Settings.configureBar(location,type,spacing); }
        function workflow(name: string): void { Workflows.activate(name); }
        function metrics(): string { return JSON.stringify({open:Desktop.opened,page:Desktop.page,settingsReady:Settings.ready,settings:Settings.values,error:Settings.error,workflowBusy:Workflows.busy}); }
    }
    IpcHandler {
        target: "launcher"
        function toggle(): void { Launcher.toggle(); }
        function open(): void { Launcher.open = true; }
        function close(): void { Launcher.open = false; }
        function search(query: string): void { Launcher.show(query); }
        function metrics(): string { return JSON.stringify({open:Launcher.open,mode:Launcher.mode,count:Launcher.resultCount,busy:Launcher.busy,error:Launcher.error}); }
    }
    IpcHandler {
        target: "capture"
        function shoot(kind: string): void { Capture.shoot(kind); }
        function record(audio: bool): void { Capture.startRecording(audio); }
        function stop(): void { Capture.stop(); }
        function toggle(): void { if (Capture.recording) Capture.stop(); else Capture.startRecording(false); }
        function annotate(): void { Capture.annotateLast(); }
        function metrics(): string { return JSON.stringify({recording:Capture.recording,seconds:Capture.seconds,busy:Capture.busy,availability:Capture.availability,message:Capture.message}); }
    }
    IpcHandler {
        target: "notifs"
        function lockSnapshot(): string { return Notifs.lockSnapshot(); }
        function toggle(): void { Notifs.centerOpen = !Notifs.centerOpen; if (Notifs.centerOpen) Control.open = false; }
        function clear(): void { Notifs.clearAll(); }
        function dnd(): void { Notifs.dnd = !Notifs.dnd; }
        function metrics(): string { return JSON.stringify({open:Notifs.centerOpen,dnd:Notifs.dnd,historyCount:Notifs.historyCount,liveCount:Notifs.liveCount,popupCount:Notifs.popupCount,loaded:Notifs.loaded,error:Notifs.error}); }
    }
    IpcHandler {
        target: "idle"
        function caffeine(): void { Idle.caffeine = !Idle.caffeine; }
        function lock(): void { Idle.lockNow(); }
    }
    IpcHandler {
        target: "control"
        function toggle(): void { Control.toggle(); }
        function page(name: string): void { Control.open = true; Control.page = name; }
        function hiddenWifi(): void { Control.open = true; Control.page = "wifi"; Control.hiddenWifiRequest++; }
    }
    IpcHandler {
        target: "osd"
        function brightness(pct: int): void { Osd.show("brightness", pct); }
        function volume(): void { Osd.show("volume", Status.volume); }
    }
}
