pragma Singleton
import Quickshell
import QtQuick

Singleton {
    property bool open: false
    property string page: "main"
    property real openedAt: 0
    // Bumped to ask the control center to open the hidden Wi-Fi form.
    property int hiddenWifiRequest: 0
    onOpenChanged: if (open) openedAt = Date.now()
    function toggle() {
        open = !open;
        if (open) { Notifs.centerOpen = false; Status.refreshBrightness(); }
    }
}
