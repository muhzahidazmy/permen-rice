import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick

PanelWindow {
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    visible: pop.needed
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-launcher"
    WlrLayershell.keyboardFocus: Launcher.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string scriptDir: Quickshell.shellDir + "/scripts/"
    property string query: ""
    property int sel: 0
    property var providerResults: []
    property string message: ""
    property string error: ""
    property string requestKey: ""
    property bool received: false
    property bool timedOut: false
    property string actionKind: ""
    property bool actionTimedOut: false
    property bool actionResponseError: false
    readonly property string mode: query.startsWith("=") ? "calc" : query.startsWith("/") ? "files"
        : query.startsWith(":") ? "clipboard" : query.startsWith(">") ? "commands" : "apps"
    readonly property string payload: mode === "apps" ? query : query.slice(1).trim()
    readonly property string currentKey: mode + ":" + query
    readonly property bool busy: debounce.running || (mode !== "apps" && provider.running) || action.running
    readonly property string modeName: ({apps: "Aplikasi", calc: "Kalkulator", files: "File di Home",
        clipboard: "Clipboard", commands: "Perintah"})[mode]
    readonly property var apps: DesktopEntries.applications.values
        .filter(a => !a.noDisplay)
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property var results: {
        if (mode !== "apps") return providerResults;
        const q = query.toLowerCase().trim();
        let entries;
        if (q === "") entries = apps.slice(0, 8);
        else {
            const scored = [];
            apps.forEach(a => {
                const n = (a.name || "").toLowerCase();
                const extra = ((a.genericName || "") + " " + (a.comment || "") + " " + (a.keywords || []).join(" ")).toLowerCase();
                let s = -1;
                if (n.startsWith(q)) s = 3;
                else if (n.split(/\s+/).some(w => w.startsWith(q))) s = 2;
                else if (n.includes(q)) s = 1;
                else if (extra.includes(q)) s = 0;
                if (s >= 0) scored.push({ a: a, s: s });
            });
            scored.sort((x, y) => y.s - x.s || x.a.name.localeCompare(y.a.name));
            entries = scored.slice(0, 8).map(x => x.a);
        }
        return entries.map(a => ({kind: "app", title: a.name, subtitle: a.genericName || a.comment || "Buka aplikasi", icon: a.icon, app: a}));
    }

    onModeChanged: Launcher.mode = mode
    onResultsChanged: { Launcher.resultCount = results.length; sel = Math.min(Math.max(0, sel), Math.max(0, results.length - 1)); }
    onBusyChanged: Launcher.busy = busy
    onErrorChanged: Launcher.error = error
    onQueryChanged: {
        sel = 0;
        list.positionViewAtBeginning();
        providerResults = [];
        error = "";
        message = "";
        // Derived mode bindings may not have propagated while this handler runs.
        Qt.callLater(scheduleSearch);
    }

    function scheduleSearch() {
        if (Launcher.open && mode !== "apps") debounce.restart();
        else debounce.stop();
    }

    function close() { Launcher.open = false; }
    function moveSelection(delta) {
        if (!results.length) return;
        sel = (sel + delta + results.length) % results.length;
        list.positionViewAtIndex(sel, ListView.Contain);
    }
    function refresh() {
        if (!Launcher.open || mode === "apps" || provider.running) return;
        requestKey = currentKey;
        received = false;
        timedOut = false;
        provider.command = mode === "clipboard"
            ? ["python3", scriptDir + "clipboard-history.py", "list", payload]
            : ["python3", scriptDir + "launcher-search.py", mode, payload];
        provider.running = true;
        providerWatchdog.restart();
    }
    function acceptProvider(data) {
        if (!Launcher.open || requestKey !== currentKey || timedOut) return;
        received = true;
        try {
            const value = JSON.parse(data);
            if (!Array.isArray(value.items)) throw new Error("Invalid provider");
            providerResults = value.items.slice(0, 8);
            message = value.message || "";
            error = value.error || "";
        } catch (_) {
            providerResults = [];
            error = "Respons launcher tidak valid. Coba lagi.";
        }
    }
    // Launch through niri so each app gets its own systemd scope. Launching from this
    // process would put apps inside permen-shell.service, and restarting the shell
    // would then kill them.
    function spawnApp(app) {
        let argv = (app.command || []).map(String).filter(a => a.length > 0);
        if (argv.length === 0) { app.execute(); return; }
        if (app.runInTerminal) argv = ["ghostty", "-e"].concat(argv);
        if (app.workingDirectory) argv = ["env", "-C", String(app.workingDirectory)].concat(argv);
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--"].concat(argv));
    }
    function launch(entry) {
        if (!entry || action.running || debounce.running || (mode !== "apps" && provider.running)) return;
        error = "";
        if (entry.kind === "app") {
            try { spawnApp(entry.app); close(); }
            catch (_) { error = "Aplikasi gagal dibuka. Coba aplikasi lain."; }
            return;
        }
        // Only descriptors from bounded providers reach Process: never sh -c.
        const argv = entry.kind === "clipboard"
            ? ["python3", scriptDir + "clipboard-history.py", "copy", entry.id] : entry.argv;
        if (!Array.isArray(argv) || argv.length === 0) { error = "Aksi tidak dikenal."; return; }
        actionKind = entry.kind;
        actionTimedOut = false;
        actionResponseError = false;
        action.command = argv;
        action.running = true;
        actionWatchdog.restart();
    }
    function clearHistory() {
        if (mode !== "clipboard" || action.running) return;
        actionKind = "clear";
        actionTimedOut = false;
        actionResponseError = false;
        action.command = ["python3", scriptDir + "clipboard-history.py", "clear"];
        action.running = true;
        actionWatchdog.restart();
    }

    Timer { id: debounce; interval: 130; onTriggered: win.refresh() }
    Timer {
        id: providerWatchdog
        interval: 3500
        onTriggered: {
            win.timedOut = true;
            provider.running = false;
            if (Launcher.open && win.requestKey === win.currentKey) {
                win.providerResults = [];
                win.error = "Pencarian melewati batas waktu. Ubah pencarian untuk mencoba lagi.";
            }
        }
    }
    Process {
        id: provider
        stdout: SplitParser { onRead: data => win.acceptProvider(data) }
        stderr: SplitParser { onRead: _data => {} }
        onExited: (exitCode, exitStatus) => {
            providerWatchdog.stop();
            if (!Launcher.open) return;
            if (win.requestKey !== win.currentKey) { Qt.callLater(win.refresh); return; }
            if (!win.received && !win.timedOut) win.error = "Pencarian gagal. Periksa helper launcher lalu coba lagi.";
        }
    }
    Timer {
        id: actionWatchdog
        interval: 4000
        onTriggered: {
            win.actionTimedOut = true;
            action.running = false;
            win.error = "Aksi melewati batas waktu. Coba lagi.";
        }
    }
    Process {
        id: action
        stdout: SplitParser {
            onRead: data => {
                if (win.actionKind !== "clipboard" && win.actionKind !== "clear") return;
                try {
                    if (JSON.parse(data).error) win.actionResponseError = true;
                } catch (_) { win.actionResponseError = true; }
            }
        }
        stderr: SplitParser { onRead: _data => {} }
        onExited: (exitCode, exitStatus) => {
            actionWatchdog.stop();
            if (win.actionTimedOut) return;
            if (exitCode !== 0 || exitStatus !== 0 || win.actionResponseError) {
                win.error = "Aksi gagal. Periksa layanan atau aplikasi tujuan lalu coba lagi.";
            } else if (win.actionKind === "clear") {
                win.providerResults = [];
                win.message = "Riwayat sesi dihapus.";
                win.refresh();
            } else win.close();
        }
    }
    Connections {
        target: Launcher
        function onSearchRequested(query) { input.text = query; input.forceActiveFocus(); Qt.callLater(win.scheduleSearch); }
        function onOpenChanged() {
            if (Launcher.open) {
                input.text = Launcher.pendingQuery;
                win.query = input.text;
                Launcher.pendingQuery = "";
                win.error = "";
                win.message = "";
                win.sel = 0;
                list.positionViewAtBeginning();
                input.forceActiveFocus();
                Qt.callLater(win.scheduleSearch);
            } else {
                debounce.stop();
                win.providerResults = [];
                input.text = "";
                win.query = "";
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.ink
        opacity: Launcher.open ? 0.33 : 0
        Behavior on opacity { NumberAnimation { duration: Launcher.open ? 180 : 140; easing.type: Easing.OutQuad } }
    }
    MouseArea { anchors.fill: parent; onClicked: win.close() }
    PopIn {
        id: pop
        shown: Launcher.open
        fromScale: 0.96; fromY: 18
        transformOrigin: Item.Top
        width: Math.min(680, parent.width - 40)
        height: card.height
        x: (parent.width - width) / 2
        y: Math.max(18, Math.min(parent.height * 0.14, (parent.height - height) / 2))

        Tile {
            id: card
            width: pop.width
            height: Math.min(win.height - 36, 228 + Math.max(72, list.contentHeight) + depth)
            radius: 26
            MouseArea { anchors.fill: parent }

            Row {
                x: 24; y: 20; spacing: 8
                Repeater {
                    model: [{label: "Aplikasi", prefix: "", mode: "apps"}, {label: "= Hitung", prefix: "= ", mode: "calc"},
                        {label: "/ File", prefix: "/ ", mode: "files"}, {label: ": Clip", prefix: ": ", mode: "clipboard"},
                        {label: "> Aksi", prefix: "> ", mode: "commands"}]
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        width: chipLabel.implicitWidth + 18; height: 30; radius: 9
                        color: win.mode === modelData.mode ? Theme.ink : chipMouse.containsMouse ? Theme.soft : "transparent"
                        Text {
                            id: chipLabel
                            anchors.centerIn: parent
                            text: chip.modelData.label
                            color: win.mode === chip.modelData.mode ? Theme.acid : Theme.ink
                            font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { input.text = chip.modelData.prefix; input.forceActiveFocus(); }
                        }
                    }
                }
            }
            Tile {
                id: field
                x: 20; y: 62
                width: parent.width - 40; height: 64
                depth: 4; radius: 16; face: "#FFFFFF"
                Flower { x: 18; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2; size: 22; center: Theme.acid }
                TextInput {
                    id: input
                    anchors { left: parent.left; leftMargin: 54; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                    font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold
                    color: Theme.ink; selectionColor: Theme.soft; selectedTextColor: Theme.ink
                    clip: true; maximumLength: 257
                    Accessible.name: "Launcher · " + win.modeName
                    cursorDelegate: Rectangle { width: 3; color: Theme.ink; radius: 1 }
                    onTextChanged: win.query = text
                    Keys.onEscapePressed: win.close()
                    Keys.onDownPressed: win.moveSelection(1)
                    Keys.onUpPressed: win.moveSelection(-1)
                    Keys.onTabPressed: event => { win.moveSelection(1); event.accepted = true; }
                    Keys.onBacktabPressed: event => { win.moveSelection(-1); event.accepted = true; }
                    Keys.onReturnPressed: win.launch(win.results[win.sel])
                    Keys.onEnterPressed: win.launch(win.results[win.sel])
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ControlModifier) && win.mode === "clipboard") {
                            win.clearHistory(); event.accepted = true;
                        }
                    }
                    Text {
                        visible: input.text === ""
                        text: "Cari aplikasi, file, atau aksi…"
                        font: input.font; color: Theme.muted
                    }
                }
            }
            Text {
                x: 24; y: 140; width: parent.width - 48; height: 36
                text: win.error || (win.busy ? "Mencari…" : win.message || (win.mode === "apps" ? "Aplikasi terpasang · mulai mengetik untuk mencari" : win.modeName))
                color: Theme.ink2
                font.family: Theme.font; font.pixelSize: 13; font.weight: win.error ? Font.Bold : Font.Medium
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                Accessible.role: Accessible.StaticText
            }
            ListView {
                id: list
                x: 20; y: 180; width: parent.width - 40
                height: Math.max(0, Math.min(contentHeight, card.height - 228))
                clip: true; spacing: 8
                model: win.results
                currentIndex: win.sel
                boundsBehavior: Flickable.StopAtBounds
                delegate: Tile {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === win.sel
                    width: ListView.view.width; height: 64; depth: selected ? 1 : 3; radius: 14
                    face: selected ? Theme.ink : Theme.cream
                    IconImage {
                        x: 14; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2
                        implicitSize: 28
                        source: Quickshell.iconPath(row.modelData.icon || "application-x-executable", "application-x-executable")
                    }
                    Column {
                        x: 56; width: parent.width - 118; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2; spacing: 3
                        Text {
                            width: parent.width; text: row.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight
                            font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold
                            color: row.selected ? Theme.cream : Theme.ink
                        }
                        Text {
                            width: parent.width; text: row.modelData.subtitle || ""; textFormat: Text.PlainText; elide: Text.ElideMiddle
                            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium
                            color: row.selected ? Theme.mutedOnInk : Theme.muted
                        }
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        text: row.selected ? "enter" : ""
                        color: Theme.acid; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                    }
                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: win.sel = row.index
                        onClicked: win.launch(row.modelData)
                    }
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.title + ". " + (modelData.subtitle || "")
                    Accessible.selected: selected
                    Accessible.onPressAction: win.launch(modelData)
                }
            }
            Text {
                visible: !win.results.length && !win.busy && !win.error
                x: 26; y: 190; width: parent.width - 52
                text: win.mode === "calc" ? "Tulis angka dan operasi aritmetika." : win.mode === "clipboard"
                    ? "Belum ada riwayat yang cocok." : win.mode === "files" && !win.payload
                    ? "Ketik nama file. Pencarian dibatasi ke Home." : "Tidak ada hasil. Coba kata lain."
                color: Theme.muted; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.Wrap
            }
            Text {
                x: 24; y: parent.height - 28; width: parent.width - 48
                text: win.mode === "clipboard" ? "↑ ↓ pilih · enter salin · ctrl+delete hapus riwayat · esc tutup" : "↑ ↓ / tab pilih · enter buka · esc tutup"
                color: Theme.muted; font.family: Theme.font; font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }
}