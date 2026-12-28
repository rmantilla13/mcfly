import QtQuick
import QtQuick.Controls
import McFly

// A word on a small pill, in its colour: only where the colour says something
// (an alert, a level's difficulty).
Rectangle {
    property string text: ""
    property color tint: Theme.accentSoft
    property color ink: Theme.accent

    implicitWidth: label.implicitWidth + 24
    implicitHeight: label.implicitHeight + 12
    radius: height / 2
    color: tint

    Label {
        id: label
        anchors.centerIn: parent
        text: parent.text.charAt(0).toUpperCase() + parent.text.slice(1)
        // The inks are dark shades; lift them so they read on the night palette.
        color: Theme.dark ? Qt.lighter(parent.ink, 2.6) : parent.ink
        font.pixelSize: Theme.fontXs
        font.weight: Font.DemiBold
    }
}
