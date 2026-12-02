import QtQuick

// Fixed timeline: delegates retain identity while the whole verse reel moves.
// Timestamped lines only; no invented word-level timing or manual scrolling.
Item {
    id: reel
    property var lines: []
    property int currentIndex: -1
    property bool animated: true
    property bool reducedMotion: false
    property bool compact: false
    property real rowHeight: compact ? 22 : 64
    property real textSize: compact ? 13 : 21
    property color activeColor: "#0E1620"
    property color inactiveColor: "#4D5B68"
    property string fontFamily: "Gabarito"
    // Click a timed line to jump the player there (disabled in the compact pill).
    property bool clickable: !compact
    signal lineClicked(int index, real time)
    readonly property real targetY: (height - rowHeight) / 2 - Math.max(-1, currentIndex) * rowHeight
    property bool settled: false
    readonly property bool moving: shift.running
    implicitHeight: compact ? 22 : 192
    clip: true
    Component.onCompleted: Qt.callLater(function() { reel.settled = true; })
    onLinesChanged: { settled = false; Qt.callLater(function() { reel.settled = true; }); }

    Item {
        id: verse
        width: parent.width
        y: reel.targetY
        Behavior on y {
            enabled: reel.settled && reel.animated && !reel.reducedMotion
            NumberAnimation { id: shift; duration: 380; easing.type: Easing.OutCubic }
        }
        Repeater {
            model: reel.lines
            delegate: Loader {
                id: row
                required property int index
                required property var modelData
                readonly property bool current: index === reel.currentIndex
                y: index * reel.rowHeight
                width: verse.width; height: reel.rowHeight
                // Only seven nearby text nodes exist, even for very long tracks.
                active: Math.abs(index - reel.currentIndex) <= 3
                MouseArea {
                    anchors.fill: parent
                    enabled: reel.clickable && row.active
                    cursorShape: Qt.PointingHandCursor
                    onClicked: reel.lineClicked(row.index, Number(row.modelData.time) || 0)
                }
                sourceComponent: Text {
                    width: row.width; height: row.height
                    text: row.modelData.text || "♪"
                    textFormat: Text.PlainText
                    color: row.current ? reel.activeColor : reel.inactiveColor
                    font.family: reel.fontFamily; font.pixelSize: reel.textSize
                    font.weight: Font.DemiBold
                    wrapMode: reel.compact ? Text.NoWrap : Text.Wrap
                    maximumLineCount: reel.compact ? 1 : 2
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    Behavior on color { ColorAnimation { duration: reel.animated ? 280 : 0 } }
                }
            }
        }
    }
    Text {
        anchors.centerIn: parent; width: parent.width
        visible: reel.currentIndex < 0
        text: "Menunggu vokal…"; color: reel.inactiveColor
        font.family: reel.fontFamily; font.pixelSize: reel.textSize
        elide: Text.ElideRight
    }
}