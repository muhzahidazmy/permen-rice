import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
Item {
    id:notch
    required property var shell
    property real unit:1
    property string screenName:""
    property real availableHeight:530*unit
    property bool expanded:false
    property bool lyricsVisible:true
    readonly property bool compactLyrics:!expanded && kind === "media" && lyricsVisible
    readonly property string lyricPreview:shell.lyrics.canTime ? (shell.lyrics.currentLine || "Interlude") : ({loading:"Mencari lirik…",instrumental:"Instrumental",not_found:"Lirik belum tersedia",no_metadata:"Metadata lagu belum lengkap",offline:"Lirik offline · coba lagi",rate_limited:"Pencarian lirik dibatasi",error:"Lirik belum bisa dimuat"})[shell.lyrics.state.status] || (shell.lyrics.state.status === "ready" ? "Lirik tersedia · belum sinkron" : title)
    readonly property bool wantsLyrics:expanded && page === "activity" && kind === "media" && lyricsVisible
    onWantsLyricsChanged:shell.lyricsReaders += wantsLyrics ? 1 : -1
    Component.onDestruction:if(wantsLyrics)shell.lyricsReaders--
    property bool keyboardRequested:false
    property bool suppressHover:false
    readonly property string page:shell.notchPage
    property bool receivingDrop:false
    readonly property real mediaPosition:shell.player && shell.player.positionSupported ? shell.player.position : 0
    readonly property real mediaDuration:shell.player && shell.player.lengthSupported ? shell.player.length : 0
    function timeLabel(seconds) { const value=Math.max(0,Math.floor(seconds || 0));return Math.floor(value/60)+":"+String(value%60).padStart(2,"0"); }
    Timer { interval:500; repeat:true; running:notch.expanded && notch.page === "activity" && !!notch.shell.player && notch.shell.player.isPlaying; onTriggered:if(notch.shell.player.positionSupported)notch.shell.player.positionChanged() }

    // Every live activity in priority order; the first leads, the second becomes the side bubble.
    readonly property var activeKinds:{
        const kinds=[], activity=shell.activity.kind;
        if(activity === "recording" || activity === "clipboard") kinds.push(activity);
        if((shell.privacy || []).length) kinds.push("privacy");
        // Smart focus and screen sharing: only warnings and live security signals interrupt.
        const focusing=shell.quiet;
        if(shell.net && ((shell.net.netEvent && (!focusing || shell.net.netEvent.tone === "warn")) || shell.net.uploading)) kinds.push("network");
        if(shell.net && shell.net.deviceEvent && (!focusing || shell.net.deviceEvent.tone === "warn")) kinds.push("device");
        if(shell.focusSummary) kinds.push("focus");
        if(activity === "package" || activity === "task") kinds.push(activity);
        if(shell.osd.title) kinds.push("osd");
        if(shell.toast && !shell.dnd && !focusing) kinds.push("notification");
        if(shell.player) kinds.push("media");
        return kinds;
    }
    property string focusKind:""
    readonly property string kind:activeKinds.includes(focusKind) ? focusKind : activeKinds[0] || "idle"
    readonly property string secondKind:activeKinds.find(other => other !== kind) || ""
    readonly property real headerHeight:56
    readonly property real desiredWidth:(expanded ? 430 : compactLyrics ? 430 : kind === "idle" ? 204 : 306)*unit
    readonly property real expandedHeight:24+(page === "calendar" ? 554 : page === "shelf" ? 392 : page === "focus" ? 400 : page === "system" ? 410 : page === "mirror" ? 420 : kind === "media" ? (lyricsVisible ? 520 : 286) : kind === "idle" ? 232 : kind === "osd" ? 238 : 206)
    implicitHeight:expanded ? expandedHeight*unit : headerHeight
    readonly property real bodyOpacity:expanded ? Math.max(0,Math.min(1,(height-headerHeight-24*unit)/(90*unit))) : 0

    readonly property string title:kind === "osd" ? shell.osd.title : kind === "package" ? shell.activity.phase === "error" ? "Installation failed" : shell.activity.phase === "done" ? (shell.activity.title || "").replace(/^Installing /,"Installed ") : shell.activity.title || "Installing packages" : kind === "task" ? shell.activity.title || "Task" : kind === "clipboard" ? (shell.sharing ? "Secret" : shell.activity.title)+" copied" : kind === "network" ? (netEvent ? netEvent.title : "Uploading") : kind === "device" ? deviceEvent.title : kind === "focus" ? shell.focusSummary.title : kind === "privacy" ? sensorNames[privacyFirst.sensor]+" · "+privacyFirst.app+(privacyUses.length > 1 ? " +"+(privacyUses.length-1) : "") : kind === "media" ? shell.player.trackTitle || shell.player.identity : kind === "recording" ? "Screen recording" : kind === "notification" ? shell.toast.summary : "Your workspace"
    readonly property string elapsed:String(Math.floor((shell.activity.seconds || 0)/60)).padStart(2,"0")+":"+String((shell.activity.seconds || 0)%60).padStart(2,"0")
    readonly property string taskIcon:shell.activity.phase === "error" ? "close" : shell.activity.phase === "done" ? "check" : shell.activity.phase === "waiting" ? "bell" : kind === "task" ? (shell.activity.source === "agent" ? "code" : "terminal") : "download"
    readonly property var privacyUses:shell.privacy || []
    // kind can lag one frame behind privacy; the fallback keeps the header binding from throwing.
    readonly property var privacyFirst:privacyUses[0] || ({sensor:"screen",app:""})
    readonly property var sensorNames:({camera:"Camera",microphone:"Microphone",screen:"Screen"})
    readonly property var sensorIcons:({camera:"camera",microphone:"mic",screen:"display"})
    readonly property var sensorColors:({camera:"#D4FF3F",microphone:"#FF7A2D",screen:"#8FB3D1"})
    readonly property var netEvent:shell.net ? shell.net.netEvent : null
    function rate(bytes) { return bytes >= 1048576 ? (bytes/1048576).toFixed(1)+" MB/s" : Math.round(bytes/1024)+" KB/s"; }
    readonly property color netTone:netEvent ? ({warn:"#FF7A2D",good:"#D4FF3F",info:"#9FB2C4"})[netEvent.tone] : "#8FB3D1"
    function kindIcon(which) { return ({recording:"record",clipboard:"lock",privacy:privacyUses.length ? sensorIcons[privacyUses[0].sensor] : "camera",network:netEvent ? netEvent.icon : "download",package:"download",task:shell.activity.source === "agent" ? "code" : "terminal",osd:shell.osd.icon || "audio",notification:"bell",media:"music",device:deviceEvent ? deviceEvent.icon : "bluetooth",focus:"timer"})[which] || "settings"; }
    function kindColor(which) { return ({recording:"#FF7A8A",clipboard:"#FF7A2D",privacy:privacyUses.length ? sensorColors[privacyUses[0].sensor] : "#D4FF3F",network:netTone,task:shell.activity.phase === "waiting" ? "#FF7A2D" : "#9FB2C4",media:"#8FB3D1",device:deviceTone,focus:"#D4FF3F"})[which] || "#9FB2C4"; }
    readonly property var deviceEvent:shell.net ? shell.net.deviceEvent : null
    readonly property color deviceTone:deviceEvent ? ({warn:"#FF7A2D",good:"#D4FF3F",info:"#9FB2C4"})[deviceEvent.tone] : "#9FB2C4"
    readonly property bool taskWaiting:kind === "task" && shell.activity.phase === "waiting"
    clip:true
    Accessible.name:"Dynamic Island · "+title
    Accessible.description:"Hover to preview. Click the header to keep controls open for keyboard navigation; Escape closes."
    Keys.onEscapePressed: { openTimer.stop(); expanded=false; shell.notchRequested=false; }
    onExpandedChanged:if(!expanded) { focusKind=""; suppressHover=hover.hovered; shell.notchRequested=false; keyboardRequested=false; }
    onKeyboardRequestedChanged: {
        if(keyboardRequested) { shell.activeScreen=screenName; shell.overlay="notch"; focusTimer.restart(); }
        else if(shell.overlay === "notch") shell.overlay="";
    }
    Timer { id:focusTimer; interval:30; onTriggered:if(notch.keyboardRequested)notch.forceActiveFocus() }
    Connections { target:notch.shell
        function onNotchPinRequested() { if(notch.expanded && notch.shell.activeScreen === notch.screenName)notch.keyboardRequested=true; }
        function onNotchCloseRequested() { notch.expanded=false; }
        function onOverlayChanged() { if(notch.shell.overlay !== "notch" && (notch.shell.overlay !== "" || notch.keyboardRequested)) notch.expanded=false; }
        function onNotchRequestedChanged() { if(notch.shell.activeScreen === notch.screenName) { notch.expanded=notch.shell.notchRequested; notch.keyboardRequested=notch.expanded; if(notch.expanded)notch.forceActiveFocus(); } }
    }
    HoverHandler { id:hover; enabled:notch.shell.overlay === "" || notch.shell.overlay === "notch"; onHoveredChanged: { if(hovered) { closeTimer.stop();if(!notch.suppressHover && !notch.expanded)openTimer.restart(); } else { notch.suppressHover=false;openTimer.stop();closeTimer.restart(); } } }
    Timer { id:openTimer; interval:180; onTriggered:if(hover.hovered && !notch.expanded){notch.shell.notchPage="activity";notch.expanded=true;} }
    Timer { id:closeTimer; interval:420; onTriggered:if(!hover.hovered && !notch.keyboardRequested && !notch.receivingDrop && !tools.dragInProgress && !tools.containsFileDrag && !notch.shell.nativeDialogOpen) notch.expanded=false }
    // A detached capsule: all four corners stay round throughout the morph.
    Rectangle {
        anchors.fill:parent
        color:"#0E1620"
        radius:notch.expanded ? 32*notch.unit : notch.height/2
        antialiasing:true
        Behavior on radius {NumberAnimation {duration:220;easing.type:Easing.OutCubic}}
    }
    MouseArea { anchors.fill:parent; onClicked:if(!notch.keyboardRequested){notch.expanded=true;notch.keyboardRequested=true;} }
    Item {
        id:header; x:24*notch.unit; y:0; width:parent.width-48*notch.unit; height:notch.headerHeight
        MouseArea { anchors.fill:parent; onClicked:{if(notch.keyboardRequested) notch.expanded=false; else {notch.expanded=true;notch.keyboardRequested=true;notch.forceActiveFocus();}} }
        // Gestures on the notch header (hover opens the notch, so they work open or closed): sideways swipe = track, middle click = play/pause.
        // Vertical wheel is intentionally ignored here so volume never jumps unexpectedly; use the sliders or keys.
        property real swipe:0
        Timer { id:gestureReset; interval:350; onTriggered:header.swipe=0; }
        WheelHandler {
            acceptedDevices:PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel:event => {
                const dx=event.angleDelta.x || event.pixelDelta.x*4, dy=event.angleDelta.y || event.pixelDelta.y*4;
                gestureReset.restart();
                if(Math.abs(dx) > Math.abs(dy)) {
                    header.swipe+=dx;
                    if(Math.abs(header.swipe) >= 240 && notch.shell.player) {
                        if(header.swipe < 0 && notch.shell.player.canGoNext) notch.shell.player.next();
                        else if(header.swipe > 0 && notch.shell.player.canGoPrevious) notch.shell.player.previous();
                        header.swipe=0;
                    }
                }
            }
        }
        TapHandler { acceptedButtons:Qt.MiddleButton; enabled:!!notch.shell.player; onTapped:if(notch.shell.player.canTogglePlaying)notch.shell.player.togglePlaying() }
        RowLayout { anchors.fill:parent; spacing:14*notch.unit
            Item {
                visible:notch.kind === "idle" && !notch.expanded
                Layout.preferredWidth:24*notch.unit; Layout.preferredHeight:24*notch.unit
                Repeater {
                    model:[[0.5,0.2],[0.5,0.8],[0.2,0.5],[0.8,0.5]]
                    Rectangle {
                        required property var modelData
                        width:8*notch.unit; height:width; radius:width/2; color:"#8FB3D1"
                        x:parent.width*modelData[0]-width/2; y:parent.height*modelData[1]-height/2
                    }
                }
                Rectangle {width:7*notch.unit;height:width;radius:width/2;color:"#D4FF3F";anchors.centerIn:parent}
            }
            Image { visible:notch.kind === "media" && status === Image.Ready; source:notch.shell.player ? notch.shell.player.trackArtUrl : ""; asynchronous:true; sourceSize:Qt.size(48,48); fillMode:Image.PreserveAspectCrop; Layout.preferredWidth:22*notch.unit; Layout.preferredHeight:22*notch.unit }
            Rectangle { visible:notch.kind === "recording"; Layout.preferredWidth:6*notch.unit; Layout.preferredHeight:6*notch.unit; radius:width/2; color:"#FF7A8A" }
            Icon { rotation:notch.kind === "network" && !notch.netEvent ? 180 : 0; visible:notch.kind !== "media" && (notch.kind === "package" || notch.kind === "task" || notch.kind === "clipboard" || notch.kind === "privacy" || notch.kind === "network" || notch.kind === "device" || notch.kind === "focus" || notch.kind === "notification" || notch.kind === "media" || notch.kind === "osd"); name:notch.kind === "osd" ? notch.shell.osd.icon || "audio" : notch.kind === "package" || notch.kind === "task" ? notch.taskIcon : notch.kind === "clipboard" ? "lock" : notch.kind === "privacy" ? notch.sensorIcons[notch.privacyFirst.sensor] : notch.kind === "network" ? (notch.netEvent ? notch.netEvent.icon : "download") : notch.kind === "device" ? notch.deviceEvent.icon : notch.kind === "focus" ? "timer" : notch.kind === "media" ? "music" : "bell"; tone:"light"; Layout.preferredWidth:15*notch.unit; Layout.preferredHeight:15*notch.unit }
            ColumnLayout {
                visible:notch.compactLyrics;Layout.fillWidth:true;spacing:6*notch.unit
                RiceText {text:notch.title; color:"#9FB2C4"; font.pixelSize:10*notch.unit;Layout.fillWidth:true;elide:Text.ElideRight}
                Item {Layout.fillWidth:true;Layout.preferredHeight:20*notch.unit
                    KaraokeLines {anchors.fill:parent;compact:true;rowHeight:20*notch.unit;textSize:13*notch.unit;lines:notch.shell.lyrics.state.lines || [];currentIndex:notch.shell.lyrics.lineIndex;activeColor:"#EEF0EC";inactiveColor:"#9FB2C4";visible:notch.shell.lyrics.canTime;animated:notch.compactLyrics}
                    RiceText {anchors.fill:parent;visible:!notch.shell.lyrics.canTime;text:notch.lyricPreview;textFormat:Text.PlainText;color:"#EEF0EC";font.pixelSize:13*notch.unit;elide:Text.ElideRight}
                }
            }
            RiceText { visible:!notch.compactLyrics && (notch.kind !== "idle" || notch.expanded); text:!notch.expanded && notch.kind === "media" ? notch.title : notch.expanded ? ({idle:notch.shell.notch.state.timer.running ? "Focus" : "",package:"Package manager",clipboard:"Clipboard Guard",privacy:"Privacy",network:"Network",device:"Devices",focus:"Focus",task:notch.shell.activity.source === "agent" ? "Agent" : "Terminal",media:notch.shell.player && notch.shell.player.isPlaying ? "Now playing" : "Paused",recording:"Recording",notification:"Notification",osd:notch.title})[notch.kind] : notch.kind === "idle" ? "Workspace" : notch.title; color:notch.expanded ? "#9FB2C4" : "#EEF0EC"; font.pixelSize:12*notch.unit; font.weight:Font.Medium; Layout.fillWidth:true; elide:Text.ElideRight }
            RiceText { visible:notch.kind === "recording" || notch.kind === "package" || notch.kind === "task" || notch.kind === "clipboard" || (notch.kind === "network" && !notch.netEvent) || (notch.kind === "device" && notch.deviceEvent.level >= 0) || notch.kind === "idle" || notch.kind === "osd"; text:notch.kind === "osd" ? (notch.shell.osd.value == null ? "" : notch.shell.osd.value+"%") : notch.kind === "network" ? notch.rate(notch.shell.net.network.up) : notch.kind === "device" ? Math.round(notch.deviceEvent.level*100)+"%" : notch.kind === "clipboard" ? "0:"+String(notch.shell.activity.seconds || 0).padStart(2,"0") : notch.kind === "recording" || notch.kind === "task" ? (notch.taskWaiting ? "Input" : notch.elapsed) : notch.kind === "idle" ? (notch.shell.notch.state.timer.running ? String(Math.floor(notch.shell.notch.remaining/60)).padStart(2,"0")+":"+String(notch.shell.notch.remaining%60).padStart(2,"0") : Qt.formatDateTime(notch.shell.now,"hh:mm")) : notch.shell.activity.phase === "error" ? "Failed" : notch.shell.activity.progress == null ? "…" : notch.shell.activity.progress+"%"; color:notch.kind === "network" ? notch.netTone : notch.kind === "device" ? notch.deviceTone : notch.taskWaiting || notch.kind === "clipboard" ? "#FF7A2D" : notch.kind === "task" && notch.shell.activity.phase === "error" ? "#FF7A8A" : notch.kind === "task" && notch.shell.activity.phase === "done" ? "#D4FF3F" : "#EEF0EC"; font.pixelSize:(notch.kind === "idle" ? 18 : 13)*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:notch.kind === "idle"; horizontalAlignment:notch.kind === "idle" ? Text.AlignHCenter : Text.AlignRight }
            Row { visible:notch.privacyUses.length > 0; spacing:4*notch.unit
                Repeater { model:["camera","screen","microphone"].filter(sensor => notch.privacyUses.some(use => use.sensor === sensor))
                    Rectangle { required property string modelData; width:7*notch.unit; height:width; radius:width/2; color:notch.sensorColors[modelData]; anchors.verticalCenter:parent.verticalCenter; Accessible.name:notch.sensorNames[modelData]+" in use" }
                }
            }
            Row { visible:notch.kind === "media"; spacing:2*notch.unit; Layout.preferredWidth:18*notch.unit; Layout.preferredHeight:16*notch.unit
                Repeater { model:4
                    Rectangle { required property int index; width:2*notch.unit; height:(5+index%3*3)*notch.unit; radius:1; anchors.verticalCenter:parent.verticalCenter; color:"#8FB3D1"
                        SequentialAnimation on height { running:notch.kind === "media" && (!notch.expanded || notch.page === "activity") && notch.shell.player && notch.shell.player.isPlaying; loops:Animation.Infinite; NumberAnimation { to:(6+index%2*7)*notch.unit; duration:330+index*40; easing.type:Easing.InOutSine } NumberAnimation { to:(3+index%3*2)*notch.unit; duration:290+index*50; easing.type:Easing.InOutSine } }
                    }
                }
            }
            NotchButton { visible:notch.expanded; implicitWidth:26; implicitHeight:26; padding:7; iconName:"close"; label:"Close notch"; onClicked:notch.expanded=false }
        }
    }
    Rectangle {
        x:24*notch.unit; y:notch.headerHeight+12*notch.unit; width:parent.width-48*notch.unit; height:40*notch.unit
        radius:14*notch.unit; color:"#1B2B3A"; antialiasing:true
        opacity:notch.bodyOpacity; visible:opacity>0
    }
    RowLayout {
        x:28*notch.unit; y:notch.headerHeight+16*notch.unit; width:parent.width-56*notch.unit; height:32*notch.unit
        opacity:notch.bodyOpacity;visible:opacity>0;enabled:notch.expanded;spacing:4*notch.unit
        Repeater { model:[{page:"activity",icon:"music",label:"Activity & music"},{page:"shelf",icon:"folder",label:"File shelf"},{page:"calendar",icon:"calendar",label:"Calendar & reminders"},{page:"focus",icon:"timer",label:"Focus timer"},{page:"system",icon:"settings",label:"System controls"},{page:"mirror",icon:"camera",label:"Camera mirror"}]
            NotchButton { required property var modelData; Layout.fillWidth:true; Layout.preferredHeight:32*notch.unit; padding:8*notch.unit; iconName:modelData.icon; label:modelData.label; accent:notch.page === modelData.page; onClicked:{notch.shell.notchPage=modelData.page;notch.shell.activeScreen=notch.screenName;notch.keyboardRequested=true;} }
        }
    }
    DropArea { anchors.fill:parent
        onEntered:drag=>{if(drag.hasUrls && !drag.source){notch.receivingDrop=true;notch.shell.notchPage="shelf";notch.expanded=true;drag.accepted=true;}else drag.accepted=false;}
        onExited:{notch.receivingDrop=false;closeTimer.restart();}
        onDropped:drop=>{if(drop.hasUrls && !drop.source){notch.shell.notch.act({action:"shelf-add",urls:drop.urls.map(url=>url.toString())});notch.shell.activeScreen=notch.screenName;notch.keyboardRequested=true;drop.acceptProposedAction();}notch.receivingDrop=false;}
    }
    Item {
        id:body; x:24*notch.unit; y:notch.headerHeight+68*notch.unit; width:parent.width-48*notch.unit; height:Math.max(0,Math.min(notch.expandedHeight*notch.unit,notch.availableHeight)-y-18*notch.unit)
        opacity:notch.bodyOpacity
        visible:opacity>0
        enabled:notch.expanded
        ColumnLayout { anchors.fill:parent; spacing:13*notch.unit; visible:notch.page === "activity" && notch.kind === "package"
            RowLayout { spacing:12*notch.unit
                Rectangle { Layout.preferredWidth:38*notch.unit; Layout.preferredHeight:38*notch.unit; radius:12*notch.unit; color:"#1B2B3A"; Icon { anchors.centerIn:parent; width:19*notch.unit; height:19*notch.unit; name:notch.taskIcon; tone:"light" } }
                ColumnLayout { Layout.fillWidth:true; spacing:4*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:notch.shell.activity.detail || "Pacman transaction"; color:"#9FB2C4"; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
                NotchButton { iconName:"terminal"; label:"Open terminal"; onClicked:{notch.expanded=false;notch.shell.launchApp("foot",["foot"]);} }
            }
            Rectangle { Layout.fillWidth:true; implicitHeight:5*notch.unit; radius:height/2; color:"#24384B"; clip:true
                Rectangle { id:progressFill; height:parent.height; radius:height/2; color:notch.shell.activity.phase === "error" ? "#FF7A8A" : "#8FB3D1"; width:notch.shell.activity.progress == null ? (notch.shell.activity.phase === "error" ? 0 : parent.width*.22) : parent.width*Math.max(0,Math.min(100,notch.shell.activity.progress))/100
                    SequentialAnimation on x { running:notch.page === "activity" && notch.kind === "package" && notch.expanded && notch.shell.activity.phase !== "error" && notch.shell.activity.progress == null; loops:Animation.Infinite; onStopped:progressFill.x=0; NumberAnimation { from:0; to:240*notch.unit; duration:950; easing.type:Easing.InOutSine } NumberAnimation { from:240*notch.unit; to:0; duration:950; easing.type:Easing.InOutSine } }
                    Behavior on width { NumberAnimation { duration:180; easing.type:Easing.OutCubic } }
                }
            }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:12*notch.unit; visible:notch.page === "activity" && (notch.kind === "device" || notch.kind === "focus")
            RowLayout { spacing:12*notch.unit
                Rectangle { Layout.preferredWidth:38*notch.unit; Layout.preferredHeight:38*notch.unit; radius:12*notch.unit; color:"#1B2B3A"; border.width:1; border.color:notch.kind === "focus" ? "#D4FF3F" : notch.deviceTone; Icon { anchors.centerIn:parent; width:19*notch.unit; height:19*notch.unit; name:notch.kind === "focus" ? "timer" : notch.deviceEvent ? notch.deviceEvent.icon : "bluetooth"; tone:"light" } }
                ColumnLayout { Layout.fillWidth:true; spacing:4*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:notch.kind === "focus" ? notch.shell.focusSummary.detail : notch.deviceEvent ? notch.deviceEvent.detail : ""; color:notch.kind === "focus" ? "#D4FF3F" : notch.deviceTone; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
                NotchButton { visible:notch.kind === "focus"; iconName:"bell"; label:"Open notifications"; onClicked:notch.shell.show("notifications",notch.screenName) }
            }
            Rectangle { visible:notch.kind === "device" && !!notch.deviceEvent && notch.deviceEvent.level >= 0; Layout.fillWidth:true; implicitHeight:5*notch.unit; radius:height/2; color:"#24384B"
                Rectangle { height:parent.height; radius:height/2; color:notch.deviceTone; width:parent.width*(notch.deviceEvent ? Math.max(0,notch.deviceEvent.level) : 0); Behavior on width { NumberAnimation { duration:420; easing.type:Easing.OutCubic } } }
            }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:12*notch.unit; visible:notch.page === "activity" && notch.kind === "network"
            RowLayout { spacing:12*notch.unit
                Rectangle { Layout.preferredWidth:38*notch.unit; Layout.preferredHeight:38*notch.unit; radius:12*notch.unit; color:"#1B2B3A"; border.width:1; border.color:notch.netTone; Icon { anchors.centerIn:parent; width:19*notch.unit; height:19*notch.unit; rotation:notch.netEvent ? 0 : 180; name:notch.netEvent ? notch.netEvent.icon : "download"; tone:"light" } }
                ColumnLayout { Layout.fillWidth:true; spacing:4*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:notch.netEvent ? notch.netEvent.detail : notch.shell.net ? "Sending "+notch.rate(notch.shell.net.network.up)+" · receiving "+notch.rate(notch.shell.net.network.down) : ""; color:notch.netTone; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
            }
            Row { visible:!notch.netEvent; Layout.fillWidth:true; Layout.preferredHeight:28*notch.unit; spacing:3*notch.unit
                readonly property real peak:Math.max(1048576,...(notch.shell.net ? notch.shell.net.upHistory : [0]))
                Repeater { model:notch.shell.net ? notch.shell.net.upHistory : []
                    Rectangle { required property var modelData; width:(notch.width-64*notch.unit)/24-3*notch.unit; height:Math.max(2,28*notch.unit*modelData/parent.peak); radius:1.5; anchors.bottom:parent.bottom; color:modelData > 1048576 ? "#8FB3D1" : "#4D5B68"; Behavior on height { NumberAnimation { duration:250; easing.type:Easing.OutCubic } } }
                }
            }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:8*notch.unit; visible:notch.page === "activity" && notch.kind === "privacy"
            Repeater { model:notch.privacyUses
                RowLayout { required property var modelData; Layout.fillWidth:true; spacing:12*notch.unit
                    Rectangle { Layout.preferredWidth:34*notch.unit; Layout.preferredHeight:34*notch.unit; radius:11*notch.unit; color:"#1B2B3A"; border.width:1; border.color:notch.sensorColors[modelData.sensor]; Icon { anchors.centerIn:parent; width:17*notch.unit; height:17*notch.unit; name:notch.sensorIcons[modelData.sensor]; tone:"light" } }
                    ColumnLayout { Layout.fillWidth:true; spacing:2*notch.unit
                        RiceText { text:modelData.app; color:"#EEF0EC"; font.pixelSize:14*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                        RiceText { text:"Using your "+notch.sensorNames[modelData.sensor].toLowerCase(); color:notch.sensorColors[modelData.sensor]; font.pixelSize:11*notch.unit }
                    }
                    NotchButton { iconName:"close"; label:"Disconnect "+modelData.app+" from the "+notch.sensorNames[modelData.sensor].toLowerCase(); onClicked:Quickshell.execDetached(["z4u10-activity","privacy-cut",String(modelData.node)]) }
                }
            }
            RiceText { visible:notch.shell.sharing; text:"Share mode · notifications and private details held"; color:"#8FB3D1"; font.pixelSize:11*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:13*notch.unit; visible:notch.page === "activity" && notch.kind === "clipboard"
            RowLayout { spacing:12*notch.unit
                Rectangle { Layout.preferredWidth:38*notch.unit; Layout.preferredHeight:38*notch.unit; radius:12*notch.unit; color:"#3a2e17"; Icon { anchors.centerIn:parent; width:19*notch.unit; height:19*notch.unit; name:"lock"; tone:"light" } }
                ColumnLayout { Layout.fillWidth:true; spacing:4*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:"Auto-clears in "+(notch.shell.activity.seconds || 0)+"s · history too"; color:"#FF7A2D"; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
                NotchButton { iconName:"check"; label:"Keep in clipboard"; onClicked:Quickshell.execDetached(["z4u10-activity","clip-keep"]) }
                NotchButton { iconName:"close"; label:"Clear now"; accent:true; onClicked:Quickshell.execDetached(["z4u10-activity","clip-clear"]) }
            }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:13*notch.unit; visible:notch.page === "activity" && notch.kind === "task"
            RowLayout { spacing:12*notch.unit
                Rectangle { Layout.preferredWidth:38*notch.unit; Layout.preferredHeight:38*notch.unit; radius:12*notch.unit; color:notch.taskWaiting ? "#3a2e17" : "#1B2B3A"; Icon { anchors.centerIn:parent; width:19*notch.unit; height:19*notch.unit; name:notch.taskIcon; tone:"light" } }
                ColumnLayout { Layout.fillWidth:true; spacing:4*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:notch.shell.activity.detail || ""; color:"#9FB2C4"; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
                NotchButton { iconName:"arrow"; label:notch.shell.activity.source === "agent" ? "Go to agent" : "Go to terminal"; accent:notch.taskWaiting; onClicked:{notch.expanded=false;Quickshell.execDetached(["z4u10-activity","focus"]);} }
            }
            RiceText { text:({running:"Running · "+notch.elapsed,waiting:"Waiting for your input",done:"Finished in "+notch.elapsed,error:"Failed after "+notch.elapsed})[notch.shell.activity.phase] || ""; color:notch.taskWaiting ? "#FF7A2D" : notch.shell.activity.phase === "error" ? "#FF7A8A" : notch.shell.activity.phase === "done" ? "#D4FF3F" : "#9FB2C4"; font.pixelSize:12*notch.unit }
            Item { Layout.fillHeight:true }
        }
        ColumnLayout { anchors.fill:parent; spacing:12*notch.unit; visible:notch.page === "activity" && notch.kind === "media"
            RowLayout { spacing:14*notch.unit
                Rectangle { Layout.preferredWidth:52*notch.unit; Layout.preferredHeight:52*notch.unit; radius:12*notch.unit; color:"#1B2B3A"; clip:true
                    Icon { anchors.centerIn:parent; name:"music"; tone:"light"; width:24*notch.unit; height:24*notch.unit }
                    Image { anchors.fill:parent; asynchronous:true; sourceSize:Qt.size(156,156); smooth:true; mipmap:true; source:notch.shell.player ? notch.shell.player.trackArtUrl : ""; fillMode:Image.PreserveAspectCrop; visible:status === Image.Ready }
                }
                ColumnLayout { Layout.fillWidth:true; spacing:5*notch.unit
                    RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:17*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
                    RiceText { text:notch.shell.player ? notch.shell.player.trackArtist || notch.shell.player.identity : ""; color:"#9FB2C4"; font.pixelSize:12*notch.unit; Layout.fillWidth:true; elide:Text.ElideRight }
                }
            }
            RowLayout { Layout.fillWidth:true; spacing:10*notch.unit
                RiceText { text:notch.timeLabel(notch.mediaPosition); color:"#9FB2C4"; font.pixelSize:10*notch.unit; Layout.preferredWidth:34*notch.unit }
                CobaltSlider { objectName:"playbackSeek"; from:0; to:notch.mediaDuration || 1; liveValue:notch.mediaPosition; Layout.fillWidth:true; enabled:!!notch.shell.player && notch.shell.player.canSeek && notch.mediaDuration>0; Accessible.name:"Playback position"; onMoved:notch.shell.player.position=value }
                RiceText { text:notch.timeLabel(notch.mediaDuration); color:"#9FB2C4"; font.pixelSize:10*notch.unit; Layout.preferredWidth:34*notch.unit; horizontalAlignment:Text.AlignRight }
            }
            RowLayout { Layout.fillWidth:true; spacing:12*notch.unit
                Item { Layout.preferredWidth:36 }
                Item { Layout.fillWidth:true }
                NotchButton { iconName:"previous"; label:"Previous track"; enabled:notch.shell.player && notch.shell.player.canGoPrevious; onClicked:notch.shell.player.previous() }
                NotchButton { iconName:notch.shell.player && notch.shell.player.isPlaying ? "pause" : "play"; label:"Play or pause"; accent:true; implicitWidth:44; implicitHeight:44; padding:12; enabled:notch.shell.player && notch.shell.player.canTogglePlaying; onClicked:notch.shell.player.togglePlaying() }
                NotchButton { iconName:"next"; label:"Next track"; enabled:notch.shell.player && notch.shell.player.canGoNext; onClicked:notch.shell.player.next() }
                Item { Layout.fillWidth:true }
                NotchButton { iconName:"lyrics"; label:notch.lyricsVisible ? "Hide lyrics" : "Load lyrics from LRCLIB (sends song title, artist, album and duration)"; accent:notch.lyricsVisible; onClicked:notch.lyricsVisible=!notch.lyricsVisible }
            }
            LyricsView { Layout.fillWidth:true; Layout.fillHeight:true; visible:notch.lyricsVisible; service:notch.shell.lyrics; player:notch.shell.player; unit:notch.unit; active:notch.expanded && notch.page === "activity" && notch.kind === "media" && notch.lyricsVisible }

        }
        RowLayout { anchors.fill:parent; spacing:16*notch.unit; visible:notch.page === "activity" && notch.kind === "recording"
            ColumnLayout { Layout.fillWidth:true; spacing:7*notch.unit
                RiceText { text:"Screen recording"; color:"#EEF0EC"; font.pixelSize:17*notch.unit; font.weight:Font.DemiBold }
                RiceText { text:notch.elapsed+" · Videos / Recordings"; color:"#9FB2C4"; font.pixelSize:12*notch.unit }
            }
            NotchButton { Layout.alignment:Qt.AlignRight; iconName:"stop"; label:"Stop and save recording"; accent:true; implicitWidth:44; implicitHeight:44; onClicked:Quickshell.execDetached(["z4u10-activity","record-stop"]) }
        }
        ColumnLayout { anchors.fill:parent; spacing:9*notch.unit; visible:notch.page === "activity" && notch.kind === "notification"
            RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:16*notch.unit; font.weight:Font.DemiBold; Layout.fillWidth:true; elide:Text.ElideRight }
            RiceText { text:notch.shell.toast ? notch.shell.toast.body : ""; color:"#9FB2C4"; font.pixelSize:12*notch.unit; wrapMode:Text.Wrap; maximumLineCount:2; elide:Text.ElideRight; Layout.fillWidth:true; Layout.fillHeight:true }
            NotchButton { iconName:"bell"; label:"Open notification center"; Layout.alignment:Qt.AlignRight; onClicked:notch.shell.show("notifications",notch.screenName) }
        }
        ColumnLayout { anchors.fill:parent; spacing:15*notch.unit; visible:notch.page === "activity" && notch.kind === "idle"
            RowLayout { Layout.fillWidth:true
                ColumnLayout { Layout.fillWidth:true; spacing:5*notch.unit
                    RiceText { text:"Your workspace"; color:"#EEF0EC"; font.pixelSize:18*notch.unit; font.weight:Font.DemiBold }
                    RiceText { text:notch.shell.history.length ? notch.shell.history.length+" notifications" : "No active tasks"; color:"#9FB2C4"; font.pixelSize:12*notch.unit }
                }
                NotchButton { iconName:"bell"; label:"Notifications"; onClicked:notch.shell.show("notifications",notch.screenName) }
                NotchButton { iconName:"record"; label:"Start screen recording"; accent:true; onClicked:{notch.expanded=false;Quickshell.execDetached(["z4u10-activity","record-start"]);} }
            }
            Rectangle { Layout.fillWidth:true; height:1; color:"#24384B" }
            RowLayout { Layout.fillWidth:true
                RiceText { text:"Music, files and focus"; color:"#9FB2C4"; font.pixelSize:11*notch.unit; Layout.fillWidth:true }
                NotchButton { iconName:"settings"; label:"Open control center"; onClicked:notch.shell.show("control",notch.screenName) }
            }
        }
        ColumnLayout { anchors.fill:parent; visible:notch.page === "activity" && notch.kind === "osd"; spacing:16
            RowLayout { Layout.fillWidth:true; spacing:12
                Icon { name:notch.shell.osd.icon || "audio"; tone:"light"; Layout.preferredWidth:28; Layout.preferredHeight:28 }
                RiceText { text:notch.title; color:"#EEF0EC"; font.pixelSize:18; Layout.fillWidth:true }
                RiceText { text:notch.shell.osd.value == null ? "" : notch.shell.osd.value+"%"; color:"#9FB2C4"; font.pixelSize:14 }
            }
            Rectangle { Layout.fillWidth:true; height:5; radius:3; color:"#24384B"
                Rectangle { width:parent.width*Math.max(0,Math.min(100,notch.shell.osd.value || 0))/100; height:5; radius:3; color:"#8FB3D1"; Behavior on width { NumberAnimation { duration:120; easing.type:Easing.OutCubic } } }
            }
            Item { Layout.fillHeight:true }
        }
        // The tool pages are laid out at their natural size inside the fixed body; no
        // scroll container here so there is never a scrollbar or overscroll — overflowing
        // lists paginate inside NotchTools instead.
        Item {
            id:toolsViewport
            anchors.fill:parent
            visible:notch.page !== "activity"
            clip:true
            NotchTools {id:tools;anchors.fill:parent;shell:notch.shell;page:notch.page;active:notch.expanded}
        }
    }
}
