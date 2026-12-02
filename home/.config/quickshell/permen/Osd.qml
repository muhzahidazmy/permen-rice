pragma Singleton
import Quickshell
import QtQuick

Singleton {
    id: osd
    property string kind: "volume"
    property int value: 0
    property bool shown: false
    property bool ready: false

    function show(k, v) {
        kind = k; value = v; shown = true; hide.restart();
    }

    Timer { id: hide; interval: 1400; onTriggered: osd.shown = false }
    Timer { interval: 2500; running: true; onTriggered: osd.ready = true }

    Connections {
        target: Status
        function onVolumeChanged() { if (osd.ready) osd.show("volume", Status.volume); }
        function onMutedChanged() { if (osd.ready) osd.show("volume", Status.muted ? 0 : Status.volume); }
    }
}
