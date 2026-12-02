import QtQuick
import QtQuick.Layouts
import QtMultimedia
Item {
    id:mirror
    property bool active:false
    property int selected:0
    MediaDevices { id:devices }
    readonly property bool available:devices.videoInputs.length>0
    CaptureSession {
        camera:Camera { id:camera; cameraDevice:mirror.available ? devices.videoInputs[Math.min(mirror.selected,devices.videoInputs.length-1)] : devices.defaultVideoInput; active:mirror.active && mirror.available }
        videoOutput:video
    }
    ColumnLayout { anchors.fill:parent; spacing:12
        RowLayout { Layout.fillWidth:true
            RiceText { text:"Mirror"; color:"#f4f5fa"; font.pixelSize:17; font.weight:Font.DemiBold; Layout.fillWidth:true }
            Rectangle { width:6; height:6; radius:3; color:camera.active ? "#7ee2b0" : "#626b7e" }
            RiceText { text:camera.active ? "Camera on" : "Camera off"; color:"#a4aaba"; font.pixelSize:11 }
            NotchButton { iconName:"restart"; label:"Switch camera"; enabled:devices.videoInputs.length>1; onClicked:mirror.selected=(mirror.selected+1)%devices.videoInputs.length }
        }
        Rectangle { Layout.fillWidth:true; Layout.fillHeight:true; radius:14; color:"#171b23"; clip:true
            VideoOutput { id:video; anchors.fill:parent; fillMode:VideoOutput.PreserveAspectFit; mirrored:true; visible:camera.active && camera.error === Camera.NoError }
            Column { anchors.centerIn:parent; spacing:8; width:parent.width-32; visible:!mirror.available || camera.error !== Camera.NoError
                Icon { anchors.horizontalCenter:parent.horizontalCenter; name:"camera"; tone:"light"; width:26; height:26 }
                RiceText { width:parent.width; text:!mirror.available ? "No camera detected" : "Camera unavailable"; color:"#f4f5fa"; horizontalAlignment:Text.AlignHCenter }
                RiceText { width:parent.width; text:!mirror.available ? "Connect a webcam to use Mirror." : camera.errorString; color:"#a4aaba"; font.pixelSize:11; wrapMode:Text.Wrap; horizontalAlignment:Text.AlignHCenter }
            }
        }
        RiceText { text:"Preview only · camera stops when this view closes"; color:"#9299a9"; font.pixelSize:11; Layout.fillWidth:true; horizontalAlignment:Text.AlignHCenter }
    }
}
