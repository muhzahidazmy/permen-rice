import QtQuick
import QtQuick.Controls
Button {
    id:button
    property string iconName:"play"
    property string label:""
    property bool accent:false
    implicitWidth:38; implicitHeight:38; padding:9; hoverEnabled:true
    Accessible.name:label; ToolTip.visible:hovered; ToolTip.text:label; ToolTip.delay:450
    opacity:enabled ? 1 : .35
    scale:enabled && down ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration:150; easing.type:Easing.OutCubic } }
    contentItem:Icon { name:button.iconName; tone:"light"; opacity:button.accent || button.hovered || button.visualFocus ? 1 : .72 }
    background:Rectangle { radius:12; antialiasing:true; color:button.down ? "#4D5B68" : button.hovered ? "#24384B" : button.accent ? "#1B2B3A" : "transparent"; border.color:"#D4FF3F"; border.width:button.visualFocus ? 2 : 0; Behavior on color { ColorAnimation { duration:150 } } }
}
