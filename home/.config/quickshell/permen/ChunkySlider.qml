import QtQuick

// Thick bordered slider; emits moved(value 0..100) while dragging.
Item {
    id: s
    property real value: 50
    property color fill: Theme.ink
    signal moved(real v)
    height: 30

    function setFrom(x) {
        const v = Math.max(0, Math.min(100, Math.round(x / width * 100)));
        s.moved(v);
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 18; radius: 9
        color: Theme.cream; border.width: Theme.stroke; border.color: Theme.ink
        Rectangle {
            height: parent.height; radius: 9
            width: Math.max(18, parent.width * s.value / 100)
            color: s.fill; border.width: Theme.stroke; border.color: Theme.ink
        }
    }
    Rectangle {
        x: Math.max(0, Math.min(s.width - width, s.width * s.value / 100 - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        width: 30; height: 30; radius: 15
        color: Theme.acid; border.width: Theme.stroke; border.color: Theme.ink
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => s.setFrom(mouse.x)
        onPositionChanged: mouse => { if (pressed) s.setFrom(mouse.x); }
    }
}
