import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import QtQuick

// Authentication dialog for polkit requests (admin password prompts from apps).
PanelWindow {
    id: dlg
    required property var agent
    readonly property var flow: agent.flow
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    readonly property bool active: agent.isActive && flow !== null
    visible: pop.needed
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "permen-polkit"
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property bool busy: false

    function submit() {
        if (!flow || !flow.isResponseRequired) return;
        busy = true;
        flow.submit(pass.text);
        pass.text = "";
    }
    function cancel() { if (flow) flow.cancelAuthenticationRequest(); }

    onActiveChanged: if (active) { busy = false; pass.text = ""; pass.forceActiveFocus(); }
    Connections {
        target: dlg.flow
        function onIsResponseRequiredChanged() { if (dlg.flow.isResponseRequired) { dlg.busy = false; pass.forceActiveFocus(); } }
        function onAuthenticationFailed() { dlg.busy = false; pop.shake(); }
    }

    Rectangle {
        anchors.fill: parent
        color: "#0E1620"
        opacity: dlg.active ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: dlg.active ? 200 : 140; easing.type: Easing.OutQuad } }
    }

    PopIn {
        id: pop
        shown: dlg.active
        anchors.centerIn: parent
        width: 520; height: card.height
        fromScale: 0.86; fromY: 30; inMs: 320

    Tile {
        id: card
        width: 520
        height: col.implicitHeight + 48 + depth
        radius: 28

        Column {
            id: col
            x: 24; y: 24
            width: parent.width - 48
            spacing: 14

            Row {
                spacing: 14
                Rectangle {
                    width: 48; height: 48; radius: 14; color: Theme.ink
                    Flower { anchors.centerIn: parent; size: 26; dot: Theme.steel; center: Theme.acid }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text { text: "Butuh izin admin"; font.family: Theme.font; font.pixelSize: 24; font.weight: Font.Black; color: Theme.ink }
                    Text {
                        text: dlg.flow && dlg.flow.selectedIdentity ? "sebagai " + dlg.flow.selectedIdentity.displayName : ""
                        visible: text !== ""
                        font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium; color: Theme.muted
                    }
                }
            }
            Text {
                width: parent.width
                text: dlg.flow ? dlg.flow.message : ""
                wrapMode: Text.Wrap
                font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Medium; color: Theme.ink
            }
            Text {
                width: parent.width
                visible: dlg.flow && dlg.flow.actionId !== ""
                text: dlg.flow ? dlg.flow.actionId : ""
                elide: Text.ElideMiddle
                font.family: Theme.mono; font.pixelSize: 12; color: Theme.muted
            }
            Tile {
                width: parent.width; height: 54 + 4; depth: 4; radius: 16; face: "#FFFFFF"
                TextInput {
                    id: pass
                    anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                    echoMode: dlg.flow && dlg.flow.responseVisible ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "●"
                    enabled: !dlg.busy
                    font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold; color: Theme.ink
                    cursorDelegate: Rectangle { width: 3; color: Theme.ink; radius: 1 }
                    Keys.onReturnPressed: dlg.submit()
                    Keys.onEnterPressed: dlg.submit()
                    Keys.onEscapePressed: dlg.cancel()
                    Text {
                        visible: pass.text === ""
                        text: dlg.flow && dlg.flow.inputPrompt ? dlg.flow.inputPrompt.replace(/:\s*$/, "") : "Password"
                        font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold; color: Theme.muted
                    }
                }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: dlg.flow ? (dlg.flow.supplementaryMessage || (dlg.flow.failed ? "Password salah, coba lagi." : "")) : ""
                wrapMode: Text.Wrap
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                color: dlg.flow && (dlg.flow.supplementaryIsError || dlg.flow.failed) ? "#B3261E" : Theme.ink
            }
            Row {
                anchors.right: parent.right
                spacing: 12
                Tile {
                    width: 120; height: 48 + 5; depth: 5; radius: 16
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "Batal"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dlg.cancel() }
                }
                Tile {
                    width: 140; height: 48 + 5; depth: 5; radius: 16; face: Theme.acid
                    Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: dlg.busy ? "Memeriksa" : "Izinkan"; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.ExtraBold; color: Theme.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dlg.submit() }
                }
            }
        }
    }
    }
}
