import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly

// A list and the thing picked from it. The list has the page to itself and a
// tap opens the detail as a page over it, with a back arrow, cross-fading like
// a Page. Only Wide, a TV or a monitor, has room to keep both up side by side.
//
//   MasterDetail {
//       anchors.fill: parent              // the whole screen; it applies the page margin
//       master: ColumnLayout { ... }      // the list, with its ScreenHeader
//       detailTitle: …; detailSubtitle: …; detailControls: PillButton { ... }
//       detail: RowList { ... }           // what is under that header
//       hasDetail: !!current.id           // nothing picked: the pane hides
//   }
//   ... md.open()                         // a tap on a row (no-op on Wide)
Item {
    id: md
    property alias master: masterHolder.data
    property alias detail: detailHolder.data
    // Something to show on the detail side (otherwise the pane stays hidden
    // and the master takes the room).
    property bool hasDetail: true
    // The detail is pushed over the master (not on Wide).
    property bool detailOpen: false
    // The detail's header: its title, the line under it, its controls.
    property string detailTitle: ""
    property string detailSubtitle: ""
    property alias detailControls: detailHeader.controls
    // The pane's width when the detail is the fixed side...
    property int paneWidth: 720
    // ...or the master's when the list is (Briefs: list fixed, reader fills).
    property bool masterFixed: false
    property int masterWidth: 520

    readonly property bool paned: Theme.wide
    readonly property bool pushed: !paned && detailOpen && hasDetail
    signal closed()

    function open() { if (hasDetail) detailOpen = true }
    function back() { detailOpen = false; closed() }
    // Idle, re-pair, the nav item tapped again: nothing pushed stays up.
    function closeDetail() { if (detailOpen) back() }
    onHasDetailChanged: if (!hasDetail) detailOpen = false

    // Wide only: the gap between the two sides, a hairline down its middle.
    readonly property int gutter: 2 * Theme.spacing
    readonly property int paneSpace: masterFixed ? Math.max(0, width - 2 * Theme.pageMargin - gutter - masterWidth) : paneWidth

    Item {
        id: masterHolder
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        anchors.rightMargin: Theme.pageMargin + (md.paned && md.hasDetail ? md.gutter + md.paneSpace : 0)
    }
    Item {
        id: paneSlot
        visible: md.paned && md.hasDetail
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: Theme.pageMargin
        width: md.paneSpace
        Rectangle { x: -md.gutter / 2; width: 1; height: parent.height; color: Theme.divider }
    }
    PushedPage {
        open: md.pushed
        Item { id: pushedSlot; anchors.fill: parent }
    }

    // The detail under its header, in the pane or on the pushed page.
    ColumnLayout {
        parent: md.paned ? paneSlot : pushedSlot
        anchors.fill: parent
        spacing: Theme.spacing
        ScreenHeader {
            id: detailHeader
            Layout.fillWidth: true
            title: md.detailTitle
            subtitle: md.detailSubtitle
            backVisible: !md.paned
            onBack: md.back()
        }
        Item {
            id: detailHolder
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
