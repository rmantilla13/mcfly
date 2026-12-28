import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// More: every page that isn't on the nav, a large tile each with the one line
// that says whether it is worth opening, and the two things done to the
// display itself, Settings and Sleep. Four across, two on Tall.
Item {
    id: more
    property bool shown: true
    property bool isCurrent: true
    signal openScreen(int index)
    signal openSettings()

    Reveal { id: rv; shown: more.isCurrent }
    FontMetrics { id: lineSize; font.family: Theme.fontFamily; font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm }

    readonly property var blocked: Store.projectGroups.length > 0 ? Store.projectGroups[0].count : 0
    readonly property var active: Store.projectGroups.length > 1 ? Store.projectGroups[1].count : 0
    readonly property var tiles: [
        { id: "briefs", screen: 1, icon: "brief", name: qsTr("Briefs"), line: Store.latestBrief.title || qsTr("What your agents wrote") },
        { id: "markets", screen: 2, icon: "chart", name: qsTr("Markets"),
          line: Store.portfolio.dayPctLabel ? qsTr("Holdings %1 today").arg(Store.portfolio.dayPctLabel) : Store.marketBreadth.label || qsTr("Prices and your holdings") },
        { id: "news", screen: 3, icon: "news", name: qsTr("News"), line: Store.news.hero ? Store.news.hero.headline : qsTr("The day's stories") },
        { id: "projects", screen: 4, icon: "chores", name: qsTr("Projects"),
          line: blocked > 0 ? qsTr("%1 blocked, %2 active").arg(blocked).arg(active) : active > 0 ? qsTr("%1 active").arg(active) : qsTr("What's being worked on") },
        { id: "boards", screen: 5, icon: "board", name: qsTr("Boards"),
          line: Store.dashboards.map(d => d.title).join(", ") || qsTr("Numbers from your agents") },
        { id: "games", screen: 7, icon: "games", name: qsTr("Games"), line: qsTr("Play alone or together") },
        { id: "settings", screen: -1, icon: "settings", name: qsTr("Settings"), line: qsTr("Screen, voice, Wi-Fi") },
        { id: "sleep", screen: -1, icon: "moon", name: qsTr("Sleep"), line: qsTr("Starts the screen saver") }
    ]
    function pick(tile) {
        if (tile.id === "settings") openSettings()
        else if (tile.id === "sleep") Device.sleepNow()
        else openScreen(tile.screen)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        spacing: Theme.spacing
        ScreenHeader { Layout.fillWidth: true; title: qsTr("More"); visible: !Theme.mini }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: Theme.tall ? 2 : 4
            columnSpacing: Theme.spacing
            rowSpacing: Theme.spacing
            uniformCellWidths: true
            uniformCellHeights: true
            Repeater {
                model: more.tiles
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    required property int index
                    objectName: "more-" + modelData.id
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: tap.pressed ? Theme.surfaceAlt : Theme.surface
                    opacity: rv.at(index)
                    transform: Translate { y: rv.rise(tile.index) }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Theme.mini ? 16 : Theme.wide ? 32 : 26
                        spacing: Theme.mini ? 2 : 6
                        Icon {
                            Layout.leftMargin: -Math.round(size * 0.14) // the glyph's own margin
                            name: tile.modelData.icon
                            size: Theme.mini ? 28 : Theme.wide ? 52 : 42
                            color: Theme.text
                        }
                        Item { Layout.fillHeight: true }
                        Label {
                            Layout.fillWidth: true
                            text: tile.modelData.name
                            color: Theme.text
                            font.pixelSize: Theme.fontMd
                            font.weight: Font.DemiBold
                        }
                        Label {
                            Layout.fillWidth: true
                            text: tile.modelData.line
                            color: Theme.textMuted
                            // Room for two lines either way, so the names line up across a row.
                            Layout.minimumHeight: Math.ceil(lineSize.lineSpacing) * maximumLineCount
                            font.pixelSize: lineSize.font.pixelSize
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                    TapHandler { id: tap; onTapped: more.pick(tile.modelData) }
                }
            }
        }
    }
}
