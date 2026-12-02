import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import ".." as Notch

// Isolated integration harness: never touches real playback or real offsets.
ShellRoot {
    id: test
    property int ticks: 0
    property bool finished: false
    property bool failed: false
    property var results: []
    FileView {id:report;path:"/tmp/permen-lyrics-test-report.json";printErrors:false;atomicWrites:true}
    function finish() {
        report.setText(JSON.stringify({failed:failed,results:results}));
        report.waitForJob();
        finished=true;Qt.quit();
    }
    PanelWindow {
        implicitWidth: 1; implicitHeight: 1; color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "permen-lyrics-test"
        mask: Region {}
    }
    function check(condition, name) {
        results=results.concat([{passed:!!condition,name:name}]);
        if (!condition) { console.error("FAIL: " + name); failed = true; }
        else console.log("PASS: " + name);
    }
    QtObject {
        id: fake
        property string trackTitle: "Timing fixture"
        property string trackArtist: "Permen Test"
        property string trackAlbum: ""
        property bool lengthSupported: true
        property real length: 30
        property var metadata: ({"xesam:url": "file:///tmp/permen-lyrics-timing-fixture.wav"})
        property string dbusName: "test.fixture"
        property int uniqueId: 1
        property bool positionSupported: true
        property bool isPlaying: true
        property real position: 0
    }
    Notch.LyricsService { publishLive:false;
        id: lyrics
        player: fake; enabled: true
        timingPath: "/tmp/permen-lyrics-test-offsets.json"
    }
    Timer {
        interval: 100; repeat: true; running: !test.finished
        onTriggered: {
            test.ticks++;
            if (test.ticks > 100) {
                test.check(false, "local lookup timed out: " + lyrics.state.status);
                test.finish(); return;
            }
            if (lyrics.state.status !== "ready") return;
            test.check(lyrics.canTime && lyrics.state.lines.length === 3, "local LRC loaded and timed");
            test.check(lyrics.lineIndex === -1, "intro before first timestamp");
            fake.position = 2; lyrics.syncPosition();
            test.check(lyrics.lineIndex === 0, "exact first timestamp");
            fake.position = 5; lyrics.syncPosition();
            test.check(lyrics.lineIndex === 1, "second timestamp");
            fake.position = 3; lyrics.syncPosition();
            test.check(lyrics.lineIndex === 0, "seek backward recomputes line");
            fake.isPlaying = false;
            test.check(lyrics.lineIndex === 0, "pause preserves current line");
            lyrics.adjust(2);
            test.check(lyrics.offset === 2 && lyrics.lineIndex === 1, "positive offset advances lyric");
            lyrics.adjust(99);
            test.check(lyrics.offset === 30, "offset bounded at 30 seconds");
            lyrics.reset();
            test.check(lyrics.offset === 0 && lyrics.lineIndex === 0, "reset restores original timing");
            fake.positionSupported = false;
            test.check(!lyrics.canTime && lyrics.lineIndex === -1, "unsupported position never claims sync");
            fake.positionSupported = true;
            fake.position = 10; lyrics.syncPosition();
            const snapshot = JSON.parse(lyrics.snapshot());
            test.check(snapshot.lineIndex === 2 && snapshot.position === 10, "IPC snapshot matches shared clock");
            lyrics.enabled = false;
            test.check(lyrics.state.status === "idle" && lyrics.lineIndex === -1, "disable clears stale lines");
            console.log(test.failed ? "TIMING TESTS FAILED" : "ALL TIMING TESTS PASSED");
            test.finish();
        }
    }
}