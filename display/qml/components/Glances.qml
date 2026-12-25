import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// One line each from the newest brief, the markets and the news, in one block
// split by hairlines: side by side, or `vertical`. Each opens its page; one
// with nothing to say isn't there.
Rectangle {
    id: glances
    property bool vertical: false
    signal openScreen(int index)

    readonly property var rows: {
        const out = [], brief = Store.latestBrief, held = Store.portfolio, news = Store.news
        if (brief.title)
            out.push({ name: qsTr("Brief, %1").arg(brief.whenLabel), line: brief.title, screen: 1 })
        if (held.dayPctLabel)
            out.push({ name: qsTr("Your holdings"), line: qsTr("%1 today").arg(held.dayPctLabel), ink: held.dayUp ? Theme.gain : Theme.loss, screen: 2 })
        else if (Store.quotes.length > 0)
            out.push({ name: qsTr("Markets"), line: Store.marketBreadth.label, screen: 2 })
        if (news.hero)
            out.push({ name: qsTr("News"), line: news.hero.headline, screen: 3 })
        return out
    }

    visible: rows.length > 0
    implicitHeight: grid.implicitHeight
    radius: Theme.radius
    color: Theme.surface

    GridLayout {
        id: grid
        anchors.fill: parent
        columns: glances.vertical ? 1 : 3
        rowSpacing: 0
        columnSpacing: 0
        uniformCellWidths: true
        Repeater {
            model: glances.rows
            delegate: Item {
                id: glance
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: words.implicitHeight + 44
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: Theme.radius - 8
                    color: Theme.surfaceAlt
                    opacity: tap.pressed ? 1 : 0
                }
                ColumnLayout {
                    id: words
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: 22
                    anchors.margins: 28
                    spacing: 6
                    SectionLabel { Layout.fillWidth: true; text: glance.modelData.name }
                    Label {
                        Layout.fillWidth: true
                        text: glance.modelData.line
                        color: glance.modelData.ink || Theme.text
                        font.pixelSize: Theme.fontMd - 2
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
                // A hairline before it, but for the first.
                Rectangle {
                    visible: glance.index > 0
                    x: glances.vertical ? 28 : 0
                    y: glances.vertical ? 0 : 24
                    width: glances.vertical ? parent.width - 56 : 1
                    height: glances.vertical ? 1 : parent.height - 48
                    color: Theme.divider
                    opacity: 0.6
                }
                TapHandler { id: tap; onTapped: glances.openScreen(glance.modelData.screen) }
            }
        }
    }
}
