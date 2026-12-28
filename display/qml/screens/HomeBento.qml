import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Home as a bento (Settings → Screen → Home screen): six equal tiles, one fact each,
// every one a door to its page. The time, what's next, what needs you; the
// newest brief, the markets, the lead story. A tile keeps its place with
// nothing in it and says so, so the same thing is always in the same spot.
// Three across, two on Tall.
Item {
    id: bento
    // On screen and not covered (Main.qml via HomeLayouts).
    property bool shown: true
    property bool isCurrent: true
    signal openScreen(int index, var row)
    signal openAssistant(string question)
    signal pushToTalk()
    signal openAsk()

    Reveal { id: rv; shown: bento.isCurrent }
    property date now: new Date()
    Timer { interval: 1000; running: bento.visible; repeat: true; triggeredOnStart: true; onTriggered: bento.now = new Date() }

    readonly property var story: Store.news.hero || null

    // A quiet line at the top, the fact at the foot.
    component Tile: Rectangle {
        id: tile
        property int place: 0
        property string name: ""
        property string fact: ""
        property color ink: Theme.text
        // A short fact fills its tile; a long one is set smaller and still whole.
        property int size: fact.length <= 48 ? (Theme.mini ? Theme.fontMd : Theme.fontLg) : (Theme.mini ? Theme.fontSm : Theme.fontMd)
        property int lines: Theme.mini ? 5 : 6
        property string detail: ""
        default property alias extra: extraSlot.data
        signal clicked()
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Theme.radius
        color: tap.pressed ? Theme.surfaceAlt : Theme.surface
        opacity: rv.at(place)
        transform: Translate { y: rv.rise(tile.place) }
        Item { id: extraSlot; anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.mini ? 16 : Theme.wide ? 36 : 28
            spacing: Theme.mini ? 2 : 6
            SectionLabel { Layout.fillWidth: true; text: tile.name; font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm }
            Item { Layout.fillHeight: true }
            Label {
                Layout.fillWidth: true
                text: tile.fact
                color: tile.ink
                font.pixelSize: tile.size
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: tile.lines
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: tile.detail
                color: Theme.textMuted
                font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
        TapHandler { id: tap; onTapped: tile.clicked() }
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        columns: Theme.tall ? 2 : 3
        columnSpacing: Theme.spacing
        rowSpacing: Theme.spacing
        uniformCellWidths: true
        uniformCellHeights: true

        // The time stands on the page itself.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: rv.at(0)
            spacing: 0
            Label {
                Layout.fillWidth: true
                text: Qt.formatDate(bento.now, "ddd, MMMM d") + (Store.mode === "demo" ? qsTr(" · Demo") : "")
                color: Theme.textMuted
                font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                Layout.leftMargin: -6
                text: Qt.formatTime(bento.now, "h:mm AP").split(" ")[0]
                color: Theme.text
                font.pixelSize: Math.round(Theme.fontClock * (Theme.mini ? 0.8 : 0.88))
                renderTypeQuality: Text.VeryHighRenderTypeQuality
                font.weight: Font.Light
                fontSizeMode: Text.HorizontalFit
            }
            Item { Layout.fillHeight: true }
            AskPill { visible: !Theme.mini; Layout.fillWidth: true; onType: bento.openAssistant(""); onTalk: bento.pushToTalk() }
        }
        NextCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spread: true
            minuteMs: Math.floor(bento.now.getTime() / 60000) * 60000
            active: bento.shown
            sweep: rv.at(1)
            opacity: rv.at(1)
            onClicked: bento.openScreen(6, Store.ahead.next)
        }
        // Everything that needs you, as on the other two Homes; a tile when nothing does.
        Item {
            visible: Store.needs.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: rv.at(2)
            NeedsList {
                width: parent.width
                room: parent.height
                onOpenAsk: bento.openAsk()
                onOpenScreen: (index, row) => bento.openScreen(index, row)
            }
        }
        Tile {
            visible: Store.needs.length === 0
            place: 2
            name: qsTr("Needs you")
            fact: qsTr("Nothing right now")
        }
        Tile {
            place: 3
            name: Store.latestBrief.title ? qsTr("Brief, %1").arg(Store.latestBrief.whenLabel) : qsTr("Briefs")
            fact: Store.latestBrief.title || qsTr("None yet")
            detail: Store.latestBrief.title ? Store.latestBrief.agentName || "" : qsTr("Tap to set it up")
            onClicked: bento.openScreen(1, null)
        }
        Tile {
            readonly property bool held: !!Store.portfolio.dayPctLabel
            place: 4
            name: held ? qsTr("Your holdings today") : qsTr("Markets")
            fact: held ? Store.portfolio.dayPctLabel : Store.quotes.length > 0 ? Store.marketBreadth.label : qsTr("None yet")
            ink: held ? (Store.portfolio.dayUp ? Theme.gain : Theme.loss) : Theme.text
            size: held ? Theme.fontXl : Theme.mini ? Theme.fontMd : Theme.fontLg
            detail: held ? Store.portfolio.dayChangeLabel || "" : Store.quotes.length > 0 ? "" : qsTr("Tap to set it up")
            onClicked: bento.openScreen(2, null)
        }
        Tile {
            place: 5
            name: qsTr("News")
            fact: bento.story ? bento.story.headline : qsTr("None yet")
            detail: bento.story ? bento.story.sourceDomain || Store.news.agentName || "" : qsTr("Tap to set it up")
            onClicked: bento.openScreen(3, null)
        }
    }
}
