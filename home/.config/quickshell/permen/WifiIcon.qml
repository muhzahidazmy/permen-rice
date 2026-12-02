import QtQuick
Canvas {
    id: c
    property bool on: true
    width: 20; height: 16
    onOnChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        g.strokeStyle = on ? Theme.ink : Theme.muted;
        g.lineWidth = 2.2; g.lineCap = "round";
        const cx = 10, cy = 15;
        [12, 8, 4].forEach(r => { g.beginPath(); g.arc(cx, cy, r, Math.PI * 1.22, Math.PI * 1.78); g.stroke(); });
        g.fillStyle = on ? Theme.ink : Theme.muted;
        g.beginPath(); g.arc(cx, cy - 0.5, 1.6, 0, Math.PI * 2); g.fill();
        if (!on) { g.beginPath(); g.moveTo(2, 2); g.lineTo(18, 15); g.stroke(); }
    }
}
