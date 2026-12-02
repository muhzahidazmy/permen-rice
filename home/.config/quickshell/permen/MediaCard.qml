import Quickshell
import Quickshell.Services.Mpris
import QtQuick

Tile {
    id: card
    readonly property var player: {
        const ps = Mpris.players.values;
        return ps.find(p => p.isPlaying) || ps[0] || null;
    }
    visible: player !== null
    face: Theme.orange
    radius: 24
    width: 400
    height: 168 + depth

    Timer {
        running: card.player !== null && card.player.isPlaying
        interval: 1000; repeat: true
        onTriggered: card.player.positionChanged()
    }

    Item {
        anchors.fill: parent; anchors.margins: 20

        Rectangle {
            id: disc
            width: 84; height: 84; radius: 42
            color: Theme.ink
            Rectangle { width: 30; height: 30; radius: 15; anchors.centerIn: parent; color: Theme.acid; border.width: Theme.stroke; border.color: Theme.ink }
            Rectangle { width: 8; height: 8; radius: 4; x: 20; y: 16; color: Theme.ink2 }
            RotationAnimator on rotation {
                from: 0; to: 360; duration: 6000; loops: Animation.Infinite
                running: card.player !== null && card.player.isPlaying
            }
        }
        Column {
            anchors { left: disc.right; leftMargin: 16; right: parent.right; verticalCenter: disc.verticalCenter }
            spacing: 2
            Text { text: "Sedang diputar"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.ink }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: card.player ? (card.player.trackTitle || card.player.identity) : ""
                font.family: Theme.font; font.pixelSize: 22; font.weight: Font.ExtraBold; color: Theme.ink
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: card.player ? (card.player.trackArtist || card.player.identity) : ""
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.ink
            }
        }
        Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: 12
            RoundKey { glyph: "prev"; size: 44; anchors.verticalCenter: parent.verticalCenter; onClicked: card.player.previous() }
            RoundKey { glyph: card.player && card.player.isPlaying ? "pause" : "play"; size: 52; face: Theme.acid; anchors.verticalCenter: parent.verticalCenter; onClicked: card.player.togglePlaying() }
            RoundKey { glyph: "next"; size: 44; anchors.verticalCenter: parent.verticalCenter; onClicked: card.player.next() }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 44 * 2 - 52 - 36; height: 14; radius: 7
                color: Theme.cream; border.width: Theme.stroke; border.color: Theme.ink
                Rectangle {
                    x: 0; y: 0; height: parent.height; radius: 7; color: Theme.ink
                    width: (card.player && card.player.length > 0) ? parent.width * Math.min(1, card.player.position / card.player.length) : 0
                }
            }
        }
    }
}
