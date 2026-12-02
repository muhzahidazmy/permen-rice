import QtQuick
import QtQuick.Controls

// No service access: previews and regression tests supply the same inputs.
Item {
    id: root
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
    property bool notchPresent: false
    property real notchWidth: 204
    property string appIcon: ""
    signal launcherRequested()
    signal controlRequested()
    signal workspaceRequested(int index)
    signal stopRequested()
    readonly property alias navigationItem: navigation
    readonly property alias systemItem: system
    readonly property alias titleItem: titleItem
    readonly property alias captureItem: captureButton
    readonly property alias clockItem: clockTile
    // Reserve both halves even when the notch morphs or displays a second bubble.
    readonly property bool externalClock: location === "top" && notchPresent
    readonly property real centerClearance: externalClock ? Math.max(0, Math.min(width - (capturing ? 320 : 140), Math.max(228, notchWidth + 152))) : 104
    readonly property real wingWidth: Math.max(64, (width - centerClearance) / 2)
    readonly property bool capturing: recording || captureBusy
    readonly property bool showStatus: wingWidth >= (capturing ? 420 : 278)
    readonly property bool showVolume: wingWidth >= 340
    readonly property bool showTray: showStatus && !capturing && wingWidth >= 390 && trayLoader.item !== null && trayLoader.item.implicitWidth > 0
    readonly property bool showTitle: wingWidth >= 560 && appName !== ""
    readonly property bool namedWorkspace: wingWidth >= 280
    readonly property real captureWidth: capturing ? (wingWidth >= 340 ? 140 : wingWidth >= 200 ? 72 : 60) : 0
    readonly property real trayWidth: showTray ? Math.min(100, trayLoader.item.implicitWidth) + 14 : 0
    readonly property real statusWidth: showStatus ? 32 + (showVolume ? 66 : 0) + (hasBattery ? 100 : 0) : 0
    // Room for the acid control button plus an inset from the pill border.
    readonly property real systemInset: showStatus ? 10 : 0
    readonly property real systemWidth: 54 + systemInset + trayWidth + statusWidth
    readonly property real naturalWorkspaces: workspaces.reduce((total, w) => total + (w.is_active && namedWorkspace ? 100 : 36), 0) + Math.max(0, workspaces.length - 1) * 4
    onWorkspacesChanged: revealTimer.restart()
    implicitWidth: 900
    implicitHeight: 62

    function workspaceLabel(workspace) {
        if (workspace.name) return workspace.name;
        return "Ruang " + workspace.idx;
    }

    Tile {
        id: navigation
        objectName: "barNavigation"
        width: Math.min(root.wingWidth, 66 + root.naturalWorkspaces)
        height: 56; radius: 18; depth: 4
        Item {
            objectName: "barLauncher"
            x: 7; y: 7; width: 38; height: 38
            Rectangle { anchors.fill: parent; radius: 11; color: launcher.hovered ? Qt.darker(Theme.acid, 1.06) : Theme.acid }
            Flower { anchors.centerIn: parent; size: 25 }
            Button {
                id: launcher
                anchors.fill: parent; Accessible.name: "Buka launcher"
                background: Rectangle { color: "transparent"; radius: 11; border.width: launcher.visualFocus ? 3 : 0; border.color: Theme.orange }
                contentItem: Item {}
                onClicked: root.launcherRequested()
                ToolTip.visible: hovered; ToolTip.text: "Buka launcher"
            }
        }
        Flickable {
            id: workspaceViewport
            objectName: "barWorkspaces"
            x: 53; y: 8; width: Math.max(0, navigation.width - 60); height: 36
            clip: true; contentWidth: workspaceRow.width; contentHeight: height
            boundsBehavior: Flickable.StopAtBounds; flickableDirection: Flickable.HorizontalFlick
            function reveal(item) {
                if (item.x < contentX) contentX=item.x;
                else if (item.x+item.width > contentX+width) contentX=Math.max(0,item.x+item.width-width);
            }
            function revealActive() {
                for (let i=0; i<workspaceRepeater.count; i++) {
                    const item=workspaceRepeater.itemAt(i);
                    if (item && item.modelData.is_active) {
                        contentX=Math.max(0, Math.min(Math.max(0, contentWidth-width), item.x+item.width-width));
                        return;
                    }
                }
            }
            onWidthChanged: revealTimer.restart()
            onContentWidthChanged: revealTimer.restart()
            Row {
                id: workspaceRow
                spacing: 4
                Repeater {
                    id: workspaceRepeater
                    model: root.workspaces
                    Button {
                        id: workspaceButton
                        required property var modelData
                        readonly property bool active: modelData.is_active
                        width: active && root.namedWorkspace ? 100 : 36; height: 36
                        Accessible.name: "Workspace " + modelData.idx + (modelData.name ? ": " + modelData.name : "")
                        Accessible.checkable: true; Accessible.checked: active
                        background: Rectangle {
                            radius: 10
                            color: workspaceButton.active ? Theme.ink : workspaceButton.hovered ? Qt.darker(Theme.cream, 1.05) : "transparent"
                            border.width: workspaceButton.visualFocus ? 3 : 0; border.color: Theme.orange
                        }
                        contentItem: Item {
                            Text {
                                anchors.centerIn: parent; width: parent.width - 10
                                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: workspaceButton.active && root.namedWorkspace ? workspaceButton.modelData.idx + " · " + root.workspaceLabel(workspaceButton.modelData) : workspaceButton.modelData.idx
                                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                                color: workspaceButton.active ? Theme.cream : workspaceButton.modelData.active_window_id === null ? Theme.muted : Theme.ink
                            }
                            Rectangle {
                                visible: workspaceButton.active; x: parent.width / 2 - 2; y: parent.height - 4
                                width: 4; height: 2; radius: 1; color: Theme.acid
                            }
                        }
                        onVisualFocusChanged: if (visualFocus) workspaceViewport.reveal(workspaceButton)
                        onClicked: root.workspaceRequested(modelData.idx)
                        ToolTip.visible: hovered; ToolTip.text: root.workspaceLabel(modelData)
                    }
                }
            }
            Timer { id: revealTimer; interval: 0; onTriggered: workspaceViewport.revealActive() }
        }
    }

    Item {
        id: titleItem
        objectName: "barTitle"
        visible: root.showTitle && width >= 100
        x: navigation.width + 24; y: 4
        width: Math.min(260, Math.max(0, root.wingWidth - x)); height: 44
        Image { id: appImage; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; source: root.appIcon; visible: status === Image.Ready; sourceSize.width: 28; sourceSize.height: 28 }
        Column {
            x: appImage.visible ? 40 : 0; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Text { width: parent.width; text: root.appName.split(".").pop(); textFormat: Text.PlainText; elide: Text.ElideRight; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.onBg }
            Text { width: parent.width; text: root.appTitle; textFormat: Text.PlainText; elide: Text.ElideRight; font.family: Theme.font; font.pixelSize: 12; color: Theme.onBgMuted }
        }
    }

    ActionButton {
        id: captureButton
        objectName: "barCapture"
        visible: root.capturing
        x: root.width - system.width - 8 - width; y: 5
        width: root.captureWidth; height: 42
        text: root.recording ? (width < 100 ? "Stop" : "● " + Math.floor(root.recordingSeconds / 60) + ":" + String(root.recordingSeconds % 60).padStart(2, "0") + " · Stop") : "Capture…"
        destructive: true; enabled: root.recording && !root.captureBusy
        Accessible.name: "Hentikan recording, " + root.recordingSeconds + " detik"
        onClicked: root.stopRequested()
    }

    Tile {
        id: system
        objectName: "barSystem"
        x: root.width - width; width: root.systemWidth; height: 56
        radius: 18; depth: 4
        Flickable {
            objectName: "barTray"
            x: 12; y: 11; width: root.trayWidth > 0 ? root.trayWidth - 14 : 0; height: 30
            visible: root.showTray; clip: true
            contentWidth: trayLoader.item ? trayLoader.item.implicitWidth : 0; contentHeight: height
            boundsBehavior: Flickable.StopAtBounds; flickableDirection: Flickable.HorizontalFlick
            Loader { id: trayLoader; y: 2; sourceComponent: root.trayComponent }
        }
        Rectangle { visible: root.showTray; x: 12 + root.trayWidth - 7; y: 12; width: 1; height: 28; color: Theme.muted; opacity: .35 }
        Button {
            id: statusButton
            objectName: "barStatus"
            visible: root.showStatus
            x: 9 + root.trayWidth; y: 6; width: root.statusWidth; height: 40
            Accessible.name: "Buka pusat kontrol, " + (root.wifiOn ? "Wi-Fi aktif" : "Wi-Fi nonaktif") + ", volume " + (root.muted ? "senyap" : root.volume) + (root.hasBattery ? ", baterai " + root.batteryPct + " persen" : "")
            background: Rectangle { radius: 10; color: statusButton.hovered ? Qt.darker(Theme.cream, 1.04) : "transparent"; border.width: statusButton.visualFocus ? 3 : 0; border.color: Theme.orange }
            contentItem: Item {
                Row {
                    anchors.centerIn: parent; spacing: 16
                    WifiIcon { anchors.verticalCenter: parent.verticalCenter; on: root.wifiOn }
                    Row {
                        visible: root.showVolume; spacing: 6
                        SpeakerIcon { anchors.verticalCenter: parent.verticalCenter; muted: root.muted }
                        Text { text: root.muted ? "off" : root.volume; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.ink }
                    }
                    Row {
                        visible: root.hasBattery; spacing: 6
                        BatteryIcon { anchors.verticalCenter: parent.verticalCenter; pct: root.batteryPct; charging: root.charging }
                        Text { text: root.batteryPct + "%"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.ink }
                    }
                }
            }
            onClicked: root.controlRequested()
        }
        Button {
            id: controlButton
            objectName: "barControl"
            x: system.width - 45 - (root.showStatus ? 7 : 0); y: 7; width: 38; height: 38
            Accessible.name: "Buka pusat kontrol"
            background: Rectangle { radius: 11; color: controlButton.hovered ? Qt.darker(Theme.acid, 1.06) : Theme.acid; border.width: controlButton.visualFocus ? 3 : 0; border.color: Theme.orange }
            contentItem: Item { RibbonGlyph { anchors.centerIn: parent } }
            onClicked: root.controlRequested()
            ToolTip.visible: hovered; ToolTip.text: "Pusat kontrol"
        }
    }

    Tile {
        id: clockTile
        objectName: "barClock"
        visible: !root.externalClock
        x: (root.width - width) / 2; width: 88; height: 56; radius: 26; depth: 0; face: Theme.ink
        Text { anchors.centerIn: parent; text: root.timeText; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.cream }
        Button {
            id: clockButton
            anchors.fill: parent; Accessible.name: root.timeText + ", buka pusat kontrol"
            background: Rectangle { color: "transparent"; radius: 26; border.width: clockButton.visualFocus ? 3 : 0; border.color: Theme.orange }
            contentItem: Item {}
            onClicked: root.controlRequested()
        }
    }
}
