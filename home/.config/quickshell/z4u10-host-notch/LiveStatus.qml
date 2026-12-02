import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
Item {
    id:live
    visible:false
    property var fast:({})
    signal refreshRequested()
    Process {id:networkMonitor;command:["nmcli","monitor"];running:true
        stdout:SplitParser {splitMarker:"\n";onRead:data=>networkSettle.restart()}
        onExited:networkRestart.restart()
    }
    Timer {id:networkSettle;interval:100;onTriggered:live.refreshRequested()}
    Timer {id:networkRestart;interval:2500;onTriggered:networkMonitor.running=true}
    property bool audioPrimed:false
    readonly property var sink:Pipewire.defaultAudioSink
    PwObjectTracker {objects:live.sink ? [live.sink] : []}
    onSinkChanged:{audioPrimed=false;prime.restart();}
    Timer {id:prime;interval:120;onTriggered:live.audioPrimed=true}
    Component.onCompleted:prime.restart()
    readonly property var overrides: {
        let value=Object.assign({},fast);
        if(Pipewire.ready) {
            value.volume=sink && sink.audio && audioPrimed ? Math.round(sink.audio.volume*100) : null;
            value.audio=value.volume == null ? "Audio —" : sink.audio.muted ? "Senyap" : "Vol "+value.volume+"%";
        }
        return value;
    }
    function setVolume(value) {if(sink && sink.audio && audioPrimed){if(value>0)sink.audio.muted=false;sink.audio.volume=Math.max(0,Math.min(1,value/100));}}
    property int pendingBrightness:-1
    function setBrightness(value) {pendingBrightness=Math.max(1,Math.min(100,Math.round(value)));if(!brightnessThrottle.running && !brightness.running)brightnessThrottle.start();}
    Timer {id:brightnessThrottle;interval:65;onTriggered:if(!brightness.running && live.pendingBrightness>=0){brightness.sent=live.pendingBrightness;brightness.running=true;}}
    Process {id:brightness;property int sent:0;command:["brightnessctl","set",String(sent)+"%"]
        onExited:if(live.pendingBrightness !== sent)brightnessThrottle.restart()
    }
    Process {id:watch;command:["z4u10-status","--watch"];running:true
        stdout:SplitParser {splitMarker:"\n";onRead:data=>{try{live.fast=JSON.parse(data);}catch(e){}}}
        onExited:restart.restart()
    }
    Timer {id:restart;interval:1500;onTriggered:watch.running=true}
}
