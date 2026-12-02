pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick

// System status used by the bar, OSD and wallpaper.
Singleton {
    id: st

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volume: sink && sink.audio ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.isLaptopBattery
    readonly property int batteryPct: {
        if (!battery) return 0;
        const p = battery.percentage;
        return Math.round(p <= 1 ? p * 100 : p);
    }
    readonly property bool charging: battery && battery.state === UPowerDeviceState.Charging

    property bool wifiOn: false
    property bool online: false
    property bool wifiRadio: true
    property bool nightLight: false
    function setNightLight(on) {
        nightLight = on;
        nlCmd.command = ["systemctl", "--user", on ? "start" : "stop", "permen-nightlight.service"];
        nlCmd.running = true;
    }
    Process { id: nlCmd }
    Process {
        id: nlGet
        command: ["systemctl", "--user", "is-active", "permen-nightlight.service"]
        stdout: SplitParser { onRead: line => st.nightLight = line.trim() === "active" }
    }
    property int brightness: 0

    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool micMuted: source && source.audio ? source.audio.muted : false

    function setVolume(pct) {
        if (sink && sink.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, pct / 100)); }
    }
    function toggleMute() { if (sink && sink.audio) sink.audio.muted = !sink.audio.muted; }
    function toggleMic() { if (source && source.audio) source.audio.muted = !source.audio.muted; }
    function setWifi(on) {
        wifiCmd.command = ["nmcli", "radio", "wifi", on ? "on" : "off"];
        wifiCmd.running = true;
        wifiRadio = on;
    }
    function setBrightness(pct) {
        brightness = pct;
        briSet.command = ["sh", "-c", "$HOME/.config/quickshell/permen/scripts/brightness.sh set " + Math.round(pct)];
        briSet.running = true;
    }
    function refreshBrightness() { briGet.running = true; }

    Process { id: wifiCmd; onExited: net.running = true }
    Process { id: briSet }
    Process {
        id: briGet
        command: ["sh", "-c", "d=$(ls /sys/class/backlight | head -n1); [ -n \"$d\" ] && echo $(( $(cat /sys/class/backlight/$d/brightness) * 100 / $(cat /sys/class/backlight/$d/max_brightness) ))"]
        stdout: SplitParser { onRead: line => { const v = parseInt(line); if (!isNaN(v)) st.brightness = v; } }
    }
    Process {
        id: radio
        command: ["nmcli", "radio", "wifi"]
        stdout: SplitParser { onRead: line => st.wifiRadio = line.trim() === "enabled" }
    }

    // Low battery warnings at 15% and 5% while discharging.
    property int lowWarned: 100
    Process { id: warn }
    onBatteryPctChanged: {
        if (!hasBattery) return;
        if (charging || !UPower.onBattery) { lowWarned = 100; return; }
        const levels = [[5, "critical", "Baterai hampir habis", "Sisa " + batteryPct + "%. Colokkan charger sekarang."],
                        [15, "normal", "Baterai lemah", "Sisa " + batteryPct + "%."]];
        for (const l of levels) {
            if (batteryPct <= l[0] && lowWarned > l[0]) {
                lowWarned = l[0];
                warn.command = ["notify-send", "-u", l[1], "-a", "Permen", l[2], l[3]];
                warn.running = true;
                break;
            }
        }
    }

    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource] }

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property date now: clock.date

    Process {
        id: net
        command: ["nmcli", "-t", "-f", "TYPE,STATE", "device"]
        property string buf: ""
        stdout: SplitParser {
            onRead: line => net.buf += line + "\n"
        }
        onExited: {
            const lines = buf.split("\n");
            st.wifiOn = lines.some(l => l.startsWith("wifi:connected"));
            st.online = lines.some(l => l.endsWith(":connected"));
            buf = "";
        }
    }
    Timer {
        interval: 8000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: { net.running = true; radio.running = true; nlGet.running = true; }
    }
}
