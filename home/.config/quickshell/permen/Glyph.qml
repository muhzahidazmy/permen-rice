import QtQuick
// Small media/action glyphs drawn in ink: "prev", "next", "play", "pause", "check", "lyrics".
Canvas {
    id: c
    property string kind: "play"
    property color ink: Theme.ink
    width: 18; height: 18
    onKindChanged: requestPaint()
    onInkChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset(); g.fillStyle = ink; g.strokeStyle = ink;
        const tri = (x, dir) => { g.beginPath(); g.moveTo(x, 3); g.lineTo(x + 7 * dir, 9); g.lineTo(x, 15); g.closePath(); g.fill(); };
        if (kind === "play") { g.beginPath(); g.moveTo(5, 2); g.lineTo(16, 9); g.lineTo(5, 16); g.closePath(); g.fill(); }
        else if (kind === "pause") { g.fillRect(4, 3, 3.6, 12); g.fillRect(10.4, 3, 3.6, 12); }
        else if (kind === "next") { tri(2, 1); tri(9, 1); }
        else if (kind === "prev") { tri(16, -1); tri(9, -1); }
        else if (kind === "lyrics") {
            // Three text lines and a music note: "lyrics".
            g.lineWidth = 2.2; g.lineCap = "round";
            g.beginPath(); g.moveTo(2, 4); g.lineTo(10, 4); g.moveTo(2, 9); g.lineTo(8, 9); g.moveTo(2, 14); g.lineTo(7, 14); g.stroke();
            g.lineWidth = 1.8; g.beginPath(); g.moveTo(15.5, 13); g.lineTo(15.5, 3); g.lineTo(17.5, 5); g.stroke();
            g.beginPath(); g.ellipse(10.8, 11.4, 4.8, 3.6); g.fill();
        }
        else if (kind === "check") { g.lineWidth = 2.6; g.lineCap = "round"; g.lineJoin = "round"; g.beginPath(); g.moveTo(3, 9.5); g.lineTo(7.5, 14); g.lineTo(15, 4.5); g.stroke(); }
    }
}
