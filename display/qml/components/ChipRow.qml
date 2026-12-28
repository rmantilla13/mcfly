import QtQuick
import QtQuick.Controls
import McFly

// A row of pill chips, one chosen, that scrolls sideways when there are more
// than fit, fading at an edge with more behind it: news sources, the boards
// picker, Holdings | Watchlist | Metrics. In glass (Lens): the chosen chip
// gathers the aura under Glass.ink, the rest are resting glass; no shadows,
// which the row's clip would cut.
//
//   ChipRow { model: [{ id, label, color? }]; current: "ops"; onPicked: id => ... }
//
// The row is a touch target tall with the chips drawn across its middle, and
// a chip is never narrower than one: each takes the taps in its own column.
// Not a TapHandler margin: a Flickable takes no touch outside its edges, and
// margins reaching across the gap would pick both neighbours with one tap.
Flickable {
    id: chips
    property var model: []
    property string current: ""
    property int chipHeight: Theme.mini ? 48 : 52
    // What the edges fade into: the page's own colour.
    property color fadeColor: Theme.background
    signal picked(string id)

    implicitWidth: row.width
    implicitHeight: Math.max(chipHeight, Theme.touchTarget)
    contentWidth: row.width
    contentHeight: height
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentWidth > width
    clip: true

    Row {
        id: row
        height: chips.height
        spacing: Theme.mini ? 6 : 10
        Repeater {
            model: chips.model
            delegate: Item {
                id: chip
                required property var modelData
                readonly property bool chosen: chips.current === modelData.id
                readonly property bool dotted: !!modelData.color
                width: Math.max(Theme.touchTarget, label.implicitWidth + (dotted ? 52 : 40))
                height: row.height
                Lens {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: chips.chipHeight
                    kind: chip.chosen ? "active" : "rest"
                    shadow: 0
                    Rectangle {
                        visible: chip.dotted
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10; height: 10; radius: 5
                        color: chip.modelData.color || Theme.accent
                    }
                    Label {
                        id: label
                        // Centred when the chip is wider than its words.
                        x: chip.dotted ? 36 : (parent.width - implicitWidth) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.label
                        color: chip.chosen ? Glass.ink : Theme.text
                        font.pixelSize: Theme.mini ? Theme.fontXs + 1 : Theme.fontSm - 1
                        font.weight: Font.DemiBold
                    }
                }
                TapHandler { onTapped: chips.picked(chip.modelData.id) }
            }
        }
    }

    // Over the chips rather than among them.
    component Edge: Rectangle {
        parent: chips
        z: 1
        width: 40
        height: chips.height
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: chips.fadeColor }
            GradientStop { position: 1; color: Qt.rgba(chips.fadeColor.r, chips.fadeColor.g, chips.fadeColor.b, 0) }
        }
    }
    Edge { visible: chips.contentX > 1.5 }
    Edge { visible: chips.contentX + chips.width < chips.contentWidth - 1.5; x: chips.width - width; rotation: 180 }
}
