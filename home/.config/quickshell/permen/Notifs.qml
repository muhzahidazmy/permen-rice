pragma Singleton
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Io
import QtQuick
import QtQml.Models
import "LockSnapshot.js" as LockSnapshot

Singleton {
    id: ns
    property bool centerOpen: false
    // Keep legacy shell/control callers writable; Settings remains the persisted source.
    property bool dnd: Settings.dnd
    property var archive: []
    property var archiveKeys: ({})
    property string error: ""
    property bool loaded: false
    property bool dirty: false
    property int retryDelay: 1000
    property bool discardLoaded: false
    property string sessionKey: Date.now() + "-" + Math.random().toString(36).slice(2)
    readonly property var live: server.trackedNotifications.values
    readonly property int liveCount: live.length
    readonly property int historyCount: archive.length
    readonly property string summary: liveCount + " aktif · " + historyCount + " tersimpan" + (dnd ? " · Senyap" : "")
    readonly property var history: {
        const keys = live.map(n => archiveKeys[n.id]);
        return live.slice().reverse().map(n => ({live: n, record: null})).concat(
            archive.filter(r => keys.indexOf(r.key) < 0).map(r => ({live: null, record: r})));
    }
    onDndChanged: {
        if (Settings.dnd !== dnd) Settings.dnd = dnd;
        if (dnd) { model.clear(); expiry = ({}); }
    }
    onLiveChanged: {
        const ids = live.map(n => n.id);
        const b = {}, e = {}, keys = {};
        for (const id of ids) { b[id] = byId[id]; keys[id] = archiveKeys[id]; e[id] = expiry[id]; }
        byId = b; expiry = e; archiveKeys = keys;
        for (let i = model.count - 1; i >= 0; i--)
            if (ids.indexOf(model.get(i).nid) < 0) model.remove(i);
    }
    // Popups live in a ListModel so the view can animate add/remove.
    property ListModel model: ListModel {}
    property var byId: ({})
    property var expiry: ({})
    readonly property int popupCount: model.count

    function indexOf(id) {
        for (let i = 0; i < model.count; i++) if (model.get(i).nid === id) return i;
        return -1;
    }
    function lockSnapshot() {
        return JSON.stringify(LockSnapshot.snapshot(archive,Settings.notificationHistory,loaded,Settings.historyDays,Date.now()));
    }
    function pushPopup(n) {
        const ms = n.urgency === NotificationUrgency.Critical ? 0 : (n.expireTimeout > 0 ? n.expireTimeout : 6000);
        const e = Object.assign({}, expiry); e[n.id] = ms > 0 ? Date.now() + ms : 0; expiry = e;
        const b = Object.assign({}, byId); b[n.id] = n; byId = b;
        const old = indexOf(n.id);
        if (old >= 0) model.remove(old);
        model.insert(0, { nid: n.id });
        while (model.count > 4) model.remove(model.count - 1);
    }
    function prune(rows) {
        const cutoff = Date.now() - Settings.historyDays * 86400000;
        return rows.filter(r => r.timestamp >= cutoff && r.timestamp <= Date.now())
            .sort((a, b) => b.timestamp - a.timestamp).slice(0, 100);
    }
    function archiveNotification(n) {
        const key = String(n.id) + ":" + sessionKey;
        if (!Settings.ready) return;
        if (!Settings.notificationHistory || n.transient || privateHint(n.hints)) {
            const filtered = archive.filter(r => r.key !== key);
            if (filtered.length !== archive.length) { archive = filtered; dirty = true; saveTimer.restart(); }
            return;
        }
        const item = {key: key, timestamp: Date.now(), appName: String(n.appName || "").slice(0, 128),
            summary: String(n.summary || "").slice(0, 256), body: String(n.body || "").slice(0, 2048),
            urgency: Number(n.urgency)};
        const rows = archive.filter(r => r.key !== key).concat([item]);
        const next = Object.assign({}, archiveKeys); next[n.id] = key; archiveKeys = next;
        archive = prune(rows); dirty = true; saveTimer.restart();
    }
    function privateHint(hints) {
        if (!hints) return false;
        for (const key in hints) {
            const name = String(key).toLowerCase().replace(/_/g, "-").split("-").pop();
            const value = String(hints[key]).trim().toLowerCase();
            if (["transient", "private", "secret"].indexOf(name) >= 0 && ["", "0", "false", "no", "none"].indexOf(value) < 0) return true;
            if (["privacy", "visibility"].indexOf(name) >= 0 && ["private", "secret", "1", "2"].indexOf(value) >= 0) return true;
        }
        return false;
    }
    function dismissPopup(n) {
        if (!n) return;
        const i = indexOf(n.id);
        if (i >= 0) model.remove(i);
    }
    function clearAll() {
        server.trackedNotifications.values.slice().forEach(n => n.dismiss());
        model.clear(); expiry = ({}); byId = ({}); archiveKeys = ({});
        discardLoaded = true; archive = []; dirty = true; saveTimer.restart();
    }
    function applyPolicy() {
        if (!Settings.notificationHistory) { discardLoaded = true; archive = []; }
        else archive = prune(archive);
        dirty = true;
        if (!loaded && !historyRead.running) historyRead.running = true;
        saveTimer.restart();
    }
    function flush() {
        if (!loaded || !Settings.ready || !dirty) return;
        if (historySave.running) { saveTimer.restart(); return; }
        archive = Settings.notificationHistory ? prune(archive) : [];
        historySave.payload = JSON.stringify(archive);
        dirty = false;
        historySave.stdinEnabled = true;
        historySave.running = true;
    }
    Component.onCompleted: {
        if (Settings.ready) {
            applyPolicy();
            live.forEach(n => archiveNotification(n));
        }
    }
    Connections {
        target: Settings
        function onDndChanged() { if (ns.dnd !== Settings.dnd) ns.dnd = Settings.dnd; }
        function onReadyChanged() {
            if (!Settings.ready) return;
            ns.applyPolicy();
            // Notifications received while preferences loaded were kept live, not persisted.
            ns.live.forEach(n => ns.archiveNotification(n));
        }
        function onNotificationHistoryChanged() { if (Settings.ready) ns.applyPolicy(); }
        function onHistoryDaysChanged() { if (Settings.ready) ns.applyPolicy(); }
    }
    Timer { id: saveTimer; interval: 200; onTriggered: ns.flush() }
    Timer { id: retryTimer; interval: ns.retryDelay; onTriggered: ns.flush() }
    Timer {
        interval: 60000; repeat: true; running: ns.loaded && Settings.notificationHistory
        onTriggered: { ns.archive = ns.prune(ns.archive); ns.dirty = true; saveTimer.restart(); }
    }
    Process {
        id: historyRead
        command: ["python3", Quickshell.shellDir + "/scripts/notification-history.py", "read", "--days", String(Settings.historyDays)]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    ns.error = result.ok ? "" : result.error;
                    if (result.ok && !ns.discardLoaded && Settings.notificationHistory) {
                        const keys = ns.archive.map(r => r.key);
                        ns.archive = ns.prune(ns.archive.concat(result.history.filter(r => keys.indexOf(r.key) < 0)));
                    }
                } catch (e) { ns.error = "Riwayat notifikasi tidak bisa dibaca."; }
                ns.loaded = true;
                if (ns.dirty) saveTimer.restart();
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                ns.error = "Riwayat notifikasi tidak bisa dibaca."; ns.loaded = true;
                if (ns.dirty) saveTimer.restart();
            }
        }
    }
    Process {
        id: historySave
        property string payload: ""
        command: ["python3", Quickshell.shellDir + "/scripts/notification-history.py", "save", "--days", String(Settings.historyDays)]
        onStarted: { write(payload); payload = ""; stdinEnabled = false; }
        stdout: StdioCollector {
            onStreamFinished: {
                try { const result = JSON.parse(text); ns.error = result.ok ? "" : result.error; }
                catch (e) { ns.error = "Riwayat notifikasi belum tersimpan."; }
                if (ns.error !== "") ns.dirty = true;
            }
        }
        onExited: (code) => {
            if (code !== 0) { ns.error = "Riwayat notifikasi belum tersimpan."; ns.dirty = true; }
            // Serialize snapshots; a policy change/clear during a write wins next.
            if (code !== 0 || ns.error !== "") {
                retryTimer.restart(); ns.retryDelay = Math.min(30000, ns.retryDelay * 2);
            } else {
                retryTimer.stop(); ns.retryDelay = 1000;
                if (ns.dirty) saveTimer.restart();
            }
        }
    }

    // Replacements update the existing QObject, not necessarily the server signal.
    // Coalesce its property changes before applying privacy and taking a snapshot.
    Instantiator {
        model: server.trackedNotifications
        delegate: QtObject {
            id: watcher
            required property var modelData
            property Timer updateTimer: Timer {
                interval: 0
                onTriggered: {
                    if (ns.live.indexOf(watcher.modelData) >= 0) ns.archiveNotification(watcher.modelData);
                }
            }
            property Connections updates: Connections {
                target: watcher.modelData
                function onSummaryChanged() { watcher.updateTimer.restart(); }
                function onBodyChanged() { watcher.updateTimer.restart(); }
                function onAppNameChanged() { watcher.updateTimer.restart(); }
                function onUrgencyChanged() { watcher.updateTimer.restart(); }
                function onHintsChanged() {
                    if (ns.privateHint(watcher.modelData.hints)) ns.archiveNotification(watcher.modelData);
                    watcher.updateTimer.restart();
                }
                function onTransientChanged() {
                    if (watcher.modelData.transient) ns.archiveNotification(watcher.modelData);
                    watcher.updateTimer.restart();
                }
            }
        }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        // Custom hints are opt-in in the installed API; standard transient is a property.
        extraHints: ["transient", "private", "secret", "privacy", "visibility",
            "x-private", "x-secret", "x-privacy", "x-visibility", "x-transient",
            "x-permen-private", "x-permen-secret", "x-permen-privacy", "x-permen-visibility",
            "x-kde-private", "x-kde-secret", "x-kde-privacy", "x-kde-visibility", "x-kde-transient",
            "x-gnome-private", "x-gnome-secret", "x-gnome-privacy", "x-gnome-visibility", "x-gnome-transient",
            "x-canonical-private", "x-canonical-secret", "x-canonical-privacy", "x-canonical-visibility"]
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;
            ns.archiveNotification(n);
            if (Settings.ready && !ns.dnd) ns.pushPopup(n);
        }
    }

    Timer {
        interval: 250; repeat: true; running: ns.model.count > 0
        onTriggered: {
            const now = Date.now();
            for (let i = ns.model.count - 1; i >= 0; i--) {
                const t = ns.expiry[ns.model.get(i).nid];
                if (t && t <= now) ns.model.remove(i);
            }
        }
    }
}
