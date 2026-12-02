//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris

ShellRoot {
    id:root
    property alias notch:notchService
    NotchService { id:notchService }
    property string notchPage:"activity"
    property bool notchDragging:false
    signal notchPinRequested()
    signal notchCloseRequested()
    function pinNotch() { notchPinRequested(); }
    function closeNotch() { notchCloseRequested(); }
    property var osd:({})
    property var previousStatus:null
    function showOsd(icon,title,value) { osd={icon:icon,title:title,value:value};osdTimer.restart(); }
    Timer { id:osdTimer; interval:3000; onTriggered:root.osd=({}) }
    onStatusChanged: {
        if(previousStatus) {
            if(status.volume != null && previousStatus.volume != null && (status.volume !== previousStatus.volume || status.audio !== previousStatus.audio)) showOsd("audio",status.audio === "Senyap" ? "Muted" : "Volume",status.volume);
            else if(status.brightness != null && previousStatus.brightness != null && status.brightness !== previousStatus.brightness) showOsd("sun","Brightness",status.brightness);
            else if(status.batteryState && previousStatus.batteryState && status.batteryState !== previousStatus.batteryState) showOsd("battery",status.batteryState,status.batteryPercent);
        }
        previousStatus=status;
    }
    property int lyricsReaders:0
    property alias lyrics:lyricsService
    // Fetch once per track, not per hover or per desktop widget.
    property bool automaticLyrics:true
    LyricsService { id:lyricsService; player:root.player; enabled:root.automaticLyrics || root.lyricsReaders>0 }
    property bool notchRequested:false
    readonly property var activity:activityService.state || ({kind:"idle"})
    readonly property var privacy:activityService.privacy || []
    readonly property var net:activityService
    // Smart focus: a running focus timer quiets DMS notification popups until it ends.
    readonly property bool focusing:!!(notch.state.timer && notch.state.timer.running) && notch.remaining > 0
    // Share mode: the notch hides private details while any app captures the screen; DMS's own notificationDndWhileScreenSharing holds the popups.
    readonly property bool sharing:privacy.some(use => use.sensor === "screen")
    readonly property bool quiet:focusing || sharing
    property bool focusQuieted:false
    property var focusSummary:null
    Timer {id:focusSummaryTimer;interval:8000;onTriggered:root.focusSummary=null}
    // Only take over Do Not Disturb when the user has not already turned it on.
    Process {id:dndCheck;command:["z4u10-host-action","dnd-get"]
        stdout:StdioCollector {onStreamFinished:if(root.focusing && text.trim() === "false") {root.focusQuieted=true;Quickshell.execDetached(["z4u10-host-action","dnd-on",String(Math.round(root.notch.state.timer.deadline*1000))]);}}
    }
    onFocusingChanged: {
        if(focusing) dndCheck.running=true;
        else if(focusQuieted) {
            focusQuieted=false;
            Quickshell.execDetached(["z4u10-host-action","dnd-off"]);
            focusSummary={title:"Focus done",detail:"Notifications were held · review them now"};focusSummaryTimer.restart();
        }
    }
    ActivityService {id:activityService}
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null
    function launchApp(app,command) { closeNotch();Quickshell.execDetached(["z4u10-host-action","terminal"]); }
    property alias live:liveStatus
    LiveStatus {id:liveStatus;onRefreshRequested:statusRefresh.restart()}
    Timer {id:statusRefresh;interval:100;onTriggered:if(statusQuery.running)restart();else statusQuery.running=true}
    readonly property var status:Object.assign({},sampledStatus,liveStatus.overrides)
    property var sampledStatus:({live:false})
    property date now:clock.date
    property string overlay:""
    property string activeScreen:""
    property bool nativeDialogOpen:false
    property bool dnd:false
    property var history:[]
    property var toast:null
    function openSettings(section) { closeNotch();Quickshell.execDetached(["z4u10-host-action","settings",section]); }
    function show(name,screenName) { activeScreen=screenName || activeScreen;closeNotch();Quickshell.execDetached(["z4u10-host-action",name === "notifications" ? "notifications" : name === "control" ? "control" : "settings"]); }
    SystemClock { id:clock; precision:SystemClock.Minutes }
    Process { id:statusQuery; command:["z4u10-status"]; running:true
        stdout:StdioCollector { onStreamFinished: { try {root.sampledStatus=JSON.parse(text);}catch(e){} } }
    }

    Timer { interval:10000; running:true; repeat:true; onTriggered:if(!statusQuery.running)statusQuery.running=true }
    IpcHandler {target:"lyrics"
        function snapshot(): string {return root.lyrics.snapshot();}
        function adjust(delta: real): void {root.lyrics.adjust(delta);}
        function reset(): void {root.lyrics.reset();}
        function retry(): void {root.lyrics.retry();}
        function enabled(enable: bool): void {root.automaticLyrics=enable;}
    }
    IpcHandler { target:"hostNotch"
        function open(page: string): void {root.activeScreen=Quickshell.screens[0].name;root.notchPage=["activity","shelf","calendar","focus","system","mirror"].includes(page) ? page : "activity";root.notchRequested=true;root.pinNotch();}
        function close(): void {root.closeNotch();}
        function state(): string {return JSON.stringify({overlay:root.overlay,page:root.notchPage,screens:Quickshell.screens.length,shelf:root.notch.state.shelf.length,reminders:root.notch.state.reminders.length,error:root.notch.message,lyrics:root.lyrics.state.status,lyricsLines:(root.lyrics.state.lines || []).length});}
    }
    Variants { model:Quickshell.screens
        Scope {
            id:output; required property var modelData
            readonly property real unit:Math.min(1,Math.max(.85,modelData.width/1100))
            NotchSurface {id:islandPanel;shell:root;output:output.modelData}

            PanelWindow {
                id:popup; screen:output.modelData; visible:root.overlay === "notch" && !root.notchDragging && root.activeScreen === output.modelData.name
                anchors {top:true;left:true;right:true;bottom:true}
                color:"transparent"; exclusionMode:ExclusionMode.Ignore
                WlrLayershell.namespace:"z4u10-host-notch-popup"
                WlrLayershell.layer:root.nativeDialogOpen ? WlrLayer.Bottom : root.overlay === "notch" ? WlrLayer.Top : WlrLayer.Overlay
                WlrLayershell.keyboardFocus:(root.nativeDialogOpen || root.overlay === "notch") ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask:Region {item:popup.contentItem}
                contentItem.focus:true
                contentItem.Keys.onEscapePressed:root.closeNotch()
                MouseArea {anchors.fill:parent;onClicked:root.closeNotch()}
            }
        }
    }
}
