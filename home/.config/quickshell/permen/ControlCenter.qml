import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Io
import QtQuick

PanelWindow {
    id: cc
    // Full-screen (below the bar) so a click anywhere outside the panel closes it.
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    visible: pop.needed
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-control"
    WlrLayershell.keyboardFocus: Control.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property var pages: ["main", "wifi", "bt", "audio", "input", "power"]
    readonly property string page: Control.page
    onPageChanged: {
        if (pages.indexOf(page) < 0) {
            Qt.callLater(() => { if (cc.pages.indexOf(Control.page) < 0) Control.page = "main"; });
            return;
        }
        clearPassword();
        viewport.contentY = 0;
        panel.forceActiveFocus();
        if (page === "wifi" && Control.open) refreshWifi();
        if (page === "power") PowerProfiles.refresh();
        if (page !== "bt" && bt) bt.discovering = false;
    }
    onVisibleChanged: if (!visible) { Control.page = "main"; clearPassword(); if (bt) bt.discovering = false; }

    function clearPassword() { pwInput.text = ""; wifiPass.ssid = ""; hiddenSsid.text = ""; wifiPass.hidden = false; }
    function submitPassword() {
        if (connectingSsid !== "") return;
        const hidden = wifiPass.hidden;
        const ssid = hidden ? hiddenSsid.text : wifiPass.ssid;
        if (!ssid) return;
        // SSIDs are at most 32 bytes and never contain control characters.
        if (hidden && (/[\x00-\x1f\x7f]/.test(ssid) || unescape(encodeURIComponent(ssid)).length > 32)) {
            wifiError = "Nama jaringan tidak valid (maksimal 32 byte, tanpa karakter kontrol).";
            return;
        }
        const password = pwInput.text;
        clearPassword();
        connectWifi({ ssid: ssid, hidden: hidden }, password === "" ? undefined : password);
        panel.forceActiveFocus();
    }
    function openHidden() {
        clearPassword();
        wifiError = ""; wifiMessage = "";
        wifiPass.hidden = true;
        hiddenSsid.forceActiveFocus();
    }
    function back() {
        if (wifiPass.ssid !== "" || wifiPass.hidden) { clearPassword(); panel.forceActiveFocus(); }
        else if (page !== "main") Control.page = "main";
        else Control.open = false;
    }

    Connections {
        target: Control
        function onOpenChanged() {
            if (Control.open) {
                panel.forceActiveFocus();
                PowerProfiles.refresh();
                if (cc.page === "wifi") cc.refreshWifi();
                [drop0, drop1, drop2, drop3, drop4, drop5].forEach(a => a.restart());
            } else cc.clearPassword();
        }
        // Wait for the page switch (which clears the form) before opening it.
        function onHiddenWifiRequestChanged() { Qt.callLater(cc.openHidden); }
    }

    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var days: ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"]
    readonly property var months: ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"]

    Process { id: run }
    function exec(cmd) { Control.open = false; run.command = ["sh", "-c", cmd]; run.running = true; }

    // ---------- Wi-Fi data ----------
    property var networks: []
    property string connectingSsid: ""
    property string wifiError: ""
    property string scanError: ""
    property string wifiMessage: ""
    property string pendingPassword: ""
    property bool scanTimedOut: false
    property bool connectTimedOut: false
    readonly property bool scanning: scan.running
    Process {
        id: scan
        property string buf: ""
        command: ["nmcli", "--wait", "15", "-t", "-e", "no", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "dev", "wifi", "list", "--rescan", "auto"]
        stdout: SplitParser { onRead: line => scan.buf += line + "\n" }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            scanGuard.stop();
            if (cc.scanTimedOut) { buf = ""; return; }
            if (code !== 0 || status !== 0) {
                cc.scanError = "Pemindaian gagal. Periksa Wi-Fi lalu tekan Pindai.";
                buf = "";
                return;
            }
            cc.scanError = "";
            const seen = [];
            const all = [];
            buf.split("\n").forEach(line => {
                const p = line.split(":");
                if (p.length < 4) return;
                const ssid = p.slice(3).join(":");
                if (ssid === "") return;
                all.push({ inUse: p[0].trim() === "*", signal: parseInt(p[1]) || 0, secure: p[2] !== "" && p[2] !== "--", ssid: ssid });
            });
            all.sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal));
            const list = [];
            all.forEach(n => { if (seen.indexOf(n.ssid) < 0) { seen.push(n.ssid); list.push(n); } });
            cc.networks = list;
            buf = "";
        }
    }
    Process {
        id: connect
        stdinEnabled: true
        // nmcli may echo stdin when no TTY is attached. Never forward either stream.
        stdout: SplitParser { onRead: _line => {} }
        stderr: SplitParser { onRead: _line => {} }
        onStarted: {
            if (cc.pendingPassword !== "") connect.write(cc.pendingPassword + "\n");
            cc.pendingPassword = "";
            connect.stdinEnabled = false;
        }
        onExited: (code, status) => {
            connectGuard.stop();
            cc.pendingPassword = "";
            cc.connectingSsid = "";
            if (cc.connectTimedOut) return;
            cc.wifiError = code === 0 && status === 0 ? "" : "Gagal tersambung. Periksa kata sandi atau profil jaringan lalu coba lagi.";
            cc.wifiMessage = code === 0 && status === 0 ? "Jaringan tersambung." : "";
            cc.refreshWifi();
        }
    }
    Timer { id: scanGuard; interval: 20000; onTriggered: { cc.scanTimedOut = true; scan.running = false; scan.buf = ""; cc.scanError = "Pemindaian tidak merespons. Coba lagi."; } }
    Timer { id: connectGuard; interval: 40000; onTriggered: { cc.connectTimedOut = true; connect.running = false; cc.pendingPassword = ""; cc.connectingSsid = ""; cc.wifiError = "Koneksi tidak merespons. Periksa jaringan lalu coba lagi."; } }
    function refreshWifi() {
        if (scan.running) return;
        scan.buf = "";
        scanTimedOut = false;
        scanError = "";
        scan.running = true;
        scanGuard.restart();
    }
    function connectWifi(n, password) {
        if (connect.running || connectingSsid !== "" || !n.ssid) return;
        if (password !== undefined && /[\r\n\x00]/.test(password)) {
            wifiError = "Kata sandi tidak boleh berisi baris baru.";
            return;
        }
        wifiError = "";
        wifiMessage = "";
        connectingSsid = n.ssid;
        connectTimedOut = false;
        pendingPassword = password || "";
        connect.stdinEnabled = true;
        // Hidden networks do not broadcast their name, so nmcli must probe for it.
        connect.command = (pendingPassword !== ""
            ? ["nmcli", "--wait", "30", "--ask", "dev", "wifi", "connect", n.ssid]
            : ["nmcli", "--wait", "30", "dev", "wifi", "connect", n.ssid]).concat(n.hidden ? ["hidden", "yes"] : []);
        connect.running = true;
        connectGuard.restart();
    }
    QtObject { id: wifiPass; property string ssid: ""; property bool hidden: false }

    // ---------- audio ----------
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio !== null)
    readonly property var sources: Pipewire.nodes.values.filter(n => (n.type & PwNodeType.Source) && !n.isStream && n.audio !== null)
    readonly property var source: Pipewire.defaultAudioSource
    readonly property int sourceVolume: source && source.audio ? Math.round(source.audio.volume * 100) : 0
    PwObjectTracker { objects: [Pipewire.defaultAudioSource] }
    function setSourceVolume(value) {
        if (source && source.ready && source.audio) source.audio.volume = Math.max(0, Math.min(1, value / 100));
    }
    function nodeName(n) { return n ? (n.description || n.nickname || n.name) : "—"; }

    component FocusRing: Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: 18
        color: "transparent"
        border.width: 2; border.color: Theme.ink
        visible: parent.parent.activeFocus
    }
    component ActionRow: PickerRow {
        id: action
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) cc.reveal(action)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onSpacePressed: clicked()
        FocusRing {}
    }
    component KeyToggle: ToggleKey {
        id: toggle
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) cc.reveal(toggle)
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onRightPressed: if (detail) openDetail()
        FocusRing {}
    }
    component KeySlider: ChunkySlider {
        id: slider
        activeFocusOnTab: enabled
        onActiveFocusChanged: if (activeFocus) cc.reveal(slider)
        Keys.onLeftPressed: moved(Math.max(0, value - 5))
        Keys.onRightPressed: moved(Math.min(100, value + 5))
        FocusRing { visible: slider.activeFocus }
    }
    function reveal(item) {
        const pos = item.mapToItem(viewport.contentItem, 0, 0);
        if (pos.y < viewport.contentY) viewport.contentY = Math.max(0, pos.y - 8);
        else if (pos.y + item.height > viewport.contentY + viewport.height)
            viewport.contentY = Math.min(Math.max(0, viewport.contentHeight - viewport.height), pos.y + item.height - viewport.height + 8);
    }

    MouseArea {
        anchors.fill: parent
        enabled: Control.open
        acceptedButtons: Qt.AllButtons
        onPressed: Control.open = false
    }

    PopIn {
        id: pop
        shown: Control.open
        fromScale: 0.94; fromY: -16
        transformOrigin: Item.TopRight
        x: parent.width - width - Theme.gap
        y: 8
        width: panel.width; height: panel.height

        // Swallow clicks on the panel itself so they don't close it.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    Tile {
        id: panel
        objectName: "controlPanel"
        width: Math.min(400, cc.width - 2 * Theme.gap)
        height: Math.min((cc.page === "main" ? mainPage.implicitHeight : subPage.implicitHeight) + 40 + depth, 760, cc.height - pop.y - 12)
        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        radius: 26
        focus: true
        Keys.onEscapePressed: cc.back()
        Keys.onUpPressed: viewport.contentY = Math.max(0, viewport.contentY - 48)
        Keys.onDownPressed: viewport.contentY = Math.min(Math.max(0, viewport.contentHeight - viewport.height), viewport.contentY + 48)

        Flickable {
            id: viewport
            objectName: "controlViewport"
            x: 16; y: 16
            width: panel.width - 32; height: panel.height - panel.depth - 32
            contentWidth: width
            contentHeight: (cc.page === "main" ? mainPage.implicitHeight : subPage.implicitHeight) + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Rectangle {
                parent: panel.faceItem
                anchors { right: parent.right; rightMargin: 6 }
                width: 3; radius: 2; color: Theme.muted
                height: Math.max(16, viewport.height * viewport.visibleArea.heightRatio)
                y: 20 + viewport.visibleArea.yPosition * viewport.height
                visible: viewport.contentHeight > viewport.height
            }

        // ================= main page =================
        Column {
            id: mainPage
            transform: Translate { id: mainPageT }
            onVisibleChanged: if (visible) { mainPageAnim.restart(); }
            ParallelAnimation {
                id: mainPageAnim
                NumberAnimation { target: mainPageT; property: "x"; from: -18; to: 0; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { target: mainPage; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutQuad }
            }
            visible: cc.page === "main"
            width: parent.width
            spacing: 10

            Item {
                width: parent.width; height: 52
                Column {
                    Text { text: "Kontrol"; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.Black; color: Theme.ink }
                    Text {
                        text: cc.days[Status.now.getDay()] + ", " + Status.now.getDate() + " " + cc.months[Status.now.getMonth()]
                        font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.muted
                    }
                }
                Tile {
                    anchors.right: parent.right; y: 4
                    width: 44; height: 40 + 4; depth: 4; radius: 12
                    activeFocusOnTab: true
                    Keys.onReturnPressed: Control.open = false
                    Keys.onSpacePressed: Control.open = false
                    FocusRing {}
                    Glyph { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; kind: "check" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Control.open = false }
                }
            }

            Grid {
                columns: 2; columnSpacing: 12; rowSpacing: 12
                width: parent.width
                KeyToggle {
                    id: tk0
                    EnterDrop { id: drop0; target: tk0; delay: 60; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Wi-Fi"; on: Status.wifiRadio; detail: true
                    sub: !Status.wifiRadio ? "mati" : (Status.wifiOn ? "tersambung" : "tidak tersambung")
                    onClicked: Status.setWifi(!Status.wifiRadio)
                    onOpenDetail: Control.page = "wifi"
                }
                KeyToggle {
                    id: tk1
                    EnterDrop { id: drop1; target: tk1; delay: 95; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Bluetooth"; on: cc.bt ? cc.bt.enabled : false; detail: cc.bt !== null
                    sub: !cc.bt ? "tidak ada" : (cc.bt.enabled ? "nyala" : "mati")
                    onClicked: if (cc.bt) cc.bt.enabled = !cc.bt.enabled
                    onOpenDetail: { Control.page = "bt"; if (cc.bt && cc.bt.enabled) cc.bt.discovering = true; }
                }
                KeyToggle {
                    id: tk2
                    EnterDrop { id: drop2; target: tk2; delay: 130; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Senyap"; on: Notifs.dnd
                    sub: Notifs.dnd ? "notifikasi ditahan" : "notifikasi tampil"
                    onClicked: Notifs.dnd = !Notifs.dnd
                }
                KeyToggle {
                    id: tk3
                    EnterDrop { id: drop3; target: tk3; delay: 165; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Mikrofon"; on: !!cc.source && !Status.micMuted; detail: true
                    sub: !cc.source ? "tidak tersedia" : Status.micMuted ? "dibisukan" : "aktif"
                    onClicked: Status.toggleMic()
                    onOpenDetail: Control.page = "input"
                }
                KeyToggle {
                    id: tk4
                    EnterDrop { id: drop4; target: tk4; delay: 200; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Lampu malam"; on: Status.nightLight
                    sub: Status.nightLight ? "18.00 sampai 06.00" : "mati"
                    onClicked: Status.setNightLight(!Status.nightLight)
                }
                KeyToggle {
                    id: tk5
                    EnterDrop { id: drop5; target: tk5; delay: 235; from: -14; auto: false }
                    width: (mainPage.width - 12) / 2
                    label: "Kafein"; on: Idle.caffeine
                    sub: Idle.caffeine ? "tidak tidur" : "kunci 5 menit"
                    onClicked: Idle.caffeine = !Idle.caffeine
                }
            }

            ActionRow {
                width: parent.width
                title: "Output: " + cc.nodeName(Pipewire.defaultAudioSink)
                sub: cc.sinks.length + " perangkat audio"
                onClicked: Control.page = "audio"
            }

            ActionRow {
                width: parent.width
                title: "Profil daya: " + (PowerProfiles.available ? PowerProfiles.label(PowerProfiles.current) : "tidak tersedia")
                sub: PowerProfiles.busy ? "Memeriksa layanan daya…" : PowerProfiles.available ? "tuned-ppd · pilih profil" : "Periksa layanan daya"
                onClicked: Control.page = "power"
            }

            ActionRow {
                width: parent.width
                title: "Pengaturan"
                sub: "Aksen, jarak, dan widget desktop"
                onClicked: {
                    Control.open = false;
                    Quickshell.execDetached(["qs", "-c", "permen", "ipc", "call", "desktop", "open", "settings"]);
                }
            }

            Column {
                width: parent.width; spacing: 6
                Item {
                    width: parent.width; height: 22
                    Text { text: "Volume"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.ink }
                    Text { anchors.right: parent.right; text: Status.muted ? "bisu" : Status.volume; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.ExtraBold; color: Theme.ink }
                }
                KeySlider { width: parent.width; enabled: !!Pipewire.defaultAudioSink; value: Status.muted ? 0 : Status.volume; onMoved: v => Status.setVolume(v) }
            }
            Column {
                width: parent.width; spacing: 6
                Item {
                    width: parent.width; height: 22
                    Text { text: "Kecerahan"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.ink }
                    Text { anchors.right: parent.right; text: Status.brightness; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.ExtraBold; color: Theme.ink }
                }
                KeySlider { width: parent.width; value: Status.brightness; fill: Theme.orange; onMoved: v => Status.setBrightness(Math.max(1, v)) }
            }

            Row {
                spacing: 12
                Tile {
                    width: (mainPage.width - 24) / 3; height: 48 + 5; depth: 5; radius: 16
                    activeFocusOnTab: true
                    onActiveFocusChanged: if (activeFocus) cc.reveal(this)
                    Keys.onReturnPressed: cc.exec("$HOME/.config/quickshell/permen/scripts/lock.sh")
                    Keys.onSpacePressed: cc.exec("$HOME/.config/quickshell/permen/scripts/lock.sh")
                    FocusRing {}
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Kunci"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.exec("$HOME/.config/quickshell/permen/scripts/lock.sh") }
                }
                Tile {
                    width: (mainPage.width - 24) / 3; height: 48 + 5; depth: 5; radius: 16
                    activeFocusOnTab: true
                    onActiveFocusChanged: if (activeFocus) cc.reveal(this)
                    Keys.onReturnPressed: cc.exec("systemctl suspend")
                    Keys.onSpacePressed: cc.exec("systemctl suspend")
                    FocusRing {}
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Tidur"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.exec("systemctl suspend") }
                }
                Tile {
                    width: (mainPage.width - 24) / 3; height: 48 + 5; depth: 5; radius: 16; face: Theme.ink
                    activeFocusOnTab: true
                    onActiveFocusChanged: if (activeFocus) cc.reveal(this)
                    Keys.onReturnPressed: cc.exec("$HOME/.config/quickshell/permen/scripts/power.sh")
                    Keys.onSpacePressed: cc.exec("$HOME/.config/quickshell/permen/scripts/power.sh")
                    FocusRing {}
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Daya"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: Theme.acid }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.exec("$HOME/.config/quickshell/permen/scripts/power.sh") }
                }
            }
        }

        // ================= picker pages =================
        Column {
            id: subPage
            transform: Translate { id: subPageT }
            onVisibleChanged: if (visible) { subPageAnim.restart(); }
            ParallelAnimation {
                id: subPageAnim
                NumberAnimation { target: subPageT; property: "x"; from: 18; to: 0; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { target: subPage; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutQuad }
            }
            visible: cc.page !== "main"
            width: parent.width
            spacing: 12

            Item {
                width: parent.width; height: 44
                Tile {
                    width: 44; height: 40 + 4; depth: 4; radius: 12
                    activeFocusOnTab: true
                    Keys.onReturnPressed: cc.back()
                    Keys.onSpacePressed: cc.back()
                    FocusRing {}
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -2; text: "‹"; font.family: Theme.font; font.pixelSize: 28; font.weight: Font.Black; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cc.clearPassword(); Control.page = "main"; } }
                }
                Text {
                    x: 58; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2
                    text: ({ wifi: "Wi-Fi", bt: "Bluetooth", audio: "Output audio", input: "Input audio", power: "Profil daya" })[cc.page] || "Kontrol"
                    font.family: Theme.font; font.pixelSize: 24; font.weight: Font.Black; color: Theme.ink
                }
                Tile {
                    visible: cc.page === "wifi" || (cc.page === "bt" && cc.bt !== null && cc.bt.enabled)
                    anchors.right: parent.right
                    width: refreshText.implicitWidth + 28; height: 40 + 4; depth: 4; radius: 12
                    activeFocusOnTab: true
                    enabled: cc.page !== "wifi" || !cc.scanning
                    opacity: enabled ? 1 : 0.7
                    Keys.onReturnPressed: { if (cc.page === "wifi") cc.refreshWifi(); else cc.bt.discovering = !cc.bt.discovering; }
                    Keys.onSpacePressed: { if (cc.page === "wifi") cc.refreshWifi(); else cc.bt.discovering = !cc.bt.discovering; }
                    FocusRing {}
                    face: cc.scanning || (cc.page === "bt" && cc.bt && cc.bt.discovering) ? Theme.acid : Theme.cream
                    Text { id: refreshText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: (cc.page === "wifi" && cc.scanning) || (cc.page === "bt" && cc.bt && cc.bt.discovering) ? "Memindai" : "Pindai"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.ink }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (cc.page === "wifi") cc.refreshWifi(); else cc.bt.discovering = !cc.bt.discovering; }
                    }
                }
            }

            Text {
                visible: cc.page === "wifi"
                width: parent.width; wrapMode: Text.Wrap
                text: cc.wifiError || (wifiPass.hidden ? "Jaringan tersembunyi: ketik namanya (SSID) persis, termasuk huruf besar-kecil. Kosongkan kata sandi untuk jaringan terbuka." : "") || cc.scanError || (cc.connectingSsid ? "Menghubungkan ke " + cc.connectingSsid + "…" : cc.scanning ? "Memindai jaringan…" : cc.wifiMessage || "Pilih jaringan. Untuk jaringan terkunci, isi kata sandi atau gunakan profil tersimpan.")
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.ink
            }

            // Hidden network: the name has to be typed, it is never in the scan list.
            Tile {
                visible: cc.page === "wifi" && wifiPass.hidden
                width: parent.width; height: 56 + 4; depth: 4; radius: 16; face: "#FFFFFF"
                TextInput {
                    id: hiddenSsid
                    objectName: "wifiHiddenSsid"
                    activeFocusOnTab: true
                    onActiveFocusChanged: if (activeFocus) cc.reveal(hiddenSsid)
                    anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                    maximumLength: 32
                    clip: true
                    font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.ink
                    cursorDelegate: Rectangle { width: 3; color: Theme.ink; radius: 1 }
                    selectByMouse: true
                    selectionColor: Theme.ink; selectedTextColor: Theme.cream
                    Keys.onReturnPressed: pwInput.forceActiveFocus()
                    Keys.onEnterPressed: pwInput.forceActiveFocus()
                    Keys.onEscapePressed: { cc.clearPassword(); panel.forceActiveFocus(); }
                    Text { width: parent.width; elide: Text.ElideRight; visible: hiddenSsid.text === ""; text: "Nama jaringan (SSID)"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.muted }
                }
                FocusRing { visible: hiddenSsid.activeFocus }
            }

            // Optional password: blank submits through the saved NetworkManager profile.
            Tile {
                visible: cc.page === "wifi" && (wifiPass.ssid !== "" || wifiPass.hidden)
                width: parent.width; height: 56 + 4; depth: 4; radius: 16; face: "#FFFFFF"
                TextInput {
                    id: pwInput
                    objectName: "wifiPassword"
                    activeFocusOnTab: true
                    onActiveFocusChanged: if (activeFocus) cc.reveal(pwInput)
                    anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                    echoMode: TextInput.Password; passwordCharacter: "●"
                    font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.ink
                    cursorDelegate: Rectangle { width: 3; color: Theme.ink; radius: 1 }
                    selectByMouse: true
                    selectionColor: Theme.ink; selectedTextColor: Theme.cream
                    Keys.onReturnPressed: cc.submitPassword()
                    Keys.onEnterPressed: cc.submitPassword()
                    Keys.onEscapePressed: { cc.clearPassword(); panel.forceActiveFocus(); }
                    Text { width: parent.width; elide: Text.ElideRight; visible: pwInput.text === ""; text: wifiPass.hidden ? "Kata sandi (kosongkan jika terbuka)" : "Kata sandi " + wifiPass.ssid; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.muted }
                }
                FocusRing { visible: pwInput.activeFocus }
            }

            ActionRow {
                visible: cc.page === "wifi" && (wifiPass.ssid !== "" || wifiPass.hidden)
                width: parent.width
                enabled: !wifiPass.hidden || hiddenSsid.text !== ""
                opacity: enabled ? 1 : 0.6
                title: wifiPass.hidden ? "Sambungkan ke jaringan tersembunyi" : "Sambungkan"
                sub: wifiPass.hidden ? "Enter · Esc batal" : "Enter · kosongkan untuk profil tersimpan · Esc batal"
                onClicked: cc.submitPassword()
            }

            ActionRow {
                visible: cc.page === "audio"
                width: parent.width
                title: "Input: " + cc.nodeName(Pipewire.defaultAudioSource)
                sub: cc.sources.length + " mikrofon · pilih dan atur volume"
                onClicked: Control.page = "input"
            }

            Column {
                visible: cc.page === "input"
                width: parent.width; spacing: 10
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: cc.source ? "Volume mikrofon · " + cc.sourceVolume + "%" + (Status.micMuted ? " · dibisukan" : "") : "Tidak ada input audio. Sambungkan mikrofon untuk mengatur volume."
                    font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.ink
                }
                KeySlider {
                    width: parent.width
                    enabled: !!cc.source && cc.source.ready && !!cc.source.audio
                    opacity: enabled ? 1 : 0.5
                    value: cc.sourceVolume
                    onMoved: v => cc.setSourceVolume(v)
                }
                ActionRow {
                    width: parent.width; enabled: !!cc.source
                    title: Status.micMuted ? "Aktifkan mikrofon" : "Bisukan mikrofon"
                    sub: "Mengubah volume tidak membuka bisu"
                    onClicked: Status.toggleMic()
                }
            }

            Text {
                visible: cc.page === "power"
                width: parent.width; wrapMode: Text.Wrap
                text: PowerProfiles.error || (PowerProfiles.busy ? "Memeriksa profil daya…" : PowerProfiles.available ? "Layanan tuned-ppd · profil aktif: " + PowerProfiles.label(PowerProfiles.current) : "Profil daya tidak tersedia.")
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.ink
            }
            ActionRow {
                visible: cc.page === "power" && (!PowerProfiles.available || PowerProfiles.error !== "")
                width: parent.width; enabled: !PowerProfiles.busy
                title: "Periksa lagi"; sub: "Baca ulang layanan daya"
                onClicked: PowerProfiles.refresh()
            }

            Item {
                width: parent.width
                height: list.implicitHeight
                Column {
                    id: list
                    width: parent.width
                    spacing: 10

                    // Wi-Fi
                    Repeater {
                        model: cc.page === "wifi" ? cc.networks : []
                        ActionRow {
                            required property var modelData
                            width: list.width
                            title: modelData.ssid
                            active: modelData.inUse
                            busy: cc.connectingSsid === modelData.ssid
                            enabled: cc.connectingSsid === ""
                            opacity: enabled || busy ? 1 : 0.6
                            sub: (modelData.inUse ? "tersambung, " : "") + "sinyal " + modelData.signal + "%" + (modelData.secure ? ", terkunci" : ", terbuka")
                            onClicked: {
                                if (modelData.inUse) return;
                                if (modelData.secure) { cc.clearPassword(); wifiPass.ssid = modelData.ssid; pwInput.forceActiveFocus(); }
                                else cc.connectWifi(modelData);
                            }
                        }
                    }
                    ActionRow {
                        objectName: "wifiHiddenRow"
                        visible: cc.page === "wifi" && Status.wifiRadio && !wifiPass.hidden
                        width: list.width
                        enabled: cc.connectingSsid === ""
                        opacity: enabled ? 1 : 0.6
                        title: "Jaringan tersembunyi…"
                        sub: "Tambah Wi-Fi yang tidak menyiarkan namanya"
                        onClicked: cc.openHidden()
                    }
                    Text {
                        visible: cc.page === "wifi" && cc.networks.length === 0
                        text: !Status.wifiRadio ? "Wi-Fi mati" : cc.scanning ? "Mencari jaringan…" : "Tidak ada jaringan. Tekan Pindai untuk mencoba lagi."
                        width: parent.width; wrapMode: Text.Wrap
                        font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Medium; color: Theme.muted
                    }

                    // Bluetooth
                    Repeater {
                        model: cc.page === "bt" && cc.bt ? Bluetooth.devices.values
                            .filter(d => d.name && d.name !== d.address.replace(/:/g, "-"))
                            .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)) : []
                        ActionRow {
                            id: btRow
                            required property var modelData
                            width: list.width
                            title: modelData.name
                            active: modelData.connected
                            busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting
                            sub: (modelData.connected ? "tersambung" : modelData.paired ? "dipasangkan" : "baru")
                                 + (modelData.batteryAvailable ? ", baterai " + Math.round(modelData.battery * 100) + "%" : "")
                            onClicked: {
                                const d = modelData;
                                if (d.connected) d.disconnect();
                                else if (d.paired) d.connect();
                                else { d.trusted = true; d.pair(); }
                            }
                            Connections {
                                target: btRow.modelData
                                function onPairedChanged() { if (btRow.modelData.paired && !btRow.modelData.connected) btRow.modelData.connect(); }
                            }
                        }
                    }
                    Text {
                        visible: cc.page === "bt" && (cc.bt === null || !cc.bt.enabled)
                        text: "Bluetooth mati"
                        font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Medium; color: Theme.muted
                    }

                    // Audio output
                    Repeater {
                        model: cc.page === "audio" ? cc.sinks : []
                        ActionRow {
                            required property var modelData
                            width: list.width
                            title: cc.nodeName(modelData)
                            active: Pipewire.defaultAudioSink === modelData
                            sub: Pipewire.defaultAudioSink === modelData ? "dipakai sekarang" : ""
                            onClicked: Pipewire.preferredDefaultAudioSink = modelData
                        }
                    }
                    Repeater {
                        model: cc.page === "input" ? cc.sources : []
                        ActionRow {
                            required property var modelData
                            width: list.width
                            title: cc.nodeName(modelData)
                            active: Pipewire.defaultAudioSource === modelData
                            sub: active ? "dipakai sekarang" : "Jadikan input utama"
                            onClicked: Pipewire.preferredDefaultAudioSource = modelData
                        }
                    }
                    Text {
                        visible: cc.page === "audio" && cc.sinks.length === 0
                        width: parent.width; wrapMode: Text.Wrap
                        text: "Tidak ada output audio. Sambungkan speaker atau headphone."
                        font.family: Theme.font; font.pixelSize: 15; color: Theme.muted
                    }
                    Repeater {
                        model: cc.page === "power" && PowerProfiles.available ? PowerProfiles.profiles : []
                        ActionRow {
                            required property string modelData
                            width: list.width
                            title: PowerProfiles.label(modelData)
                            active: PowerProfiles.current === modelData
                            enabled: !PowerProfiles.busy
                            opacity: enabled || active ? 1 : 0.6
                            sub: PowerProfiles.pending === modelData ? "Menerapkan…" : active ? "dipakai sekarang" : "Terapkan profil"
                            onClicked: PowerProfiles.select(modelData)
                        }
                    }
                }
            }
        }
        }
    }
    }
}
