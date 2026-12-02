import QtQuick

Canvas {
    id: glyph
    property string kind: "control"
    width: 20; height: 20
    onKindChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset(); g.strokeStyle = Theme.ink; g.lineWidth = 1.8; g.lineCap = "round"; g.lineJoin = "round";
        if (kind === "control") {
            for (const pair of [[4,7],[10,13],[16,5]]) {
                const x=pair[0], y=pair[1];
                g.beginPath();g.moveTo(x,2);g.lineTo(x,y-3);g.moveTo(x,y+3);g.lineTo(x,18);g.stroke();
                g.strokeRect(x-2,y-3,4,6);
            }
        } else {
            g.beginPath();g.moveTo(8,5);g.lineTo(13,10);g.lineTo(8,15);g.stroke();
        }
    }
}
