import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Shared visual composition. Only Bar.qml connects it to desktop services;
// Settings and isolated tests supply illustrative values instead.
Item {
    id: root
    property bool notchPresent: false
    property real notchWidth: 204
    property string appIcon: ""
    property string location: "top"
    property string barType: "floating"
    property var workspaces: []
    property string appName: ""
    property string appTitle: ""
    property string timeText: "00:00"
    property bool wifiOn: true
    property bool muted: false
    property int volume: 0
    property bool hasBattery: false
    property int batteryPct: 100
    property bool charging: false
    property bool recording: false
    property bool captureBusy: false
    property int recordingSeconds: 0
    property Component trayComponent: null
    readonly property bool vertical: location === "left" || location === "right"
    readonly property bool compact: barType === "compact"
    readonly property bool floating: barType === "floating"
    readonly property bool docked: barType === "docked"
    readonly property int padding: floating ? 0 : 8
    readonly property int tileDepth: floating ? Theme.depth : 0
    readonly property int unit: 56 + tileDepth
    readonly property int captureExtent: vertical ? 56 : width < 620 ? 80 : 160
    readonly property int clockExtent: vertical ? 56 : width < 450 ? 84 : 100
    readonly property bool showStatus: !compact && (vertical ? height >= 650 : width >= (recording || captureBusy ? 960 : 620))
    readonly property bool showTitle: !vertical && !compact && width >= (recording || captureBusy ? 1440 : 1100) && appName !== ""
    signal launcherRequested()
    signal controlRequested()
    signal workspaceRequested(int index)
    signal stopRequested()
    readonly property int naturalWorkspaceWidth: workspaces.reduce((total, workspace) => total + (workspace.is_active ? 64 : 38), 0) + Math.max(0, workspaces.length - 1) * 8 + 22
    implicitWidth: vertical ? 72 : compact ? 56 + (workspaces.length ? naturalWorkspaceWidth + 8 : 0) + 100 + 8 + padding * 2 + (recording || captureBusy ? 168 : 0) : layout.implicitWidth + padding * 2
    implicitHeight: vertical ? layout.implicitHeight + padding * 2 : 56 + Theme.depth + padding * 2

    Tile {
        anchors.fill: parent; visible: !root.floating
        radius: root.docked ? 0 : 22; depth: root.docked ? 0 : Theme.depth
    }

    GridLayout {
        id: layout
        anchors.fill: parent; anchors.margins: root.padding
        anchors.bottomMargin: root.padding + (!root.floating && !root.docked ? Theme.depth : 0)
        columns: root.vertical ? 1 : 100
        columnSpacing: root.floating ? 12 : 8; rowSpacing: root.floating ? 12 : 8

        Tile {
            objectName: "barLauncher"
            Layout.preferredWidth: 56; Layout.preferredHeight: root.unit; Layout.alignment: Qt.AlignCenter
            depth: root.tileDepth; face: Theme.acid; radius: 16
            Flower { anchors.centerIn: parent; size: 26 }
            ToolTip.visible: launcher.hovered; ToolTip.text: "Buka launcher"
            Button {
                id: launcher
                anchors.fill: parent; Accessible.name: "Buka launcher"
                background: Rectangle { color: "transparent"; radius: 16; border.width: launcher.visualFocus ? 3 : 0; border.color: Theme.orange }
                contentItem: Item {}
                onClicked: root.launcherRequested()
            }
        }

        Tile {
            objectName: "barWorkspaces"
            readonly property real otherWidth: 56 + root.clockExtent + root.padding * 2
                + (root.recording || root.captureBusy ? root.captureExtent : 0)
                + (titleTile.visible ? titleTile.Layout.preferredWidth : 0)
                + (trayTile.visible ? Math.min(trayTile.Layout.preferredWidth, trayTile.Layout.maximumWidth) : 0)
                + (statusTile.visible ? statusTile.Layout.preferredWidth : 0)
                + layout.columnSpacing * (2 + (root.compact ? 0 : 1) + (root.recording || root.captureBusy ? 1 : 0)
                    + (titleTile.visible ? 1 : 0) + (trayTile.visible ? 1 : 0) + (statusTile.visible ? 1 : 0))
            readonly property real otherHeight: root.unit + 70 + root.tileDepth + root.padding * 2
                + (root.compact ? Theme.depth : 0)
                + (root.recording || root.captureBusy ? 56 : 0)
                + (trayTile.visible ? trayTile.Layout.preferredHeight : 0)
                + (statusTile.visible ? statusTile.Layout.preferredHeight : 0)
                + layout.rowSpacing * (2 + (root.compact ? 0 : 1) + (root.recording || root.captureBusy ? 1 : 0)
                    + (trayTile.visible ? 1 : 0) + (statusTile.visible ? 1 : 0))
            Layout.preferredWidth: root.vertical ? 56 : Math.min(workspaceGrid.implicitWidth + 22, Math.max(50, root.width - otherWidth))
            Layout.preferredHeight: root.vertical ? Math.min(workspaceGrid.implicitHeight + 22 + root.tileDepth, root.compact ? 420 : Math.max(50, root.height - otherHeight)) : root.unit
            Layout.maximumHeight: root.vertical ? Math.max(50, root.height - otherHeight) : root.unit
            Layout.maximumWidth: root.vertical ? 56 : Math.max(58, root.width * (root.compact ? .7 : .42))
            Layout.minimumWidth: 50; Layout.alignment: Qt.AlignCenter
            visible: root.workspaces.length > 0
            depth: root.tileDepth; radius: 18
            face: Theme.cream
            faceItem.border.width: root.floating ? Theme.stroke : 0
            Flickable {
                anchors.fill: parent; anchors.margins: root.vertical ? 5 : 10
                contentWidth: root.vertical ? width : workspaceGrid.implicitWidth
                contentHeight: root.vertical ? workspaceGrid.implicitHeight : height
                clip: true; boundsBehavior: Flickable.StopAtBounds
                flickableDirection: root.vertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
                Grid {
                    id: workspaceGrid
                    columns: root.vertical ? 1 : Math.max(1, root.workspaces.length)
                    spacing: root.vertical ? 6 : 8
                    x: root.vertical ? (parent.width - width) / 2 : 0
                    y: root.vertical ? 0 : (parent.height - height) / 2
                    Repeater {
                        model: root.workspaces
                        Tile {
                            id: workspace
                            required property var modelData
                            readonly property bool active: modelData.is_active
                            width: root.vertical ? 38 : active ? 64 : 38
                            height: 41; depth: 3; radius: 12; sunk: active
                            face: active ? Theme.acid : Theme.cream
                            Text {
                                anchors.centerIn: parent
                                text: workspace.modelData.name ? workspace.modelData.name.charAt(0) : workspace.modelData.idx
                                font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold
                                color: workspace.modelData.active_window_id === null && !workspace.active ? Theme.muted : Theme.ink
                            }
                            Button {
                                id: workspaceButton
                                anchors.fill: parent
                                Accessible.name: "Workspace " + (workspace.modelData.name || workspace.modelData.idx)
                                Accessible.checkable: true; Accessible.checked: workspace.active
                                background: Rectangle { color: "transparent"; radius: 12; border.width: workspaceButton.visualFocus ? 3 : 0; border.color: Theme.orange }
                                contentItem: Item {}
                                onClicked: root.workspaceRequested(workspace.modelData.idx)
                            }
                        }
                    }
                }
            }
        }

        Tile {
            id: titleTile
            objectName: "barTitle"; visible: root.showTitle
            Layout.preferredWidth: Math.min(400, Math.max(120, root.width * .25)); Layout.preferredHeight: root.unit
            depth: root.tileDepth; radius: 18
            face: Theme.cream; faceItem.border.width: root.floating ? Theme.stroke : 0
            RowLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 8
                Text { text: root.appName.split(".").pop(); textFormat: Text.PlainText; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Medium; color: Theme.ink; elide: Text.ElideRight; Layout.maximumWidth: 160 }
                Text { text: root.appTitle; textFormat: Text.PlainText; font.family: Theme.font; font.pixelSize: 16; color: Theme.muted; elide: Text.ElideRight; Layout.fillWidth: true }
            }
        }

        Item { visible: !root.compact; Layout.fillWidth: !root.vertical; Layout.fillHeight: root.vertical }

        ActionButton {
            objectName: "barCapture"; visible: root.recording || root.captureBusy
            Layout.preferredWidth: root.captureExtent
            Layout.preferredHeight: root.vertical ? 56 : 42; Layout.alignment: Qt.AlignCenter
            text: root.recording ? (root.vertical || root.width < 620 ? "Stop" : "● " + Math.floor(root.recordingSeconds / 60) + ":" + String(root.recordingSeconds % 60).padStart(2, "0") + " · Stop") : "Capture…"
            destructive: true; enabled: root.recording && !root.captureBusy
            Accessible.name: "Hentikan recording, " + root.recordingSeconds + " detik"
            onClicked: root.stopRequested()
        }

        Tile {
            id: trayTile
            objectName: "barTray"
            visible: root.showStatus && trayLoader.item !== null && (root.vertical ? trayLoader.item.implicitHeight > 0 : trayLoader.item.implicitWidth > 0)
            Layout.preferredWidth: root.vertical ? 56 : trayLoader.implicitWidth + 32
            Layout.preferredHeight: root.vertical ? Math.min(trayLoader.implicitHeight + 24 + root.tileDepth, Math.max(56, root.height * .18)) : root.unit
            Layout.maximumWidth: root.vertical ? 56 : root.width * .2
            depth: root.tileDepth; radius: 18
            face: Theme.cream; faceItem.border.width: root.floating ? Theme.stroke : 0
            Flickable {
                anchors.fill: parent; anchors.margins: 10; clip: true
                contentWidth: root.vertical ? width : trayLoader.implicitWidth
                contentHeight: root.vertical ? trayLoader.implicitHeight : height
                boundsBehavior: Flickable.StopAtBounds
                Loader { id: trayLoader; sourceComponent: root.compact ? null : root.trayComponent; x: root.vertical ? (parent.width - width) / 2 : 0; y: root.vertical ? 0 : (parent.height - height) / 2 }
            }
        }

        Tile {
            id: statusTile
            objectName: "barStatus"; visible: root.showStatus
            Layout.preferredWidth: root.vertical ? 56 : statusGrid.implicitWidth + 36
            Layout.preferredHeight: root.vertical ? statusGrid.implicitHeight + 26 + root.tileDepth : root.unit
            depth: root.tileDepth; radius: 18
            face: Theme.cream; faceItem.border.width: root.floating ? Theme.stroke : 0
            Grid {
                id: statusGrid
                anchors.centerIn: parent; columns: root.vertical ? 1 : 3
                spacing: root.vertical ? 12 : 16
                WifiIcon { on: root.wifiOn }
                Row {
                    spacing: 6
                    SpeakerIcon { muted: root.muted }
                    Text { visible: !root.vertical; text: root.muted ? "off" : root.volume; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold; color: Theme.ink }
                }
                Row {
                    visible: root.hasBattery; spacing: 6
                    BatteryIcon { pct: root.batteryPct; charging: root.charging }
                    Text { visible: !root.vertical; text: root.batteryPct + "%"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold; color: Theme.ink }
                }
            }
            Button {
                id: controlButton
                anchors.fill: parent; Accessible.name: "Buka pusat kontrol"
                background: Rectangle { color: "transparent"; radius: 18; border.width: controlButton.visualFocus ? 3 : 0; border.color: Theme.orange }
                contentItem: Item {}
                onClicked: root.controlRequested()
            }
        }

        Tile {
            objectName: "barClock"
            Layout.preferredWidth: root.clockExtent
            Layout.preferredHeight: root.vertical ? 70 + root.tileDepth : root.unit; Layout.alignment: Qt.AlignCenter
            depth: root.tileDepth; face: Theme.ink; radius: 18
            Text {
                anchors.centerIn: parent
                text: root.vertical ? root.timeText.replace(":", "\n") : root.timeText
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.font; font.pixelSize: 20; font.weight: Font.ExtraBold; color: Theme.acid
            }
            ToolTip.visible: clockButton.hovered; ToolTip.text: "Jam · buka pusat kontrol"
            Button {
                id: clockButton
                anchors.fill: parent; Accessible.name: root.timeText + ", buka pusat kontrol"
                background: Rectangle { color: "transparent"; radius: 18; border.width: clockButton.visualFocus ? 3 : 0; border.color: Theme.orange }
                contentItem: Item {}
                onClicked: root.controlRequested()
            }
        }
    }
}
