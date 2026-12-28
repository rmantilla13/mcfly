import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// A board's statuses in one tile (Store.boardLayout merges two or more in a
// row). All is well: one quiet line. Something isn't: each status is its name
// and a word in its colour, with what is wrong under the ones that need a
// look; one that is down breathes (StatusDot). A long run wraps, `perRow` to a
// row. A tap asks for all of them in full.
//
//   HealthStrip { statuses: [widgets, the worst first]; summary: cell.summary
//                 perRow: cell.perRow; running: boards.shown; onClicked: … }
Rectangle {
    id: strip
    property var statuses: []
    property string summary: ""
    property int perRow: statuses.length
    // Someone can see it: what is down breathes.
    property bool running: true
    signal clicked()

    readonly property bool calm: statuses.every(s => s.state === "ok")
    readonly property int pad: Math.max(16, Theme.spacing)

    implicitHeight: (calm ? line.implicitHeight : grid.implicitHeight) + 2 * pad
    radius: Theme.radius
    color: tap.pressed ? Theme.surfaceAlt : Theme.surface

    RowLayout {
        id: line
        visible: strip.calm
        anchors.left: parent.left
        anchors.right: chevron.left
        anchors.margins: strip.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.mini ? 10 : 16
        Icon { name: "check"; size: Theme.mini ? 22 : 30; color: Theme.gain }
        Label {
            text: strip.summary
            color: Theme.text
            font.pixelSize: Theme.fontMd
            font.weight: Font.DemiBold
        }
        SectionLabel {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            text: strip.calm ? strip.statuses.map(s => s.label).join(", ") : ""
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
    }

    GridLayout {
        id: grid
        visible: !strip.calm
        anchors.left: parent.left
        anchors.right: chevron.left
        anchors.margins: strip.pad
        anchors.verticalCenter: parent.verticalCenter
        columns: Math.max(1, Math.min(strip.perRow, strip.statuses.length))
        columnSpacing: strip.pad
        rowSpacing: strip.pad
        Repeater {
            model: strip.statuses
            delegate: ColumnLayout {
                id: status
                objectName: "healthStatus"
                required property var modelData
                readonly property bool needsLook: modelData.state === "warn" || modelData.state === "down"
                Layout.fillWidth: true
                Layout.preferredWidth: 1 // equal shares
                Layout.alignment: Qt.AlignTop
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.mini ? 10 : 16
                    StatusDot {
                        visible: status.modelData.state === "down"
                        size: Theme.mini ? 10 : 14
                        color: Theme.danger
                        breathing: true
                        running: strip.running
                    }
                    Label {
                        Layout.fillWidth: true
                        text: status.modelData.label || ""
                        color: status.needsLook ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: status.needsLook && status.modelData.detail ? qsTr("%1: %2").arg(status.modelData.stateLabel).arg(status.modelData.detail)
                                                                      : status.modelData.stateLabel || ""
                    color: status.modelData.state === "down" ? Theme.danger : status.modelData.state === "warn" ? Theme.warningInk : Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.Wrap
                    maximumLineCount: Theme.tall ? 3 : 2 // narrower columns
                    elide: Text.ElideRight
                }
            }
        }
    }

    Icon {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: strip.pad
        anchors.verticalCenter: parent.verticalCenter
        name: "right"
        size: Theme.mini ? 18 : 22
        color: Theme.textMuted
    }
    TapHandler { id: tap; onTapped: strip.clicked() }
}
