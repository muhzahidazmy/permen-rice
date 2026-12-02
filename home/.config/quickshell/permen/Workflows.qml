pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: workflows
    property string message: "Preset hanya memakai workspace kosong. Jendela yang sudah terbuka tidak dipindah atau ditutup."
    readonly property bool busy: job.running
    function activate(name) {
        if (busy || !["kerja","jelajah","santai"].includes(name)) return;
        message = "Menyiapkan workspace…";
        Desktop.close();
        job.command = ["python3",Quickshell.shellDir + "/scripts/workflows.py",name];
        job.running = true;
    }
    Process {
        id: job
        stdout: StdioCollector {
            onStreamFinished: {
                try { workflows.message = JSON.parse(text).message; }
                catch (e) { workflows.message = "Preset gagal. Periksa koneksi compositor."; }
            }
        }
    }
}