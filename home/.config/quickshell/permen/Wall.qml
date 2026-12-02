import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

// Background, never an overlay: app windows always cover the widgets.
PanelWindow {
    id: wall
    required property var modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Theme.lav
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "permen-wall"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property real unit: Math.min(width / 1920, height / 1080)
    readonly property bool desktopVisible: {
        const active = Niri.workspacesFor(screen.name).find(w => w.is_active);
        return active !== undefined && active.active_window_id === null;
    }
    readonly property bool widgetsShown: Settings.widgetsShown
    readonly property bool sampling: desktopVisible && widgetsShown
    property bool registered: false
    onSamplingChanged: {
        if (registered) DesktopStats.readers += sampling ? 1 : -1;
    }
    Component.onCompleted: {
        registered = true;
        if (sampling) DesktopStats.readers++;
    }
    Component.onDestruction: if (registered && sampling) DesktopStats.readers--

    function openNotch(page) {
        Quickshell.execDetached(["qs", "-c", "z4u10-host-notch", "ipc", "call", "hostNotch", "open", page]);
    }

    Image {
        anchors.fill: parent
        source: "assets/permen-fold.png"
        cache: false
        fillMode: Image.PreserveAspectFit
        smooth: true
        sourceSize.width: wall.width
        sourceSize.height: wall.height
    }
    Item {
        id: stage
        width: 1920; height: 1080
        x: (wall.width - width * wall.unit) / 2
        y: (wall.height - height * wall.unit) / 2
        scale: wall.unit; transformOrigin: Item.TopLeft
        visible: wall.widgetsShown

        DesktopClock { x: 94; y: 168; visible:Settings.clock; scale:Settings.widgetScale;transformOrigin:Item.TopLeft; animate: wall.sampling && !Settings.reducedMotion; onCalendarRequested: wall.openNotch("calendar") }
        DesktopCalendar { id:calendar; x: 1818-width*Settings.widgetScale; y: 150; visible:Settings.calendar;scale:Settings.widgetScale;transformOrigin:Item.TopLeft; onOpenRequested: wall.openNotch("calendar") }
        DesktopSystem { id:system; x: 1818-width*Settings.widgetScale; y: calendar.y+calendar.height*Settings.widgetScale+34; visible:Settings.system;scale:Settings.widgetScale;transformOrigin:Item.TopLeft; onOpenRequested: wall.openNotch("system") }
        DesktopFocus { x: 1818-width*Settings.widgetScale; y: system.y+system.height*Settings.widgetScale+34; visible:Settings.focus;scale:Settings.widgetScale;transformOrigin:Item.TopLeft; onOpenRequested: wall.openNotch("focus") }
        // Lyrics keep following the notch even when a window sits on this workspace:
        // reading the feed is cheap, and a frozen line looks broken when the card is visible.
        DesktopMusic { x: 100; y: 470; visible:Settings.music;scale:Settings.widgetScale;transformOrigin:Item.TopLeft; active: wall.widgetsShown && Settings.music; animate: wall.widgetsShown && !Settings.reducedMotion; onOpenRequested: wall.openNotch("activity") }
    }

    IdleInhibitor { window: wall; enabled: Idle.caffeine }

    IpcHandler {
        target: "wall-" + wall.screen.name
        function toggle(): void { Settings.widgetsShown = !Settings.widgetsShown; }
        function metrics(): string {
            return JSON.stringify({width: wall.width, height: wall.height, unit: wall.unit,
                desktopVisible: wall.desktopVisible, widgetsShown: wall.widgetsShown,
                sampling: wall.sampling, statsReady: DesktopStats.ready, cpu: DesktopStats.cpu,
                memory: DesktopStats.memory, statsError: DesktopStats.error,
                lyrics: {status: DesktopLyricsState.status, readers: DesktopLyricsState.readers,
                    polling: DesktopLyricsState.polling, inFlight: DesktopLyricsState.inFlight,
                    trackKey: DesktopLyricsState.state.trackKey, lineIndex: DesktopLyricsState.state.lineIndex,
                    offset: DesktopLyricsState.state.offset, synced: DesktopLyricsState.state.synced}});
        }
    }
}
