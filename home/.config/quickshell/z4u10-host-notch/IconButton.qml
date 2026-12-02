import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
Button {
    id:button
    property string iconName:"settings"
    property string hint:""
    property bool selected:false
    implicitWidth:text.length ? contentItem.implicitWidth+24 : 34
    implicitHeight:34; leftPadding:text.length ? 12 : 7; rightPadding:text.length ? 12 : 7; topPadding:7; bottomPadding:7
    hoverEnabled:true; Accessible.name:hint || text
    ToolTip.visible:hovered && hint.length>0; ToolTip.text:hint; ToolTip.delay:650
    opacity:enabled ? 1 : .45
    contentItem:RowLayout { spacing:10
        Icon { name:button.iconName; tone:button.selected ? "cobalt" : "ink"; Layout.preferredWidth:18; Layout.preferredHeight:18; Layout.alignment:Qt.AlignVCenter }
        RiceText { visible:button.text.length>0; text:button.text; color:button.selected ? Style.cobalt : Style.ink; font.weight:button.selected ? Font.DemiBold : Font.Normal; Layout.fillWidth:true; elide:Text.ElideRight }
    }
    background:Rectangle { radius:Style.controlRadius; color:button.down ? "#dce5fa" : button.selected ? "#e9efff" : button.hovered ? Style.hover : "transparent"; border.width:button.visualFocus ? 2 : 0; border.color:Style.cobalt; Behavior on color { ColorAnimation { duration:120 } } }
}
