import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PanelWindow {
    id: editor
    property bool opened: false
    property string sourceFile: ""
    property string lastSaved: ""
    property string message: ""
    signal saved(string path)
    property bool busy: false
    property int imageWidth: 0
    property int imageHeight: 0
    property var operations: []
    property var draft: null
    property string tool: "pen"
    property string ink: "#FF7A2D"
    property bool fit: true
    property string request: ""
    property string action: ""
    readonly property bool ready: imageWidth > 0 && picture.status === Image.Ready
    readonly property real viewScale: fit ? Math.min(1, Math.max(1, viewport.width - 24) / Math.max(1, imageWidth),
                                                               Math.max(1, viewport.height - 24) / Math.max(1, imageHeight)) : 1
    readonly property string helper: Quickshell.shellDir + "/scripts/annotate.py"

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    visible: opened
    color: "#B31B1330"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-annotation"
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function openFile(path) {
        if (busy) return;
        opened = true;
        operations = []; draft = null;
        imageWidth = 0; imageHeight = 0;
        fit = true; lastSaved = "";
        sourceFile = String(path);
        if (!sourceFile.startsWith("/") || !/\.png$/i.test(sourceFile) || sourceFile.length > 4096) {
            message = "Pilih berkas PNG lokal dengan path absolut.";
            return;
        }
        message = "Memeriksa batas dan memuat PNG…";
        startRequest({action: "inspect", source: sourceFile});
    }
    function startRequest(payload) {
        if (busy) return;
        busy = true;
        action = payload.action;
        request = JSON.stringify(payload) + "\n";
        job.running = true;
        watchdog.restart();
    }
    function consume(raw) {
        watchdog.stop(); busy = false;
        try {
            const result = JSON.parse(raw);
            message = result.message || "Helper tidak memberi pesan.";
            if (result.ok !== true) return;
            if (action === "inspect") {
                imageWidth = result.width; imageHeight = result.height;
            } else if (result.file) {
                lastSaved = result.file;
                saved(lastSaved);
            }
        } catch (error) { message = "Respons helper anotasi tidak valid."; }
    }
    function closeEditor() { draft = null; opened = false; }
    function undo() {
        if (busy) return;
        if (draft) draft = null;
        else operations = operations.slice(0, -1);
    }
    function appendOperation(op) {
        if (!ready || busy || !op) return;
        if (operations.length >= 500) { message = "Batas 500 anotasi; undo sebelum melanjutkan."; return; }
        let points = op.type === "pen" ? op.points.length : 0;
        for (let i = 0; i < operations.length; i++)
            if (operations[i].type === "pen") points += operations[i].points.length;
        if (points > 20000) { message = "Batas 20000 titik pena; undo sebelum melanjutkan."; return; }
        operations = operations.concat([op]);
    }
    function save() {
        if (!ready || busy || draft) return;
        message = "Menyimpan salinan PNG…";
        startRequest({action: "save", source: sourceFile, operations: operations});
    }
    function imagePoint(x, y) {
        return [Math.max(0, Math.min(imageWidth - 1, x / viewScale)),
                Math.max(0, Math.min(imageHeight - 1, y / viewScale))];
    }
    function placeText(at) {
        const value = labelInput.text;
        if (!value.trim() || /[\x00-\x1f\x7f-\x9f\u2028\u2029]/.test(value)) {
            message = "Isi teks satu baris (maksimum 160 karakter) terlebih dahulu.";
            labelInput.forceActiveFocus(); return;
        }
        appendOperation({type: "text", at: at, text: value, size: Number(textSize.currentText), color: ink});
    }
    onOpenedChanged: if (opened) Qt.callLater(() => keyScope.forceActiveFocus());
    onOperationsChanged: drawing.requestPaint()
    onDraftChanged: drawing.requestPaint()
    onViewScaleChanged: drawing.requestPaint()

    Process {
        id: job
        command: ["python3", editor.helper]
        stdinEnabled: true
        onStarted: write(editor.request)
        stdout: StdioCollector { onStreamFinished: editor.consume(text) }
        onExited: Qt.callLater(() => {
            if (editor.busy) {
                watchdog.stop(); editor.busy = false;
                editor.message = "Helper anotasi berhenti tanpa hasil. Coba lagi.";
            }
        })
    }
    Timer {
        id: watchdog
        interval: 30000
        onTriggered: {
            job.running = false; editor.busy = false;
            editor.message = "Helper melewati batas waktu 30 detik.";
        }
    }

    FocusScope {
        id: keyScope
        objectName: "annotationSurface"
        anchors.fill: parent
        focus: editor.opened
        Keys.priority: Keys.BeforeItem
        Keys.onEscapePressed: event => { editor.closeEditor(); event.accepted = true; }
        Keys.onPressed: event => {
            if (event.modifiers & Qt.ControlModifier) {
                if (event.key === Qt.Key_S) { editor.save(); event.accepted = true; }
                else if (event.key === Qt.Key_Z && !labelInput.activeFocus) { editor.undo(); event.accepted = true; }
            }
        }
        Tile {
            anchors.fill: parent
            anchors.margins: Math.min(24, parent.width * .025)
            face: Theme.cream
            radius: 24
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Anotasi gambar"; color: Theme.ink; font.family: Theme.font; font.pixelSize: 24; font.bold: true }
                    Item { Layout.fillWidth: true }
                    ActionButton { text: "Tutup · Esc"; onClicked: editor.closeEditor() }
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: childrenRect.height
                    spacing: 8
                    Repeater {
                        model: [{name: "Pena", value: "pen"}, {name: "Kotak", value: "rectangle"}, {name: "Teks", value: "text"}]
                        ActionButton {
                            required property var modelData
                            text: modelData.name; selected: editor.tool === modelData.value
                            enabled: !editor.busy
                            onClicked: { editor.draft = null; editor.tool = modelData.value; }
                        }
                    }
                    ComboBox {
                        id: strokeWidth
                        width: 100; height: 42
                        model: ["2", "4", "8", "16", "32"]; currentIndex: 1
                        Accessible.name: "Lebar garis dalam piksel gambar"
                        enabled: !editor.busy
                        ToolTip.visible: hovered; ToolTip.text: "Lebar garis (px asli)"
                    }
                    Repeater {
                        model: [{name: "Oranye", value: "#FF7A2D"}, {name: "Merah", value: "#E02D45"}, {name: "Tinta", value: "#0E1620"}]
                        ActionButton {
                            required property var modelData
                            text: modelData.name; selected: editor.ink === modelData.value
                            enabled: !editor.busy
                            onClicked: editor.ink = modelData.value
                        }
                    }
                    ActionButton { text: "Undo"; enabled: !editor.busy && (editor.operations.length > 0 || editor.draft !== null); onClicked: editor.undo() }
                    ActionButton { text: editor.fit ? "Ukuran asli" : "Pas gambar"; selected: !editor.fit; onClicked: { editor.fit = !editor.fit; viewport.contentX = 0; viewport.contentY = 0; } }
                    ActionButton { text: editor.busy ? "Memproses…" : "Simpan PNG"; selected: true; enabled: editor.ready && !editor.busy && !editor.draft; onClicked: editor.save() }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: editor.tool === "text"
                    TextField {
                        id: labelInput
                        Layout.fillWidth: true
                        maximumLength: 160
                        placeholderText: "Teks satu baris, lalu klik gambar untuk menempatkan"
                        Accessible.name: "Teks anotasi"
                        enabled: !editor.busy
                        selectByMouse: true
                        font.family: "Noto Sans"
                    }
                    ComboBox {
                        id: textSize
                        model: ["12", "20", "32", "48", "72", "128"]; currentIndex: 2
                        Accessible.name: "Ukuran teks dalam piksel gambar"
                        enabled: !editor.busy
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "Tarik untuk pena/kotak · Teks: isi lalu klik · Ctrl+Z undo · Ctrl+S simpan salinan · Ukuran asli: scroll untuk melihat gambar"
                    wrapMode: Text.Wrap
                    font.family: Theme.font; font.pixelSize: 14; color: Theme.muted
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 60
                    color: Theme.ink2
                    radius: 10
                    Flickable {
                        id: viewport
                        anchors.fill: parent
                        anchors.margins: 6
                        clip: true
                        contentWidth: Math.max(width, sheet.width + 12)
                        contentHeight: Math.max(height, sheet.height + 12)
                        // Drawing owns left-drag. Wheel/trackpad and scrollbars pan.
                        interactive: false
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                        Item {
                            id: sheet
                            x: Math.max(6, (viewport.width - width) / 2)
                            y: Math.max(6, (viewport.height - height) / 2)
                            width: editor.imageWidth * editor.viewScale
                            height: editor.imageHeight * editor.viewScale
                            visible: editor.ready
                            clip: true
                            Image {
                                id: picture
                                anchors.fill: parent
                                // Inspect completes BEFORE Qt decodes; never load unbounded input.
                                source: editor.imageWidth > 0 ? "file://" + editor.sourceFile.split("/").map(encodeURIComponent).join("/") : ""
                                cache: false
                                asynchronous: true
                                fillMode: Image.Stretch
                                onStatusChanged: if (status === Image.Error) editor.message = "PNG gagal dimuat oleh Qt."
                            }
                            Canvas {
                                id: drawing
                                anchors.fill: parent
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    ctx.clearRect(0, 0, width, height);
                                    ctx.save();
                                    ctx.scale(editor.viewScale, editor.viewScale);
                                    const list = editor.draft ? editor.operations.concat([editor.draft]) : editor.operations;
                                    for (let i = 0; i < list.length; i++) {
                                        const op = list[i];
                                        ctx.strokeStyle = op.color; ctx.fillStyle = op.color;
                                        ctx.lineWidth = op.width || 1;
                                        ctx.lineCap = "round"; ctx.lineJoin = "round";
                                        ctx.beginPath();
                                        if (op.type === "pen") {
                                            if (op.points.length === 1) {
                                                ctx.arc(op.points[0][0], op.points[0][1], op.width / 2, 0, 2 * Math.PI);
                                                ctx.fill();
                                            } else {
                                                ctx.moveTo(op.points[0][0], op.points[0][1]);
                                                for (let p = 1; p < op.points.length; p++) ctx.lineTo(op.points[p][0], op.points[p][1]);
                                                ctx.stroke();
                                            }
                                        } else if (op.type === "rectangle") {
                                            const x = Math.min(op.start[0], op.end[0]);
                                            const y = Math.min(op.start[1], op.end[1]);
                                            const w = Math.abs(op.end[0] - op.start[0]);
                                            const h = Math.abs(op.end[1] - op.start[1]);
                                            const inset = op.width / 2;
                                            ctx.strokeRect(x + inset, y + inset, Math.max(0, w - op.width), Math.max(0, h - op.width));
                                        } else {
                                            ctx.font = op.size + "px 'Noto Sans'";
                                            ctx.textBaseline = "top";
                                            ctx.fillText(op.text, op.at[0], op.at[1]);
                                        }
                                    }
                                    ctx.restore();
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: editor.ready && !editor.busy
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.CrossCursor
                                preventStealing: true
                                onPressed: mouse => {
                                    keyScope.forceActiveFocus();
                                    const p = editor.imagePoint(mouse.x, mouse.y);
                                    if (editor.tool === "text") { editor.placeText(p); return; }
                                    editor.draft = editor.tool === "pen"
                                        ? {type: "pen", points: [p], width: Number(strokeWidth.currentText), color: editor.ink}
                                        : {type: "rectangle", start: p, end: p, width: Number(strokeWidth.currentText), color: editor.ink};
                                }
                                onPositionChanged: mouse => {
                                    if (!pressed || !editor.draft) return;
                                    const p = editor.imagePoint(mouse.x, mouse.y);
                                    if (editor.draft.type === "pen") {
                                        const pts = editor.draft.points;
                                        const last = pts[pts.length - 1];
                                        if (pts.length < 4096 && Math.hypot(p[0] - last[0], p[1] - last[1]) >= 1) pts.push(p);
                                    } else editor.draft.end = p;
                                    drawing.requestPaint();
                                }
                                onReleased: mouse => {
                                    if (!editor.draft) return;
                                    const op = editor.draft;
                                    if (op.type === "rectangle") op.end = editor.imagePoint(mouse.x, mouse.y);
                                    editor.draft = null;
                                    editor.appendOperation(op);
                                }
                                onCanceled: editor.draft = null
                                onWheel: wheel => {
                                    const dx = wheel.pixelDelta.x || wheel.angleDelta.x / 2;
                                    const dy = wheel.pixelDelta.y || wheel.angleDelta.y / 2;
                                    if (wheel.modifiers & Qt.ShiftModifier)
                                        viewport.contentX = Math.max(0, Math.min(viewport.contentWidth - viewport.width, viewport.contentX - dy));
                                    else {
                                        viewport.contentX = Math.max(0, Math.min(viewport.contentWidth - viewport.width, viewport.contentX - dx));
                                        viewport.contentY = Math.max(0, Math.min(viewport.contentHeight - viewport.height, viewport.contentY - dy));
                                    }
                                    wheel.accepted = true;
                                }
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !editor.ready
                        text: editor.busy ? "Memuat PNG…" : "PNG belum siap"
                        color: Theme.cream; font.family: Theme.font
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: editor.message + (editor.lastSaved ? "\n" + editor.lastSaved : "")
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideMiddle
                    color: Theme.ink; font.family: Theme.mono; font.pixelSize: 13
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }
    }
}


