import QtQuick

// The Permen logo: four ink dots around an acid center.
Item {
    id: root
    property real size: 26
    property color dot: Theme.ink
    property color center: Theme.acid
    width: size; height: size
    Repeater {
        model: [[0.5, 0.19], [0.5, 0.81], [0.19, 0.5], [0.81, 0.5]]
        Rectangle {
            width: root.size * 0.35; height: width; radius: width / 2
            color: root.dot
            x: root.size * modelData[0] - width / 2
            y: root.size * modelData[1] - height / 2
        }
    }
    Rectangle {
        width: root.size * 0.27; height: width; radius: width / 2
        color: root.center
        anchors.centerIn: parent
    }
}
