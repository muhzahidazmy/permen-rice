import Quickshell
import QtQuick

Column {
    spacing: 12
    Text { width:parent.width; text:"Super adalah tombol logo Windows. Semua fitur juga tersedia lewat launcher (>)."; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:16; color:Theme.muted }
    Repeater {
        model: [
            ["Super + Space", "Launcher · = hitung · / file · : clipboard · > aksi"],
            ["Super + ,", "Control center / perangkat"],
            ["Super + N", "Riwayat notifikasi dan Senyap"],
            ["Super + V", "Riwayat clipboard lokal"],
            ["Super + Alt + S", "Pengaturan rice"],
            ["Super + Alt + W", "Preset workspace"],
            ["Super + Alt + C", "Screenshot, anotasi PNG, dan rekaman"],
            ["Super + F1", "Bantuan Permen ini"],
            ["Super + Alt + R", "Mulai / hentikan rekaman tanpa audio"],
            ["Print / Ctrl + Print / Alt + Print", "Screenshot area / layar / jendela"],
            ["Super + 1…9 / Super + Shift + 1…9", "Pindah workspace / kirim kolom"],
            ["Super + T / Super + Q", "Terminal / tutup jendela"],
            ["Super + Tab / Super + Shift + T", "Overview / ubah floating"],
            ["Super + Alt + L", "Kunci layar"],
            ["Super + Shift + /", "Daftar pintasan lengkap dari compositor"]
        ]
        Row {
            required property var modelData
            spacing:16; width:parent.width
            Text { width:280; text:modelData[0]; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:14; font.weight:Font.DemiBold; color:Theme.ink }
            Text { width:parent.width - 296; text:modelData[1]; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:14; color:Theme.muted }
        }
    }
    Row {
        spacing:12
        ActionButton { text:"Daftar lengkap"; onClicked:{Desktop.close();Quickshell.execDetached(["niri","msg","action","show-hotkey-overlay"]);} }
        ActionButton { text:"Buka panduan"; onClicked:Quickshell.execDetached(["niri","msg","action","spawn","--","xdg-open",Quickshell.shellDir + "/README.md"]) }
    }
    Text { width:parent.width; text:"Tema browser tidak memaksa perubahan profil. Paket tema lokal tersedia di folder assets/browser-theme; aktivasi perlu persetujuan browser."; wrapMode:Text.Wrap; font.family:Theme.font; font.pixelSize:14; color:Theme.muted }
}