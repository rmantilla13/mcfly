import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// What is waiting on you (Store.needs), in one block: as many rows as `room`
// holds, the rest a scroll away. An agent's question opens to be answered;
// trouble opens its page, and its × puts it away on every screen.
ColumnLayout {
    id: box
    property real room: 99999
    signal openAsk()
    signal openScreen(int index, var row)

    // Every question an agent has open, and each trouble row.
    readonly property int count: Store.needs.reduce((n, need) => n + need.count, 0)

    visible: Store.needs.length > 0
    spacing: Theme.mini ? 6 : 8

    SectionLabel {
        id: heading
        Layout.fillWidth: true
        text: box.count > 1 ? qsTr("%1 things need you").arg(box.count) : qsTr("Needs you")
    }
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(rows.height + 2 * 6, Math.max(Theme.rowHeight, box.room - heading.implicitHeight - box.spacing))
        radius: Theme.radius
        color: Theme.surface
        FocusFlickable {
            objectName: "needsList"
            // In from the edges, so its fades stay off the block's round corners.
            anchors.fill: parent
            anchors.margins: 6
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            contentHeight: rows.height
            Column {
                id: rows
                width: parent.width
                Repeater {
                    model: Store.needs
                    delegate: Loader {
                        id: need
                        required property var modelData
                        required property int index
                        readonly property bool last: index === Store.needs.length - 1
                        width: rows.width
                        sourceComponent: modelData.kind === "ask" ? question : trouble
                    }
                }
            }
        }
    }

    // The question in full (up to five lines, four at Mini), then who asks and
    // the button.
    // The whole row opens it.
    component Question: Item {
        id: ask
        property var need: ({})
        property bool last: false
        implicitHeight: words.implicitHeight + (Theme.mini ? 16 : 28)
        ColumnLayout {
            id: words
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Theme.mini ? 6 : 16
            anchors.rightMargin: Theme.mini ? 6 : 16
            spacing: Theme.mini ? 4 : 8
            Label {
                Layout.fillWidth: true
                text: ask.need.detail || ""
                color: Theme.text
                font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: Theme.mini ? 4 : 5
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                Label {
                    Layout.fillWidth: true
                    // Not in a narrow tile (Bento's): the heading counts them too.
                    text: ask.need.count > 1 && ask.width > 17 * Theme.fontSm ? qsTr("%1, and %2 more").arg(ask.need.title).arg(ask.need.count - 1) : ask.need.title || ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Lens {
                    kind: "primary"
                    shadow: 0 // the list would cut it off in a straight line
                    implicitWidth: answer.implicitWidth + 44
                    implicitHeight: Theme.mini ? 40 : 52
                    Label {
                        id: answer
                        anchors.centerIn: parent
                        text: qsTr("Answer")
                        color: "white"
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
        Rectangle {
            visible: !ask.last
            anchors.bottom: parent.bottom
            x: words.anchors.leftMargin
            width: words.width
            height: 1
            color: Theme.divider
            opacity: 0.6
        }
        TapHandler { onTapped: box.openAsk() }
    }
    Component {
        id: question
        Question { need: parent.modelData; last: parent.last }
    }
    Component {
        id: trouble
        ListRow {
            id: row
            readonly property var need: parent.modelData
            inset: Theme.mini ? 6 : 16
            last: parent.last
            title: need.title
            detail: need.detail
            detailLines: 2
            onClicked: box.openScreen(need.screen, need)
            IconButton {
                objectName: "dismissNeed"
                icon: "close"
                iconSize: 20
                fill: Theme.surfaceAlt
                ink: Theme.textMuted
                onClicked: Store.dismiss(row.need.id, row.need.kind === "blocked" ? Store.project(row.need.itemId).name : row.need.title)
            }
        }
    }
}
