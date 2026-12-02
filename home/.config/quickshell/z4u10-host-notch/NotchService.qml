import QtQuick
import Quickshell.Io
Item {
    id:service
    visible:false
    property var state:({shelf:[],reminders:[],timer:{}})
    property var pending:[]
    property string message:""
    property string notice:""
    signal actionCompleted(var request)
    Timer { id:noticeTimer; interval:3000; onTriggered:service.notice="" }
    property bool busy:false
    property double now:Date.now()/1000
    readonly property int remaining:Math.max(0,Math.ceil(state.timer.running ? state.timer.deadline-now : state.timer.remaining || 0))
    function act(data) { if(pending.length>=24) { message="Please wait for the current action.";return; } pending=pending.concat([data]); pump(); }
    function pump() {
        if(query.running || busy || !pending.length)return;
        busy=true;query.request=pending[0];query.payload=JSON.stringify(query.request)+"\n";pending=pending.slice(1);query.stdinEnabled=true;query.running=true;
    }
    Process { id:query; property var request:({}); property string payload:""; property string response:""; command:["timeout","10s","z4u10-notch"]; stdinEnabled:true
        onStarted:{response="";write(payload);payload="";stdinEnabled=false;}
        stdout:StdioCollector { onStreamFinished:query.response=text }
        onExited: {
            try { let result=JSON.parse(response); if(result.ok) { service.state=result;if(request.action !== "snapshot")service.message="";service.actionCompleted(request);if(request.action === "shelf-copy"){service.notice="File copied · paste it in Files";noticeTimer.restart();} } else service.message=result.message || "Action could not be completed."; }
            catch(e) { service.message="Notch service is unavailable. Try again."; }
            service.now=Date.now()/1000;service.busy=false;service.pump();
        }
    }
    Timer { interval:1000; running:true; repeat:true; onTriggered:service.now=Date.now()/1000 }
    Timer { interval:5000; running:true; repeat:true; onTriggered:if(!service.busy && !service.pending.length)service.act({action:"snapshot"}) }
    Component.onCompleted:act({action:"snapshot"})
}
