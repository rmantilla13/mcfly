import QtQuick
import McFly

// A page laid over another: a detail over its list (MasterDetail), a story, a
// tile in full. It fades in with a short rise, inside the page's margins.
//
//   PushedPage { open: …; ColumnLayout { anchors.fill: parent; ScreenHeader { backVisible: true; … } … } }
Rectangle {
    id: page
    property bool open: false
    default property alias content: slot.data

    anchors.fill: parent
    color: Theme.background
    visible: opacity > 0.001
    opacity: open ? 1 : 0
    enabled: open
    Behavior on opacity { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: page.open ? 0 : 24
        Behavior on y { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    }
    // What is tapped here stays here: a row's TapHandler only watches a press,
    // so the rows underneath can take it too, unless this claims it.
    TapHandler { gesturePolicy: TapHandler.WithinBounds }
    Item { id: slot; anchors.fill: parent; anchors.margins: Theme.pageMargin }
}
