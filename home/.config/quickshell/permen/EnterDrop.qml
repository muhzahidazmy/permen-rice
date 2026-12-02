import QtQuick

// One-shot entrance: the target drops in from above with a bounce after `delay` ms.
// The target needs `dropY` (Tile has it) and starts hidden via `opacity: 0` set here.
SequentialAnimation {
    id: a
    property var target
    property int delay: 0
    property bool auto: true
    running: auto
    property real from: -26
    ScriptAction { script: { a.target.opacity = 0; a.target.dropY = a.from; } }
    PauseAnimation { duration: a.delay }
    ParallelAnimation {
        NumberAnimation { target: a.target; property: "opacity"; to: 1; duration: 180; easing.type: Easing.OutQuad }
        NumberAnimation { target: a.target; property: "dropY"; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
    }
}
