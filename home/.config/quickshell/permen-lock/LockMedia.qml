import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Tile {
    id: media

    // Only already-running players; no app launch, raise, URI, art or links.
    property var player: Mpris.players.values.find((p) => {
        return p.isPlaying;
    }) || Mpris.players.values[0] || null

    // Synced lyrics from the notch feed (read-only, same reader as the desktop card).
    // Follows the "Lirik di kartu musik" setting. No seeking from the lock screen.
    readonly property var lyrics: DesktopLyricsState.state
    readonly property bool reading: visible && Settings.lyrics && player !== null
    property bool registered: false
    onReadingChanged: if (registered) DesktopLyricsState.readers += reading ? 1 : -1
    Component.onCompleted: { registered = true; if (reading) DesktopLyricsState.readers++; }
    Component.onDestruction: if (registered && reading) DesktopLyricsState.readers--
    readonly property bool sameTrack: !!player && lyrics.trackTitle === player.trackTitle && lyrics.trackArtist === player.trackArtist
    readonly property bool timed: Settings.lyrics && sameTrack && lyrics.status === "ready" && lyrics.synced === true && lyrics.canTime === true

    face: Theme.orange
    radius: 24
    height: body.implicitHeight + 40 + depth

    Column {
        id: body

        x: 20
        y: 20
        width: parent.width - 40
        spacing: 10

        Text {
            width: parent.width
            text: "Media"
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: 18
            font.weight: Font.ExtraBold
            color: Theme.ink
        }

        Text {
            objectName: "mediaTitle"
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: media.player ? (media.player.trackTitle || media.player.identity || "Media") : "Tidak ada media aktif"
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.ExtraBold
            color: Theme.ink
        }

        Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            visible: media.player !== null
            text: media.player ? (media.player.trackArtist || media.player.identity || "") : ""
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.ink
        }

        KaraokeLines {
            objectName: "mediaLyrics"
            width: parent.width
            height: 120
            visible: media.timed
            lines: media.timed ? media.lyrics.lines : []
            currentIndex: media.timed ? media.lyrics.lineIndex : -1
            rowHeight: 40
            textSize: 16
            clickable: false
            animated: !Settings.reducedMotion
            activeColor: Theme.ink
            inactiveColor: "#7A3410"
            fontFamily: Theme.font
        }

        Row {
            visible: media.player !== null
            spacing: 12

            RoundKey {
                objectName: "mediaPrevious"
                glyph: "prev"
                size: 44
                enabled: !!media.player && media.player.canControl && media.player.canGoPrevious
                opacity: enabled ? 1 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Lagu sebelumnya"
                activeFocusOnTab: enabled
                Keys.onSpacePressed: clicked()
                Keys.onReturnPressed: clicked()
                onClicked: {
                    if (enabled && media.player) {
                        media.player.previous();
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: 22
                    border.width: 3
                    border.color: Theme.ink
                    visible: parent.activeFocus
                }

            }

            RoundKey {
                objectName: "mediaToggle"
                glyph: media.player && media.player.isPlaying ? "pause" : "play"
                size: 44
                face: Theme.acid
                enabled: !!media.player && media.player.canControl && media.player.canTogglePlaying
                opacity: enabled ? 1 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: media.player && media.player.isPlaying ? "Jeda" : "Putar"
                activeFocusOnTab: enabled
                Keys.onSpacePressed: clicked()
                Keys.onReturnPressed: clicked()
                onClicked: {
                    if (enabled && media.player) {
                        media.player.togglePlaying();
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: 22
                    border.width: 3
                    border.color: Theme.ink
                    visible: parent.activeFocus
                }

            }

            RoundKey {
                objectName: "mediaNext"
                glyph: "next"
                size: 44
                enabled: !!media.player && media.player.canControl && media.player.canGoNext
                opacity: enabled ? 1 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Lagu berikutnya"
                activeFocusOnTab: enabled
                Keys.onSpacePressed: clicked()
                Keys.onReturnPressed: clicked()
                onClicked: {
                    if (enabled && media.player) {
                        media.player.next();
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: 22
                    border.width: 3
                    border.color: Theme.ink
                    visible: parent.activeFocus
                }

            }

        }

    }

}
