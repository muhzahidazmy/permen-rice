pragma Singleton
import Quickshell
import QtQuick

Singleton {
    // Bengkel palette: steel-blue backdrop, bone tiles, navy ink, neon accent.
    readonly property color lav: "#2E4A62"        // backdrop (name kept for compatibility)
    readonly property color ink: "#0E1620"
    readonly property color ink2: "#1B2B3A"
    readonly property color steel: "#8FB3D1"      // light accent on dark surfaces
    readonly property color soft: "#D7E0E8"       // pressed/hover highlight on tiles
    readonly property color onBg: "#EEF0EC"       // text placed directly on the backdrop
    readonly property color onBgMuted: "#B9C7D3"
    readonly property color acid: Settings.accent
    readonly property color orange: "#FF7A2D"
    readonly property color cream: "#EEF0EC"
    readonly property color muted: "#4D5B68"
    readonly property color mutedOnInk: "#9FB2C4"
    readonly property string font: "Gabarito"
    readonly property string mono: "JetBrains Mono"
    readonly property real stroke: 2.5
    readonly property int depth: 6
    readonly property int gap: Settings.gap
}
