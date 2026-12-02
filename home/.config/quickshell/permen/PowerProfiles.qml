pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Confirmed locally: tuned-ppd implements this system D-Bus interface.
// No startup writes, guessed tuned profile mappings, or optimistic active state.
Singleton {
    id: power
    property bool available: false
    property string current: ""
    property var profiles: []
    property string error: ""
    property string pending: ""
    property bool timedOut: false
    readonly property bool busy: query.running || setter.running || pending !== ""
    readonly property string service: "org.freedesktop.UPower.PowerProfiles"
    readonly property string path: "/org/freedesktop/UPower/PowerProfiles"

    function label(profile) {
        return ({ "power-saver": "Hemat daya", "balanced": "Seimbang", "performance": "Performa" })[profile] || profile;
    }
    function refresh(clearError) {
        if (query.running || setter.running) return;
        timedOut = false;
        if (clearError !== false) error = "";
        query.running = true;
        watchdog.restart();
    }
    function select(profile) {
        if (!available || busy || profiles.indexOf(profile) < 0 || profile === current) return;
        error = "";
        pending = profile;
        timedOut = false;
        setter.command = ["busctl", "--system", "--timeout=5", "set-property", service, path, service, "ActiveProfile", "s", profile];
        setter.running = true;
        watchdog.restart();
    }
    Process {
        id: query
        command: ["busctl", "--system", "--timeout=5", "--json=short", "call", power.service, power.path, "org.freedesktop.DBus.Properties", "GetAll", "s", power.service]
        stdout: StdioCollector { id: result }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            watchdog.stop();
            if (power.timedOut) return;
            try {
                if (code !== 0 || status !== 0) throw new Error("backend");
                const data = JSON.parse(result.text).data[0];
                const supported = data.Profiles.data.map(p => p.Profile.data)
                    .filter(p => ["power-saver", "balanced", "performance"].indexOf(p) >= 0);
                if (!supported.length || supported.indexOf(data.ActiveProfile.data) < 0) throw new Error("profile");
                power.profiles = supported;
                power.current = data.ActiveProfile.data;
                power.available = true;
                if (power.pending && power.current !== power.pending)
                    power.error = "Profil belum berubah. Coba lagi atau periksa layanan daya.";
                else if (power.pending) power.error = "";
            } catch (_) {
                power.available = false;
                power.profiles = [];
                power.current = "";
                power.error = "Profil daya tidak tersedia. Periksa layanan tuned-ppd lalu coba lagi.";
            }
            power.pending = "";
        }
    }
    Process {
        id: setter
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: (code, status) => {
            watchdog.stop();
            if (power.timedOut) return;
            if (code !== 0 || status !== 0) {
                power.pending = "";
                power.error = "Profil gagal diubah. Periksa izin dan layanan daya, lalu coba lagi.";
            }
            power.refresh(false);
        }
    }
    Timer {
        id: watchdog
        interval: 8000
        onTriggered: {
            power.timedOut = true;
            query.running = false;
            setter.running = false;
            power.pending = "";
            power.available = false;
            power.error = "Layanan daya tidak merespons. Coba lagi.";
        }
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: power.refresh() }
}