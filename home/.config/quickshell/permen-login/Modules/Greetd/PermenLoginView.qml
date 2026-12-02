import QtQuick
import Quickshell
import qs.Services

// Presentation only. The installed GreeterContent owns authentication, user
// selection, external auth, session discovery and session launch unchanged.
Rectangle {
    id: view
    required property var host
    readonly property bool compact: width < 1000
    readonly property string displayUser: GreeterState.username || host.pickerThemeUsername || ""
    readonly property color ink: "#0E1620"
    readonly property string displayFont: fontLoader.status === FontLoader.Ready ? fontLoader.name : "Gabarito"
    readonly property string heavyFont: blackLoader.status === FontLoader.Ready ? blackLoader.name : displayFont
    color: "#8FB3D1"
    clip: true

    FontLoader { id: fontLoader; source: "../../assets/permen/Gabarito.ttf" }
    FontLoader { id: blackLoader; source: "../../assets/permen/Gabarito-Black.ttf" }
    SystemClock { id: clock; precision: SystemClock.Seconds }

    Text {
        visible: !view.compact
        anchors { left: parent.left; leftMargin: Math.max(32, view.width * 0.047); verticalCenter: parent.verticalCenter }
        text: Qt.formatDateTime(clock.date, "HH") + "\n" + Qt.formatDateTime(clock.date, "mm")
        font.family: view.heavyFont; font.pixelSize: Math.min(300, view.height * 0.38)
        font.weight: Font.Black; font.letterSpacing: -8
        lineHeight: 0.8; color: view.ink
    }

    Flickable {
        id: scroll
        objectName: "loginScroll"
        visible: view.host.isPrimaryScreen
        width: Math.min(500, view.width - 48)
        height: Math.min(card.height, view.height - 48)
        anchors { right: parent.right; rightMargin: view.compact ? (view.width - width) / 2 : Math.max(32, view.width * 0.0625); verticalCenter: parent.verticalCenter }
        contentWidth: width; contentHeight: card.height
        clip: true; boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Item {
            id: card
            width: scroll.width; height: column.implicitHeight + 62
            Rectangle { x: 0; y: 6; width: parent.width; height: parent.height - 6; radius: 30; color: view.ink }
            Rectangle { width: parent.width; height: parent.height - 6; radius: 30; color: "#EEF0EC"; border.width: 2.5; border.color: view.ink }
            Column {
                id: column
                x: 28; y: 28; width: parent.width - 56; spacing: 20

                Row {
                    width: parent.width; spacing: 16
                    Rectangle {
                        width: 64; height: 64; radius: 20; color: view.ink; clip: true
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
                            fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(128, 128)
                        }
                        Text {
                            visible: avatar.status !== Image.Ready; anchors.centerIn: parent
                            text: view.displayUser ? view.displayUser.charAt(0).toUpperCase() : "?"
                            font.family: view.heavyFont; font.pixelSize: 30; font.weight: Font.Black; color: "#D4FF3F"
                        }
                    }
                    Column {
                        width: parent.width - 80; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        Text {
                            width: parent.width; text: view.displayUser || "Selamat datang"
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            font.family: view.heavyFont; font.pixelSize: 28; font.weight: Font.Black; color: view.ink
                        }
                        Text {
                            width: parent.width; text: clock.date.toLocaleDateString(Qt.locale("id_ID"), "dddd, d MMMM")
                            textFormat: Text.PlainText; wrapMode: Text.Wrap
                            font.family: view.displayFont; font.pixelSize: 15; color: "#4D5B68"
                        }
                    }
                }

                GreeterAuthWidget {
                    objectName: "loginAuth"
                    width: parent.width; height: implicitHeight
                    lockHost: view.host
                    instanceData: ({config:{style:"pill",profileVisibility:"never",passwordVisibility:"always"}})
                }

                Text {
                    width: parent.width; text: GreeterState.unlocking ? "Memulai sesi…" : "Enter untuk masuk"
                    wrapMode: Text.Wrap; textFormat: Text.PlainText
                    font.family: view.displayFont; font.pixelSize: 14; color: "#4D5B68"
                }

                GreeterSessionWidget {
                    objectName: "loginSession"
                    width: parent.width; height: implicitHeight; lockHost: view.host
                }

                Rectangle {
                    width: parent.width; height: 1; color: "#4D5B68"; opacity: 0.3
                }
                Text {
                    id: power
                    objectName: "loginPower"
                    width: parent.width; height: 44; verticalAlignment: Text.AlignVCenter
                    text: "Opsi daya"; font.family: view.displayFont; font.pixelSize: 16
                    font.weight: Font.Bold; color: view.ink
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button; Accessible.name: text
                    Keys.onReturnPressed: view.host.showPowerMenu()
                    Keys.onSpacePressed: view.host.showPowerMenu()
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.host.showPowerMenu() }
                    Rectangle { anchors.fill: parent; color: "transparent"; radius: 6; border.width: 2; border.color: view.ink; visible: power.activeFocus }
                }
            }
        }
    }
}