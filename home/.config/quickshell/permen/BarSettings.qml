import QtQuick
import QtQuick.Controls

Column {
    id: section
    spacing: 16
    readonly property var locations: [{key:"top",name:"Atas"},{key:"bottom",name:"Bawah"},{key:"left",name:"Kiri"},{key:"right",name:"Kanan"}]
    readonly property var types: [{key:"floating",name:"Floating",detail:"Ribbon: workspace menyatu, status lebih rapi."},{key:"docked",name:"Menyatu",detail:"Satu panel utuh sepanjang tepi layar."},{key:"compact",name:"Ringkas",detail:"Launcher, workspace, dan jam di tengah."}]
    readonly property bool vertical: Settings.barLocation === "left" || Settings.barLocation === "right"

    Row {
        width: parent.width
        Text { width: parent.width - 130; height: 42; verticalAlignment: Text.AlignVCenter; text: "Bar"; font.family: Theme.font; font.pixelSize: 24; font.weight: Font.Bold; color: Theme.ink }
        ActionButton { text: "Reset bar"; onClicked: Settings.resetBar() }
    }
    Text { width: parent.width; text: "Pilih sisi dan bentuk bar. Perubahan langsung diterapkan dan tersimpan otomatis."; wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 15; color: Theme.muted }

    Text { text:"Lokasi bar";font.family:Theme.font;font.pixelSize:16;font.weight:Font.DemiBold;color:Theme.ink }
    Flow {
        width: parent.width; spacing: 8
        Repeater {
            model: section.locations
            ActionButton {
                required property var modelData
                objectName: "barLocation-" + modelData.key
                text: modelData.name; selected: Settings.barLocation === modelData.key
                Accessible.name: "Lokasi bar: " + text
                Accessible.checkable: true; Accessible.checked: selected
                onClicked: Settings.barLocation = modelData.key
            }
        }
    }
    Text { text:"Tipe bar";font.family:Theme.font;font.pixelSize:16;font.weight:Font.DemiBold;color:Theme.ink }
    Flow {
        width: parent.width; spacing: 8
        Repeater {
            model: section.types
            ActionButton {
                required property var modelData
                objectName: "barType-" + modelData.key
                text: modelData.name; selected: Settings.barType === modelData.key
                Accessible.name: "Tipe bar: " + text
                Accessible.description: modelData.detail
                Accessible.checkable: true; Accessible.checked: selected
                onClicked: Settings.barType = modelData.key
            }
        }
    }
    Text { width: parent.width; text: section.types.find(option => option.key === Settings.barType).detail; wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 14; color: Theme.muted }
    Flow {
        width:parent.width;spacing:10
        Text { width: Math.min(145,section.width); height: 42; text: "Jarak dari tepi"; verticalAlignment: Text.AlignVCenter; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        ActionButton { objectName:"barGapMinus"; text:"−"; Accessible.name:"Kurangi jarak bar"; enabled:Settings.barType!=="docked" && Settings.barGap>8; onClicked:Settings.barGap=Math.max(8,Settings.barGap-2) }
        Text { width:70;height:42;verticalAlignment:Text.AlignVCenter;horizontalAlignment:Text.AlignHCenter;text:(Settings.barType==="docked"?0:Settings.barGap)+" px";font.family:Theme.font;font.pixelSize:16;color:Theme.ink }
        ActionButton { objectName:"barGapPlus"; text:"+"; Accessible.name:"Tambah jarak bar"; enabled:Settings.barType!=="docked" && Settings.barGap<36; onClicked:Settings.barGap=Math.min(36,Settings.barGap+2) }
    }
    Text { width:parent.width;text:Settings.barType==="docked"?"Menyatu selalu menempel di tepi. Jarak sebelumnya diingat untuk tipe lain.":"Jarak bar terpisah dari jarak panel dan widget.";wrapMode:Text.Wrap;font.family:Theme.font;font.pixelSize:14;color:Theme.muted }

    Rectangle {
        id: preview
        width: parent.width; height: Math.round(width * .48)
        radius: 16; color: Theme.lav; clip: true
        border.width: 2; border.color: Theme.ink
        readonly property real factor: width / 1440
        readonly property real edge: Settings.barType === "docked" ? 0 : Settings.barGap * factor
        readonly property real thickness: (section.vertical ? 72 : Settings.barType === "floating" ? 62 : 78) * factor
        Text {
            anchors.centerIn: parent
            text: "10:24"; font.family: Theme.font; font.pixelSize: preview.width * .11; font.weight: Font.ExtraBold; color: Theme.ink
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * .68
            text: "PREVIEW · DATA ILUSTRASI"; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.ink
        }
        Item {
            id: previewSlot
            width: section.vertical ? preview.thickness : Settings.barType === "compact" ? Math.min(previewBar.implicitWidth * preview.factor, preview.width - 2 * preview.edge) : preview.width - 2 * preview.edge
            height: !section.vertical ? preview.thickness : Settings.barType === "compact" ? Math.min(previewBar.implicitHeight * preview.factor, preview.height - 2 * preview.edge) : preview.height - 2 * preview.edge
            x: section.vertical ? (Settings.barLocation === "left" ? preview.edge : preview.width - width - preview.edge) : (preview.width - width) / 2
            y: !section.vertical ? (Settings.barLocation === "top" ? preview.edge : preview.height - height - preview.edge) : (preview.height - height) / 2
            BarContent {
                id: previewBar
                objectName: "barSettingsPreview"
                width: previewSlot.width / preview.factor; height: previewSlot.height / preview.factor
                scale: preview.factor; transformOrigin: Item.TopLeft; enabled: false
                location: Settings.barLocation; barType: Settings.barType
                workspaces: [{idx:1,name:"",is_active:true,active_window_id:1},{idx:2,name:"",is_active:false,active_window_id:2},{idx:3,name:"",is_active:false,active_window_id:null}]
                appName: "Permen"; appTitle: "Desktop kamu"; timeText: "10:24"
                volume: 72; hasBattery: true; batteryPct: 86
            }
        }
    }
    Text {
        width: parent.width
        text: (section.vertical ? "Bar vertikal menumpuk workspace dan ikon; nama aplikasi disembunyikan." : "Floating horizontal memakai Ribbon; notch menyediakan jam jika tersedia.") + " Ringkas menyembunyikan tray dan status; klik jam untuk pusat kontrol."
        wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 14; color: Theme.muted
    }
    Rectangle { width:parent.width;height:1;color:Theme.muted;opacity:.25 }
}
