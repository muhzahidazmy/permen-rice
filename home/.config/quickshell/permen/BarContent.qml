import QtQuick

// Presentation-only switch. Classic layouts remain available for vertical,
// docked and compact modes; the approved Ribbon is the horizontal floating bar.
Item {
    id: root
    property string location: "top"
    property string barType: "floating"
    property var workspaces: []
    property string appName: ""
    property string appTitle: ""
    property string timeText: "00:00"
    property bool wifiOn: true
    property bool muted: false
    property int volume: 0
    property bool hasBattery: false
    property int batteryPct: 100
    property bool charging: false
    property bool recording: false
    property bool captureBusy: false
    property int recordingSeconds: 0
    property Component trayComponent: null
    property bool notchPresent: false
    property real notchWidth: 204
    property string appIcon: ""
    readonly property bool vertical: location === "left" || location === "right"
    readonly property bool compact: barType === "compact"
    readonly property bool floating: barType === "floating"
    readonly property bool ribbon: floating && !vertical
    readonly property var visualItem: composition.item
    implicitWidth: floating && !vertical ? 900 : composition.item ? composition.item.implicitWidth : 0
    implicitHeight: composition.item ? composition.item.implicitHeight : 62
    signal launcherRequested()
    signal controlRequested()
    signal workspaceRequested(int index)
    signal stopRequested()

    Loader {
        id: composition
        anchors.fill: parent
        source: root.ribbon ? "RibbonBarContent.qml" : "ClassicBarContent.qml"
        onLoaded: {
            for (const key of ["location", "barType", "workspaces", "appName", "appTitle", "timeText",
                    "wifiOn", "muted", "volume", "hasBattery", "batteryPct", "charging", "recording",
                    "captureBusy", "recordingSeconds", "trayComponent", "notchPresent", "notchWidth", "appIcon"]) {
                const propertyName = key;
                item[propertyName] = Qt.binding(() => root[propertyName]);
            }
            item.launcherRequested.connect(root.launcherRequested);
            item.controlRequested.connect(root.controlRequested);
            item.workspaceRequested.connect(root.workspaceRequested);
            item.stopRequested.connect(root.stopRequested);
        }
    }
}
