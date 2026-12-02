import QtQuick
Tile {
    id: k
    property string glyph: "play"
    property real size: 48
    signal clicked()
    width: size; height: size + depth
    radius: size / 2
    sunk: ma.pressed
    Glyph { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; kind: k.glyph }
    MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: k.clicked() }
}
