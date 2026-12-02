pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Read-only appearance at lock startup. No desktop service dependencies and no
// writes: a damaged settings file must never prevent authentication.
Singleton {
    id: appearance
    property color accent: "#D4FF3F"
    property int gap: 20
    property bool reducedMotion: false
    property bool lyrics: true
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/permen/settings.json"
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (["#D4FF3F","#8FB3D1","#8FF0E0","#FFD15C"].includes(data.accent)) appearance.accent = data.accent;
                if (Number.isInteger(data.gap) && data.gap >= 12 && data.gap <= 36) appearance.gap = data.gap;
                appearance.reducedMotion = data.reducedMotion === true;
                appearance.lyrics = data.lyrics !== false;
            } catch (error) { /* Safe defaults; lock/PAM stay independent. */ }
        }
    }
}