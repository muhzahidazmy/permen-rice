import QtQuick

Column {
    spacing: 22
    Text { width: parent.width; text: "Ruang berbeda, ritme berbeda."; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:22; font.weight:Font.DemiBold; color:Theme.ink }
    Repeater {
        model: [{id:"kerja",name:"Kerja",description:"Terminal + file manager. Mulai dari workspace khusus."},{id:"jelajah",name:"Jelajah",description:"Ruang browser tanpa mencampur jendela kerja."},{id:"santai",name:"Santai",description:"Workspace kosong untuk wallpaper dan musik."}]
        Column {
            required property var modelData
            width: parent.width; spacing: 8
            Row {
                spacing: 16
                ActionButton { text: "Buka " + modelData.name; enabled:!Workflows.busy; onClicked:Workflows.activate(modelData.id) }
                Text { width: 400; height:42; verticalAlignment:Text.AlignVCenter; text:modelData.description; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:15; color:Theme.muted }
            }
            Rectangle { width:parent.width; height:1; color:"#D3D9DE" }
        }
    }
    Text { width:parent.width; text:Workflows.message; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:15; color:Theme.muted }
    ActionButton { text:"Lihat semua workspace"; onClicked:{Desktop.close(); Qt.callLater(function(){ Niri.overview(); });} }
}