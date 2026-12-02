import QtQuick

Tile {
    id: card
    width: 430; height: 238; radius: 24; face: Theme.cream
    property bool active: true
    property bool registered: false
    property int page: 0
    readonly property var lyrics: DesktopLyricsState.state
    readonly property bool synced: lyrics.synced && lyrics.status === "ready"
    readonly property bool plainReady: !lyrics.synced && lyrics.plain.length > 0 && lyrics.status === "ready"
    readonly property string plainText: plainReady ? lyrics.plain : ""
    readonly property var pages: paginate(plainText)
    readonly property string pageText: pages[Math.min(page, pages.length - 1)] || ""
    readonly property string stateTitle: {
        switch (lyrics.status) {
        case "loading": return "Mencari lirik…";
        case "not_found": return "Lirik belum ditemukan.";
        case "offline": return "Layanan lirik tidak terhubung.";
        case "no_metadata": return "Menunggu judul dan artis.";
        case "instrumental": return "Instrumental · tanpa lirik.";
        case "disabled": return "Lirik dinonaktifkan.";
        case "idle": return "Putar musik untuk melihat lirik.";
        default: return "Lirik belum tersedia.";
        }
    }

    onActiveChanged: if (registered) DesktopLyricsState.readers += active ? 1 : -1
    Component.onCompleted: {
        registered = true;
        if (active) DesktopLyricsState.readers++;
    }
    Component.onDestruction: if (registered && active) DesktopLyricsState.readers--
    onPagesChanged: page = 0

    // Fit real, untimed text into four measured lines per page. No invented clock.
    function paginate(text) {
        if (!text) return [];
        const lines = [];
        const paragraphs = text.split("\n");
        for (let paragraph of paragraphs) {
            let line = "";
            for (const character of paragraph) {
                if (measure.advanceWidth(line + character) > card.width - 44 && line.length > 0) {
                    lines.push(line);
                    line = "";
                }
                line += character;
            }
            lines.push(line);
        }
        const result = [];
        for (let i = 0; i < lines.length; i += 4) result.push(lines.slice(i, i + 4).join("\n"));
        return result;
    }
    FontMetrics { id: measure; font.family: Theme.font; font.pixelSize: 17 }

    Text {
        x: 22; y: 15; width: parent.width - 44
        text: "LIRIK" + (card.lyrics.source ? " · " + card.lyrics.source : "")
            + (card.synced ? (card.lyrics.canTime ? " / sinkron" : " / waktu tidak tersedia") : card.plainReady ? " / tanpa sinkron" : "")
        font.family: Theme.mono; font.pixelSize: 10; font.weight: Font.Medium
        color: Theme.muted; elide: Text.ElideRight; textFormat: Text.PlainText
    }
    Text {
        x: 22; y: 35; width: parent.width - 44
        text: card.lyrics.trackTitle ? card.lyrics.trackTitle + (card.lyrics.trackArtist ? " — " + card.lyrics.trackArtist : "") : "Soundtrack harimu"
        font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium
        color: Theme.ink; elide: Text.ElideRight; textFormat: Text.PlainText
    }
    Item {
        x: 22; y: 64; width: parent.width - 44; height: 114; clip: true
        visible: card.synced
        Text {
            width: parent.width; height: 22
            text: card.lyrics.previousLine; textFormat: Text.PlainText
            font.family: Theme.font; font.pixelSize: 15; color: Theme.muted
            elide: Text.ElideRight; maximumLineCount: 1
        }
        Text {
            y: 25; width: parent.width; height: 54
            text: card.lyrics.currentLine || (card.lyrics.canTime ? "Menunggu bait pertama…" : "Waktu pemutar tidak tersedia.")
            textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold
            color: Theme.ink; verticalAlignment: Text.AlignVCenter
        }
        Text {
            y: 87; width: parent.width; height: 22
            text: card.lyrics.nextLine; textFormat: Text.PlainText
            font.family: Theme.font; font.pixelSize: 15; color: Theme.muted
            elide: Text.ElideRight; maximumLineCount: 1
        }
    }
    Text {
        x: 22; y: 66; width: parent.width - 44; height: 108
        visible: !card.synced
        text: card.plainReady ? card.pageText : card.stateTitle
        textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
        verticalAlignment: card.plainReady ? Text.AlignTop : Text.AlignVCenter
        font.family: Theme.font; font.pixelSize: card.plainReady ? 17 : 19
        font.weight: Font.Medium; color: Theme.ink
    }

    component LyricButton: Rectangle {
        id: button
        property string label: ""
        property string accessibleLabel: label
        signal clicked()
        width: 48; height: 30; radius: 9
        color: enabled ? (mouse.pressed ? Theme.soft : Theme.cream) : "transparent"
        border.color: activeFocus ? Theme.orange : Theme.ink
        border.width: activeFocus ? 2.5 : 1
        opacity: enabled ? 1 : 0.35
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: accessibleLabel
        Accessible.onPressAction: if (enabled) clicked()
        Keys.onSpacePressed: event => { if (enabled) clicked(); event.accepted = true; }
        Keys.onReturnPressed: event => { if (enabled) clicked(); event.accepted = true; }
        Keys.onEnterPressed: event => { if (enabled) clicked(); event.accepted = true; }
        Text {
            anchors.centerIn: parent; text: button.label
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.ink
        }
        MouseArea {
            id: mouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: { button.forceActiveFocus(); button.clicked(); }
        }
    }

    Row {
        x: 22; y: card.height - card.depth - 46; spacing: 6
        visible: !card.plainReady
        LyricButton {
            label: "−0,25"; accessibleLabel: "Mundurkan lirik 0,25 detik"
            enabled: card.synced && card.lyrics.canTime
            onClicked: DesktopLyricsState.adjust(-0.25)
        }
        LyricButton {
            label: "Reset"; accessibleLabel: "Reset offset lirik"
            enabled: card.synced && card.lyrics.canTime
            onClicked: DesktopLyricsState.reset()
        }
        LyricButton {
            label: "+0,25"; accessibleLabel: "Majukan lirik 0,25 detik"
            enabled: card.synced && card.lyrics.canTime
            onClicked: DesktopLyricsState.adjust(0.25)
        }
    }
    Text {
        x: 192; y: card.height - card.depth - 38; width: 120
        visible: card.synced
        text: (card.lyrics.offset >= 0 ? "+" : "") + Number(card.lyrics.offset).toFixed(2) + " s" + (card.lyrics.playing ? "" : " · jeda")
        font.family: Theme.mono; font.pixelSize: 10; color: Theme.muted; elide: Text.ElideRight
    }
    Row {
        x: 22; y: card.height - card.depth - 46; spacing: 8
        visible: card.plainReady
        LyricButton {
            width: 32; label: "‹"; accessibleLabel: "Halaman lirik sebelumnya"
            enabled: card.page > 0; onClicked: card.page--
        }
        Text {
            width: 66; height: 30; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter
            text: (card.page + 1) + " / " + card.pages.length
            font.family: Theme.mono; font.pixelSize: 11; color: Theme.muted
        }
        LyricButton {
            width: 32; label: "›"; accessibleLabel: "Halaman lirik berikutnya"
            enabled: card.page < card.pages.length - 1; onClicked: card.page++
        }
    }
    LyricButton {
        x: parent.width - width - 22; y: card.height - card.depth - 46; width: 68
        label: "Ulangi"; accessibleLabel: "Cari ulang lirik"
        enabled: card.active && !DesktopLyricsState.actionBusy
        onClicked: DesktopLyricsState.retry()
    }
}