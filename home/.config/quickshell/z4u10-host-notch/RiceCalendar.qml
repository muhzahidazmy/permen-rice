import QtQuick
import QtQuick.Layouts
Item {
    id: calendar
    property bool dark:false
    property date selected:new Date()
    signal dateSelected(date value)
    property date today: new Date()
    property date displayed: new Date(today.getFullYear(),today.getMonth(),1)
    property var days: {
        let first = new Date(displayed.getFullYear(),displayed.getMonth(),1);
        let offset = (first.getDay() + 6) % 7;
        let result = [];
        for (let i=0;i<42;i++) { let d = new Date(first.getFullYear(),first.getMonth(),1-offset+i); result.push({day:d.getDate(), current:d.getMonth() === first.getMonth(), today:d.toDateString() === today.toDateString(), date:d, selected:d.toDateString() === calendar.selected.toDateString()}); }
        return result;
    }
    implicitHeight: 220
    ColumnLayout { anchors.fill: parent; spacing: 8
        RowLayout {
            NotchButton { visible:calendar.dark; iconName:"chevron"; rotation:180; label:"Previous month"; onClicked:calendar.displayed=new Date(calendar.displayed.getFullYear(),calendar.displayed.getMonth()-1,1) }
            IconButton { visible:!calendar.dark; iconName: "chevron"; rotation: 180; hint: "Previous month"; onClicked: calendar.displayed = new Date(calendar.displayed.getFullYear(),calendar.displayed.getMonth()-1,1) }
            RiceText { text: Qt.formatDate(calendar.displayed,"MMMM yyyy"); color:calendar.dark ? "#f4f5fa" : Style.ink; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
            NotchButton { visible:calendar.dark; iconName:"chevron"; label:"Next month"; onClicked:calendar.displayed=new Date(calendar.displayed.getFullYear(),calendar.displayed.getMonth()+1,1) }
            IconButton { visible:!calendar.dark; iconName: "chevron"; hint: "Next month"; onClicked: calendar.displayed = new Date(calendar.displayed.getFullYear(),calendar.displayed.getMonth()+1,1) }
        }
        GridLayout { columns: 7; columnSpacing: 2; rowSpacing: 3; Layout.fillWidth: true
            Repeater { model: ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
                RiceText { required property string modelData; text: modelData; color:calendar.dark ? "#9299a9" : Style.muted; font.pixelSize: 10; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true; Layout.preferredHeight: 20 }
            }
            Repeater { model: calendar.days
                Rectangle { required property var modelData; Layout.fillWidth: true; implicitHeight: 22; radius: 5; color:modelData.selected ? "#245bff" : modelData.today ? (calendar.dark ? "#252e46" : "#e5ecff") : "transparent"
                    RiceText { anchors.centerIn: parent; text: modelData.day; font.pixelSize: 11; color:modelData.selected ? "white" : modelData.current ? (calendar.dark ? "#e4e7f0" : "#263147") : "#737c90" }
                    MouseArea { anchors.fill:parent; onClicked:{calendar.selected=modelData.date;calendar.dateSelected(modelData.date);} }
                }
            }
        }
    }
}
