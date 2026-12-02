pragma Singleton
import Quickshell
import QtQuick

Singleton {
    property bool open: false
    property real openedAt: 0
    // Content-free shell metrics; queries and clipboard text remain private.
    property string mode: "apps"
    property int resultCount: 0
    property bool busy: false
    property string error: ""
    property string pendingQuery: ""
    signal searchRequested(string query)
    onOpenChanged: if (open) openedAt = Date.now()
    function toggle() { open = !open; }
    function show(query) {
        pendingQuery = String(query || "").slice(0, 257);
        if (open) { searchRequested(pendingQuery); pendingQuery = ""; }
        else open = true;
    }
}
