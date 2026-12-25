import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// One row of a list, the same on every page: a title that wraps, a line under
// it, and one thing on the right (a value, or whatever is put inside). Rows sit
// in one block with a hairline between them, never in a box each.
//
//   ListRow { title: …; detail: …; value: …; last: index === count - 1; onClicked: … }
Item {
    id: row
    property string title: ""
    property int titleLines: 99
    property string detail: ""
    property int detailLines: 1
    // StyledText for a detail with a word in a colour: its other words escaped.
    property int detailFormat: Text.PlainText
    property color detailColor: Theme.textMuted
    // A glyph before the words, on a disc of its colour.
    property string icon: ""
    property color iconColor: Theme.textMuted
    property string value: ""
    property color valueColor: Theme.text
    // Leads somewhere: a chevron says so.
    property bool chevron: false
    property bool last: false
    // The one open beside the list (Wide).
    property bool chosen: false
    // Room between the block's edge and the words.
    property int inset: Theme.mini ? 16 : 28
    property int titleSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
    // Font.Normal for a row that is something to read, not a name.
    property int titleWeight: Font.DemiBold
    // Seen on the page and on a block, in light and dark.
    property color pressedColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
    // Before the words, after the glyph (a picture, a colour bar).
    property alias leading: leadingSlot.data
    default property alias trailing: trailingSlot.data
    signal clicked()

    implicitHeight: Math.max(Theme.rowHeight, content.implicitHeight + (Theme.mini ? 20 : 32))
    implicitWidth: 320

    Rectangle {
        anchors.fill: parent
        anchors.margins: 6
        radius: Theme.radius - 8
        color: row.chosen ? Theme.accentSoft : row.pressedColor
        opacity: tap.pressed || row.chosen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
    }

    RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: row.inset
        anchors.rightMargin: row.inset
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        readonly property int gap: Theme.mini ? 12 : 20

        Rectangle {
            visible: row.icon.length > 0
            Layout.rightMargin: content.gap
            Layout.preferredWidth: Theme.mini ? 36 : 48
            Layout.preferredHeight: Layout.preferredWidth
            radius: width / 2
            color: Qt.rgba(row.iconColor.r, row.iconColor.g, row.iconColor.b, 0.18)
            Icon { anchors.centerIn: parent; name: row.icon; size: Theme.mini ? 18 : 24; color: row.iconColor }
        }
        // Both slots stay, empty or not: a hidden Row never hears that
        // something in it has come back.
        Row {
            id: leadingSlot
            Layout.rightMargin: implicitWidth > 0 ? content.gap : 0
            spacing: content.gap
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Label {
                Layout.fillWidth: true
                text: row.title
                textFormat: Text.PlainText
                color: Theme.text
                font.pixelSize: row.titleSize
                font.weight: row.titleWeight
                wrapMode: Text.Wrap
                maximumLineCount: row.titleLines
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: row.detail
                textFormat: row.detailFormat
                color: row.detailColor
                font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                wrapMode: Text.WordWrap
                maximumLineCount: row.detailLines
                elide: Text.ElideRight
            }
        }
        Row {
            id: trailingSlot
            Layout.leftMargin: implicitWidth > 0 ? content.gap : 0
            spacing: content.gap
        }
        Label {
            visible: row.value.length > 0
            Layout.leftMargin: content.gap
            text: row.value
            textFormat: Text.PlainText
            color: row.valueColor
            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
            font.features: ({ "tnum": 1 })
        }
        Icon { visible: row.chevron; Layout.leftMargin: content.gap; name: "right"; size: Theme.mini ? 18 : 22; color: Theme.textMuted }
    }

    Rectangle {
        visible: !row.last
        anchors.bottom: parent.bottom
        x: row.inset
        width: parent.width - 2 * row.inset
        height: 1
        color: Theme.divider
        opacity: 0.6
    }
    TapHandler { id: tap; onTapped: row.clicked() }
}
