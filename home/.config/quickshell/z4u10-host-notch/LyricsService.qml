import QtQuick
import Quickshell
import Quickshell.Io
Item {
    id:service
    visible:false
    property var player:null
    property bool enabled:false
    property var state:({status:"idle",lines:[],plain:""})
    property double cooldownUntil:0
    property bool refreshRequested:false
    property real position:0
    property var offsets:({})
    property string timingPath:Quickshell.env("HOME")+"/.local/share/permen/lyrics-timing.json"
    readonly property string trackKey:player ? JSON.stringify([request.title,request.artist,request.album,Math.round(request.duration)]) : ""
    readonly property real offset:Number(offsets[trackKey]) || 0
    readonly property bool canTime:state.status === "ready" && state.synced === true && !!player && player.positionSupported
    readonly property int lineIndex: {
        if(!canTime) return -1;
        const rows=state.lines || [], now=position+offset;
        let low=0,high=rows.length;
        while(low<high) {const mid=(low+high)>>1;if(rows[mid].time<=now)low=mid+1;else high=mid;}
        return low-1;
    }
    readonly property string currentLine:canTime ? (lineIndex>=0 ? String(state.lines[lineIndex].text || "") : "Intro · menunggu vokal") : ""
    readonly property string previousLine:canTime && lineIndex>0 ? String(state.lines[lineIndex-1].text || "") : ""
    readonly property string nextLine:canTime && lineIndex+1<state.lines.length ? String(state.lines[lineIndex+1].text || "") : ""
    // Some players (Firefox/YouTube) drop mpris:length for a while mid-song. Remember the
    // last real length for the same track so the lookup key (and synced lyrics) stay stable.
    property var knownLengths:({})
    readonly property string lengthKey:player ? JSON.stringify([player.trackTitle || "",player.trackArtist || "",String((player.metadata || {})["xesam:url"] || "")]) : ""
    readonly property real liveLength:player && player.lengthSupported ? Math.max(0,player.length) : 0
    // Players update the title before the length on a track change, so a length seen right
    // after a change can belong to the previous song. Trust it only once it has held steady.
    property bool lengthSettled:false
    function rememberLength() {
        if(lengthSettled && liveLength>0 && lengthKey && Math.round(Number(knownLengths[lengthKey]) || 0) !== Math.round(liveLength)) {
            const copy=Object.assign({},knownLengths);copy[lengthKey]=liveLength;knownLengths=copy;
        }
    }
    Timer {id:lengthSettle;interval:2500;onTriggered:{service.lengthSettled=true;service.rememberLength();}}
    onLiveLengthChanged:{lengthSettled=false;lengthSettle.restart();}
    onLengthKeyChanged:{lengthSettled=false;lengthSettle.restart();}
    readonly property real stableLength:lengthSettled ? (liveLength>0 ? liveLength : (Number(knownLengths[lengthKey]) || 0)) : (Number(knownLengths[lengthKey]) || 0)
    readonly property var request:player ? ({title:player.trackTitle || "",artist:player.trackArtist || "",album:player.trackAlbum || "",duration:Math.round(stableLength),url:String((player.metadata || {})["xesam:url"] || "")}) : ({})
    readonly property string key:enabled && player ? JSON.stringify([player.dbusName,player.uniqueId,request]) : ""
    onKeyChanged: {
        state={status:key ? "loading" : "idle",lines:[],plain:""};
        refreshRequested=false;
        syncPosition();
        debounce.restart();
    }
    function syncPosition() {
        position=player && player.positionSupported ? player.position : 0;
        // Republish when the clock jumps (seek) so readers re-anchor immediately.
        const expected=publishedPos+(publishedPlaying ? (Date.now()-publishedAt)/1000*publishedRate : 0);
        if(Math.abs(position-expected)>0.25) publish();
    }
    function adjust(delta) {
        if(!trackKey || !Number.isFinite(delta))return;
        const copy=Object.assign({},offsets);
        copy[trackKey]=Math.round(Math.max(-30,Math.min(30,offset+delta))*100)/100;
        offsets=copy;
        persist.restart();
    }
    function reset() {if(trackKey){const copy=Object.assign({},offsets);delete copy[trackKey];offsets=copy;persist.restart();}}
    function snapshot() {
        return JSON.stringify({status:state.status,lines:state.lines || [],plain:state.plain || "",synced:state.synced === true,source:state.source || "",
            position:position,lineIndex:lineIndex,currentLine:currentLine,previousLine:previousLine,nextLine:nextLine,offset:offset,
            trackTitle:player ? player.trackTitle : "",trackArtist:player ? player.trackArtist : "",playing:!!player && player.isPlaying,
            canTime:canTime,trackKey:trackKey,message:state.message || ""});
    }
    // ---- Live lyrics feed for other shells (Permen desktop widget) ----
    // One clock: readers extrapolate position from sampledAt with the same wall clock,
    // so they never lag behind by IPC latency.
    property bool publishLive:true
    property string livePath:Quickshell.env("XDG_RUNTIME_DIR")+"/permen-lyrics-live.json"
    property real publishedPos:0
    property double publishedAt:0
    property bool publishedPlaying:false
    property real publishedRate:1
    readonly property bool livePlaying:!!player && player.isPlaying
    function publish() {if(publishLive)publishTimer.restart();}
    function writeLive() {
        const now=Date.now(), rate=player && player.rate > 0 ? player.rate : 1;
        syncPositionQuiet();
        liveFile.setText(JSON.stringify({version:1,sampledAt:now,status:state.status,lines:state.lines || [],plain:state.plain || "",
            synced:state.synced === true,source:state.source || "",position:position,rate:rate,offset:offset,
            trackTitle:player ? player.trackTitle : "",trackArtist:player ? player.trackArtist : "",playing:livePlaying,
            canTime:canTime,trackKey:trackKey,message:state.message || ""})+"\n");
        publishedPos=position;publishedAt=now;publishedPlaying=livePlaying;publishedRate=rate;
    }
    function syncPositionQuiet() {position=player && player.positionSupported ? player.position : 0;}
    FileView {id:liveFile;path:service.livePath;atomicWrites:true;printErrors:false;blockLoading:false}
    Timer {id:publishTimer;interval:15;onTriggered:service.writeLive()}
    // Drift guard while playing (rate changes, missed signals).
    Timer {interval:4000;repeat:true;running:service.livePlaying;onTriggered:service.publish()}
    onStateChanged:publish()
    onOffsetChanged:publish()
    onTrackKeyChanged:publish()
    onCanTimeChanged:publish()
    onLivePlayingChanged:publish()

    FileView {
        id:timingFile
        path:service.timingPath
        atomicWrites:true;printErrors:false
        onLoaded: {try {const parsed=JSON.parse(text());if(parsed.offsets && typeof parsed.offsets === "object")service.offsets=parsed.offsets;}catch(error){}}
    }
    Timer {id:persist;interval:300;onTriggered:timingFile.setText(JSON.stringify({offsets:service.offsets})+"\n")}
    Connections {
        target:service.player;ignoreUnknownSignals:true
        function onPositionChanged(){service.syncPosition();}
        function onIsPlayingChanged(){service.syncPosition();}
        function onPostTrackChanged(){service.syncPosition();}
    }
    Timer {interval:25;repeat:true;running:service.enabled && !!service.player && service.player.isPlaying && service.player.positionSupported;onTriggered:service.syncPosition()}
    function retry() {
        if(!key) return;
        refreshRequested=true;
        if(query.running) return;
        state={status:"loading",lines:[],plain:""};
        debounce.restart();
    }
    function startLookup() {
        if(!key || query.running) return;
        if(Date.now()<cooldownUntil) { state={status:"rate_limited",message:"Lyrics service is busy. Try again later.",lines:[],plain:""}; return; }
        query.requestKey=key;
        query.payload=JSON.stringify(Object.assign({},request,{refresh:refreshRequested}))+"\n";
        refreshRequested=false;
        query.stdinEnabled=true;
        query.running=true;
    }
    Timer { id:debounce; interval:650; onTriggered:service.startLookup() }
    Process {
        id:query
        property string requestKey:""
        property string payload:""
        command:["timeout","--kill-after=1s","22s","python3",Quickshell.shellDir+"/lyrics.py"]
        stdinEnabled:true
        onStarted: { write(payload);payload="";stdinEnabled=false; }
        stdout:StdioCollector { onStreamFinished: {
            if(query.requestKey !== service.key) return;
            try {
                let value=JSON.parse(text);
                if(!value || typeof value.status !== "string" || !Array.isArray(value.lines)) throw new Error("Invalid lyrics response");
                service.state=value;
                if(value.status === "rate_limited") service.cooldownUntil=Date.now()+Math.max(1,Number(value.retryAfter) || 60)*1000;
            } catch(e) { service.state={status:"offline",message:"Lyrics could not load. Try again.",lines:[],plain:""}; }
        } }
        onExited:if(service.key && (requestKey !== service.key || service.refreshRequested)) debounce.restart()
    }
    Component.onCompleted: {if(key)debounce.restart();publish();}
}
