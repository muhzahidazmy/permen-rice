import Quickshell.Services.Mpris
import QtQuick

Tile {
    id: card
    property bool active: true
    property bool animate: true
    property bool registered: false
    property bool timingOpen: false
    property int plainPage: 0
    signal openRequested()
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null
    readonly property var lyrics: DesktopLyricsState.state
    readonly property bool sameTrack: !!player && lyrics.trackTitle === player.trackTitle && lyrics.trackArtist === player.trackArtist
    readonly property bool timed: sameTrack && lyrics.status === "ready" && lyrics.synced && lyrics.canTime
    readonly property var lines: timed ? lyrics.lines : []
    readonly property string title: player ? (player.trackTitle || player.identity) : "Belum ada musik"
    readonly property string artist: player ? (player.trackArtist || "Penyanyi belum tersedia") : "Buka pemutar favoritmu"
    readonly property string plainText: sameTrack && lyrics.status === "ready" && !lyrics.synced ? String(lyrics.plain || "") : ""
    readonly property var plainLines: plainText ? plainText.split("\n").filter(line => line.trim()) : []
    readonly property int plainPages: Math.max(1, Math.ceil(plainLines.length / 4))
    readonly property string message: !player ? "Lirik muncul saat musik diputar." : !sameTrack ? "Menyiapkan lirik…" : lyrics.status === "ready" && !lyrics.canTime && lyrics.synced ? "Pemutar tidak memberikan posisi lagu." : ({loading:"Mencari lirik…", not_found:"Lirik untuk rekaman ini belum tersedia.", offline:"Layanan lirik terputus. Coba lagi.", instrumental:"Instrumental · tanpa lirik", no_metadata:"Judul atau penyanyi belum lengkap.", idle:"Menunggu lagu…", rate_limited:"Pencarian dibatasi. Coba lagi nanti."})[lyrics.status] || "Lirik belum tersedia."
    // Lyrics can be hidden from the card (button below, or Pengaturan): it shrinks to
    // just the player and stops reading the lyrics feed.
    readonly property bool showLyrics: Settings.lyrics
    readonly property bool reading: active && showLyrics
    readonly property real controlsY: showLyrics ? 394 : 160
    width: 460; height: (showLyrics ? 464 : 230) + depth; face: Theme.cream; radius: 26
    Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    onReadingChanged: if (registered) DesktopLyricsState.readers += reading ? 1 : -1
    Component.onCompleted: { registered = true; if (reading) DesktopLyricsState.readers++; }
    Component.onDestruction: if (registered && reading) DesktopLyricsState.readers--
    onShowLyricsChanged: if (!showLyrics) timingOpen = false
    onPlainLinesChanged: plainPage = 0

    // Jump the player to a lyric line: position + offset = line time.
    function seekToLine(time) {
        if (!player || !player.canSeek || !isFinite(time)) return;
        player.position = Math.max(0, time - (Number(lyrics.offset) || 0) + 0.05);
    }
    // Tap sync: pressed when the highlighted line actually starts being sung, so set the
    // offset that makes this moment equal that line's timestamp. Saved per track by the notch.
    function tapSync() {
        const k = lyrics.lineIndex;
        if (!timed || k < 0 || k >= lines.length) return;
        const pos = DesktopLyricsState.positionNow(DesktopLyricsState.feed);
        const wanted = Number(lines[k].time) - pos;
        DesktopLyricsState.adjust(Math.round((wanted - (Number(lyrics.offset) || 0)) * 100) / 100);
    }

    Rectangle {
        id: cover
        x: 26; y: 26; width: 84; height: 84; radius: 12; color: Theme.ink2; clip: true
        Text { anchors.centerIn: parent; text: "♪"; color: Theme.steel; font.pixelSize: 28 }
        Image {
            id: coverImage; anchors.fill: parent; source: card.player ? card.player.trackArtUrl : ""
            asynchronous: true; sourceSize: Qt.size(252,252); fillMode: Image.PreserveAspectCrop
            visible: status === Image.Ready
        }
    }
    Text {
        x: 130; y: 29; width: parent.width - 156; height: 52
        text: card.title; textFormat: Text.PlainText; color: Theme.ink
        font.family: Theme.font; font.pixelSize: 21; font.weight: Font.Bold
        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
    }
    Text {
        x: 130; y: 88; width: parent.width - 156
        text: card.artist; textFormat: Text.PlainText; color: Theme.muted
        font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight
    }
    Rectangle { x: 26; y: 134; width: parent.width - 52; height: 1; color: "#D3D9DE" }
    KaraokeLines {
        id: karaoke
        x: 26; y: 153; width: parent.width - 52; height: 192
        lines: card.lines; currentIndex: card.timed ? card.lyrics.lineIndex : -1
        visible: card.timed && card.showLyrics; animated: card.active && card.animate
        activeColor: Theme.ink; inactiveColor: Theme.muted; fontFamily: Theme.font
        onLineClicked: (index, time) => card.seekToLine(time)
    }
    Text {
        x: 26; y: 159; width: parent.width - 52; height: 180
        visible: !card.timed && card.showLyrics
        text: card.plainLines.length ? card.plainLines.slice(card.plainPage * 4, card.plainPage * 4 + 4).join("\n") : card.message
        textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 7; elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: Theme.muted; font.family: Theme.font; font.pixelSize: 19
    }
    Text {
        x: 26; y: 356; width: parent.width - 52
        visible: card.showLyrics
        text: card.timingOpen && card.timed
            ? "Tekan Sinkron saat baris tebal mulai dinyanyikan · " + (card.lyrics.offset >= 0 ? "+" : "") + Number(card.lyrics.offset).toFixed(2) + "s"
            : card.sameTrack && !card.plainLines.length ? (card.lyrics.source || "Lirik") + (card.timed ? (String(card.lyrics.message || "").indexOf("perkiraan") >= 0 ? " · timing perkiraan · Timing → Sinkron bila meleset" : " · sinkron per baris · klik baris untuk loncat") : "") : ""
        textFormat: Text.PlainText; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12
        elide: Text.ElideRight
    }
    Row {
        x: 26; y: card.controlsY; spacing: 14
        RoundKey { glyph: "prev"; size: 38; depth: 3; enabled: !!card.player && card.player.canGoPrevious; opacity: enabled ? 1 : .3; onClicked: card.player.previous() }
        RoundKey { glyph: card.player && card.player.isPlaying ? "pause" : "play"; size: 42; depth: 3; face: Theme.acid; enabled: !!card.player && card.player.canTogglePlaying; opacity: enabled ? 1 : .3; onClicked: card.player.togglePlaying() }
        RoundKey { glyph: "next"; size: 38; depth: 3; enabled: !!card.player && card.player.canGoNext; opacity: enabled ? 1 : .3; onClicked: card.player.next() }
    }
    component SmallButton: Rectangle {
        id: control
        property string label: ""
        property string accessibleLabel: label
        signal clicked()
        width: 64; height: 32; radius: 10
        color: mouse.pressed ? Theme.soft : "transparent"
        border.width: activeFocus ? 2 : 1; border.color: activeFocus ? Theme.orange : Theme.muted
        opacity: enabled ? 1 : .35; activeFocusOnTab: true
        Accessible.role: Accessible.Button; Accessible.name: accessibleLabel
        Accessible.onPressAction: if (enabled) clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Text { anchors.centerIn: parent; text: control.label; font.family: Theme.font; font.pixelSize: 13; color: Theme.ink }
        MouseArea { id: mouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { control.forceActiveFocus();control.clicked(); } }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 26; y: card.controlsY + 6; spacing: 10
        SmallButton { label: "Timing"; visible: card.showLyrics; enabled: card.timed; onClicked: card.timingOpen = !card.timingOpen }
        SmallButton { label: "Ulangi"; visible: card.showLyrics; enabled: card.active && !DesktopLyricsState.actionBusy; onClicked: DesktopLyricsState.retry() }
        // Icon-only lyrics toggle: acid when lyrics show, plain when hidden.
        Rectangle {
            id: lyricsToggle
            width: 38; height: 32; radius: 10
            color: lyricsMouse.pressed ? Theme.soft : card.showLyrics ? Theme.acid : "transparent"
            border.width: activeFocus ? 2 : 1
            border.color: activeFocus ? Theme.orange : card.showLyrics ? Theme.ink : Theme.muted
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.checkable: true; Accessible.checked: card.showLyrics
            Accessible.name: "Lirik"
            Accessible.onPressAction: Settings.lyrics = !Settings.lyrics
            Keys.onSpacePressed: Settings.lyrics = !Settings.lyrics
            Keys.onReturnPressed: Settings.lyrics = !Settings.lyrics
            Glyph { anchors.centerIn: parent; kind: "lyrics"; ink: card.showLyrics ? Theme.ink : Theme.muted }
            MouseArea { id: lyricsMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { lyricsToggle.forceActiveFocus(); Settings.lyrics = !Settings.lyrics; } }
        }
    }
    // Timing controls are an intentional expansion within the same music card.
    Rectangle {
        x: 20; y: 386; width: parent.width - 40; height: 62
        visible: card.timingOpen && card.timed && card.showLyrics; color: Theme.cream; radius: 14; border.color: Theme.muted
        Row {
            anchors.centerIn: parent; spacing: 10
            SmallButton { label: "−0,25s"; accessibleLabel: "Lirik 0,25 detik lebih lambat"; enabled: card.timed; onClicked: DesktopLyricsState.adjust(-.25) }
            SmallButton { width: 92; label: "Sinkron"; accessibleLabel: "Tekan saat baris tebal mulai dinyanyikan"; enabled: card.timed && !!card.player && card.player.isPlaying; onClicked: card.tapSync() }
            SmallButton { label: "+0,25s"; accessibleLabel: "Lirik 0,25 detik lebih awal"; enabled: card.timed; onClicked: DesktopLyricsState.adjust(.25) }
            SmallButton { label: "Reset"; enabled: card.timed; onClicked: DesktopLyricsState.reset() }
            SmallButton { label: "Tutup"; onClicked: card.timingOpen = false }
        }
    }
    Row {
        x: 26; y: 356; spacing: 12; visible: card.plainLines.length > 0 && card.showLyrics
        SmallButton { label: "Sebelum"; enabled: card.plainPage > 0; onClicked: card.plainPage-- }
        SmallButton { label: "Berikut"; enabled: card.plainPage < card.plainPages - 1; onClicked: card.plainPage++ }
        Text { height: 32; verticalAlignment: Text.AlignVCenter; text: "Tanpa sinkron · " + (card.plainPage + 1) + "/" + card.plainPages; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12 }
    }
}
