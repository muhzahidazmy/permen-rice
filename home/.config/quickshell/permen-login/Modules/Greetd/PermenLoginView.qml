import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.UPower
import qs.Services

// Presentation only. The installed GreeterContent owns authentication, user
// selection, external auth, session discovery and session launch unchanged.
//
// Same "Bento" look as the Permen lock screen: the clock is a poster on the left,
// and a grid of sticker tiles on the right (sign-in, session, power, status).
// Narrow screens (< 1000 px): the tiles stack in one scrollable column.
Rectangle {
    id: view
    required property var host
    readonly property bool compact: width < 1000
    readonly property string displayUser: GreeterState.username || host.pickerThemeUsername || ""
    readonly property string displayFont: fontLoader.status === FontLoader.Ready ? fontLoader.name : "Gabarito"
    readonly property string heavyFont: blackLoader.status === FontLoader.Ready ? blackLoader.name : displayFont
    readonly property var days: ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"]
    readonly property var months: ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"]
    readonly property real gridGap: 24
    readonly property real sideMargin: Math.max(32, width * 0.0625)

    // Bengkel palette (kept here: the greeter cannot read the user's Permen theme).
    readonly property color ink: "#0E1620"
    readonly property color steelBg: "#2E4A62"
    readonly property color steel: "#8FB3D1"
    readonly property color cream: "#EEF0EC"
    readonly property color onBgMuted: "#B9C7D3"
    readonly property color muted: "#4D5B68"
    readonly property color acid: "#D4FF3F"
    readonly property color orange: "#FF7A2D"

    property bool ready: false
    color: steelBg
    clip: true

    FontLoader { id: fontLoader; source: "../../assets/permen/Gabarito.ttf" }
    FontLoader { id: blackLoader; source: "../../assets/permen/Gabarito-Black.ttf" }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Timer { running: true; interval: 30; onTriggered: view.ready = true }

    // A thick sticker tile: ink hard shadow below, bordered face on top.
    component LoginTile: Item {
        id: tile
        property color face: view.cream
        property real radius: 30
        property int depth: 6
        default property alias content: faceRect.data
        Rectangle { y: tile.depth; width: tile.width; height: tile.height - tile.depth; radius: tile.radius; color: view.ink }
        Rectangle {
            id: faceRect
            width: tile.width; height: tile.height - tile.depth; radius: tile.radius
            color: tile.face; border.width: 2.5; border.color: view.ink
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        font.family: view.displayFont
        color: view.muted
    }

    // ---------- left poster: clock, date sticker, welcome ----------
    Column {
        visible: !view.compact
        width: view.width - scroll.width - view.sideMargin * 3
        spacing: 30
        opacity: view.ready ? 1 : 0
        anchors { left: parent.left; leftMargin: view.sideMargin; verticalCenter: parent.verticalCenter }
        transform: Translate {
            x: view.ready ? 0 : -40
            Behavior on x { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        }
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutQuad } }

        Text {
            text: Qt.formatDateTime(clock.date, "HH") + "\n" + Qt.formatDateTime(clock.date, "mm")
            font.family: view.heavyFont
            font.pixelSize: Math.min(300, view.height * 0.3)
            height: Math.round(font.pixelSize * 1.95)
            font.weight: Font.Black
            font.letterSpacing: -12
            lineHeightMode: Text.ProportionalHeight
            lineHeight: 0.8
            color: view.cream
        }

        LoginTile {
            width: dateText.implicitWidth + 44
            height: 50 + depth
            depth: 5
            radius: 26
            face: view.orange
            rotation: -2
            Text {
                id: dateText
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: view.days[clock.date.getDay()] + ", " + clock.date.getDate() + " " + view.months[clock.date.getMonth()]
                textFormat: Text.PlainText
                font.family: view.heavyFont; font.pixelSize: 24; font.weight: Font.ExtraBold
                color: view.ink
            }
        }

        Label {
            text: "Selamat datang kembali"
            font.pixelSize: 17
            color: view.onBgMuted
        }
    }

    // ---------- right: bento grid ----------
    Flickable {
        id: scroll
        objectName: "loginScroll"
        visible: view.host.isPrimaryScreen
        width: view.compact ? Math.min(460, view.width - 48) : Math.min(840, view.width * 0.44)
        height: Math.min(stack.implicitHeight, view.height - 48)
        anchors {
            right: parent.right
            rightMargin: view.compact ? (view.width - width) / 2 : view.sideMargin
            verticalCenter: parent.verticalCenter
        }
        contentWidth: width; contentHeight: stack.implicitHeight
        clip: true; boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        opacity: view.ready ? 1 : 0
        transform: Translate {
            y: view.ready ? 0 : 40
            Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        }
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutQuad } }

        Column {
            id: stack
            width: scroll.width
            spacing: view.gridGap

            // ----- sign-in tile (full width) -----
            LoginTile {
                width: parent.width
                height: signIn.implicitHeight + 56 + depth

                Column {
                    id: signIn
                    x: 28; y: 28; width: parent.width - 56; spacing: 18

                    Row {
                        width: parent.width; spacing: 22

                        // Avatar: rounded mask, ink frame and a hard shadow like every tile.
                        Item {
                            id: avatarFrame
                            readonly property real size: view.compact ? 68 : 96
                            readonly property real corner: size * 0.3
                            width: size; height: size + 5
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle { y: 5; width: avatarFrame.size; height: avatarFrame.size; radius: avatarFrame.corner; color: view.ink }
                            Rectangle {
                                width: avatarFrame.size; height: avatarFrame.size; radius: avatarFrame.corner; color: view.ink

                                Image {
                                    id: avatar
                                    objectName: "loginAvatar"
                                    anchors.fill: parent; anchors.margins: 3
                                    // The greeter cannot read home folders: use the AccountsService icon
                                    // (set by GNOME/KDE settings or the installer), then a bundled
                                    // assets/permen/<user>.jpg, then the initial below.
                                    property bool triedBundled: false
                                    source: view.displayUser ? "file:///var/lib/AccountsService/icons/" + view.displayUser : ""
                                    onSourceChanged: if (String(source).indexOf("AccountsService") >= 0) triedBundled = false
                                    onStatusChanged: if (status === Image.Error && !triedBundled) {
                                        triedBundled = true;
                                        source = Qt.resolvedUrl("../../assets/permen/" + view.displayUser + ".jpg");
                                    }
                                    fillMode: Image.PreserveAspectCrop
                                    verticalAlignment: Image.AlignTop
                                    sourceSize.width: 256
                                    smooth: true; mipmap: true
                                    visible: false
                                }
                                Rectangle {
                                    id: avatarMask
                                    anchors.fill: avatar
                                    radius: avatarFrame.corner - 3
                                    visible: false
                                    layer.enabled: true
                                }
                                MultiEffect {
                                    anchors.fill: avatar
                                    source: avatar
                                    maskEnabled: true; maskSource: avatarMask
                                    maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                                    visible: avatar.status === Image.Ready
                                }
                                Text {
                                    visible: avatar.status !== Image.Ready; anchors.centerIn: parent
                                    text: view.displayUser ? view.displayUser.charAt(0).toUpperCase() : "?"
                                    font.family: view.heavyFont; font.pixelSize: avatarFrame.size * 0.45
                                    font.weight: Font.Black; color: view.acid
                                }
                            }
                        }

                        Column {
                            width: parent.width - avatarFrame.width - 22
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Text {
                                width: parent.width; text: view.displayUser || "Selamat datang"
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                font.family: view.heavyFont; font.pixelSize: view.compact ? 28 : 32
                                font.weight: Font.Black; color: view.ink
                            }
                            Label {
                                width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 16
                                text: GreeterState.unlocking ? "Memulai sesi…" : "Masukkan password untuk masuk"
                            }
                        }
                    }

                    GreeterAuthWidget {
                        objectName: "loginAuth"
                        width: parent.width; height: implicitHeight
                        lockHost: view.host
                        instanceData: ({config:{style:"pill",profileVisibility:"never",passwordVisibility:"always"}})
                    }
                }
            }

            // ----- session + power (side by side; stacked when narrow) -----
            Grid {
                id: pair
                width: parent.width
                columns: view.compact ? 1 : 2
                spacing: view.gridGap
                readonly property real cell: view.compact ? width : (width - spacing) / 2
                readonly property real cellHeight: Math.max(sessionCol.implicitHeight, powerCol.implicitHeight) + 48 + 6

                LoginTile {
                    width: pair.cell; height: view.compact ? sessionCol.implicitHeight + 54 : pair.cellHeight
                    Column {
                        id: sessionCol
                        x: 22; y: 22; width: parent.width - 44; spacing: 12
                        Text {
                            text: "Sesi"; textFormat: Text.PlainText
                            font.family: view.heavyFont; font.pixelSize: 22; font.weight: Font.Black; color: view.ink
                        }
                        GreeterSessionWidget {
                            objectName: "loginSession"
                            width: parent.width; height: implicitHeight; lockHost: view.host
                        }
                    }
                }

                LoginTile {
                    width: pair.cell; height: view.compact ? powerCol.implicitHeight + 54 : pair.cellHeight
                    face: view.steel
                    Column {
                        id: powerCol
                        x: 22; y: 22; width: parent.width - 44; spacing: 12
                        Text {
                            text: "Daya"; textFormat: Text.PlainText
                            font.family: view.heavyFont; font.pixelSize: 22; font.weight: Font.Black; color: view.ink
                        }
                        // Sticker button: acid face with an ink shadow, presses down on click.
                        Item {
                            id: power
                            objectName: "loginPower"
                            width: Math.min(parent.width, powerLabel.implicitWidth + 44); height: 44 + 4
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button; Accessible.name: powerLabel.text
                            Keys.onReturnPressed: view.host.showPowerMenu()
                            Keys.onSpacePressed: view.host.showPowerMenu()
                            Rectangle { y: 4; width: parent.width; height: 44; radius: 22; color: view.ink }
                            Rectangle {
                                y: powerMouse.pressed ? 3 : 0
                                width: parent.width; height: 44; radius: 22
                                color: view.acid; border.width: 2.5; border.color: view.ink
                                Text {
                                    id: powerLabel
                                    anchors.centerIn: parent
                                    text: "Opsi daya"; textFormat: Text.PlainText
                                    font.family: view.displayFont; font.pixelSize: 16; font.weight: Font.Bold; color: view.ink
                                }
                                Behavior on y { NumberAnimation { duration: 90 } }
                            }
                            Rectangle {
                                anchors.fill: parent; anchors.margins: -4; radius: 26
                                color: "transparent"; border.width: 2; border.color: view.cream
                                visible: power.activeFocus
                            }
                            MouseArea {
                                id: powerMouse
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: view.host.showPowerMenu()
                            }
                        }
                        Label { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 14; color: view.ink; text: "Mulai ulang, matikan atau tidur" }
                    }
                }
            }

            // ----- status strip -----
            LoginTile {
                width: parent.width
                id: statusTile
                height: 58 + depth
                radius: 24
                readonly property var battery: UPower.displayDevice
                readonly property bool hasBattery: !!battery && battery.isLaptopBattery
                readonly property int pct: hasBattery ? Math.round(battery.percentage <= 1 ? battery.percentage * 100 : battery.percentage) : 0

                Row {
                    x: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Rectangle {
                        width: 12; height: 12; radius: 6; anchors.verticalCenter: parent.verticalCenter
                        color: statusTile.hasBattery && statusTile.pct < 20 ? view.orange : view.acid
                        border.width: 2; border.color: view.ink
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: statusTile.hasBattery ? "Baterai " + statusTile.pct + "%" : "Daya AC"
                        font.family: view.heavyFont; font.pixelSize: 17; font.weight: Font.Black; color: view.ink
                    }
                }
                Label {
                    anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                    font.pixelSize: 14
                    text: view.compact ? "Enter masuk" : "Tab pindah · Enter masuk"
                }
            }
        }
    }
}
