import QtQuick

Column {
    id: page
    spacing: 22
    Component.onCompleted: Capture.refresh()

    Column {
        id: content
        width: parent.width
        spacing: 10
        Text {
            width: parent.width
            text: "Tangkap layar tanpa slurp."
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold
            color: Theme.ink
        }
        Text {
            width: parent.width
            text: "Area dibuka melalui UI screenshot niri. Jendela memakai fokus saat ini. Recording hanya aktif saat compositor mengiklankan protokol screencopy."
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: 15
            color: Theme.muted
        }
    }

    Row {
        spacing: 10
        ActionButton { text: "Pilih area"; enabled: Capture.availability.region && !Capture.busy && !Capture.recording; onClicked: Capture.shoot("region") }
        ActionButton { text: "Layar penuh"; enabled: Capture.availability.full && !Capture.busy && !Capture.recording; onClicked: Capture.shoot("full") }
        ActionButton { text: "Jendela fokus"; enabled: Capture.availability.window && !Capture.busy && !Capture.recording; onClicked: Capture.shoot("window") }
    }

    Rectangle { width: parent.width; height: 1; color: "#D3D9DE" }

    Column {
        width: parent.width
        spacing: 12
        Text { text: "Recording"; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; color: Theme.ink }
        Row {
            spacing: 10
            ActionButton {
                text: Capture.recording ? "Hentikan recording" : "Mulai tanpa audio"
                enabled: Capture.availability.recording && !Capture.busy
                selected: Capture.recording
                destructive: Capture.recording
                onClicked: Capture.recording ? Capture.stop() : Capture.startRecording(false)
            }
            ActionButton {
                text: "Mulai dengan audio"
                enabled: Capture.availability.audio && !Capture.busy && !Capture.recording
                onClicked: Capture.startRecording(true)
            }
        }
        Text {
            width: parent.width
            text: Capture.recording ? ("Berjalan · " + Capture.seconds + " detik") : Capture.availability.reason
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: 15
            color: Capture.recording ? Theme.orange : Theme.muted
        }
    }

    Rectangle { width: parent.width; height: 1; color: "#D3D9DE" }

    Column {
        width: parent.width
        spacing: 8
        Text { text: "Anotasi"; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; color: Theme.ink }
        Text {
            width: parent.width
            text: "Setelah screenshot tersimpan, gunakan pena, kotak, dan teks. Undo tersedia; simpan membuat salinan PNG baru tanpa menimpa sumber."
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: 15; color: Theme.muted
        }
        ActionButton {
            text: "Anotasi screenshot terakhir"
            enabled: Capture.availability.annotation && !Capture.busy && !Capture.recording && Capture.lastFile.toLowerCase().endsWith(".png")
            onClicked: Capture.annotateLast()
        }
    }

    Text {
        width: parent.width
        text: Capture.message + (Capture.lastFile ? "\n" + Capture.lastFile : "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: Theme.mono; font.pixelSize: 13
        color: Capture.message.indexOf("gagal") >= 0 ? "#A42D49" : Theme.muted
    }
}
