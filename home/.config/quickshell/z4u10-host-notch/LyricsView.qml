import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
Item {
    id:view
    required property var service
    property var player:null
    property bool active:false
    property real unit:1
    readonly property real position:service.position+service.offset
    readonly property var state:service.state
    readonly property bool timed:service.canTime
    readonly property var rows:state.status !== "ready" ? [] : timed ? state.lines : String(state.plain || "").split("\n").filter(line=>line.trim().length>0).slice(0,5000).map(line=>({text:line,time:0}))
    readonly property int lineIndex:service.lineIndex
    implicitHeight:124*unit
    // No manual scrolling: the page only follows the sung line automatically.
    readonly property int pageSize:3
    readonly property int pageCount:Math.max(1,Math.ceil(rows.length/Math.max(1,pageSize)))
    property int page:0
    readonly property int safePage:Math.max(0,Math.min(pageCount-1,page))
    readonly property int windowStart:timed ? Math.max(0,lineIndex-1) : safePage*pageSize
    readonly property var windowRows:rows.slice(windowStart,windowStart+pageSize)
    component TimingButton: Button {
        id:control
        implicitHeight:26;leftPadding:10;rightPadding:10;hoverEnabled:true
        contentItem:RiceText {text:control.text;color:"#EEF0EC";font.pixelSize:10;horizontalAlignment:Text.AlignHCenter}
        background:Rectangle {radius:8;color:control.down ? "#4D5B68" : control.hovered ? "#24384B" : "#1B2B3A";border.width:control.visualFocus ? 1 : 0;border.color:"#D4FF3F"}
    }
    function followCurrent() {
        if(!active || !timed || lineIndex<0 || !String(rows[lineIndex].text || "").trim()) return;
        page=Math.floor(lineIndex/pageSize);
    }
    onActiveChanged:if(active)Qt.callLater(function(){view.followCurrent();})
    onLineIndexChanged:if(active)Qt.callLater(function(){view.followCurrent();})
    onRowsChanged:{page=0;Qt.callLater(function(){if(view.timed)view.followCurrent();});}
    ColumnLayout { anchors.fill:parent; spacing:8*view.unit
        Rectangle { Layout.fillWidth:true; height:1; color:"#252831" }
        Item { Layout.fillWidth:true; Layout.fillHeight:true
            // Swallow wheel input so the page never scrolls; the follow logic above changes pages.
            WheelHandler { acceptedDevices:PointerDevice.Mouse | PointerDevice.TouchPad; onWheel:event=>event.accepted=true }
            KaraokeLines {anchors.fill:parent;lines:view.state.lines || [];currentIndex:view.lineIndex;visible:view.timed;animated:view.active;rowHeight:58*view.unit;textSize:17*view.unit;activeColor:"#EEF0EC";inactiveColor:"#9FB2C4"
                onLineClicked:(index,time)=>{const p=view.service.player;if(p && p.canSeek && isFinite(time))p.position=Math.max(0,time-view.service.offset+0.05);}}
            ColumnLayout { anchors.fill:parent; spacing:16*view.unit;clip:true;visible:!view.timed
                Repeater { id:lyricRows; objectName:"lyricsList"; model:view.windowRows
                    RiceText {
                        required property var modelData
                        required property int index
                        readonly property int rowIndex:view.windowStart+index
                        readonly property bool hasWords:String(modelData.text || "").trim().length>0
                    Layout.fillWidth:true; Layout.preferredHeight:hasWords ? implicitHeight+12*view.unit : 0
                    visible:hasWords && view.state.status === "ready"
                    text:modelData.text || ""
                    textFormat:Text.PlainText
                    font.pixelSize:13*view.unit; font.weight:Font.Medium
                    color:view.timed && rowIndex === view.lineIndex ? "#f4f5fa" : "#9299a9"
                    horizontalAlignment:Text.AlignHCenter; wrapMode:Text.Wrap;maximumLineCount:2;elide:Text.ElideRight
                    Behavior on color { ColorAnimation { duration:220; easing.type:Easing.OutCubic } }
                    }
                }
            }
            RiceText {
                anchors.centerIn:parent; width:parent.width; visible:view.state.status !== "ready"
                text:({idle:"Play a song to see lyrics",loading:"Finding lyrics…",instrumental:"Instrumental · no lyrics",no_metadata:"This player hasn't provided a title and artist.",not_found:"No lyrics found for this recording.",offline:"Lyrics couldn't load. Local LRC files still work.",error:"Lyrics couldn't load.",rate_limited:"Lyrics service is busy. Try again later."})[view.state.status] || "Lyrics unavailable"
                color:"#a4aaba"; font.pixelSize:12*view.unit; horizontalAlignment:Text.AlignHCenter; wrapMode:Text.Wrap
            }
        }
        RowLayout { Layout.fillWidth:true; spacing:5*view.unit
            RiceText { text:view.state.source || "Lyrics"; color:"#8f96a7"; font.pixelSize:10*view.unit; Layout.fillWidth:true }
            RiceText { visible:view.state.status === "ready"; text:view.timed ? "Sinkron · "+(view.service.offset>=0 ? "+" : "")+view.service.offset.toFixed(2)+"s" : "Belum sinkron"; color:"#9FB2C4"; font.pixelSize:10*view.unit }
            Button {
                visible:["offline","error","rate_limited","not_found"].includes(view.state.status)
                text:"Retry"; implicitHeight:20; leftPadding:6; rightPadding:6
                Accessible.name:"Retry lyrics lookup"
                contentItem:RiceText { text:parent.text; color:"#d0d5e2"; font.pixelSize:10*view.unit }
                background:Rectangle { radius:5; color:parent.hovered ? "#2c303b" : "transparent"; border.width:parent.visualFocus ? 1 : 0; border.color:"#9299a9" }
                onClicked:view.service.retry()
            }
        }
        RowLayout {Layout.fillWidth:true;spacing:8*view.unit
            visible:view.state.status === "ready"
            NotchButton {visible:!view.timed;implicitWidth:26;implicitHeight:26;iconName:"previous";label:"Halaman lirik sebelumnya";enabled:view.page>0;onClicked:view.page--}
            RiceText {visible:!view.timed;text:(view.safePage+1)+" / "+view.pageCount;color:"#9FB2C4";font.pixelSize:10*view.unit}
            NotchButton {visible:!view.timed;implicitWidth:26;implicitHeight:26;iconName:"next";label:"Halaman lirik berikutnya";enabled:view.page<view.pageCount-1;onClicked:view.page++}
            Item {Layout.fillWidth:true}
            TimingButton {visible:view.timed;text:"−0.25s";Accessible.name:"Tampilkan lirik 0,25 detik lebih lambat";onClicked:view.service.adjust(-0.25)}
            TimingButton {visible:view.timed;text:"Reset";Accessible.name:"Reset penyesuaian timing lirik";onClicked:view.service.reset()}
            TimingButton {visible:view.timed;text:"+0.25s";Accessible.name:"Tampilkan lirik 0,25 detik lebih awal";onClicked:view.service.adjust(0.25)}
        }
    }
}
