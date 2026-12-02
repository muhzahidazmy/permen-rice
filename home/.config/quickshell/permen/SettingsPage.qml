import QtQuick

Column {
    id: page
    enabled: Settings.ready
    spacing: 24
    Text { width: parent.width; text: "Atur Permen tanpa menyentuh konfigurasi."; wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 16; color: Theme.muted }
    BarSettings { width: parent.width }
    Row {
        spacing: 12
        Text { width: 145; height: 42; verticalAlignment: Text.AlignVCenter; text: "Warna aksen"; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        Repeater {
            model: [{name:"Lime",color:"#D4FF3F"},{name:"Baja",color:"#8FB3D1"},{name:"Mint",color:"#8FF0E0"},{name:"Madu",color:"#FFD15C"}]
            ActionButton {
                required property var modelData
                text: modelData.name; selected: String(Settings.accent).toUpperCase() === modelData.color
                onClicked: { Settings.accent = modelData.color; Settings.syncTheme(); }
            }
        }
    }
    Row {
        spacing: 12
        Text { width: 145; height: 42; verticalAlignment: Text.AlignVCenter; text: "Jarak panel"; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        ActionButton { text: "−"; enabled: Settings.gap > 12; onClicked: Settings.gap -= 2 }
        Text { width: 70; height: 42; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; text: Settings.gap + " px"; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        ActionButton { text: "+"; enabled: Settings.gap < 36; onClicked: Settings.gap += 2 }
    }
    Row {
        spacing: 12
        Text { width: 145; height: 42; verticalAlignment: Text.AlignVCenter; text: "Ukuran widget"; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        ActionButton { text: "−"; enabled: Settings.widgetScale > .8; onClicked: Settings.widgetScale = Math.max(.8, Math.round((Settings.widgetScale - .05)*100)/100) }
        Text { width: 70; height: 42; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; text: Math.round(Settings.widgetScale*100) + "%"; font.family: Theme.font; font.pixelSize: 16; color: Theme.ink }
        ActionButton { text: "+"; enabled: Settings.widgetScale < 1.1; onClicked: Settings.widgetScale = Math.min(1.1, Math.round((Settings.widgetScale + .05)*100)/100) }
    }
    Flow {
        width: parent.width; spacing: 10
        Repeater {
            model: [{key:"widgetsShown",name:"Semua widget"},{key:"clock",name:"Jam"},{key:"calendar",name:"Kalender"},{key:"system",name:"Statistik"},{key:"focus",name:"Fokus"},{key:"music",name:"Musik"},{key:"lyrics",name:"Lirik di kartu musik"}]
            ActionButton { required property var modelData; text:modelData.name; selected:Settings[modelData.key]; onClicked:Settings[modelData.key]=!Settings[modelData.key] }
        }
    }
    Row {
        spacing: 12
        ActionButton { text: "Gerakan minimal"; selected: Settings.reducedMotion; onClicked: Settings.reducedMotion = !Settings.reducedMotion }
        ActionButton { text: "Simpan riwayat notifikasi"; selected: Settings.notificationHistory; onClicked: Settings.notificationHistory = !Settings.notificationHistory }
    }
    Text { width: parent.width; text: "Riwayat notifikasi lokal: maksimum 100 entri / " + Settings.historyDays + " hari. Notifikasi bertanda privat/transient tidak diarsipkan. Clipboard hanya di memori sesi; filter rahasia tidak menjamin semua kata sandi terdeteksi. Pengaturan tersimpan otomatis."; wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 14; color: Theme.muted }
    Row {
        spacing: 12
        ActionButton { text: "Sinkron tema aplikasi"; onClicked: Settings.syncTheme() }
        ActionButton { text: "Reset tampilan"; onClicked: Settings.resetAppearance() }
    }
    Text { width: parent.width; text: Settings.error || (Settings.saving ? "Menyimpan…" : "Tersimpan otomatis · tema browser tersedia lewat bantuan"); wrapMode: Text.Wrap; font.family: Theme.font; font.pixelSize: 14; color: Settings.error ? "#A42D49" : Theme.muted }
}
