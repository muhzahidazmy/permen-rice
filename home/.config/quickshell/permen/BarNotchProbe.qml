import QtQuick
import Quickshell.Io

// Read-only local IPC. No private contents are retained; only presence/geometry.
// Failure or a deadline restores the bar clock instead of keeping stale state.
Item {
    id: probe
    property bool enabled: false
    property string outputName: ""
    readonly property bool available: present && enabled
    property bool present: false
    property real notchWidth: 204
    property bool streamDone: false
    property bool exitDone: false
    property bool exitOk: false
    property bool pending: false
    function refresh() {
        if (!enabled || pending || query.running) return;
        pending=true; streamDone=false; exitDone=false; exitOk=false;
        query.running=true; deadline.restart();
    }
    function finish() {
        if (!pending || !streamDone || !exitDone) return;
        deadline.stop(); pending=false;
        try {
            const value=JSON.parse(output.text);
            if (!exitOk || !isFinite(value.width) || value.width < 1 || value.width > 600) throw new Error("Offline");
            notchWidth=value.width; present=true;
        } catch (error) { present=false; notchWidth=204; }
    }
    onEnabledChanged: {
        if (enabled) refresh();
        else { present=false; deadline.stop(); query.running=false; pending=false; }
    }
    onOutputNameChanged: { present=false; if (enabled) refresh(); }
    Component.onCompleted: refresh()
    Timer { interval: 2000; running: probe.enabled; repeat: true; onTriggered: probe.refresh() }
    Timer {
        id: deadline; interval: 1200
        onTriggered: { probe.present=false; probe.notchWidth=204; probe.pending=false; query.running=false; }
    }
    Process {
        id: query
        command: ["/usr/bin/qs", "-c", "z4u10-host-notch", "ipc", "call", "notch-" + probe.outputName, "metrics"]
        stdout: StdioCollector { id: output; onStreamFinished: { probe.streamDone=true; probe.finish(); } }
        onExited: code => { probe.exitOk=code===0; probe.exitDone=true; probe.finish(); }
    }
}
