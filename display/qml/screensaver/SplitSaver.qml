import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Split: the time, the date and what's next on one side; on the other one
// card that turns every half minute through the latest brief, the markets, a
// blocked project, today's top story and the rest of the day, each set large.
// With no feeds it is the clock alone. Portrait panels stack the two.
SaverBase {
    id: s
    readonly property var pages: {
        const list = []
        if (brief.title) list.push("brief")
        if (tickers.length > 0) list.push("markets")
        if (blocked.length > 0) list.push("blocked")
        if (hero.headline) list.push("pulse")
        if (todaysEvents.length > 1) list.push("later")
        return list
    }
    property int page: 0
    readonly property string shown: pages.length > 0 ? pages[page % pages.length] : ""
    readonly property int pad: Theme.mini ? 18 : 32

    Timer { interval: 30000; running: s.pages.length > 1; repeat: true; onTriggered: turn.restart() }
    SequentialAnimation {
        id: turn
        NumberAnimation { target: face; property: "opacity"; to: 0; duration: Theme.enter }
        ScriptAction { script: s.page = (s.page + 1) % Math.max(1, s.pages.length) }
        NumberAnimation { target: face; property: "opacity"; to: 1; duration: Theme.enter }
    }

    GridLayout {
        anchors.fill: parent
        columns: Theme.tall ? 1 : 2
        columnSpacing: Theme.mini ? 20 : 48
        rowSpacing: 24

        Item {
            id: left
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 1
            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.mini ? 4 : 10
                Label {
                    text: s.dateText
                    color: s.ink
                    font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
                    font.weight: Font.Medium
                }
                Label {
                    width: parent.width
                    text: s.clockText
                    color: s.ink
                    readonly property real px: Math.min(left.height * 0.5, left.width * 0.4)
                    font.pixelSize: px
                    renderTypeQuality: Text.VeryHighRenderTypeQuality
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 48
                    font.weight: Font.DemiBold
                    font.letterSpacing: -px * 0.04
                    lineHeight: 0.95
                }
                NextLine { width: parent.width; text: s.nextLine; color: s.ink }
                Label {
                    width: parent.width
                    visible: text.length > 0 && !Theme.mini
                    text: s.thenLine
                    color: s.inkMuted
                    font.pixelSize: Theme.fontMd - 2
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            visible: s.shown !== ""
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 1
            radius: s.cardRadius
            color: s.shown === "blocked" ? s.tone("#FFE7DF", s.nightFill, s.dusk) : s.cardFill
            clip: true
            Loader {
                id: face
                anchors.fill: parent
                anchors.margins: s.pad
                anchors.bottomMargin: s.pad + 22
                sourceComponent: s.shown === "brief" ? briefPage
                               : s.shown === "markets" ? marketsPage
                               : s.shown === "blocked" ? blockedPage
                               : s.shown === "pulse" ? pulsePage
                               : s.shown === "later" ? laterPage : null
            }
            // Which of the pages is up.
            Row {
                visible: s.pages.length > 1
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: s.pad
                spacing: 8
                Repeater {
                    model: s.pages.length
                    Rectangle {
                        required property int index
                        readonly property bool on: index === s.page % s.pages.length
                        width: on ? 26 : 9; height: 9; radius: 4.5
                        color: s.cardInk
                        opacity: on ? 1 : 0.3
                    }
                }
            }
        }
    }

    component Kicker: Label {
        Layout.fillWidth: true
        font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    component Title: Label {
        Layout.fillWidth: true
        color: s.cardInk
        font.pixelSize: Theme.mini ? Theme.fontLg : Theme.fontXl
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        lineHeight: 1.05
    }
    component Body: Label {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: s.cardMuted
        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
        verticalAlignment: Text.AlignTop
        clip: true
        lineHeight: 1.15
    }

    Component {
        id: briefPage
        ColumnLayout {
            spacing: Theme.mini ? 6 : 14
            Kicker {
                text: s.brief.agentName + " · " + s.brief.whenLabel
                color: s.tone(s.brief.agentColor || Theme.accent, s.cardMuted, s.inkNight)
            }
            Title { text: s.brief.title || "" }
            Body { text: s.brief.summary || "" }
        }
    }
    Component {
        id: marketsPage
        ColumnLayout {
            spacing: Theme.mini ? 6 : 16
            Kicker { text: qsTr("Markets"); color: s.tone(Theme.success, s.cardMuted, s.inkNight) }
            Repeater {
                model: s.tickers.slice(0, Theme.mini ? 3 : 5)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12
                    Label { text: modelData.symbol; color: s.cardInk; font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg; font.weight: Font.DemiBold }
                    Label {
                        Layout.fillWidth: true
                        text: modelData.priceLabel
                        color: s.cardMuted
                        font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
                        horizontalAlignment: Text.AlignRight
                    }
                    Label {
                        // At least as wide as most of them, so the prices line up.
                        Layout.preferredWidth: Math.max(implicitWidth, font.pixelSize * 3.7)
                        horizontalAlignment: Text.AlignRight
                        text: modelData.pctLabel
                        color: modelData.up ? s.gain : s.loss
                        font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
                        font.weight: Font.DemiBold
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
    Component {
        id: blockedPage
        ColumnLayout {
            readonly property var project: s.blocked[0] || ({})
            spacing: Theme.mini ? 6 : 14
            Kicker { text: qsTr("Needs you"); color: s.tone("#B23224", "#FF9B8A", s.inkNight) }
            Title {
                text: s.blocked.length > 1 ? qsTr("%1 and %2 more are blocked").arg(project.name).arg(s.blocked.length - 1)
                                           : qsTr("%1 is blocked").arg(project.name)
            }
            Body { text: project.next_step || project.summary || "" }
        }
    }
    Component {
        id: pulsePage
        ColumnLayout {
            spacing: Theme.mini ? 6 : 14
            Kicker {
                text: Store.news.agentName || qsTr("Daily Pulse")
                color: s.tone(s.hero.sectionColor || Theme.accent, s.cardMuted, s.inkNight)
            }
            Title { text: s.hero.headline || "" }
            Body { text: s.hero.takeaway || "" }
        }
    }
    Component {
        id: laterPage
        ColumnLayout {
            spacing: Theme.mini ? 6 : 16
            Kicker { text: qsTr("Later today"); color: s.tone(Theme.accent, s.cardMuted, s.inkNight) }
            Repeater {
                model: s.todaysEvents.slice(1, Theme.mini ? 4 : 6)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 14
                    Rectangle { width: 5; Layout.preferredHeight: 30; Layout.alignment: Qt.AlignTop; Layout.topMargin: Theme.mini ? 0 : 7; radius: 2.5; color: modelData.color }
                    Label { Layout.fillWidth: true; text: modelData.title; color: s.cardInk; font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg; font.weight: Font.Medium; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Label { Layout.alignment: Qt.AlignTop; text: s.timeLabel(modelData.startMs); color: s.cardMuted; font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
