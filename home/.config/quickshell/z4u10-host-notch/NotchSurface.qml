import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
PanelWindow {
    id:panel
    required property var shell
    required property var output
    property real unit:Math.min(1,Math.max(.85,(output ? output.width : 1100)/1100))
    // Match the Permen bar's top inset and 56px face, without reserving space twice.
    readonly property int topInset:20
    property alias visualItem:frame
    property alias notch:island
    screen:output
    visible:true
    anchors {top:true;left:true}
    // The Wayland buffer stays fixed while the visual item morphs inside it.
    implicitWidth:Math.max(1,Math.min((output ? output.width : 1100)-32,462*unit))
    implicitHeight:Math.max(1,Math.min((output ? output.height : 720)-topInset-16,554*unit))
    margins.top:topInset
    margins.left:Math.floor(((output ? output.width : 1100)-implicitWidth)/2)
    exclusionMode:ExclusionMode.Ignore;color:"transparent"
    WlrLayershell.namespace:"z4u10-notch"
    WlrLayershell.layer:panel.shell.nativeDialogOpen ? WlrLayer.Bottom : WlrLayer.Overlay
    WlrLayershell.keyboardFocus:island.keyboardRequested && !panel.shell.nativeDialogOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    contentItem.focus:island.keyboardRequested
    contentItem.Keys.onEscapePressed:panel.shell.closeNotch()
    mask:Region {item:frame; Region {item:bubble}}
    Item {
        id:frame
        x:(panel.width-width)/2;y:0
        width:Math.min(panel.implicitWidth,island.desiredWidth)
        height:Math.min(panel.implicitHeight,island.implicitHeight)
        Behavior on width {NumberAnimation {duration:island.expanded ? 260 : 190;easing.type:Easing.OutCubic}}
        Behavior on height {NumberAnimation {duration:island.expanded ? 260 : 190;easing.type:Easing.OutCubic}}
        DynamicIsland {id:island;anchors.fill:parent;shell:panel.shell;unit:panel.unit;availableHeight:panel.implicitHeight;screenName:panel.output ? panel.output.name : ""}
    }
    // Split island: the second live activity waits beside the collapsed notch; a click brings it forward.
    Rectangle {
        id:bubble
        readonly property bool shown:!island.expanded && !island.compactLyrics && island.secondKind !== ""
        readonly property real size:island.headerHeight
        width:shown ? size : 0; height:width; radius:width/2
        x:frame.x+frame.width+8*panel.unit+(size-width)/2; y:(size-height)/2
        color:"#0E1620"; border.width:0
        opacity:shown ? 1 : 0
        Behavior on width {NumberAnimation {duration:220;easing.type:Easing.OutBack}}
        Behavior on opacity {NumberAnimation {duration:160}}
        Accessible.role:Accessible.Button; Accessible.name:"Show "+island.secondKind
        Icon {anchors.centerIn:parent;width:parent.width*.42;height:width;name:island.kindIcon(island.secondKind);tone:"light";rotation:island.secondKind === "network" && !island.netEvent ? 180 : 0}
        MouseArea {anchors.fill:parent;enabled:bubble.shown;cursorShape:Qt.PointingHandCursor;onClicked:{island.focusKind=island.secondKind;island.expanded=true;island.keyboardRequested=true;}}
    }
    IpcHandler {target:"notch-"+(panel.output ? panel.output.name : "pending")
        function metrics(): string {return JSON.stringify({expanded:island.expanded,pinned:island.keyboardRequested,page:island.page,kind:island.kind,compactLyrics:island.compactLyrics,lyricsStatus:panel.shell.lyrics.state.status,lineIndex:panel.shell.lyrics.lineIndex,offset:panel.shell.lyrics.offset,topInset:panel.topInset,headerHeight:island.headerHeight,surfaceWidth:panel.width,surfaceHeight:panel.height,width:frame.width,height:frame.height,bodyOpacity:island.bodyOpacity,volume:panel.shell.status.volume,brightness:panel.shell.status.brightness});}
    }
}
