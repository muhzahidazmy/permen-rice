import QtQuick
Canvas {
    id: c
    property bool muted: false
    property color ink: Theme.ink
    width: 20; height: 16
    onMutedChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        g.fillStyle = ink; g.strokeStyle = ink; g.lineWidth = 2; g.lineCap = "round";
        g.beginPath(); g.moveTo(2, 6); g.lineTo(5.5, 6); g.lineTo(10, 2); g.lineTo(10, 14); g.lineTo(5.5, 10); g.lineTo(2, 10); g.closePath(); g.fill();
        if (muted) {
            g.beginPath(); g.moveTo(13, 5); g.lineTo(18, 11); g.moveTo(18, 5); g.lineTo(13, 11); g.stroke();
        } else {
            g.beginPath(); g.arc(11, 8, 4, -Math.PI / 3, Math.PI / 3); g.stroke();
            g.beginPath(); g.arc(11, 8, 7.5, -Math.PI / 3, Math.PI / 3); g.stroke();
        }
    }
}
