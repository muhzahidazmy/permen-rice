pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import QtQuick

// Idle policy: lock at 5 min, screens off at 5.5 min, suspend at 15 min on battery only
// (on AC the machine stays awake so long scans keep running). Apps that inhibit idle
// (video players, browsers in fullscreen video) and the Kafein toggle pause all of this.
Singleton {
    id: idle
    property bool caffeine: false
    readonly property int lockAfter: 300
    readonly property int screenOffAfter: 330
    readonly property int suspendAfter: 900

    Process { id: run }
    function sh(cmd) { run.command = ["sh", "-c", cmd]; run.running = true; }
    function lockNow() { sh("$HOME/.config/quickshell/permen/scripts/lock.sh"); }

    IdleMonitor {
        enabled: !idle.caffeine
        respectInhibitors: true
        timeout: idle.lockAfter
        onIsIdleChanged: if (isIdle) idle.lockNow()
    }
    IdleMonitor {
        enabled: !idle.caffeine
        respectInhibitors: true
        timeout: idle.screenOffAfter
        onIsIdleChanged: if (isIdle) idle.sh("niri msg action power-off-monitors")
    }
    IdleMonitor {
        enabled: !idle.caffeine
        respectInhibitors: true
        timeout: idle.suspendAfter
        onIsIdleChanged: if (isIdle && UPower.onBattery) idle.sh("systemctl suspend")
    }
}
