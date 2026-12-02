import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: bar
    required property var modelData
    screen: modelData
    property bool notchProbeEnabled: true
    readonly property string outputName: modelData.name
    readonly property bool vertical: Settings.barLocation === "left" || Settings.barLocation === "right"
    readonly property bool compact: Settings.barType === "compact"
    readonly property bool docked: Settings.barType === "docked"
    readonly property int edgeGap: docked ? 0 : Settings.barGap
    readonly property int thickness: vertical ? 72 : 56 + Theme.depth + (docked || compact ? 16 : 0)
    readonly property int reservedSpace: thickness + edgeGap

    // Keep three anchors even for compact mode: its visual content is centered,
    // while layer-shell always has one unambiguous edge to reserve.
    anchors {
        top: Settings.barLocation === "top" || bar.vertical
        bottom: Settings.barLocation === "bottom" || bar.vertical
        left: Settings.barLocation === "left" || !bar.vertical
        right: Settings.barLocation === "right" || !bar.vertical
    }
    implicitWidth: vertical ? reservedSpace : 0
    implicitHeight: vertical ? 0 : reservedSpace
    exclusiveZone: reservedSpace
    color: "transparent"
    WlrLayershell.namespace: "permen-bar"
    WlrLayershell.layer: WlrLayer.Top
    // Unused transparent space must not intercept desktop clicks.
    mask: Region {
        item: content.ribbon ? null : content
        Region { item: content.ribbon && content.visualItem ? content.visualItem.navigationItem : null }
        Region { item: content.ribbon && content.visualItem ? content.visualItem.systemItem : null }
        Region { item: content.ribbon && content.visualItem && content.visualItem.titleItem.visible ? content.visualItem.titleItem : null }
        Region { item: content.ribbon && content.visualItem && content.visualItem.captureItem.visible ? content.visualItem.captureItem : null }
        Region { item: content.ribbon && content.visualItem && content.visualItem.clockItem.visible ? content.visualItem.clockItem : null }
    }

    BarNotchProbe {
        id: notchProbe
        enabled: bar.notchProbeEnabled && bar.visible && !bar.vertical && !bar.compact && !bar.docked && Settings.barLocation === "top"
        outputName: bar.outputName
    }

    BarContent {
        id: content
        objectName: "permenBarContent"
        location: Settings.barLocation
        barType: Settings.barType
        width: bar.vertical ? bar.thickness : bar.compact ? Math.min(implicitWidth, bar.width - 2 * bar.edgeGap) : bar.width - 2 * bar.edgeGap
        height: !bar.vertical ? bar.thickness : bar.compact ? Math.min(implicitHeight, bar.height - 2 * bar.edgeGap) : bar.height - 2 * bar.edgeGap
        x: bar.vertical ? (Settings.barLocation === "left" ? bar.edgeGap : 0) : (bar.width - width) / 2
        y: !bar.vertical ? (Settings.barLocation === "top" ? bar.edgeGap : 0) : (bar.height - height) / 2
        workspaces: Niri.workspacesFor(bar.outputName)
        appName: Niri.focusedApp; appTitle: Niri.focusedTitle
        appIcon: Niri.focusedApp ? Quickshell.iconPath(Niri.focusedApp, "application-x-executable") : ""
        notchPresent: notchProbe.available
        notchWidth: notchProbe.notchWidth
        timeText: Qt.formatDateTime(Status.now, "HH:mm")
        wifiOn: Status.wifiOn; muted: Status.muted; volume: Status.volume
        hasBattery: Status.hasBattery; batteryPct: Status.batteryPct; charging: Status.charging
        recording: Capture.recording; captureBusy: Capture.busy; recordingSeconds: Capture.seconds
        trayComponent: Component { Tray { window: bar; vertical: bar.vertical; location: Settings.barLocation } }
        onLauncherRequested: Launcher.toggle()
        onControlRequested: Control.toggle()
        onWorkspaceRequested: index => Niri.focusWorkspace(index)
        onStopRequested: Capture.stop()
    }

    IpcHandler {
        target: "bar-" + bar.outputName
        function metrics(): string {
            return JSON.stringify({output:bar.outputName,location:Settings.barLocation,type:Settings.barType,
                gap:bar.edgeGap,savedGap:Settings.barGap,vertical:bar.vertical,reserved:bar.reservedSpace,
                exclusiveZone:bar.exclusiveZone,width:bar.width,height:bar.height,
                ribbon:content.ribbon,notchPresent:notchProbe.available,notchWidth:notchProbe.notchWidth,
                centerClearance:content.ribbon && content.visualItem ? content.visualItem.centerClearance : 0,
                content:{x:content.x,y:content.y,width:content.width,height:content.height},
                anchors:{top:bar.anchors.top,bottom:bar.anchors.bottom,left:bar.anchors.left,right:bar.anchors.right}});
        }
    }
}
