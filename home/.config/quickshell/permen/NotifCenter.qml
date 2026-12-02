import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    // Full-screen (below the bar) so a click anywhere outside the panel closes it.
    anchors { top: true; bottom: true; left: true; right: true }
    visible: pop.needed
    WlrLayershell.keyboardFocus: Notifs.centerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-center"

    FocusScope {
        anchors.fill: parent
        focus: Notifs.centerOpen
        Accessible.role: Accessible.Dialog
        Accessible.name: "Pusat notifikasi"
        Keys.onEscapePressed: Notifs.centerOpen = false
        Connections {
            target: Notifs
            function onCenterOpenChanged() { if (Notifs.centerOpen) dndButton.forceActiveFocus(); }
        }

    MouseArea {
        anchors.fill: parent
        enabled: Notifs.centerOpen
        acceptedButtons: Qt.AllButtons
        onPressed: Notifs.centerOpen = false
    }

    PopIn {
        id: pop
        shown: Notifs.centerOpen
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: 8; bottomMargin: Theme.gap; rightMargin: Theme.gap }
        width: 440
        fromScale: 0.97; fromY: 0; fromX: 44; inMs: 300
        transformOrigin: Item.Right

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse => mouse.accepted = true }

    Tile {
        anchors.fill: parent
        radius: 24
        Item {
            anchors.fill: parent; anchors.margins: 20
            Text {
                id: head
                text: "Notifikasi"
                font.family: Theme.font; font.pixelSize: 26; font.weight: Font.Black; color: Theme.ink
            }
            Text {
                anchors { left: head.left; top: head.bottom; topMargin: 4 }
                text: Notifs.summary
                font.family: Theme.mono; font.pixelSize: 12; color: Theme.muted
            }
            Row {
                anchors { right: parent.right; top: head.bottom; topMargin: 30 }
                spacing: 10
                Tile {
                    id: dndButton
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Senyap — jangan ganggu"
                    Accessible.checkable: true
                    Accessible.checked: Settings.dnd
                    Accessible.onToggleAction: Settings.dnd = !Settings.dnd
                    Keys.onSpacePressed: Settings.dnd = !Settings.dnd
                    Keys.onReturnPressed: Settings.dnd = !Settings.dnd
                    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.orange; visible: dndButton.activeFocus }
                    width: dndText.implicitWidth + 28; height: 36 + 4; depth: 4; radius: 12
                    face: Notifs.dnd ? Theme.ink : Theme.cream
                    sunk: Notifs.dnd
                    Text { id: dndText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Senyap"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Notifs.dnd ? Theme.acid : Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Settings.dnd = !Settings.dnd }
                }
                Tile {
                    id: clearButton
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "Bersihkan semua notifikasi dan riwayat"
                    Accessible.onPressAction: Notifs.clearAll()
                    Keys.onSpacePressed: Notifs.clearAll()
                    Keys.onReturnPressed: Notifs.clearAll()
                    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.orange; visible: clearButton.activeFocus }
                    width: clrText.implicitWidth + 28; height: 36 + 4; depth: 4; radius: 12
                    Text { id: clrText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Bersihkan"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Notifs.clearAll() }
                }
            }
            ListView {
                anchors { top: head.bottom; topMargin: 84; left: parent.left; right: parent.right; bottom: parent.bottom }
                Accessible.role: Accessible.List
                Accessible.name: "Notifikasi aktif dan tersimpan"
                clip: true
                spacing: 14
                model: Notifs.history
                delegate: NotifCard { required property var modelData; notif: modelData; width: ListView.view.width }
                Text {
                    visible: Notifs.error !== ""
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18 }
                    text: Notifs.error
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.orange
                }
                Text {
                    visible: parent.count === 0 && Notifs.error === ""
                    anchors.centerIn: parent
                    text: "Belum ada notifikasi"
                    font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Medium; color: Theme.muted
                }
            }
        }
    }
    }
    }
}
