import QtQuick
import QtQuick.Controls
Slider {
    id:slider
    property var liveValue:null
    Binding {target:slider;property:"value";value:slider.liveValue == null ? 0 : slider.liveValue;when:slider.liveValue != null && !slider.pressed && !settle.running;restoreMode:Binding.RestoreNone}
    Timer {id:settle;interval:350}
    onPressedChanged:if(pressed)settle.stop();else if(liveValue != null)settle.restart()
    from:0; to:100; implicitHeight:32; hoverEnabled:true; opacity:enabled ? 1 : .4
    background:Rectangle {
        x:slider.leftPadding; y:slider.topPadding+slider.availableHeight/2-3
        width:slider.availableWidth; height:6; radius:3; color:"#2d2d32"
        Rectangle { width:slider.visualPosition*parent.width; height:parent.height; radius:3; color:"#e0e0e6" }
    }
    handle:Rectangle {
        x:slider.leftPadding+slider.visualPosition*(slider.availableWidth-width)
        y:slider.topPadding+slider.availableHeight/2-height/2
        implicitWidth:18; implicitHeight:18; radius:9; color:"white"
        border.color:slider.visualFocus || slider.pressed ? Style.cobalt : "#64646d"; border.width:slider.visualFocus ? 2 : 1
        scale:slider.pressed ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration:120; easing.type:Easing.OutCubic } }
    }
}
