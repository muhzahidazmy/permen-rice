import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    anchors { bottom: true }
    margins { bottom: 70 }
    implicitWidth: 360
    implicitHeight: 64 + Theme.depth
    visible: pop.needed
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-osd"

    PopIn {
        id: pop
        shown: Osd.shown
        anchors.fill: parent
        fromScale: 0.88; fromY: 24; inMs: 240; outMs: 160
        transformOrigin: Item.Bottom

    Tile {
        anchors.fill: parent
        radius: 32
        SpeakerIcon {
            x: 22; anchors.verticalCenter: parent.verticalCenter
            visible: Osd.kind === "volume"
            muted: Status.muted
        }
        Rectangle {
            x: 20; anchors.verticalCenter: parent.verticalCenter
            visible: Osd.kind === "brightness"
            width: 22; height: 22; radius: 11; color: Theme.orange; border.width: Theme.stroke; border.color: Theme.ink
        }
        Rectangle {
            anchors { left: parent.left; leftMargin: 58; right: num.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            height: 16; radius: 8
            color: Theme.cream; border.width: Theme.stroke; border.color: Theme.ink
            Rectangle {
                height: parent.height; radius: 8
                width: parent.width * Math.min(1, Osd.value / 100)
                color: Osd.kind === "volume" ? Theme.ink : Theme.orange
                border.width: Theme.stroke; border.color: Theme.ink
                Behavior on width { NumberAnimation { duration: 120 } }
            }
        }
        Text {
            id: num
            anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
            width: 38; horizontalAlignment: Text.AlignRight
            text: Osd.value
            font.family: Theme.font; font.pixelSize: 20; font.weight: Font.ExtraBold; color: Theme.ink
        }
    }
    }
}
