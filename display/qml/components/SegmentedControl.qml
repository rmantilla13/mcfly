import QtQuick
import QtQuick.Controls
import McFly

// Pill switch like List | Hours. The thumb is a lens (Lens, "active") gliding
// along the sunken track, the chosen label in Glass.ink. A tap only asks: bind
// `currentIndex` to what `selected` changes, and it follows.
Rectangle {
    id: seg
    property var options: []
    property int currentIndex: 0
    signal selected(int index)

    implicitWidth: row.implicitWidth + 12
    implicitHeight: Theme.touchTarget
    radius: height / 2
    color: Theme.sunken

    Lens {
        id: thumb
        kind: "active"
        y: 6
        height: parent.height - 12
        // Depend on row.width/count so this re-evaluates once the items exist.
        readonly property Item target: repeater.count > 0 && row.width > 0 ? repeater.itemAt(seg.currentIndex) : null
        x: row.x + (target ? target.x : 0)
        width: target ? target.width : 0
        Behavior on x { NumberAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
    }

    Row {
        id: row
        x: 6
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            id: repeater
            model: seg.options
            delegate: Item {
                required property string modelData
                required property int index
                width: label.implicitWidth + 48
                height: seg.height - 12
                Label {
                    id: label
                    anchors.centerIn: parent
                    text: modelData
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.Medium
                    color: index === seg.currentIndex ? Glass.ink : Theme.text
                }
                TapHandler { onTapped: seg.selected(index) }
            }
        }
    }
}
