import QtQuick
import QtQuick.Controls
import McFly

// Questions to ask with one tap, as buttons. With `columns` they are large and
// all one size, side by side (nothing asked yet); without, each is as wide as
// its words and they flow (under an answer). Long ones wrap, none is cut.
//
//   SuggestionChips { width: …; columns: 2; items: AI.suggestions; onPicked: text => … }
Flow {
    id: chips
    property var items: []
    property int columns: 0
    signal picked(string text)

    readonly property bool large: columns > 0
    readonly property int pad: large && !Theme.mini ? 28 : 20
    readonly property real cell: large ? Math.floor((width - (columns - 1) * spacing) / columns) : width
    // Large ones keep one height: two lines each once one of them needs two.
    readonly property bool wraps: large && Array.from(items).some(text => Math.ceil(metrics.advanceWidth(text)) + 1 > cell - 2 * pad)
    spacing: Theme.mini ? 8 : large ? 16 : 12

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pixelSize: chips.large && !Theme.mini ? Theme.fontMd - 2 : Theme.fontSm
        font.weight: Font.Medium
    }

    Repeater {
        model: chips.items
        delegate: AbstractButton {
            id: chip
            required property string modelData
            objectName: "suggestion"
            width: chips.large ? chips.cell : Math.min(chips.cell, Math.ceil(words.implicitWidth) + 2 * chips.pad)
            height: Math.max(chips.large && !Theme.mini ? 88 : Theme.touchTarget, words.implicitHeight + 24,
                             chips.wraps ? 2 * metrics.lineSpacing + 24 : 0)
            text: modelData
            scale: pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: Theme.quick } }
            background: Lens { fill: chip.pressed ? Theme.surfaceAlt : Theme.surface; radius: chips.large ? Math.min(Theme.radius, height / 2) : height / 2 }
            contentItem: Item {
                Label {
                    id: words
                    x: chips.pad
                    width: chip.width - 2 * chips.pad
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.text
                    textFormat: Text.PlainText
                    color: Theme.text
                    font: metrics.font
                    wrapMode: Text.Wrap
                }
            }
            onClicked: chips.picked(modelData)
        }
    }
}
