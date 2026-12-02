pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: capture

    readonly property string script: Quickshell.shellDir + "/scripts/capture.py"
    property bool recording: false
    property int seconds: 0
    property string message: "Memeriksa capture…"
    property string lastFile: ""
    property bool stopping: false
    property var pending: []
    signal annotateRequested(string path)
    readonly property bool busy: job.running || launchDelay.running || stopping || (recorder.running && !recording)
    property var availability: ({region:false, full:false, window:false, recording:false,
        audio:false, annotation:false, screencopy:false, reason:"Memeriksa alat capture…"})

    function shoot(kind) {
        if (!["region", "full", "window"].includes(kind) || !availability[kind] || busy || recorder.running) return;
        message = kind === "region" ? "Pilih area di UI niri; Esc untuk batal…" : "Menyimpan screenshot…";
        pending = ["screenshot", kind];
        hideShell();
        launchDelay.restart();
    }
    function annotateLast() {
        if (!availability.annotation || busy || recording || !lastFile.toLowerCase().endsWith(".png")) return;
        hideShell();
        annotateRequested(lastFile);
    }
    function hideShell() {
        Desktop.close();
        Control.open = false;
        Launcher.open = false;
        Notifs.centerOpen = false;
    }
    function startRecording(audio) {
        if (!availability.recording || busy || recorder.running) return;
        if (audio && !availability.audio) { message = "Recording dengan audio tidak tersedia."; return; }
        message = audio ? "Memulai recording dengan audio…" : "Memulai recording tanpa audio…";
        pending = ["start-recording", audio ? "true" : "false"];
        seconds = 0;
        hideShell();
        launchDelay.restart();
    }
    function stop() {
        if (!recorder.running || stopping) return;
        message = "Menghentikan dan menyelesaikan berkas…";
        stopping = true;
        recorder.write("stop\n");
    }
    function refresh() {
        if (!busy && !recorder.running) {
            job.command = ["python3", script, "status"];
            job.running = true;
        }
    }
    function consume(raw) {
        try {
            const result = JSON.parse(raw);
            if (result.availability !== undefined) availability = result.availability;
            if (result.availability !== undefined && message === "Memeriksa capture…") message = "Capture siap. Pilih tindakan.";
            if (result.recording !== undefined) recording = result.recording;
            if (result.seconds !== undefined) seconds = result.seconds;
            if (result.file) lastFile = result.file;
            if (result.message) message = result.message;
            if (result.ok === false && result.message) message = result.message;
        } catch (error) {
            message = "Capture memberi respons yang tidak valid.";
        }
    }

    Component.onCompleted: refresh()
    Timer {
        id: launchDelay
        interval: 260 // DesktopWindow's exit takes 140 ms; do not capture our UI.
        onTriggered: {
            if (capture.pending[0] === "start-recording") {
                recorder.command = ["python3", capture.script].concat(capture.pending);
                recorder.running = true;
            } else {
                job.command = ["python3", capture.script].concat(capture.pending);
                job.running = true;
            }
            capture.pending = [];
        }
    }
    Process {
        id: job
        command: ["python3", capture.script, "status"]
        stdout: StdioCollector { onStreamFinished: capture.consume(text) }
    }
    Process {
        id: recorder
        stdinEnabled: true
        stdout: SplitParser { onRead: data => capture.consume(data) }
        onExited: {
            capture.recording = false;
            capture.stopping = false;
            capture.seconds = 0;
        }
    }
}
