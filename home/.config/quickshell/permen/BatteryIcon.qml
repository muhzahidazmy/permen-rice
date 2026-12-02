import QtQuick
Item {
    id: root
    property int pct: 100
    property bool charging: false
    width: 32; height: 16
    Rectangle {
        width: 29; height: 16; radius: 5
        color: "transparent"; border.width: 2.5; border.color: Theme.ink
        Rectangle {
            x: 3.5; y: 3.5; height: parent.height - 7; radius: 2
            width: Math.max(2, (parent.width - 7) * root.pct / 100)
            color: root.charging ? Theme.acid : (root.pct <= 15 ? Theme.orange : Theme.ink)
            border.width: root.charging ? 1 : 0; border.color: Theme.ink
        }
    }
    Rectangle { x: 29; y: 5; width: 3; height: 6; radius: 1.5; color: Theme.ink }
}
