import QtQuick
import QtQuick.Layouts

Tile {
    id: calendar
    signal openRequested()
    width: 310; height: 300 + depth
    face: Theme.cream; radius: 26
    readonly property int monthStart: (new Date(Status.now.getFullYear(), Status.now.getMonth(), 1).getDay() + 6) % 7
    readonly property int monthDays: new Date(Status.now.getFullYear(), Status.now.getMonth() + 1, 0).getDate()

    Text {
        x: 22; y: 18; width: parent.width - 44
        text: Qt.locale("id_ID").toString(Status.now, "MMMM yyyy")
        font.family: Theme.font; font.pixelSize: 23; font.weight: Font.ExtraBold; color: Theme.ink
    }
    GridLayout {
        x: 20; y: 66; width: parent.width - 40; height: 212
        columns: 7; rowSpacing: 3; columnSpacing: 3
        Repeater {
            model: ["S", "S", "R", "K", "J", "S", "M"]
            Text {
                required property string modelData
                text: modelData; Layout.fillWidth: true; Layout.preferredHeight: 24
                horizontalAlignment: Text.AlignHCenter; color: Theme.muted
                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
            }
        }
        Repeater {
            model: 42
            Rectangle {
                required property int index
                readonly property int day: index - calendar.monthStart + 1
                readonly property bool current: day === Status.now.getDate()
                Layout.fillWidth: true; Layout.fillHeight: true; radius: 10
                color: current ? Theme.acid : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: parent.day > 0 && parent.day <= calendar.monthDays ? parent.day : ""
                    color: Theme.ink; font.family: Theme.font; font.pixelSize: 15
                    font.weight: parent.current ? Font.ExtraBold : Font.Medium
                }
            }
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: calendar.openRequested() }
}