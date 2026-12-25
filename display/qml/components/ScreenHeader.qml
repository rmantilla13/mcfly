import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// Every page's first row, a list's and its detail's alike: the title in full, a
// line under it, a back arrow on a detail, and the page's controls at the right
// (a switch, a button or two). On the small tiers the controls take a row of
// their own when the title needs the width.
Item {
    id: header
    property string title: ""
    property string subtitle: ""
    property bool backVisible: false
    signal back()
    default property alias controls: controlsRow.data

    readonly property int gap: Theme.mini ? 12 : 20
    readonly property bool wraps: (Theme.mini || Theme.tall) && controlsRow.implicitWidth > 0
                                  && (backVisible ? arrow.width + gap : 0) + Math.ceil(oneLine.advanceWidth) + 1 + gap + controlsRow.implicitWidth > width

    implicitHeight: col.implicitHeight
    implicitWidth: col.implicitWidth

    TextMetrics { id: oneLine; font: titleLabel.font; text: header.title }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            // The same with or without a line under the title or controls
            // beside it, so what follows starts on one line on every page.
            Layout.minimumHeight: Theme.mini ? 0 : 72
            spacing: 0
            IconButton {
                id: arrow
                objectName: "headerBack"
                Layout.rightMargin: header.gap
                visible: header.backVisible
                icon: "left"
                fill: Theme.surface
                onClicked: header.back()
            }
            ColumnLayout {
                Layout.fillWidth: true
                // At one height on every page, a line under it or not; beside a button, on its middle.
                Layout.alignment: header.backVisible || controlsRow.implicitWidth > 0 ? Qt.AlignVCenter : Qt.AlignTop
                spacing: 2
                Label {
                    id: titleLabel
                    objectName: "headerTitle"
                    Layout.fillWidth: true
                    text: header.title
                    textFormat: Text.PlainText
                    color: Theme.text
                    font.pixelSize: Theme.fontLg
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 4 // an agent's, 200 characters at most
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: header.subtitle
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
            // The slots stay, empty or not: in one that is hidden the Row never
            // hears that a control has come back.
            Item {
                id: besideTitle
                implicitWidth: header.wraps ? 0 : controlsRow.implicitWidth
                implicitHeight: header.wraps ? 0 : controlsRow.implicitHeight
                Layout.leftMargin: implicitWidth > 0 ? header.gap : 0
            }
        }
        Item {
            id: underTitle
            implicitHeight: header.wraps ? controlsRow.implicitHeight : 0
            Layout.topMargin: header.wraps ? (Theme.mini ? 8 : 16) : 0
        }
    }

    Row {
        id: controlsRow
        parent: header.wraps ? underTitle : besideTitle
        spacing: 12
    }
}
