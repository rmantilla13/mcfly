import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Boards: the few numbers the agents keep, one board at a time, as a bento.
// Each tile says one thing: a name, and a number, a word or a line under it.
// A list, a note or a health strip with more to say than its tile holds opens
// in full, as a page over the board. Six columns on a wall, four on the panel,
// two on the small ones.
//
// Store.boardLayout packs the board with no holes; the tiles are placed by
// hand from that, and keep their delegates when the board or the tier
// changes, so they glide to their new places rather than blinking.
Item {
    id: boards
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true
    property int index: 0
    readonly property int shownIndex: Math.min(index, Math.max(0, Store.dashboards.length - 1))
    readonly property var board: Store.dashboards[shownIndex] || ({})
    readonly property var widgets: board.widgets || []
    readonly property int columns: Theme.widgetColumns
    // boardLayout doesn't notify; reading Store.dashboards follows a sync.
    readonly property var cells: Store.dashboards.length > 0 ? Store.boardLayout(shownIndex, columns) : []
    // As many tiles as the fullest board needs, made once: a change of board
    // reuses them, so they move instead of being made again.
    readonly property int slots: {
        let n = 0
        for (let i = 0; i < Store.dashboards.length; ++i)
            n = Math.max(n, Store.boardLayout(i, columns).length)
        return n
    }
    // When the board last changed, and who sent it.
    readonly property string updated: board.updatedLine || ""

    Reveal { id: rv; shown: boards.isCurrent }

    // Tiles glide only just after the board or the tier changed, never as a
    // sync or the first layout puts them in place (the tier is set once the
    // window is up, after the tiles are made).
    property bool gliding: false
    property bool _placed: false
    Component.onCompleted: Qt.callLater(() => boards._placed = true)
    function glide() {
        gliding = shown && !Device.idle && Device.animatedTiles && _placed && boardsView.width > 0
        glideOff.restart()
    }
    onShownIndexChanged: { closeDetail(); boardsView.contentY = 0; glide() }
    onColumnsChanged: glide()
    Timer { id: glideOff; interval: Theme.glide + 100; onTriggered: boards.gliding = false }

    // ---- The tile open in full, by its widget: a sync makes the tiles again.
    property int opened: 0
    property bool detailOpen: false
    readonly property var openCell: cells.find(c => c.index === opened && ["health", "status", "list", "text"].includes(c.kind)) || null
    readonly property var openWidget: openCell ? widgets[opened] || ({}) : ({})
    readonly property string openKind: openCell ? openCell.kind : ""
    // Another tile in its place after a sync: back to the board. Not by its title, which can carry a count.
    // shortcut: a tile added anywhere shuts it too, and two of a kind that swap places aren't told apart, until widgets have ids.
    readonly property string openAs: openKind === "health" ? openKind : openKind + widgets.length
    onOpenAsChanged: closeDetail()
    readonly property bool pushed: detailOpen && !!openCell
    function open(widget) {
        opened = widget
        full.contentY = 0
        detailOpen = true
    }
    function closeDetail() { detailOpen = false }
    function openBoard(at) { index = at; boardsView.contentY = 0 }
    // Nobody comes back to a page left open.
    onIsCurrentChanged: if (!isCurrent) closeDetail()

    // A cell's statuses, what needs a look first.
    function statusesOf(cell) { return (cell ? cell.indexes : []).map(i => widgets[i] || ({})) }

    // Red for down, amber for a warning, `quiet` for the rest.
    function tone(state, quiet) { return state === "down" ? Theme.danger : state === "warn" ? Theme.warningInk : quiet }

    // ---- Geometry: columns of equal width; a row is as tall as what its
    // tiles have to say, so a name that wraps is never cut.
    readonly property real gap: Theme.spacing
    readonly property real colWidth: (boardsView.width - (columns - 1) * gap) / columns
    readonly property var rowHeights: {
        const out = []
        for (let i = 0; i < cells.length; ++i) {
            const c = cells[i]
            const t = i < tiles.count ? tiles.itemAt(i) : null
            const each = ((t ? t.need : 0) - (c.rowSpan - 1) * gap) / c.rowSpan
            for (let r = c.row; r < c.row + c.rowSpan; ++r)
                out[r] = Math.max(out[r] || Theme.touchTarget, Math.ceil(each))
        }
        return out
    }
    readonly property var rowTops: {
        const out = []
        let y = 0
        for (const h of rowHeights) {
            out.push(y)
            y += h + gap
        }
        out.push(y)
        return out
    }
    readonly property real tilesHeight: rowHeights.length > 0 ? rowTops[rowHeights.length] - gap : 0
    function cellHeight(c) { return Math.max(0, (rowTops[c.row + c.rowSpan] || 0) - (rowTops[c.row] || 0) - gap) }

    // A tile: its name at the top and, once there is more than it holds, a
    // line at its foot that says so (then a tap opens it).
    component Card: Rectangle {
        id: card
        property string name: ""
        property string more: ""
        readonly property int pad: Math.max(16, Theme.spacing)
        // Where the rest goes: under the name, above the foot.
        readonly property real bodyTop: pad + (head.visible ? head.height + 4 : 0)
        readonly property real foot: pad + (more.length > 0 ? moreRow.height + 12 : 0)
        property alias nameWidth: head.width
        signal clicked()
        radius: Theme.radius
        color: tap.pressed ? Theme.surfaceAlt : Theme.surface
        SectionLabel {
            id: head
            visible: text.length > 0
            x: card.pad
            y: card.pad
            width: card.width - 2 * card.pad
            text: card.name
            wrapMode: Text.Wrap
        }
        RowLayout {
            id: moreRow
            visible: card.more.length > 0
            x: card.pad
            y: card.height - card.pad - height
            width: card.width - 2 * card.pad
            Label {
                Layout.fillWidth: true
                text: card.more
                color: Theme.text
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
            }
            Icon { name: "right"; size: Theme.mini ? 18 : 22; color: Theme.textMuted }
        }
        TapHandler { id: tap; enabled: card.more.length > 0; onTapped: card.clicked() }
    }

    // One number (or a word), large, with a line or a bar under it.
    component Figure: Card {
        id: figure
        property string value: ""
        property int valueSize: Theme.fontXl
        property color valueColor: Theme.text
        property string under: ""
        property color underColor: Theme.textMuted
        property int underSize: Theme.fontSm
        property int underWeight: Font.Normal
        // 0..1 draws how far along it is, with `fractionLabel` beside the bar;
        // below 0, no bar.
        property real fraction: -1
        property string fractionLabel: ""
        readonly property bool cut: underLabel.truncated
        implicitHeight: bodyTop + block.height + foot
        Column {
            id: block
            x: figure.pad
            y: figure.height - figure.foot - height
            width: figure.width - 2 * figure.pad
            Label {
                width: parent.width
                height: contentHeight // the size it was fitted to, not the one asked for
                text: figure.value
                color: figure.valueColor
                font.pixelSize: figure.valueSize
                renderTypeQuality: figure.valueSize >= 96 ? Text.VeryHighRenderTypeQuality : Text.DefaultRenderTypeQuality
                font.weight: Font.DemiBold
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Theme.fontMd
            }
            Label {
                id: underLabel
                width: parent.width
                visible: text.length > 0
                text: figure.under
                color: figure.underColor
                font.pixelSize: figure.underSize
                font.weight: figure.underWeight
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            RowLayout {
                visible: figure.fraction >= 0
                width: parent.width
                height: Math.round(Theme.fontSm * 1.25) // a line of type, as the other tiles have
                spacing: 12
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Theme.mini ? 8 : 12
                    radius: height / 2
                    color: Theme.surfaceAlt
                    Rectangle {
                        width: Math.max(parent.height, parent.width * figure.fraction)
                        visible: figure.fraction > 0
                        height: parent.height
                        radius: parent.radius
                        color: Theme.accent
                    }
                }
                Label {
                    visible: text.length > 0
                    text: figure.fractionLabel
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSm
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        spacing: Theme.mini ? 8 : 16

        ScreenHeader {
            Layout.fillWidth: true
            title: boards.board.title || qsTr("Boards")
            subtitle: boards.board.subtitle || boards.updated
        }
        ChipRow {
            Layout.fillWidth: true
            visible: Store.dashboards.length > 1
            model: Store.dashboards.map((d, i) => ({ id: String(i), label: d.title }))
            current: String(boards.shownIndex)
            onPicked: id => boards.index = parseInt(id)
        }

        FocusFlickable {
            id: boardsView
            Layout.fillWidth: true
            Layout.fillHeight: true
            fadeColor: Theme.background
            contentHeight: boards.tilesHeight + (freshness.visible ? freshness.height + 2 * boards.gap : 0)

            Repeater {
                id: tiles
                model: boards.slots
                delegate: Item {
                    id: tile
                    objectName: "tile"
                    required property int index
                    readonly property var cell: boards.cells[index] || null
                    readonly property var widget: cell ? boards.widgets[cell.index] || ({}) : ({})
                    readonly property string kind: cell ? cell.kind : ""
                    // Lines a list or a note shows before it says there is more.
                    readonly property int room: cell && cell.rowSpan > 1 ? 8 : 4
                    // How tall it would like to be (rowHeights).
                    readonly property real need: view.item ? view.item.implicitHeight : 0
                    visible: !!cell
                    x: cell ? cell.col * (boards.colWidth + boards.gap) : 0
                    y: cell ? boards.rowTops[cell.row] || 0 : 0 // a shorter board: the rows go first
                    width: cell ? cell.colSpan * boards.colWidth + (cell.colSpan - 1) * boards.gap : 0
                    height: cell ? boards.cellHeight(cell) : 0
                    opacity: rv.at(index)
                    Behavior on x {
                        enabled: boards.gliding
                        NumberAnimation { duration: Theme.glide; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.standard }
                    }
                    Behavior on y {
                        enabled: boards.gliding
                        NumberAnimation { duration: Theme.glide; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.standard }
                    }

                    Loader {
                        id: view
                        anchors.fill: parent
                        sourceComponent: tile.kind === "hero" || tile.kind === "metric" ? metricView
                                       : tile.kind === "health" ? healthView
                                       : tile.kind === "status" ? statusView
                                       : tile.kind === "progress" ? progressView
                                       : tile.kind === "chart" ? chartView
                                       : tile.kind === "list" ? listView
                                       : tile.kind === "text" ? textView : null
                    }

                    // A number; the board's first (the hero) read from across the room.
                    Component {
                        id: metricView
                        Figure {
                            name: tile.widget.label || ""
                            value: tile.widget.valueLabel || ""
                            valueSize: tile.kind === "hero" ? Theme.fontClock : Theme.fontXl
                            under: tile.widget.hasDelta ? tile.widget.deltaLabel || "" : ""
                            underColor: (tile.widget.good ?? tile.widget.up) ? Theme.gain : Theme.loss
                            underSize: tile.kind === "hero" ? Theme.fontMd : Theme.fontSm
                            underWeight: Font.DemiBold
                        }
                    }
                    Component {
                        id: progressView
                        Figure {
                            name: tile.widget.label || ""
                            value: tile.widget.valueLabel || ""
                            fraction: tile.widget.fraction || 0
                            fractionLabel: tile.widget.fractionLabel || ""
                        }
                    }
                    Component {
                        id: healthView
                        HealthStrip {
                            statuses: boards.statusesOf(tile.cell)
                            summary: tile.cell ? tile.cell.summary || "" : ""
                            perRow: tile.cell ? tile.cell.perRow || statuses.length : 0
                            running: boards.shown && !boards.pushed
                            onClicked: boards.open(tile.cell.index)
                        }
                    }
                    Component {
                        id: statusView
                        Figure {
                            name: tile.widget.label || ""
                            value: tile.widget.stateLabel || ""
                            valueSize: Theme.fontLg
                            valueColor: boards.tone(tile.widget.state, Theme.text)
                            under: tile.widget.detail || ""
                            more: cut ? qsTr("Read all") : ""
                            onClicked: boards.open(tile.cell.index)
                        }
                    }

                    // The latest value in the first column, the way there across the rest.
                    Component {
                        id: chartView
                        Figure {
                            name: tile.widget.label || ""
                            nameWidth: Math.max(boards.colWidth, width / 4) - 2 * pad
                            value: tile.widget.valueLabel || ""
                            implicitHeight: Theme.mini ? 140 : Theme.wide ? 260 : 220
                            Sparkline {
                                objectName: "chart"
                                x: parent.nameWidth + 2 * parent.pad
                                y: parent.pad
                                width: parent.width - x - parent.pad
                                height: parent.height - 2 * parent.pad
                                points: tile.widget.points || []
                                color: Theme.accent
                                progress: rv.at(tile.index + 2)
                            }
                        }
                    }

                    Component {
                        id: listView
                        Card {
                            id: listCard
                            readonly property var items: tile.widget.items || []
                            // One over is shown: the line that says so takes as much room.
                            readonly property int fits: items.length <= tile.room + 1 ? items.length : tile.room
                            name: tile.widget.title || ""
                            more: items.length > fits ? qsTr("%1 more").arg(items.length - fits) : ""
                            implicitHeight: bodyTop + 8 + listed.height + foot
                            onClicked: boards.open(tile.cell.index)
                            Column {
                                id: listed
                                x: listCard.pad
                                y: listCard.bodyTop + 8
                                width: listCard.width - 2 * listCard.pad
                                spacing: Theme.mini ? 6 : 10
                                Repeater {
                                    model: listCard.items.slice(0, listCard.fits)
                                    delegate: Label {
                                        required property string modelData
                                        width: listed.width
                                        text: modelData
                                        color: Theme.text
                                        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }

                    Component {
                        id: textView
                        Card {
                            id: noteCard
                            name: tile.widget.title || ""
                            more: note.truncated ? qsTr("Read all") : ""
                            implicitHeight: bodyTop + 8 + note.height + foot
                            onClicked: boards.open(tile.cell.index)
                            Label {
                                id: note
                                x: noteCard.pad
                                y: noteCard.bodyTop + 8
                                width: noteCard.width - 2 * noteCard.pad
                                text: tile.widget.body || ""
                                color: Theme.text
                                font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                                lineHeight: 1.2
                                wrapMode: Text.Wrap
                                maximumLineCount: tile.room + 1
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
            // The header has the board's own line; when it came is down here.
            Label {
                id: freshness
                visible: !!boards.board.subtitle && text.length > 0
                y: boards.tilesHeight + boards.gap
                width: boardsView.width
                text: boards.updated
                color: Theme.textMuted
                font.pixelSize: Theme.fontSm
                wrapMode: Text.WordWrap
            }

            // Over the view, not in its content.
            EmptyState {
                parent: boardsView
                anchors.fill: parent
                visible: boards.cells.length === 0
                readonly property bool none: Store.dashboards.length === 0
                icon: "board"
                text: none ? qsTr("No boards yet") : qsTr("Nothing on this board yet")
                hint: none ? qsTr("An agent keeps the few numbers you track here.") : qsTr("Its numbers show here when its agent sends them.")
                url: none ? "https://mcfly.bot/agents" : ""
                action: qsTr("Add an agent")
                caption: qsTr("Pick what it's for and get the prompt to paste.")
            }
        }
    }

    // ---- One tile in full, over the board on every panel: a pane beside it
    // would squeeze the tiles.
    PushedPage {
        objectName: "fullPage"
        open: boards.pushed
        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.spacing
            ScreenHeader {
                Layout.fillWidth: true
                title: boards.openKind === "health" ? qsTr("Health")
                     : boards.openWidget.title || boards.openWidget.label || (boards.openKind === "list" ? qsTr("List") : qsTr("Note"))
                subtitle: boards.openKind === "health" ? boards.openCell.summary : boards.openWidget.stateLabel || boards.board.title || ""
                backVisible: true
                onBack: boards.closeDetail()
            }
            RowList {
                id: full
                Layout.fillWidth: true
                Layout.fillHeight: true
                Repeater {
                    id: fullRows
                    model: boards.openKind === "health" ? boards.statusesOf(boards.openCell)
                         : boards.openKind === "list" ? (boards.openWidget.items || []).map(t => ({ title: t })) : []
                    delegate: ListRow {
                        objectName: "fullRow"
                        required property var modelData
                        required property int index
                        width: full.width
                        inset: full.bleed
                        enabled: false // read, not tapped
                        last: index === fullRows.count - 1
                        title: modelData.title || modelData.label || ""
                        titleWeight: modelData.title ? Font.Normal : Font.DemiBold
                        detail: modelData.detail || ""
                        detailLines: 99
                        value: modelData.stateLabel || ""
                        valueColor: boards.tone(modelData.state, Theme.textMuted)
                    }
                }
                Label {
                    objectName: "fullText"
                    visible: text.length > 0
                    x: full.bleed
                    width: Math.min(Theme.readWidth, full.width - 2 * full.bleed)
                    text: boards.openKind === "text" ? boards.openWidget.body || "" : boards.openKind === "status" ? boards.openWidget.detail || "" : ""
                    color: Theme.text
                    font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                    lineHeight: 1.3
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
