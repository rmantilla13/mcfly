import QtQuick
import QtQuick.Controls
import McFly

// What's next on a saver: an accent dot and the line, which wraps rather than
// lose the time at its end. Hidden with no text.
Row {
    id: line
    property alias text: label.text
    property alias color: label.color
    property int size: Theme.mini ? Theme.fontMd : Theme.fontLg
    visible: label.text.length > 0
    spacing: size * 0.45
    Rectangle {
        // Beside the first line.
        y: (metrics.height - height) / 2
        width: line.size * 0.42; height: width; radius: width / 2
        color: Theme.accent
    }
    FontMetrics { id: metrics; font: label.font }
    Label {
        id: label
        width: Math.max(0, line.width - line.size * 0.87)
        font.pixelSize: line.size
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
}
