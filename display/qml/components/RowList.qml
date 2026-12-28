import QtQuick
import QtQuick.Layouts
import McFly

// A page's list: rows straight on the page with a hairline between them (no
// box), fading at an edge where there is more. The rows reach `bleed` past the
// page's margin on both sides, so a pressed row has room round its words while
// the words stay on the margin: give a ListRow in it `inset: list.bleed`.
//
//   RowList { id: list; Layout.fillWidth: true; Layout.fillHeight: true
//             Repeater { model: …; delegate: ListRow { width: parent.width; inset: list.bleed; … } } }
FocusFlickable {
    id: list
    readonly property int bleed: Theme.mini ? 12 : 16
    default property alias rows: column.data
    property alias spacing: column.spacing
    Layout.leftMargin: -bleed
    Layout.rightMargin: -bleed
    fadeColor: Theme.background
    contentHeight: column.implicitHeight
    Column {
        id: column
        width: list.width
    }
}
