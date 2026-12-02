pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// A reader of the notch clock, never a second lyrics provider or media clock.
//
// The notch (z4u10-host-notch) is the only lyrics provider. It writes a small feed to
// $XDG_RUNTIME_DIR/permen-lyrics-live.json whenever lyrics, offset, play state or the
// position anchor change (seeks included), stamped with `sampledAt` (epoch ms).
// Here we extrapolate the position from that stamp with the same wall clock and pick the
// line with the same rule as the notch, so both show the same line at the same moment
// without polling or IPC latency. Timing edits still go through the notch's IPC.
Singleton {
    id: bridge
    property int readers: 0
    property var state: emptyState("offline")
    readonly property string status: state.status
    readonly property bool polling: readers > 0
    readonly property bool inFlight: false
    property var feed: null
    property var actionQueue: []
    property string actionError: ""
    readonly property bool actionBusy: action.running || actionQueue.length > 0
    readonly property string livePath: Quickshell.env("XDG_RUNTIME_DIR") + "/permen-lyrics-live.json"

    function emptyState(status) {
        return {status: status, lines: [], plain: "", synced: false, source: "",
            position: 0, lineIndex: -1, currentLine: "", nextLine: "", previousLine: "",
            offset: 0, trackTitle: "", trackArtist: "", playing: false,
            canTime: false, trackKey: "", message: ""};
    }

    function offline() { feed = null; state = emptyState("offline"); }

    // Same clock as the notch: anchor + elapsed wall time while playing.
    function positionNow(f) {
        if (!f) return 0;
        return f.playing ? f.position + Math.max(0, Date.now() - f.sampledAt) / 1000 * (f.rate || 1) : f.position;
    }
    // Same line rule as the notch's LyricsService.lineIndex.
    function lineAt(lines, now) {
        let low = 0, high = lines.length;
        while (low < high) { const mid = (low + high) >> 1; if (lines[mid].time <= now) low = mid + 1; else high = mid; }
        return low - 1;
    }

    function applyFeed(text) {
        let value;
        try {
            value = JSON.parse(text);
            if (!value || typeof value.status !== "string" || !Array.isArray(value.lines) || !isFinite(value.sampledAt))
                throw new Error("Invalid feed");
        } catch (error) { offline(); return; }
        if (value.sampledAt === lastSampledAt && feed) return;   // unchanged since last read
        lastSampledAt = value.sampledAt;
        // Stable array identity is essential: rebuilding lyric delegates would cancel
        // the verse motion and make it jump instead.
        if (state && value.trackKey === state.trackKey && JSON.stringify(value.lines) === JSON.stringify(state.lines))
            value.lines = state.lines;
        feed = value;
        tick(true);
    }

    // Recompute the live line; only replace `state` when something visible changed.
    function tick(force) {
        const f = feed;
        if (!f) return;
        const lines = f.lines || [];
        const pos = positionNow(f);
        const idx = f.canTime ? lineAt(lines, pos + (f.offset || 0)) : -1;
        if (!force && idx === state.lineIndex && f.trackKey === state.trackKey) return;
        const line = i => i >= 0 && i < lines.length ? String(lines[i].text || "") : "";
        state = Object.assign(emptyState(f.status), {
            status: f.status, lines: lines, plain: f.plain || "", synced: f.synced === true, source: f.source || "",
            position: pos, lineIndex: idx,
            currentLine: f.canTime ? (idx >= 0 ? line(idx) : "Intro · menunggu vokal") : "",
            previousLine: f.canTime && idx > 0 ? line(idx - 1) : "",
            nextLine: f.canTime ? line(idx + 1) : "",
            offset: f.offset || 0, trackTitle: f.trackTitle || "", trackArtist: f.trackArtist || "",
            playing: f.playing === true, canTime: f.canTime === true, trackKey: f.trackKey || "", message: f.message || ""
        });
    }

    // The notch replaces the file atomically (new inode), which can drop an inotify
    // watch after the first change. So besides watching, re-read this tiny local file
    // every 200 ms while someone shows lyrics (in-process read, no subprocess).
    property double lastSampledAt: -1
    FileView {
        id: live
        path: bridge.livePath
        watchChanges: bridge.polling
        printErrors: false
        onFileChanged: if (bridge.polling) reload()
        onLoaded: if (bridge.polling) bridge.applyFeed(text())
        onLoadFailed: if (bridge.polling) bridge.offline()
    }
    Timer { interval: 200; repeat: true; running: bridge.polling; onTriggered: live.reload() }

    onPollingChanged: if (polling) { state = emptyState("loading"); lastSampledAt = -1; live.reload(); }

    // 60 Hz line check while a synced song plays; idle otherwise.
    Timer {
        interval: 16; repeat: true
        running: bridge.polling && !!bridge.feed && bridge.feed.playing && bridge.feed.canTime
        onTriggered: bridge.tick(false)
    }

    function enqueue(method, argument) {
        if (!["adjust", "reset", "retry"].includes(method)) return;
        if (method === "adjust" && (!isFinite(argument) || !state.canTime)) return;
        if (actionQueue.length >= 32) return;
        actionQueue = actionQueue.concat([{method: method, argument: argument, key: state.trackKey}]);
        runNextAction();
    }
    function adjust(delta) { enqueue("adjust", delta); }
    function reset() { enqueue("reset", 0); }
    function retry() { enqueue("retry", 0); }
    function refresh() { live.reload(); }

    function runNextAction() {
        if (action.running || actionQueue.length === 0) return;
        const next = actionQueue[0];
        actionQueue = actionQueue.slice(1);
        // Do not apply a queued timing edit to a newly selected track.
        if (next.method !== "retry" && next.key !== state.trackKey) {
            Qt.callLater(runNextAction);
            return;
        }
        let args = ["/usr/bin/qs", "-c", "z4u10-host-notch", "ipc", "call", "lyrics", next.method];
        if (next.method === "adjust") args.push(String(next.argument));
        action.command = args;
        actionError = "";
        action.running = true;
        actionWatchdog.restart();
    }

    Process {
        id: action
        onExited: (exitCode, exitStatus) => {
            actionWatchdog.stop();
            if (exitCode !== 0 || exitStatus !== 0) {
                if (!bridge.actionError) bridge.actionError = "Perintah lirik gagal.";
            } else bridge.actionError = "";
            Qt.callLater(bridge.runNextAction);
        }
    }
    Timer {
        id: actionWatchdog
        interval: 2000
        onTriggered: {
            bridge.actionQueue = [];
            bridge.actionError = "Perintah lirik melewati batas waktu.";
            action.running = false;
        }
    }
}
