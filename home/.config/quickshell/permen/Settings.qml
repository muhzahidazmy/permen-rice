pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: settings
    property color accent: "#D4FF3F"
    property int gap: 20
    property string barLocation: "top"
    property string barType: "floating"
    property int barGap: 20
    property real widgetScale: 1
    property bool widgetsShown: true
    property bool clock: true
    property bool calendar: true
    property bool system: true
    property bool focus: true
    property bool music: true
    property bool lyrics: true
    property bool reducedMotion: false
    property bool dnd: false
    property bool notificationHistory: true
    property int historyDays: 7
    property bool ready: false
    property bool applying: false
    property string error: ""
    readonly property bool saving: saveProcess.running || saveTimer.running
    readonly property var values: ({version:1, accent:String(accent).toUpperCase(), gap:gap,
        barLocation:barLocation, barType:barType, barGap:barGap,
        widgetScale:Math.round(widgetScale*100)/100, widgetsShown:widgetsShown,
        clock:clock, calendar:calendar, system:system, focus:focus, music:music, lyrics:lyrics,
        reducedMotion:reducedMotion, dnd:dnd, notificationHistory:notificationHistory, historyDays:historyDays})
    onValuesChanged: if (ready && !applying) saveTimer.restart()
    function apply(data) {
        applying = true;
        for (const key of ["accent","gap","barLocation","barType","barGap","widgetScale","widgetsShown","clock","calendar","system","focus","music","lyrics","reducedMotion","dnd","notificationHistory","historyDays"])
            if (data[key] !== undefined) settings[key] = data[key];
        applying = false;
    }
    function configureBar(location, type, spacing) {
        if (!ready || !["top","bottom","left","right"].includes(location)
            || !["floating","docked","compact"].includes(type)
            || !Number.isInteger(spacing) || spacing < 8 || spacing > 36) return false;
        apply({barLocation:location,barType:type,barGap:spacing});
        saveTimer.restart();
        return true;
    }
    function resetBar() {
        apply({barLocation:"top",barType:"floating",barGap:20});
        saveTimer.restart();
    }
    function resetAppearance() {
        apply({accent:"#D4FF3F",gap:20,barLocation:"top",barType:"floating",barGap:20,widgetScale:1,widgetsShown:true,clock:true,calendar:true,system:true,focus:true,music:true,lyrics:true,reducedMotion:false});
        saveTimer.restart(); syncTheme();
    }
    property string themeAccent: "#D4FF3F"
    property bool themeQueued: false
    function syncTheme() {
        if (!ready) return;
        if (theme.running) { themeQueued = true; return; }
        themeQueued = false;
        themeAccent = String(accent).toUpperCase();
        theme.running = true;
    }
    function flush() {
        if (!ready) return;
        if (saveProcess.running) { saveTimer.restart(); return; }
        saveProcess.payload = JSON.stringify(values);
        saveProcess.stdinEnabled = true; saveProcess.running = true;
    }
    Timer { id: saveTimer; interval: 350; onTriggered: settings.flush() }
    Process {
        id: read
        command: ["python3", Quickshell.shellDir + "/scripts/preferences.py", "read"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { const data = JSON.parse(text); settings.apply(data.settings); settings.error = data.ok ? "" : data.error; }
                catch (e) { settings.error = "Pengaturan tidak bisa dibaca; memakai nilai bawaan."; }
                settings.ready = true;
            }
        }
    }
    Process {
        id: saveProcess
        property string payload: ""
        command: ["python3", Quickshell.shellDir + "/scripts/preferences.py", "save"]
        onStarted: { write(payload); payload=""; stdinEnabled=false; }
        stdout: StdioCollector {
            onStreamFinished: {
                try { const result = JSON.parse(text); settings.error = result.ok ? "" : result.error; }
                catch (e) { settings.error = "Pengaturan belum tersimpan."; }
            }
        }
    }
    Process {
        id: theme
        command: ["python3", Quickshell.shellDir + "/scripts/theme-sync.py", "--accent", settings.themeAccent]
        onExited: (code) => {
            if (code !== 0) settings.error = "Tema aplikasi belum tersinkron. Coba lagi.";
            if (settings.themeQueued) Qt.callLater(settings.syncTheme);
        }
    }
}
