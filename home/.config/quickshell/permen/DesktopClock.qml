import QtQuick

Item {
    id: clock
    property bool animate: true
    signal calendarRequested()
    width: 510; height: 280
    Text {
        id: digits
        y: -26
        text: Qt.formatDateTime(Status.now, "HH:mm")
        color: Theme.onBg
        font.family: Theme.font; font.pixelSize: 152; font.weight: Font.Black
        font.letterSpacing: -6
        onTextChanged: if (clock.animate) minuteTick.restart()
        SequentialAnimation {
            id: minuteTick
            NumberAnimation { target: digits; property: "scale"; to: 0.98; duration: 100; easing.type: Easing.OutQuad }
            NumberAnimation { target: digits; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack }
        }
    }
    Tile {
        id: date
        x: 6; y: 138; width: label.implicitWidth + 40; height: 48 + depth
        face: Theme.orange; radius: 16; rotation: -3; sunk: pointer.pressed
        Text {
            id: label; anchors.centerIn: parent
            text: Qt.locale("id_ID").toString(Status.now, "dddd, d MMMM")
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.Bold
        }
        MouseArea { id: pointer; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: clock.calendarRequested() }
    }
    Text {
        x: 8; y: 216
        text: "Pelan sedikit. Nikmati harinya."
        color: Theme.onBg; font.family: Theme.font; font.pixelSize: 20
    }
}