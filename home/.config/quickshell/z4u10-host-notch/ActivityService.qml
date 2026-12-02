import QtQuick
import Quickshell
import Quickshell.Io
Item {
    id:service
    visible:false
    property var state:({kind:"idle"})
    property bool pending:false
    function refresh() {if(query.running)pending=true;else query.running=true;}
    FileView {path:Quickshell.env("XDG_RUNTIME_DIR")+"/z4u10-activity.json";watchChanges:true;printErrors:false;onFileChanged:service.refresh()}
    FileView {path:Quickshell.env("XDG_RUNTIME_DIR")+"/z4u10-recording.json";watchChanges:true;printErrors:false;onFileChanged:service.refresh()}
    FileView {path:Quickshell.env("XDG_RUNTIME_DIR")+"/z4u10-clipboard.json";watchChanges:true;printErrors:false;onFileChanged:service.refresh()}
    // Clipboard Guard: every text copy is checked for secret shapes; only a label and hash are kept.
    Process {id:clipWatch;running:true;command:["wl-paste","--type","text","--watch","z4u10-activity","clip-check"];onExited:clipRestart.restart()}
    Timer {id:clipRestart;interval:5000;onTriggered:clipWatch.running=true}
    // Privacy Sentinel: apps capturing the camera, microphone or screen, polled from PipeWire.
    property var privacy:[]
    // Network Pulse: VPN and Wi-Fi changes become short notch events; sustained upload shows live.
    property var network:({vpn:[],wifi:null,down:0,up:0})
    property var netEvent:null
    property var upHistory:[]
    property bool uploading:false
    property bool netReady:false
    function applyNetwork(next) {
        const prev=network;
        if(netReady) {
            const added=next.vpn.filter(name => !prev.vpn.includes(name)), removed=prev.vpn.filter(name => !next.vpn.includes(name));
            const ssid=next.wifi ? next.wifi.ssid : "", oldSsid=prev.wifi ? prev.wifi.ssid : "";
            let event=null;
            if(removed.length && !next.vpn.length) event={title:"VPN disconnected",detail:removed[0]+" · traffic is no longer tunneled",tone:"warn",icon:"lock"};
            else if(added.length) event={title:"VPN connected",detail:added[0],tone:"good",icon:"lock"};
            else if(ssid && ssid !== oldSsid) event=next.wifi.open && !next.vpn.length ? {title:"Open Wi-Fi · "+ssid,detail:"Not encrypted · turn on a VPN",tone:"warn",icon:"network"} : {title:"Wi-Fi · "+ssid,detail:next.vpn.length ? "Tunneled through "+next.vpn[0] : next.wifi.open ? "Open network" : "Secured network",tone:"info",icon:"network"};
            if(event) {netEvent=event;netEventTimer.restart();}
        }
        netReady=true;network=next;
        upHistory=upHistory.concat([next.up]).slice(-24);
        uploading=upHistory.length >= 2 && upHistory.slice(-2).every(value => value > 1048576);
    }
    Timer {id:netEventTimer;interval:6000;onTriggered:service.netEvent=null}
    // Device popup: Bluetooth connections and low-battery thresholds become short events (the status OSD already covers the charger).
    property var devices:({plugged:false,battery:null,charging:false,bluetooth:[]})
    property var deviceEvent:null
    property bool devicesReady:false
    function applyDevices(next) {
        const prev=devices;
        let event=null;
        if(devicesReady) {
            const level=next.battery == null ? -1 : next.battery/100, percent=next.battery == null ? "" : next.battery+"%";
            const joined=next.bluetooth.filter(device => !prev.bluetooth.some(old => old.id === device.id));
            const left=prev.bluetooth.filter(old => !next.bluetooth.some(device => device.id === old.id));
            const audio=device => device.icon.indexOf("audio") === 0;
            if(joined.length) event={title:joined[0].name,detail:"Connected"+(joined[0].battery == null ? "" : " · battery "+joined[0].battery+"%"),icon:audio(joined[0]) ? "headphones" : "bluetooth",tone:"info",level:joined[0].battery == null ? -1 : joined[0].battery/100};
            else if(left.length) event={title:left[0].name,detail:"Disconnected",icon:audio(left[0]) ? "headphones" : "bluetooth",tone:"info",level:-1};
            else if(!next.plugged && next.battery != null && prev.battery != null && [20,10,5].some(mark => prev.battery > mark && next.battery <= mark)) event={title:"Battery low",detail:percent+" left · plug in soon",icon:"battery",tone:"warn",level:level};
        }
        devicesReady=true;devices=next;
        if(event) {deviceEvent=event;deviceEventTimer.restart();}
    }
    Timer {id:deviceEventTimer;interval:5000;onTriggered:service.deviceEvent=null}
    // One process every 2 s feeds Privacy, Network and Device popups.
    Process {id:pulseQuery;command:["z4u10-activity","pulse"]
        stdout:StdioCollector {onStreamFinished:{
            try {
                const value=JSON.parse(text);
                if(JSON.stringify(value.privacy)!==JSON.stringify(service.privacy))service.privacy=value.privacy;
                service.applyNetwork(value.network);
                service.applyDevices(value.devices);
            } catch(e) {}
        }}
    }
    Timer {interval:2000;running:true;repeat:true;triggeredOnStart:true;onTriggered:if(!pulseQuery.running)pulseQuery.running=true}
    Process {id:query;command:["z4u10-activity","state"];running:true
        stdout:StdioCollector {onStreamFinished:{try {let value=JSON.parse(text);if(JSON.stringify(value)!==JSON.stringify(service.state))service.state=value;}catch(e){service.state={kind:"idle"};}}}
        onExited:if(service.pending){service.pending=false;settle.restart();}
    }
    Timer {id:settle;interval:25;onTriggered:service.refresh()}
    // Recorder seconds and stale publisher cleanup still need a heartbeat.
    Timer {interval:1000;running:true;repeat:true;onTriggered:service.refresh()}
}
