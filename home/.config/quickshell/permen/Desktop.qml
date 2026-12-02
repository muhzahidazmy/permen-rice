pragma Singleton
import Quickshell
import QtQuick

Singleton {
    property bool opened: false
    property string page: "settings"
    function open(name) {
        if (!["settings","help","workflows","capture"].includes(name)) return;
        page = name; opened = true;
        Launcher.open = false; Control.open = false; Notifs.centerOpen = false;
    }
    function close() { opened = false; }
    function toggle(name) { if (opened && page === name) close(); else open(name); }
}