import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// A notice over the page: a glyph on its colour, a quiet line saying what it
// is, the words, and its buttons. Reminders, the household's messages and
// agents' questions all use it. It takes every touch on it, so none reaches
// the page underneath. Words that need more than `maxHeight` scroll.
//
//   NoticeCard { shown: …; icon: "clock"; heading: …; title: …; onClosed: …
//                PillButton { … } }
Item {
    id: card
    property bool shown: false
    property string icon: "info"
    property color tint: Theme.accent
    property string heading: ""
    property string title: ""
    property int titleSize: Theme.mini ? Theme.fontMd : Theme.fontLg - 4
    property int titleLines: 99
    property string detail: ""
    // A link, as a code for the phone's camera (no room for it on Mini).
    property string url: ""
    property real maxHeight: 99999
    // The buttons at the words' right, for a card one line tall; else under them.
    property bool beside: false
    default property alias actions: actionFlow.data
    signal closed()

    // It floats, so in the dark it is a step lighter than the cards it covers;
    // `quiet` is the fill of a lesser button on it.
    readonly property color face: Theme.dark ? Theme.surfaceAlt : Theme.surface
    readonly property color quiet: Theme.dark ? Theme.sunken : Theme.surfaceAlt

    readonly property int pad: Theme.mini ? 16 : 28
    readonly property int gap: Theme.mini ? 12 : 20
    readonly property int disc: Theme.mini ? 44 : 56

    implicitWidth: 760
    implicitHeight: body.implicitHeight + 2 * pad

    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: card.shown ? 0 : -40
        Behavior on y { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    // A soft shadow under the card.
    Rectangle {
        anchors.fill: plate
        anchors.margins: -6
        anchors.topMargin: 4
        radius: plate.radius + 6
        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.35 : 0.14)
    }

    Rectangle {
        id: plate
        anchors.fill: parent
        radius: 32
        color: card.face
        border.width: Theme.dark ? 1 : 0
        border.color: Theme.divider

        ColumnLayout {
            id: body
            x: card.pad
            y: card.pad
            width: parent.width - 2 * card.pad
            spacing: card.gap

            RowLayout {
                Layout.fillWidth: true
                spacing: card.gap

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: card.disc
                    implicitHeight: card.disc
                    radius: width / 2
                    color: Qt.rgba(card.tint.r, card.tint.g, card.tint.b, Theme.dark ? 0.26 : 0.16)
                    Icon { anchors.centerIn: parent; name: card.icon; size: Math.round(card.disc * 0.48); color: card.tint }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: card.beside ? Qt.AlignVCenter : Qt.AlignTop
                    spacing: 4
                    Label {
                        id: line
                        objectName: "noticeHeading"
                        Layout.fillWidth: true
                        text: card.heading
                        color: Theme.textMuted
                        font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    FocusFlickable {
                        Layout.fillWidth: true
                        fadeColor: card.face
                        // What the card may still take, once its other rows have theirs.
                        readonly property real room: card.maxHeight - 2 * card.pad - line.implicitHeight - 4
                                                     - (under.visible ? under.implicitHeight + card.gap : 0)
                        Layout.preferredHeight: Math.min(words.implicitHeight, room)
                        contentHeight: words.implicitHeight
                        ColumnLayout {
                            id: words
                            width: parent.width
                            spacing: Theme.mini ? 8 : 14
                            Label {
                                objectName: "noticeTitle"
                                Layout.fillWidth: true
                                text: card.title
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: card.titleSize
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                maximumLineCount: card.titleLines
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: card.detail
                                textFormat: Text.PlainText
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSm
                                lineHeight: 1.25
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    visible: card.url.length > 0 && !Theme.mini
                    implicitWidth: 120
                    implicitHeight: 120
                    radius: 14
                    color: "white"
                    Image {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        height: width
                        source: parent.visible ? "image://qr/" + encodeURIComponent(card.url) : ""
                        sourceSize: Qt.size(width, width)
                        smooth: false
                    }
                }

                Item {
                    id: side
                    visible: card.beside
                    implicitWidth: actionFlow.implicitWidth
                    implicitHeight: Theme.touchTarget
                }

                IconButton {
                    objectName: "noticeClose"
                    Layout.alignment: card.beside ? Qt.AlignVCenter : Qt.AlignTop
                    icon: "close"
                    iconSize: 22
                    fill: card.quiet
                    ink: Theme.textMuted
                    onClicked: card.closed()
                }
            }

            // (In an Item: a Flow's own implicit width is every button in one row.)
            Item {
                id: under
                visible: !card.beside && actionFlow.children.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: Theme.mini ? 0 : card.disc + card.gap
                implicitHeight: card.beside ? 0 : actionFlow.implicitHeight
            }
        }
    }
    Flow {
        id: actionFlow
        objectName: "noticeActions"
        parent: card.beside ? side : under
        width: card.beside ? implicitWidth : parent.width
        spacing: 12
    }
}
