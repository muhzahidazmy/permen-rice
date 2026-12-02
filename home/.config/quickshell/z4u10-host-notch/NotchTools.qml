import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
Item {
    id:tools
    required property var shell
    property string page:"shelf"
    property bool active:false
    readonly property var service:shell.notch
    property bool dragInProgress:false
    // Pagination replaces scrolling: every entry stays reachable via prev/next.
    property int shelfPage:0
    property int reminderPage:0
    readonly property int shelfPageSize:3
    readonly property int reminderPageSize:1
    readonly property int shelfCount:service.state.shelf.length
    readonly property int reminderCount:service.state.reminders.length
    readonly property int shelfPages:Math.max(1,Math.ceil(shelfCount/Math.max(1,shelfPageSize)))
    readonly property int reminderPages:Math.max(1,Math.ceil(reminderCount/Math.max(1,reminderPageSize)))
    readonly property int shelfSafe:Math.max(0,Math.min(shelfPages-1,shelfPage))
    readonly property int reminderSafe:Math.max(0,Math.min(reminderPages-1,reminderPage))
    readonly property var shelfWindow:service.state.shelf.slice(shelfSafe*shelfPageSize,shelfSafe*shelfPageSize+shelfPageSize)
    readonly property var reminderWindow:service.state.reminders.slice(reminderSafe*reminderPageSize,reminderSafe*reminderPageSize+reminderPageSize)
    onShelfCountChanged:if(shelfPage>shelfPages-1)shelfPage=shelfPages-1
    onReminderCountChanged:if(reminderPage>reminderPages-1)reminderPage=reminderPages-1
    onPageChanged:{shelfPage=0;reminderPage=0;}
    readonly property bool containsFileDrag:shelfDrop.containsDrag
    onDragInProgressChanged:shell.notchDragging=dragInProgress
    Connections { target:tools.service
        function onActionCompleted(request) { if(request.action === "reminder-add" && reminderTitle.text === request.title)reminderTitle.clear(); }
    }
    FileDialog { id:picker; title:"Add files to the notch shelf"; fileMode:FileDialog.OpenFiles
        onVisibleChanged:tools.shell.nativeDialogOpen=picker.visible
        onAccepted:tools.service.act({action:"shelf-add",urls:selectedFiles.map(url=>url.toString())})
    }
    function pickFiles() { shell.pinNotch(); picker.open(); }
    ColumnLayout { id:toolsColumn; anchors.fill:parent; spacing:10
        RowLayout { visible:tools.page !== "mirror"; Layout.fillWidth:true
            RiceText { text:({shelf:"File shelf",calendar:"Calendar & reminders",focus:"Focus timer",system:"System",mirror:"Mirror"})[tools.page] || ""; color:"#f4f5fa"; font.pixelSize:17; font.weight:Font.DemiBold; Layout.fillWidth:true }
            NotchButton { visible:tools.page === "shelf"; iconName:"plus"; label:"Add files"; onClicked:tools.pickFiles() }
            NotchButton { visible:tools.page === "system"; iconName:"settings"; label:"Open settings"; onClicked:tools.shell.openSettings("power") }
        }
        RiceText { visible:tools.service.message.length>0; text:tools.service.message; color:"#ff9cab"; font.pixelSize:11; wrapMode:Text.Wrap; Layout.fillWidth:true }
        Item { id:toolsPage; Layout.fillWidth:true; Layout.fillHeight:true
            ColumnLayout { anchors.fill:parent; visible:tools.page === "shelf"; spacing:8
                Rectangle { visible:tools.service.state.shelf.length===0; Layout.fillWidth:true; Layout.fillHeight:true; radius:14; color:shelfDrop.containsDrag ? "#1e2b48" : "#151922"; border.color:shelfDrop.containsDrag ? "#779aff" : "#2b3240"
                    Column { anchors.centerIn:parent; spacing:10; width:parent.width-32
                        Icon { anchors.horizontalCenter:parent.horizontalCenter; name:"folder"; tone:"light"; width:28; height:28 }
                        RiceText { text:"Drop files here"; color:"#f4f5fa"; width:parent.width; horizontalAlignment:Text.AlignHCenter }
                        RiceText { text:"Or use + to choose files"; color:"#9299a9"; font.pixelSize:11; width:parent.width; horizontalAlignment:Text.AlignHCenter }
                    }
                }
                // Bounded, non-scrolling page: at most shelfPageSize rows plus a pager row.
                ColumnLayout { visible:tools.shelfCount>0; Layout.fillWidth:true; Layout.fillHeight:true; spacing:6
                    Repeater { model:tools.shelfWindow
                        delegate:Rectangle { id:fileRow; required property var modelData; Layout.fillWidth:true; Layout.preferredHeight:52; radius:11; color:"#171b23"
                            RowLayout { anchors.fill:parent; anchors.leftMargin:12; anchors.rightMargin:5; spacing:10
                                Icon { name:fileRow.modelData.folder ? "folder" : "file"; tone:"light"; Layout.preferredWidth:21; Layout.preferredHeight:21
                                    Drag.source:fileRow; Drag.dragType:Drag.Automatic; Drag.supportedActions:Qt.CopyAction; Drag.mimeData:({"text/uri-list":fileRow.modelData.url+"\r\n"}); Drag.active:fileDrag.active
                                    DragHandler { id:fileDrag; target:null; enabled:fileRow.modelData.available; onActiveChanged:tools.dragInProgress=active }
                                }
                                ColumnLayout { Layout.fillWidth:true; spacing:3
                                    RiceText { text:fileRow.modelData.name; color:fileRow.modelData.available ? "#f4f5fa" : "#9299a9"; font.pixelSize:12; Layout.fillWidth:true; elide:Text.ElideMiddle }
                                    RiceText { text:fileRow.modelData.available ? "Drag icon · reveal or copy" : "File moved or removed"; color:"#9299a9"; font.pixelSize:10 }
                                }
                                NotchButton { iconName:"folder"; label:"Reveal file in Files"; enabled:fileRow.modelData.available; onClicked:{tools.service.act({action:"shelf-reveal",id:fileRow.modelData.id});tools.shell.closeNotch();} }
                                NotchButton { iconName:"copy"; label:"Copy file to clipboard"; enabled:fileRow.modelData.available; onClicked:tools.service.act({action:"shelf-copy",id:fileRow.modelData.id}) }
                                NotchButton { iconName:"close"; label:"Remove from shelf"; onClicked:tools.service.act({action:"shelf-remove",id:fileRow.modelData.id}) }
                            }
                        }
                    }
                    Item { Layout.fillWidth:true; Layout.fillHeight:true; visible:tools.shelfWindow.length<tools.shelfPageSize }
                    RowLayout { visible:tools.shelfPages>1; Layout.fillWidth:true; spacing:8; Layout.preferredHeight:32
                        NotchButton { iconName:"previous"; label:"Previous shelf page"; enabled:tools.shelfSafe>0; onClicked:tools.shelfPage=tools.shelfSafe-1 }
                        RiceText { text:(tools.shelfSafe+1)+" / "+tools.shelfPages; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true; horizontalAlignment:Text.AlignHCenter }
                        NotchButton { iconName:"next"; label:"Next shelf page"; enabled:tools.shelfSafe<tools.shelfPages-1; onClicked:tools.shelfPage=tools.shelfSafe+1 }
                    }
                }
                RiceText { visible:tools.service.notice.length>0; text:tools.service.notice; color:"#7ee2b0"; font.pixelSize:11 }
                RiceText { text:tools.service.state.shelf.length+" / 24 items · originals stay in place"; color:"#9299a9"; font.pixelSize:11 }
            }
            ColumnLayout { anchors.fill:parent; visible:tools.page === "calendar"; spacing:8
                // Calendar + one reminder row + pager fit the fixed body without scrolling.
                RiceCalendar { id:calendar; dark:true; today:tools.shell.now; Layout.fillWidth:true; Layout.preferredHeight:196; onDateSelected:tools.shell.pinNotch() }
                NotchField { id:reminderTitle; Layout.fillWidth:true; Layout.preferredHeight:34; placeholderText:"Reminder for "+Qt.formatDate(calendar.selected,"d MMM"); maximumLength:100; Accessible.name:"Reminder title"; onActiveFocusChanged:if(activeFocus)tools.shell.pinNotch() }
                RowLayout { Layout.fillWidth:true; Layout.preferredHeight:34
                    NotchField { id:reminderTime; Layout.preferredWidth:80; Layout.preferredHeight:34; text:Qt.formatTime(new Date(Date.now()+3600000),"hh:mm"); maximumLength:5; placeholderText:"HH:mm"; Accessible.name:"Reminder time (24 hour)"; inputMethodHints:Qt.ImhTime; onActiveFocusChanged:if(activeFocus)tools.shell.pinNotch() }
                    RiceText { text:"Local time"; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true }
                    Button { text:"Add reminder"; padding:10; Accessible.name:text; enabled:reminderTitle.text.trim().length>0 && /^([01]\d|2[0-3]):[0-5]\d$/.test(reminderTime.text)
                        contentItem:RiceText { text:parent.text; color:"#f4f5fa"; font.pixelSize:11 }
                        background:Rectangle { radius:10; color:parent.down ? "#1b46cf" : parent.enabled ? "#245bff" : "#252b38"; border.color:parent.visualFocus ? "#a8bcff" : "transparent" }
                        onClicked:{let t=reminderTime.text.split(":");let d=new Date(calendar.selected);d.setHours(Number(t[0]),Number(t[1]),0,0);tools.service.act({action:"reminder-add",title:reminderTitle.text,at:d.getTime()/1000});}
                    }
                }
                ColumnLayout { Layout.fillWidth:true; Layout.preferredHeight:76; spacing:2
                    Repeater { model:tools.reminderWindow
                        delegate:RowLayout { required property var modelData; Layout.fillWidth:true; Layout.preferredHeight:40
                            Icon { name:modelData.fired ? "check" : "bell"; tone:"light"; Layout.preferredWidth:16; Layout.preferredHeight:16 }
                            ColumnLayout { Layout.fillWidth:true; spacing:2
                                RiceText { text:modelData.title; color:"#f4f5fa"; font.pixelSize:11; Layout.fillWidth:true; elide:Text.ElideRight }
                                RiceText { text:Qt.formatDateTime(new Date(modelData.at*1000),"d MMM · hh:mm")+(modelData.fired ? " · Done" : ""); color:"#9299a9"; font.pixelSize:10 }
                            }
                            NotchButton { iconName:"close"; label:"Remove reminder"; onClicked:tools.service.act({action:"reminder-remove",id:modelData.id}) }
                        }
                    }
                    RiceText { visible:tools.reminderCount===0; text:"No reminders · saved on this device"; color:"#9299a9"; font.pixelSize:11 }
                    RowLayout { visible:tools.reminderPages>1; Layout.fillWidth:true; spacing:8; Layout.preferredHeight:32
                        NotchButton { iconName:"previous"; label:"Previous reminders page"; enabled:tools.reminderSafe>0; onClicked:tools.reminderPage=tools.reminderSafe-1 }
                        RiceText { text:(tools.reminderSafe+1)+" / "+tools.reminderPages; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true; horizontalAlignment:Text.AlignHCenter }
                        NotchButton { iconName:"next"; label:"Next reminders page"; enabled:tools.reminderSafe<tools.reminderPages-1; onClicked:tools.reminderPage=tools.reminderSafe+1 }
                    }
                }
            }
            ColumnLayout { anchors.fill:parent; visible:tools.page === "focus"; spacing:12
                Item { Layout.fillHeight:true }
                RiceText {
                    objectName:"focusCountdown"
                    text:String(Math.floor(tools.service.remaining/60)).padStart(2,"0")+":"+String(tools.service.remaining%60).padStart(2,"0")
                    color:"#f4f5fa"; font.pixelSize:52; font.weight:Font.Normal
                    font.letterSpacing:-1; font.features:({"tnum":1})
                    Layout.alignment:Qt.AlignHCenter
                }
                RiceText {
                    text:tools.service.state.timer.running ? "Stay with one thing." : tools.service.state.timer.done ? "Focus complete. Take a break." : tools.service.remaining>0 ? "Paused · ready when you are" : "Make room for deep work."
                    color:"#a0a0aa"; font.pixelSize:12; Layout.fillWidth:true
                    horizontalAlignment:Text.AlignHCenter; wrapMode:Text.Wrap
                }
                RowLayout { Layout.alignment:Qt.AlignHCenter; spacing:8
                    Repeater { model:[5,25,50]
                        Button {
                            id:preset; required property int modelData
                            objectName:"focusPreset"+modelData
                            text:modelData+" min"; implicitWidth:82; implicitHeight:36; padding:8; hoverEnabled:true
                            Accessible.name:"Start "+text+" focus"
                            contentItem:RiceText { text:preset.text; color:"#ebebf0"; font.pixelSize:12; font.weight:Font.Medium; horizontalAlignment:Text.AlignHCenter }
                            background:Rectangle {
                                radius:10; antialiasing:true
                                color:preset.down ? "#38383f" : preset.hovered ? "#2b2b32" : "#1e1e24"
                                border.width:preset.visualFocus ? 1 : 0; border.color:"#a8bfff"
                                Behavior on color { ColorAnimation { duration:120 } }
                            }
                            onClicked:tools.service.act({action:"timer-start",minutes:modelData})
                        }
                    }
                }
                RowLayout {
                    objectName:"focusActions"
                    visible:tools.service.remaining>0 || tools.service.state.timer.done === true
                    Layout.alignment:Qt.AlignHCenter; spacing:12
                    NotchButton { iconName:tools.service.state.timer.running ? "pause" : "play"; label:tools.service.state.timer.running ? "Pause focus" : "Resume focus"; accent:true; enabled:tools.service.remaining>0; onClicked:tools.service.act({action:tools.service.state.timer.running ? "timer-pause" : "timer-resume"}) }
                    NotchButton { iconName:"restart"; label:"Reset focus timer"; onClicked:tools.service.act({action:"timer-reset"}) }
                }
                Item { Layout.fillHeight:true }
            }
            ColumnLayout { id:systemContent; anchors.fill:parent; visible:tools.page === "system"; spacing:12
                RowLayout { Layout.fillWidth:true; spacing:10
                    Icon { name:"battery"; tone:"light" }
                    RiceText { text:tools.shell.status.batteryPercent == null ? "External power / no battery" : tools.shell.status.batteryPercent+"% · "+(tools.shell.status.batteryState || "Battery"); color:"#f4f5fa"; font.pixelSize:12; Layout.fillWidth:true }
                }
                RowLayout { id:volumeRow; Layout.fillWidth:true; Icon { name:"audio"; tone:"light" }
                    CobaltSlider { id:volumeSlider; Layout.fillWidth:true; enabled:tools.shell.status.volume != null; liveValue:tools.shell.status.volume || 0; Accessible.name:"Notch output volume"; onMoved:tools.shell.live.setVolume(value) }
                    RiceText { id:volumeLabel; text:tools.shell.status.volume == null ? "—" : tools.shell.status.audio === "Senyap" ? "Muted" : tools.shell.status.volume+"%"; color:"#a4aaba"; font.pixelSize:11; Layout.preferredWidth:42; horizontalAlignment:Text.AlignRight }
                }
                RowLayout { Layout.fillWidth:true; Icon { name:"sun"; tone:"light" }
                    CobaltSlider { Layout.fillWidth:true; enabled:tools.shell.status.brightness != null; liveValue:tools.shell.status.brightness || 0; Accessible.name:"Notch screen brightness"; onMoved:tools.shell.live.setBrightness(value) }
                    RiceText { text:tools.shell.status.brightness == null ? "—" : tools.shell.status.brightness+"%"; color:"#a4aaba"; font.pixelSize:11; Layout.preferredWidth:42; horizontalAlignment:Text.AlignRight }
                }
                Rectangle { Layout.fillWidth:true; height:1; color:"#252c38" }
                RowLayout { Layout.fillWidth:true
                    Icon { name:"lock"; tone:"light" }
                    ColumnLayout { Layout.fillWidth:true; spacing:4
                        RiceText { text:tools.shell.status.vpn ? "VPN connected" : "VPN not connected"; color:"#f4f5fa"; font.pixelSize:12 }
                        RiceText { text:tools.shell.status.vpn || "Manage connections in Settings"; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true; elide:Text.ElideRight }
                    }
                    NotchButton { iconName:"chevron"; label:"Network and VPN settings"; onClicked:tools.shell.openSettings("network") }
                }
                Item { Layout.fillHeight:true }
                RiceText { text:tools.shell.status.brightness == null ? "Brightness needs a supported backlight device." : "Changes also appear briefly in the compact notch."; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true; wrapMode:Text.Wrap }
            }
            Loader { anchors.fill:parent; active:tools.active && tools.page === "mirror"; source:"NotchMirror.qml"; onLoaded:item.active=true }
        }
    }
    DropArea { id:shelfDrop; anchors.fill:parent; enabled:tools.page === "shelf"
        onEntered:drag=>{drag.accepted=drag.hasUrls;}
        onDropped:drop=>{if(drop.hasUrls){tools.service.act({action:"shelf-add",urls:drop.urls.map(url=>url.toString())});drop.acceptProposedAction();}}
    }
}
