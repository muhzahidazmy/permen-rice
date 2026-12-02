import QtQuick

Tile {
    id: t
    property string label: ""
    property string sub: ""
    property bool on: false
    property bool detail: false
    signal clicked()
    signal openDetail()
    height: 68 + depth
    radius: 18
    face: on ? Theme.acid : Theme.cream
    sunk: ma.pressed
    Column {
        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 }
        spacing: 1
        Text { text: t.label; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.ExtraBold; color: Theme.ink }
        Text { text: t.sub; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.ink; opacity: 1 }
    }
    Rectangle {
        visible: !t.detail
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 }
        width: 14; height: 14; radius: 7
        color: t.on ? Theme.ink : "transparent"
        border.width: Theme.stroke; border.color: Theme.ink
    }
    MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: t.clicked() }
    // chevron: opens the picker page
    Rectangle {
        visible: t.detail
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 }
        width: 36; height: 44; radius: 12
        color: t.on ? Theme.ink : Theme.soft
        Text { anchors.centerIn: parent; text: "›"; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.Black; color: t.on ? Theme.acid : Theme.ink }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: t.openDetail() }
    }
}
