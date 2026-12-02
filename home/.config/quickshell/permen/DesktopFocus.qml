import QtQuick

Tile {
    id: focus
    signal openRequested()
    width: 310; height: 104 + depth
    radius: 24; face: Theme.acid; sunk: pointer.pressed
    Flower { x: 22; y: 28; size: 42; center: Theme.orange }
    Text {
        x: 82; y: 20; text: "Satu hal dulu."
        color: Theme.ink; font.family: Theme.font; font.pixelSize: 24; font.weight: Font.ExtraBold
    }
    Text {
        x: 82; y: 54; text: "Buka timer fokus"
        color: Theme.ink; font.family: Theme.font; font.pixelSize: 16
    }
    MouseArea { id: pointer; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: focus.openRequested() }
}