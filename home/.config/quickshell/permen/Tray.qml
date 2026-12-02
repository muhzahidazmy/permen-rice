import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick

// System tray icons (StatusNotifierItem). Left click activates, right click opens the app menu.
Grid {
    id: tray
    required property var window
    property bool vertical: false
    property string location: "top"
    columns: vertical ? 1 : Math.max(1, SystemTray.items.values.length)
    spacing: 10
    Repeater {
        model: SystemTray.items.values
        Item {
            id: slot
            required property var modelData
            width: 26; height: 26
            // Light icons (e.g. a white logo) vanish on the cream pill: measure the icon's
            // brightness once it loads and give light ones an ink chip behind them.
            property bool light: false
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: Theme.ink
                visible: slot.light
            }
            IconImage {
                id: icon
                anchors.centerIn: parent
                implicitSize: slot.light ? 18 : 22
                source: slot.modelData.icon
                asynchronous: true
                onSourceChanged: probe.restart()
                Component.onCompleted: probe.restart()
            }
            Connections { target: slot.modelData; function onIconChanged() { probe.restart(); } }
            Timer {
                id: probe
                interval: 500
                onTriggered: {
                    // Canvas loads the same image-provider URL the IconImage shows.
                    if (sampler.url) sampler.unloadImage(sampler.url);
                    sampler.url = String(slot.modelData.icon || "");
                    if (sampler.url) { sampler.loadImage(sampler.url); if (sampler.isImageLoaded(sampler.url)) sampler.requestPaint(); }
                }
            }
            Canvas {
                id: sampler
                property string url: ""
                width: 24; height: 24
                opacity: 0
                onImageLoaded: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    if (!url || !isImageLoaded(url)) return;
                    ctx.drawImage(url, 0, 0, width, height);
                    const d = ctx.getImageData(0, 0, width, height).data;
                    let sum = 0, n = 0;
                    for (let i = 0; i < d.length; i += 4) {
                        if (d[i + 3] < 90) continue;
                        sum += (0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]) / 255;
                        n++;
                    }
                    slot.light = n > 6 && sum / n > 0.72;
                    unloadImage(url);
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    const it = slot.modelData;
                    if (mouse.button === Qt.RightButton || (mouse.button === Qt.LeftButton && it.onlyMenu)) {
                        if (it.hasMenu) {
                            const p = slot.mapToItem(null,
                                tray.location === "left" ? slot.width + 12 : tray.location === "right" ? -12 : 0,
                                tray.location === "bottom" ? -12 : tray.vertical ? 0 : slot.height + 12);
                            it.display(tray.window, p.x, p.y);
                        }
                    } else if (mouse.button === Qt.MiddleButton) {
                        it.secondaryActivate();
                    } else {
                        it.activate();
                    }
                }
                onWheel: wheel => slot.modelData.scroll(wheel.angleDelta.y / 120, false)
            }
        }
    }
}
