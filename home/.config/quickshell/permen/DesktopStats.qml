pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: stats
    property int readers: 0
    property var previous: null
    property int cpu: 0
    property int memory: 0
    property real memoryUsed: 0
    property real memoryTotal: 0
    property int uptime: 0
    property bool ready: false
    property string error: ""
    property var history: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    function refresh() { if (!query.running) query.running = true; }
    onReadersChanged: if (readers > 0) refresh()
    Process {
        id: query
        command: ["python3", Quickshell.shellDir + "/scripts/desktop-stats.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const next = JSON.parse(text);
                    if (next.error) { stats.error = next.error; return; }
                    if (stats.previous && next.total > stats.previous.total) {
                        const elapsed = next.total - stats.previous.total;
                        stats.cpu = Math.round(Math.max(0, Math.min(100, 100 * (1 - (next.idle - stats.previous.idle) / elapsed))));
                    }
                    stats.previous = next;
                    stats.memory = next.memoryPercent;
                    stats.memoryUsed = next.memoryUsed;
                    stats.memoryTotal = next.memoryTotal;
                    stats.uptime = next.uptime;
                    stats.history = stats.history.slice(1).concat([stats.cpu]);
                    stats.ready = true;
                    stats.error = "";
                } catch (error) { stats.error = "Statistik belum tersedia"; }
            }
        }
    }
    Timer { interval: 3000; running: stats.readers > 0; repeat: true; onTriggered: stats.refresh() }
}