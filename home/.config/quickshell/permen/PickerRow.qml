import QtQuick

// One selectable row in a picker page.
Tile {
    id: r
    property string title: ""
    property string sub: ""
    property bool active: false
    property bool busy: false
    signal clicked()
    height: 54 + (active ? 1 : 4)
    depth: active ? 1 : 4
    radius: 16
    face: active ? Theme.ink : Theme.cream
    Column {
        anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 }
        Text { width: parent.width; elide: Text.ElideRight; text: r.title; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: r.active ? Theme.cream : Theme.ink }
        Text { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: r.busy ? "menghubungkan…" : r.sub; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium; color: r.active ? Theme.acid : Theme.muted }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: r.clicked() }
}
