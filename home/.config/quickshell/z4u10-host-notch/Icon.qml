import QtQuick
Item {
    id:icon
    property string name:"settings"
    property string tone:"ink"
    width:20; height:20; implicitWidth:20; implicitHeight:20
    Image {
        anchors.fill:parent
        source:Qt.resolvedUrl("icons/"+(icon.tone === "ink" ? "" : icon.tone+"-")+icon.name+".svg")
        smooth:true; mipmap:true; sourceSize:Qt.size(64,64); fillMode:Image.PreserveAspectFit
    }
}
