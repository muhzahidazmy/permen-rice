import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: win
    anchors { top: true; right: true }
    margins { top: 8; right: Theme.gap }
    implicitWidth: 460
    implicitHeight: 720
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    visible: Settings.ready && (Notifs.popupCount > 0 || hold) && !Notifs.centerOpen && !Settings.dnd
    // Only the cards take input; the rest of this tall surface lets clicks through.
    mask: Region { item: lv.contentItem }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-notifs"

    property bool hold: false
    Timer { id: holdTimer; interval: 260; onTriggered: win.hold = false }
    Connections {
        target: Notifs
        function onPopupCountChanged() { if (Notifs.popupCount === 0) { win.hold = true; holdTimer.restart(); } }
    }

    ListView {
        id: lv
        x: 10; y: 4
        width: 420; height: parent.height - 8
        interactive: false
        spacing: 14
        model: Notifs.model
        delegate: NotifCard {
            required property int index
            required property int nid
            notif: ({live: Notifs.byId[nid] || null, record: null})
            compact: true
            rotation: index % 2 === 0 ? -1.2 : 0.8
            Behavior on rotation { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
        }
        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "x"; from: 90; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutQuad }
                NumberAnimation { property: "rotation"; from: 8; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 2.0 }
            }
        }
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "x"; to: 140; duration: 200; easing.type: Easing.InQuad }
                NumberAnimation { property: "opacity"; to: 0; duration: 180; easing.type: Easing.InQuad }
            }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
    }
}
