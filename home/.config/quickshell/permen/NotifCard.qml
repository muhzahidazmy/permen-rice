import Quickshell
import Quickshell.Services.Notifications
import QtQuick

Tile {
    id: card
    required property var notif
    property bool compact: false
    readonly property var liveNotif: notif && notif.live && Notifs.live.indexOf(notif.live) >= 0 ? notif.live : null
    readonly property var record: notif && notif.record ? notif.record : null
    readonly property bool archived: !liveNotif
    readonly property var contentData: liveNotif || record || ({summary: "", body: "", appName: ""})
    function activate() {
        if (!liveNotif) return;
        const def = liveNotif.actions.find(a => a.identifier === "default");
        if (def) def.invoke();
        Notifs.dismissPopup(liveNotif);
    }
    function dismiss() { if (liveNotif) liveNotif.dismiss(); }
    activeFocusOnTab: true
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Keys.onDeletePressed: dismiss()
    Rectangle {
        anchors.fill: parent; radius: card.radius
        color: "transparent"; border.width: 3; border.color: Theme.orange
        visible: card.activeFocus
    }
    readonly property bool critical: liveNotif && liveNotif.urgency === NotificationUrgency.Critical
    face: critical ? Theme.orange : Theme.acid
    radius: 20
    width: 400
    readonly property var extraActions: liveNotif ? liveNotif.actions.filter(a => a.identifier !== "default").slice(0, 3) : []
    height: body.implicitHeight + 32 + depth + (extraActions.length > 0 ? actionRow.height + 12 : 0)

    Accessible.role: Accessible.ListItem
    Accessible.name: contentData.summary + " — " + contentData.body
    Accessible.description: archived ? "Notifikasi tersimpan" : "Notifikasi aktif; Enter membuka, Delete menutup"
    onActiveFocusChanged: {
        if (activeFocus && ListView.view) ListView.view.positionViewAtIndex(ListView.view.indexAt(x, y), ListView.Contain);
    }

    Connections {
        target: liveNotif
        function onClosed() { Notifs.dismissPopup(liveNotif); }
    }

    Rectangle {
        id: badge
        x: 16; y: 16
        width: 40; height: 40; radius: 12
        color: Theme.ink
        Glyph { anchors.centerIn: parent; kind: "check"; ink: Theme.acid; visible: !img.visible }
        Image {
            id: img
            anchors.fill: parent; anchors.margins: 6
            source: card.liveNotif ? card.liveNotif.image : ""
            visible: status === Image.Ready
            fillMode: Image.PreserveAspectFit
        }
    }
    Column {
        id: body
        anchors { left: badge.right; leftMargin: 14; right: parent.right; rightMargin: 18; top: parent.top; topMargin: 14 }
        spacing: 2
        Text {
            width: parent.width; elide: Text.ElideRight
            text: card.contentData.summary
            textFormat: Text.PlainText
            font.family: Theme.font; font.pixelSize: 17; font.weight: Font.ExtraBold; color: Theme.ink
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: card.contentData.body
            textFormat: Text.PlainText
            wrapMode: Text.Wrap; maximumLineCount: card.compact ? 2 : 4; elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.ink
        }
        Text {
            text: card.contentData.appName + (card.archived && card.record ? " · " + Qt.formatDateTime(new Date(card.record.timestamp), "dd MMM HH:mm") + " · tersimpan" : "")
            width: parent.width; elide: Text.ElideRight
            textFormat: Text.PlainText
            visible: text !== ""
            font.family: Theme.mono; font.pixelSize: 12; color: Theme.ink
        }
    }
    MouseArea {
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        enabled: !!card.liveNotif
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) card.dismiss();
            else card.activate();
        }
    }

    Row {
        id: actionRow
        visible: card.extraActions.length > 0
        anchors { left: body.left; top: body.bottom; topMargin: 12 }
        spacing: 8
        height: 36 + 3
        Repeater {
            model: card.extraActions
            Tile {
                id: actionButton
                required property var modelData
                function invokeAction() {
                    if (!card.liveNotif) return;
                    modelData.invoke(); Notifs.dismissPopup(card.liveNotif);
                }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: modelData.text
                Accessible.onPressAction: invokeAction()
                Keys.onSpacePressed: invokeAction()
                Keys.onReturnPressed: invokeAction()
                Rectangle { anchors.fill: parent; radius: 11; color: "transparent"; border.width: 3; border.color: Theme.orange; visible: actionButton.activeFocus }
                width: Math.min(160, actText.implicitWidth + 24); height: 36 + 3; depth: 3; radius: 11
                face: Theme.cream
                Text { id: actText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; width: Math.min(implicitWidth, 136); elide: Text.ElideRight; text: modelData.text; textFormat: Text.PlainText; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.ink }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: actionButton.invokeAction() }
            }
        }
    }
}
