import QtQuick
import QtQuick.Controls
import McFly

// Poster: a clock to read from the next room, the date over it and one line
// for what's next under it. No feeds.
SaverBase {
    id: s
    Label {
        anchors.left: parent.left
        anchors.top: parent.top
        text: s.dateText
        color: s.ink
        font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
        font.weight: Font.Medium
    }
    Label {
        anchors.right: parent.right
        anchors.top: parent.top
        text: s.ampm
        color: s.inkMuted
        font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
    }
    Label {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: s.clockText
        color: s.ink
        // As wide as the room: "12:59" is the widest it gets.
        readonly property real px: Math.min(parent.height * 0.7, parent.width * 0.36)
        font.pixelSize: px
        renderTypeQuality: Text.VeryHighRenderTypeQuality
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 48
        font.weight: Font.DemiBold
        font.letterSpacing: -px * 0.04
    }
    NextLine {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        text: s.nextLine
        color: s.ink
        size: Theme.mini ? Theme.fontLg : Theme.fontXl
    }
}
