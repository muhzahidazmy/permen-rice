import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton

// Read only the desktop's explicit metadata allowlist. Never open its archive,
// import Notifs, acquire a notification bus name, or fall back to message text.
Singleton {
    id: history

    property var entries: []
    property string status: "Memuat riwayat…"

    function unavailable() {
        entries = [];
        status = "Riwayat tidak tersedia";
    }

    function accept(payload) {
        try {
            const data = JSON.parse(payload);
            if (data.version !== 1 || data.ok !== true || data.loaded !== true || typeof data.enabled !== "boolean" || !Array.isArray(data.entries)) {
                unavailable();
                return ;
            }
            const now = Date.now();
            entries = data.enabled ? data.entries.filter((row) => {
                return row && typeof row.appName === "string" && Number.isFinite(row.timestamp) && row.timestamp <= now && row.timestamp >= now - 30 * 8.64e+07;
            }).map((row) => {
                return ({
                    "appName": row.appName.slice(0, 128),
                    "timestamp": row.timestamp
                });
            }).sort((a, b) => {
                return b.timestamp - a.timestamp;
            }).slice(0, 30) : [];
            status = data.enabled ? "Belum ada notifikasi" : "Riwayat dinonaktifkan";
        } catch (error) {
            unavailable();
        }
    }

    Process {
        id: request

        command: ["qs", "ipc", "-c", "permen", "call", "notifs", "lockSnapshot"]
        running: true
        onStarted: deadline.restart()
        onExited: (code) => {
            deadline.stop();
            if (code !== 0)
                history.unavailable();

        }

        stdout: StdioCollector {
            onStreamFinished: history.accept(text)
        }

        stderr: StdioCollector {
        }

    }

    Timer {
        id: deadline

        interval: 2000
        onTriggered: {
            request.running = false;
            history.unavailable();
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            if (!request.running) {
                request.running = true;
            }
        }
    }

}
