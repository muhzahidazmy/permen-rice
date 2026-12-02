import QtQuick
import QtQuick.Controls
TextField {
    id:field
    implicitHeight:36; leftPadding:11; rightPadding:11
    color:"#f4f5fa"; placeholderTextColor:"#9299a9"; selectionColor:"#245bff"; selectedTextColor:"white"
    font.family:"Noto Sans"; font.pixelSize:12; selectByMouse:true
    background:Rectangle { radius:10; color:"#171b23"; border.color:field.activeFocus ? "#779aff" : "#353b49" }
}
