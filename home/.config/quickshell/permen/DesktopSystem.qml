import QtQuick

Tile {
    id: card
    signal openRequested()
    width: 310; height: 164 + depth
    radius: 24; face: Theme.ink
    Text {
        x: 22; y: 16; text: "Mesin kecil, ide besar."
        color: Theme.cream; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.Bold
    }
    Text {
        x: 22; y: 51
        text: DesktopStats.ready ? "CPU " + DesktopStats.cpu + "%   RAM " + DesktopStats.memoryUsed.toFixed(1) + " GB" : "Membaca sistem…"
        color: Theme.acid; font.family: Theme.mono; font.pixelSize: 14
    }
    Row {
        x: 22; y: 88; spacing: 5; height: 34
        Repeater {
            model: DesktopStats.history
            Rectangle {
                required property var modelData
                width: 17; height: Math.max(4, 34 * modelData / 100)
                anchors.bottom: parent.bottom; radius: 3; color: Theme.steel
                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
        }
    }
    Text {
        x: 22; y: 135
        text: DesktopStats.ready ? "Aktif " + Math.floor(DesktopStats.uptime / 3600) + "j " + Math.floor(DesktopStats.uptime % 3600 / 60) + "m  ·  " + (Status.online ? "terhubung" : "offline") : "Data lokal · tanpa layanan luar"
        color: Theme.mutedOnInk; font.family: Theme.font; font.pixelSize: 12
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.openRequested() }
}