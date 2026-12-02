import QtQuick

// Tactile enter/exit: pops in with a small overshoot, leaves quickly.
// Use `needed` to keep the owning window mapped while the exit plays.
Item {
    id: p
    property bool shown: false
    property real fromScale: 0.92
    property real fromY: 14
    property real fromX: 0
    property int inMs: Settings.reducedMotion ? 0 : 240
    property int outMs: Settings.reducedMotion ? 0 : 140
    readonly property bool needed: shown || opacity > 0.001

    opacity: shown ? 1 : 0
    scale: shown ? 1 : fromScale
    transform: Translate {
        y: p.shown ? 0 : p.fromY
        x: p.shown ? 0 : p.fromX
        Behavior on y { NumberAnimation { duration: p.shown ? p.inMs : p.outMs; easing.type: p.shown ? Easing.OutBack : Easing.InQuad; easing.overshoot: 1.6 } }
        Behavior on x { NumberAnimation { duration: p.shown ? p.inMs : p.outMs; easing.type: p.shown ? Easing.OutBack : Easing.InQuad; easing.overshoot: 1.6 } }
    }
    Behavior on opacity { NumberAnimation { duration: p.shown ? Math.round(p.inMs * 0.55) : p.outMs; easing.type: p.shown ? Easing.OutQuad : Easing.InQuad } }
    Behavior on scale { NumberAnimation { duration: p.shown ? p.inMs : p.outMs; easing.type: p.shown ? Easing.OutBack : Easing.InQuad; easing.overshoot: 1.7 } }

    // Horizontal shake for errors (wrong password).
    function shake() { shakeAnim.restart(); }
    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: p; property: "x"; to: -10; duration: 45; easing.type: Easing.OutQuad }
        NumberAnimation { target: p; property: "x"; to: 9; duration: 70; easing.type: Easing.InOutQuad }
        NumberAnimation { target: p; property: "x"; to: -6; duration: 60; easing.type: Easing.InOutQuad }
        NumberAnimation { target: p; property: "x"; to: 3; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: p; property: "x"; to: 0; duration: 45; easing.type: Easing.OutQuad }
    }
}
