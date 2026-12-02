import QtQuick
import QtQuick.Controls

Button {
    id: button
    property bool selected: false
    property bool destructive: false
    implicitWidth: Math.max(80, label.implicitWidth + 28)
    implicitHeight: 42
    hoverEnabled: true
    Accessible.name: text
    contentItem: Text {
        id: label
        text: button.text; textFormat: Text.PlainText
        font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold
        color: button.selected ? Theme.cream : Theme.ink
        opacity: button.enabled ? 1 : .45
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 12; color: button.selected ? Theme.ink : button.down ? Theme.soft : button.hovered ? "#E2E8EE" : "transparent"
        border.width: button.visualFocus ? 2.5 : 1
        border.color: button.visualFocus ? Theme.orange : button.destructive ? "#A42D49" : Theme.muted
        opacity: button.enabled ? 1 : .4
    }
}