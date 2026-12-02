import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: window
    anchors { top:true; bottom:true; left:true; right:true }
    color:"transparent"; visible:pop.needed
    exclusionMode:ExclusionMode.Ignore
    WlrLayershell.layer:WlrLayer.Overlay
    WlrLayershell.namespace:"permen-desktop-tools"
    WlrLayershell.keyboardFocus:Desktop.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    MouseArea { anchors.fill:parent; onClicked:Desktop.close() }
    Rectangle { anchors.fill:parent; color:Theme.ink; opacity:Desktop.opened ? .32 : 0 }
    PopIn {
        id:pop
        shown:Desktop.opened; fromScale:.98; fromY:12
        width:Math.min(820, window.width - 40);height:Math.min(760,window.height - 80)
        x:(window.width-width)/2;y:(window.height-height)/2
        MouseArea { anchors.fill:parent }
        Tile {
            anchors.fill:parent;radius:26
            focus:Desktop.opened
            Keys.onEscapePressed:Desktop.close()
            Text { x:28;y:24;text:({settings:"Pengaturan",workflows:"Workspace",help:"Pintasan & bantuan",capture:"Capture"})[Desktop.page];font.family:Theme.font;font.pixelSize:28;font.weight:Font.Bold;color:Theme.ink }
            ActionButton { anchors.right:parent.right;anchors.rightMargin:24;y:22;text:"Tutup";onClicked:Desktop.close() }
            Row {
                x:28;y:82;spacing:10
                Repeater {
                    model:[{key:"settings",name:"Tampilan"},{key:"workflows",name:"Workspace"},{key:"capture",name:"Capture"},{key:"help",name:"Bantuan"}]
                    ActionButton {required property var modelData;text:modelData.name;selected:Desktop.page===modelData.key;onClicked:Desktop.page=modelData.key}
                }
            }
            Flickable {
                id:scroll
                x:28;y:148;width:parent.width-56;height:parent.height-176
                contentHeight:loader.item ? loader.item.implicitHeight || loader.item.height : 0
                clip:true;boundsBehavior:Flickable.StopAtBounds
                Loader {
                    id:loader;width:scroll.width
                    source:({settings:"SettingsPage.qml",workflows:"WorkflowsPage.qml",help:"HelpPage.qml",capture:"CapturePage.qml"})[Desktop.page]
                    onLoaded: { scroll.contentY=0; }
                }
            }
        }
    }
}