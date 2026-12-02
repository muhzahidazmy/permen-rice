import QtQuick

// A thick "sticker" tile: ink hard shadow below, bordered face on top.
// Height includes the shadow depth.
Item {
    id: root
    property color face: Theme.cream
    property real radius: 18
    property int depth: Theme.depth
    property bool sunk: false
    property alias faceItem: faceRect
    property real dropY: 0
    transform: Translate { y: root.dropY }
    default property alias content: faceRect.data

    Rectangle {
        x: 0; y: root.depth
        width: root.width; height: root.height - root.depth
        radius: root.radius
        color: Theme.ink
    }
    Rectangle {
        id: faceRect
        x: 0; y: root.sunk ? root.depth - 2 : 0
        width: root.width; height: root.height - root.depth
        radius: root.radius
        color: root.face
        border.width: Theme.stroke
        border.color: Theme.ink
        Behavior on y { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutQuad } }
    }
}
