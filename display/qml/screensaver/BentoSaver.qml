import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// Bento: everything at once, in tiles. The clock takes four cells on a still
// gradient in the mood's glows; round it the date, what's next, the rest of
// the day, the markets, the latest brief and the top story. A tile with
// nothing to show says so, so the grid keeps its shape. Four columns, two on
// a portrait panel.
SaverBase {
    id: s
    readonly property int pad: Theme.mini ? 12 : 20
    readonly property int gap: Theme.mini ? 10 : 16
    readonly property int value: Theme.mini ? Theme.fontMd : Theme.fontLg
    readonly property int small: Theme.mini ? Theme.fontXs : Theme.fontSm

    component Tile: Rectangle {
        property int cs: 1
        property int rs: 1
        property string kicker
        property color kickerColor: s.cardMuted
        default property alias body: inner.data
        Layout.columnSpan: cs
        Layout.rowSpan: rs
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: cs
        Layout.preferredHeight: rs
        radius: s.cardRadius
        color: s.cardFill
        clip: true
        ColumnLayout {
            id: inner
            anchors.fill: parent
            anchors.margins: s.pad
            spacing: Theme.mini ? 2 : 6
            Label {
                Layout.fillWidth: true
                text: parent.parent.kicker
                color: parent.parent.kickerColor
                font.pixelSize: Theme.fontXs
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
    }
    component Value: Label {
        Layout.fillWidth: true
        color: s.cardInk
        font.pixelSize: s.value
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    component Note: Label {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: s.cardMuted
        font.pixelSize: s.small
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
        verticalAlignment: Text.AlignTop
        clip: true
    }

    GridLayout {
        anchors.fill: parent
        columns: Theme.tall ? 2 : 4
        columnSpacing: s.gap
        rowSpacing: s.gap

        Rectangle {
            Layout.columnSpan: 2
            Layout.rowSpan: 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 2
            Layout.preferredHeight: 2
            radius: s.cardRadius
            clip: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.darker(Theme.glowBlue, 1 + 0.5 * s.dusk) }
                GradientStop { position: 1; color: Qt.darker(Theme.glowCoral, 1 + 0.5 * s.dusk) }
            }
            Label {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: s.pad
                text: s.clockText
                color: "white"
                readonly property real px: Math.min(parent.height * 0.6, parent.width * 0.38)
                font.pixelSize: px
                renderTypeQuality: Text.VeryHighRenderTypeQuality
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 40
                font.weight: Font.DemiBold
                font.letterSpacing: -px * 0.04
                lineHeight: 0.9
            }
            Label {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: s.pad
                text: s.ampm
                color: Qt.rgba(1, 1, 1, 0.8)
                font.pixelSize: s.value
            }
        }
        Tile {
            kicker: Qt.formatDate(s.now, "dddd")
            Item { Layout.fillHeight: true }
            Value { text: Qt.formatDate(s.now, "MMMM d") }
        }
        Tile {
            kicker: qsTr("Next")
            kickerColor: s.tone(Theme.accent, s.cardMuted, s.inkNight)
            Item { Layout.fillHeight: true }
            Value {
                text: s.nextEvent ? s.nextEvent.title : qsTr("Nothing more today")
                // A long name a size down, and on three lines.
                font.pixelSize: text.length > 18 ? (Theme.mini ? Theme.fontSm : Theme.fontMd) : s.value
                maximumLineCount: 3
            }
            Label {
                Layout.fillWidth: true
                visible: !!s.nextEvent
                text: s.nextEvent ? (s.nextEvent.startMs <= s.minuteMs ? qsTr("until %1").arg(s.timeLabel(s.nextEvent.endMs)) : s.untilLabel(s.nextEvent.startMs)) : ""
                color: s.cardMuted
                font.pixelSize: s.small
                elide: Text.ElideRight
            }
        }
        Tile {
            cs: 2
            kicker: qsTr("Later today")
            Repeater {
                model: s.todaysEvents.slice(1, Theme.mini ? 3 : 4)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle { width: 4; Layout.preferredHeight: 20; radius: 2; color: modelData.color }
                    Label { Layout.fillWidth: true; text: modelData.title; color: s.cardInk; font.pixelSize: s.small + 2; font.weight: Font.Medium; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Label { text: s.timeLabel(modelData.startMs); color: s.cardMuted; font.pixelSize: s.small + 2 }
                }
            }
            Note { text: s.todaysEvents.length > 1 ? "" : qsTr("Nothing else on the calendar") }
        }
        Tile {
            cs: 2
            kicker: qsTr("Markets")
            kickerColor: s.tone(Theme.success, s.cardMuted, s.inkNight)
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: s.gap
                Repeater {
                    model: s.tickers.slice(0, 4)
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 0
                        Label { Layout.fillWidth: true; text: modelData.symbol; color: s.cardInk; font.pixelSize: s.small + 2; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Label { Layout.fillWidth: true; text: modelData.pctLabel; color: modelData.up ? s.gain : s.loss; font.pixelSize: s.small + 2; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    }
                }
            }
            Note { Layout.fillHeight: false; visible: s.tickers.length === 0; text: qsTr("No quotes yet") }
        }
        Tile {
            kicker: s.brief.title ? (s.brief.agentName || qsTr("Brief")) : qsTr("Brief")
            kickerColor: s.tone(s.brief.agentColor || Theme.accent, s.cardMuted, s.inkNight)
            Note { text: s.brief.title || qsTr("No brief yet"); color: s.brief.title ? s.cardInk : s.cardMuted }
        }
        Tile {
            kicker: s.blocked.length > 0 ? qsTr("Needs you") : qsTr("Top story")
            kickerColor: s.blocked.length > 0 ? s.tone("#B23224", "#FF9B8A", s.inkNight) : s.cardMuted
            Note {
                readonly property string say: s.blocked.length > 0 ? qsTr("%1 is blocked").arg(s.blocked[0].name) : (s.hero.headline || "")
                text: say || qsTr("No stories today")
                color: say ? s.cardInk : s.cardMuted
            }
        }
    }
}
