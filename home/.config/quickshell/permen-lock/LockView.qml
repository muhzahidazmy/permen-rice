import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.UPower

// One lock surface. Only the primary screen shows the password field.
// Wide screens: "Bento" — the clock is a poster on the left, and a strict grid of
// tiles on the right (password, music + lyrics, notifications, status) with equal gaps.
// Narrow screens (< 1000 px): the same tiles stacked in one scrollable column.
Rectangle {
    id: v

    required property var st
    property bool primary: true
    // ~/.face is the one source: replacing it updates the lock screen on the next lock.
    property url avatarSource: "file://" + Quickshell.env("HOME") + "/.face"
    readonly property bool compact: width < 1000
    readonly property var days: ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"]
    readonly property var months: ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"]
    readonly property date lockedAt: new Date()
    readonly property real gridGap: 24
    readonly property real sideMargin: Math.max(32, v.width * 0.0625)
    // Entrance: clock slides in, tiles rise with a bounce. Leaving fades everything out.
    property bool ready: false

    clip: true
    color: Theme.lav

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Timer {
        running: true
        interval: 30
        onTriggered: v.ready = true
    }

    Connections {
        function onErrChanged() {
            if (v.st.err !== "")
                cardPop.shake();
        }
        target: v.st
    }

    // ---------- left poster: clock, date sticker, locked-since ----------
    Column {
        id: leftColumn

        visible: !v.compact
        width: v.width - cardPop.width - v.sideMargin * 3
        spacing: 30
        opacity: v.ready && !v.st.leaving ? 1 : 0

        anchors {
            left: parent.left
            leftMargin: v.sideMargin
            verticalCenter: parent.verticalCenter
        }

        Text {
            text: Qt.formatDateTime(clock.date, "HH") + "\n" + Qt.formatDateTime(clock.date, "mm")
            font.family: Theme.font
            font.pixelSize: Math.min(300, v.height * 0.3)
            // Two tight lines; drop the empty descender space under the digits.
            height: Math.round(font.pixelSize * 1.95)
            font.weight: Font.Black
            font.letterSpacing: -12
            lineHeightMode: Text.ProportionalHeight
            lineHeight: 0.8
            color: Theme.onBg
        }

        Tile {
            width: dateText.implicitWidth + 44
            height: 50 + depth
            depth: 5
            radius: 26
            face: Theme.orange
            rotation: -2

            Text {
                id: dateText
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: v.days[clock.date.getDay()] + ", " + clock.date.getDate() + " " + v.months[clock.date.getMonth()]
                textFormat: Text.PlainText
                font.family: Theme.font
                font.pixelSize: 24
                font.weight: Font.ExtraBold
                color: Theme.ink
            }
        }

        Text {
            text: "Terkunci sejak " + Qt.formatTime(v.lockedAt, "HH:mm")
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: 17
            color: Theme.onBgMuted
        }

        transform: Translate {
            x: v.ready && !v.st.leaving ? 0 : -40
            Behavior on x {
                NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: 260; easing.type: Easing.OutQuad }
        }
    }

    // ---------- right: bento grid ----------
    PopIn {
        id: cardPop

        visible: v.primary
        shown: v.ready && !v.st.leaving
        fromScale: 0.94
        fromY: 40
        inMs: 420
        outMs: 170
        width: v.compact ? Math.min(460, v.width - 48) : Math.min(840, v.width * 0.44)
        height: Math.min(stack.implicitHeight, v.height - 48)

        anchors {
            right: parent.right
            rightMargin: v.compact ? (v.width - width) / 2 : v.sideMargin
            verticalCenter: parent.verticalCenter
        }

        Flickable {
            objectName: "lockScroll"
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: stack.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
                id: stack

                width: parent.width
                spacing: v.gridGap

                // ----- password tile (full width) -----
                Tile {
                    id: card

                    width: parent.width
                    height: col.implicitHeight + 56 + depth
                    radius: 30

                    Column {
                        id: col

                        x: 28
                        y: 28
                        width: parent.width - 56
                        spacing: 18

                        Row {
                            width: parent.width
                            spacing: 22

                            // Avatar: real rounded mask, ink frame and a hard shadow like every tile.
                            Item {
                                id: avatarFrame

                                readonly property real size: v.compact ? 68 : 96
                                readonly property real corner: size * 0.3
                                width: size
                                height: size + 5
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    y: 5
                                    width: avatarFrame.size
                                    height: avatarFrame.size
                                    radius: avatarFrame.corner
                                    color: Theme.ink
                                }

                                Rectangle {
                                    width: avatarFrame.size
                                    height: avatarFrame.size
                                    radius: avatarFrame.corner
                                    color: Theme.ink

                                    Image {
                                        id: avatar

                                        objectName: "lockAvatar"
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        source: v.avatarSource
                                        // Square crop of a portrait photo, kept to the top where the face is.
                                        fillMode: Image.PreserveAspectCrop
                                        verticalAlignment: Image.AlignTop
                                        sourceSize.width: 256
                                        cache: false
                                        smooth: true
                                        mipmap: true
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
                                        maskEnabled: true
                                        maskSource: avatarMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1.0
                                        visible: avatar.status === Image.Ready
                                    }

                                    Flower {
                                        visible: avatar.status !== Image.Ready
                                        anchors.centerIn: parent
                                        size: avatarFrame.size * 0.5
                                        dot: Theme.steel
                                        center: Theme.acid
                                    }
                                }
                            }

                            Column {
                                width: parent.width - avatarFrame.width - 22
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: v.st.user
                                    font.family: Theme.font
                                    font.pixelSize: v.compact ? 28 : 32
                                    font.weight: Font.Black
                                    color: Theme.ink
                                }

                                Text {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    textFormat: Text.PlainText
                                    text: v.compact ? v.days[clock.date.getDay()] + ", " + clock.date.getDate() + " " + v.months[clock.date.getMonth()] : "Masukkan password untuk membuka"
                                    font.family: Theme.font
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                    color: Theme.muted
                                }
                            }
                        }

                        Tile {
                            width: parent.width
                            height: 62 + 4
                            depth: 4
                            radius: 18
                            face: "#FFFFFF"

                            TextInput {
                                id: input

                                objectName: "passwordInput"
                                focus: v.primary
                                echoMode: TextInput.Password
                                passwordCharacter: "●"
                                // Clip painting, not the value. Keep native cursor scrolling.
                                clip: true
                                autoScroll: true
                                selectByMouse: false
                                activeFocusOnTab: true
                                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                                Accessible.role: Accessible.EditableText
                                Accessible.name: "Password"
                                enabled: !v.st.busy
                                font.family: Theme.font
                                font.pixelSize: 22
                                font.weight: Font.Bold
                                color: Theme.ink
                                onTextChanged: v.st.pass = text
                                Keys.onReturnPressed: v.st.tryUnlock()
                                Keys.onEnterPressed: v.st.tryUnlock()
                                Keys.onEscapePressed: text = ""
                                Component.onCompleted: {
                                    if (v.primary)
                                        forceActiveFocus();
                                }

                                anchors {
                                    left: parent.left
                                    leftMargin: 20
                                    right: hint.left
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                    verticalCenterOffset: -2
                                }

                                Connections {
                                    function onPassChanged() {
                                        if (v.st.pass === "" && input.text !== "")
                                            input.text = "";
                                    }
                                    target: v.st
                                }

                                Text {
                                    visible: input.text === ""
                                    text: v.st.busy ? "Memeriksa" : "Password"
                                    font.family: Theme.font
                                    font.pixelSize: 22
                                    font.weight: Font.Bold
                                    color: Theme.muted
                                }

                                cursorDelegate: Rectangle {
                                    width: 3
                                    color: Theme.ink
                                    radius: 1
                                }
                            }

                            Text {
                                id: hint
                                anchors.right: parent.right
                                anchors.rightMargin: 20
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -2
                                text: "Enter untuk membuka"
                                font.family: Theme.font
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                color: Theme.muted
                            }
                        }

                        Tile {
                            objectName: "passwordError"
                            visible: v.st.err !== ""
                            width: parent.width
                            height: errText.implicitHeight + 24 + depth
                            depth: 4
                            radius: 14
                            face: Theme.orange

                            Text {
                                id: errText

                                objectName: "passwordErrorText"
                                x: 16
                                y: 12
                                width: parent.width - 32
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                text: v.st.err
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.ExtraBold
                                color: Theme.ink
                            }
                        }
                    }
                }

                // ----- music + notifications (two columns wide, stacked when narrow) -----
                Grid {
                    id: middle

                    readonly property real cellWidth: v.compact ? stack.width : (stack.width - v.gridGap) / 2
                    width: parent.width
                    columns: v.compact ? 1 : 2
                    columnSpacing: v.gridGap
                    rowSpacing: v.gridGap

                    // Same music + lyrics card as the desktop, scaled to the cell.
                    Item {
                        id: mediaCell

                        objectName: "lockMedia"
                        width: middle.cellWidth
                        height: lockMusic.height * lockMusic.scale

                        DesktopMusic {
                            id: lockMusic
                            scale: Math.min(1, mediaCell.width / width)
                            transformOrigin: Item.TopLeft
                            active: v.primary
                            animate: !Settings.reducedMotion
                        }
                    }

                    Tile {
                        width: middle.cellWidth
                        height: v.compact ? historyColumn.implicitHeight + 40 + depth : Math.max(historyColumn.implicitHeight + 40 + depth, mediaCell.height)
                        radius: 24

                        Column {
                            id: historyColumn

                            x: 22
                            y: 22
                            width: parent.width - 44
                            spacing: 10

                            Text {
                                width: parent.width
                                text: "Notifikasi"
                                textFormat: Text.PlainText
                                font.family: Theme.font
                                font.pixelSize: 21
                                font.weight: Font.ExtraBold
                                color: Theme.ink
                            }

                            Text {
                                width: parent.width
                                text: "Isi pesan disembunyikan saat terkunci"
                                wrapMode: Text.Wrap
                                font.family: Theme.font
                                font.pixelSize: 14
                                color: Theme.muted
                            }

                            Item { width: 1; height: 4 }

                            Text {
                                objectName: "historyEmpty"
                                visible: LockHistory.entries.length === 0
                                width: parent.width
                                text: LockHistory.status
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                font.family: Theme.font
                                font.pixelSize: 15
                                color: Theme.muted
                            }

                            ListView {
                                objectName: "historyList"
                                width: parent.width
                                height: Math.min(count, v.compact ? 4 : 7) * 40
                                clip: true
                                spacing: 0
                                model: LockHistory.entries
                                boundsBehavior: Flickable.StopAtBounds

                                delegate: Item {
                                    required property var modelData

                                    width: ListView.view.width
                                    height: 40

                                    Text {
                                        text: modelData.appName || "Aplikasi"
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                        font.family: Theme.font
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                        color: Theme.ink

                                        anchors {
                                            left: parent.left
                                            right: stamp.left
                                            rightMargin: 16
                                            verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Text {
                                        id: stamp

                                        text: Qt.formatDateTime(new Date(modelData.timestamp), "dd/MM HH:mm")
                                        textFormat: Text.PlainText
                                        font.family: Theme.mono
                                        font.pixelSize: 13
                                        color: Theme.muted

                                        anchors {
                                            right: parent.right
                                            verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        width: parent.width
                                        height: 1
                                        color: "#DDE3E8"
                                    }
                                }
                            }
                        }
                    }
                }

                // ----- status strip (full width) -----
                Tile {
                    id: statusTile

                    readonly property var battery: UPower.displayDevice
                    readonly property bool hasBattery: !!battery && battery.isLaptopBattery
                    readonly property int pct: hasBattery ? Math.round(battery.percentage <= 1 ? battery.percentage * 100 : battery.percentage) : 0

                    width: parent.width
                    height: 66 + depth
                    radius: 22

                    Row {
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -2
                        spacing: 10
                        visible: statusTile.hasBattery

                        BatteryIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            pct: statusTile.pct
                            charging: !!statusTile.battery && statusTile.battery.state === UPowerDeviceState.Charging
                        }

                        Text {
                            text: statusTile.pct + "%"
                            font.family: Theme.font
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            color: Theme.ink
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 26
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -2
                        text: v.compact ? "Esc menghapus" : "Esc menghapus password"
                        textFormat: Text.PlainText
                        font.family: Theme.font
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Theme.muted
                    }
                }
            }
        }
    }
}
