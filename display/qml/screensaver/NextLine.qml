import QtQuick
import QtQuick.Controls
import McFly

// What's next on a saver: an accent dot and the line. Hidden with no text.
Row {
    id: line
    property alias text: label.text
    property alias color: label.color
    property int size: Theme.mini ? Theme.fontMd : Theme.fontLg
    visible: label.text.length > 0
    spacing: size * 0.45
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: line.size * 0.42; height: width; radius: width / 2
        color: Theme.accent
    }
    Label {
        id: label
        width: Math.max(0, line.width - line.size * 0.87)
        font.pixelSize: line.size
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
}
