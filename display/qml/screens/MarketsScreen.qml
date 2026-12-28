import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Markets: how the holdings are doing, a row per symbol with today's line and
// its price, under what they are worth together. A chip has the symbols only
// watched, another the other numbers agents count. What the agent says to
// keep an eye on stands after the name. A tap opens one: its day large, the
// holding, what the agent noticed and wrote, and every number it sent.
// Metrics are coloured by whether the move is the good way for that number,
// not by up or down.
Item {
    id: markets
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true

    // "held", "watching" (Store.quoteGroups) or "metrics".
    property string filter: "held"
    readonly property var filters: Store.quoteGroups.map(g => ({ id: g.id, label: g.label + " " + g.count }))
        .concat(Store.metricGroups.length > 0 ? [{ id: "metrics", label: qsTr("Metrics") }] : [])
    readonly property string showing: filters.some(f => f.id === filter) ? filter : filters.length > 0 ? filters[0].id : ""
    // What the page is on, for what the assistant is asked: "markets" or "metrics".
    readonly property string segment: showing === "metrics" ? "metrics" : "markets"
    readonly property bool onMetrics: segment === "metrics"
    // The rows, in groups: a metric group has its name over it.
    readonly property var groups: onMetrics ? Store.metricGroups.map(g => ({ name: g.name, rows: g.metrics }))
                                            : Store.quoteGroups.filter(g => g.id === showing).map(g => ({ name: "", rows: g.quotes }))
    readonly property var all: onMetrics ? Store.metrics : Store.quotes

    // The one open, by its symbol or key; read beside the list, so a sync
    // brings it up to date.
    property string selected: ""
    readonly property var current: all.find(r => idOf(r) === selected) || (groups.length > 0 ? groups[0].rows[0] : {})
    onCurrentChanged: if (selected.length > 0 && idOf(current) !== selected) md.closeDetail() // it left the feed: back to the list
    function pick(id) {
        selected = id
        body.contentY = 0
        md.open()
    }
    function closeDetail() { md.closeDetail(); filter = "held"; list.contentY = 0 }

    function idOf(row) { return row.symbol || row.key || "" }
    function toneOf(row) {
        if (onMetrics)
            return row.trend === "flat" ? Theme.textMuted : row.good ? Theme.gain : Theme.loss
        return row.flat ? Theme.textMuted : row.up ? Theme.gain : Theme.loss
    }
    function upDown(up) { return up ? Theme.gain : Theme.loss }
    // "−$48.20 today, −0.10%", or without the share when it isn't known.
    function withShare(phrase, share) { return share ? qsTr("%1, %2").arg(phrase).arg(share) : phrase }
    // A row's second line: the name, then what to keep an eye on in amber.
    // StyledText, so the agent's own words are escaped.
    function plain(text) { return String(text || "").replace(/&/g, "&amp;").replace(/</g, "&lt;") }
    function under(row) {
        if (onMetrics)
            return !row.usualLabel ? "" : row.anomaly ? qsTr("Big change, usually %1").arg(row.usualLabel) : qsTr("Usually %1").arg(row.usualLabel)
        const watch = row.watchText ? "<font color=\"" + Theme.warningInk + "\">" + plain(row.watchText) + "</font>" : ""
        return [plain(row.name), watch].filter(s => !!s).join(" · ")
    }

    Reveal { id: rv; shown: markets.isCurrent }

    // The width every row gives its price, so the digits line up: the widest there is.
    TextMetrics {
        id: widest
        font.family: Theme.fontFamily
        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
        text: markets.all.reduce((w, r) => { const t = r.priceLabel || r.valueLabel || ""; return t.length > w.length ? t : w }, "+00.00%")
    }

    // A price or a value. One this display saw change a moment ago (changedMs)
    // slides in from the way it moved; asked as the row is made, since a sync
    // makes them all again.
    component Price: Label {
        id: price
        property var row: ({})
        text: row.priceLabel || row.valueLabel || ""
        color: Theme.text
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
        transform: Translate { id: shift }
        function play() {
            if (!markets.shown || Device.idle || !Device.animatedTiles || !(row.changedMs > 0) || Date.now() - row.changedMs > 3000)
                return
            slide.from = row.changedUp ? 14 : -14
            swap.restart()
        }
        onRowChanged: play()
        Component.onCompleted: play()
        ParallelAnimation {
            id: swap
            NumberAnimation { id: slide; target: shift; property: "y"; to: 0; duration: Theme.smooth; easing.type: Easing.OutCubic }
            OpacityAnimator { target: price; from: 0; to: 1; duration: Theme.smooth }
        }
    }

    // Where the price sits between each low and high, one beside the other.
    component Ranges: ColumnLayout {
        id: ranges
        property var list: []
        visible: list.length > 0
        Layout.fillWidth: true
        spacing: 12
        SectionLabel { Layout.fillWidth: true; text: qsTr("Low to high") }
        GridLayout {
            Layout.fillWidth: true
            columns: body.roomy ? 3 : 1
            columnSpacing: Theme.mini ? 24 : 48
            rowSpacing: 20
            Repeater {
                model: ranges.list
                delegate: ColumnLayout {
                    id: range
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 6
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 16
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) }
                        Rectangle {
                            x: Math.round(range.modelData.pos * (parent.width - width))
                            width: 16; height: 16; radius: 8
                            color: Theme.text
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: span.y + span.height
                        Label { id: low; text: range.modelData.lowLabel; color: Theme.text; font.pixelSize: Theme.fontXs; font.features: ({ "tnum": 1 }) }
                        Label {
                            id: span
                            anchors.horizontalCenter: parent.horizontalCenter
                            // Under them when the two leave it no room ("1,234,568 MXN").
                            y: low.width + width + high.width + 16 > parent.width ? low.height : 0
                            text: range.modelData.label
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontXs
                        }
                        Label { id: high; anchors.right: parent.right; text: range.modelData.highLabel; color: Theme.text; font.pixelSize: Theme.fontXs; font.features: ({ "tnum": 1 }) }
                    }
                }
            }
        }
    }

    MasterDetail {
        id: md
        objectName: "marketsDetail"
        anchors.fill: parent
        hasDetail: markets.idOf(markets.current).length > 0
        detailTitle: markets.onMetrics ? markets.current.label || "" : markets.current.symbol || ""
        detailSubtitle: markets.onMetrics ? markets.current.group || "" : markets.current.name || ""

        master: ColumnLayout {
            anchors.fill: parent
            spacing: Theme.mini ? 8 : 16
            ScreenHeader {
                Layout.fillWidth: true
                title: qsTr("Markets")
                subtitle: markets.onMetrics ? "" : Store.marketBreadth.line || ""
            }
            ChipRow {
                objectName: "marketsChips"
                visible: markets.filters.length > 1
                Layout.fillWidth: true
                model: markets.filters
                current: markets.showing
                onPicked: id => {
                    markets.filter = id
                    markets.selected = "" // beside the list: its first row, not one from the list before
                    list.contentY = 0
                    body.contentY = 0
                }
            }
            RowList {
                id: list
                objectName: "marketsList"
                visible: markets.filters.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true

                // What the holdings are worth together, on the page itself.
                Item {
                    visible: markets.showing === "held"
                    width: list.width
                    height: sum.y + sum.implicitHeight + (Theme.mini ? 12 : 24)
                    GridLayout {
                        id: sum
                        readonly property bool oneLine: worth.implicitWidth + today.implicitWidth + overall.implicitWidth + 2 * columnSpacing <= width
                        x: list.bleed
                        y: Theme.mini ? 0 : 12
                        width: parent.width - 2 * x
                        columns: oneLine ? 3 : 1
                        columnSpacing: 24
                        rowSpacing: 4
                        Label {
                            id: worth
                            objectName: "marketsWorth"
                            Layout.alignment: Qt.AlignBaseline
                            text: Store.portfolio.valueLabel || ""
                            color: Theme.text
                            font.pixelSize: Theme.fontXl
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                        Label {
                            id: today
                            Layout.alignment: Qt.AlignBaseline
                            text: Store.portfolio.dayChangeLabel ? markets.withShare(qsTr("%1 today").arg(Store.portfolio.dayChangeLabel), Store.portfolio.dayPctLabel) : ""
                            color: markets.upDown(Store.portfolio.dayUp)
                            font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                            font.weight: Font.DemiBold
                        }
                        Label {
                            id: overall
                            Layout.alignment: Qt.AlignBaseline
                            Layout.fillWidth: true
                            horizontalAlignment: sum.oneLine ? Text.AlignRight : Text.AlignLeft
                            text: Store.portfolio.totalChangeLabel ? markets.withShare(qsTr("%1 overall").arg(Store.portfolio.totalChangeLabel), Store.portfolio.totalPctLabel) : ""
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSm
                        }
                    }
                }

                Repeater {
                    model: markets.groups
                    delegate: Column {
                        id: group
                        required property var modelData
                        required property int index
                        width: list.width
                        SectionLabel {
                            visible: text.length > 0
                            x: list.bleed
                            topPadding: group.index > 0 ? Theme.spacing : 8
                            text: group.modelData.name
                        }
                        Repeater {
                            model: group.modelData.rows
                            delegate: ListRow {
                                id: row
                                required property var modelData
                                required property int index
                                objectName: "marketsRow"
                                width: list.width
                                inset: list.bleed
                                last: index === group.modelData.rows.length - 1
                                chosen: md.paned && markets.idOf(modelData) === markets.idOf(markets.current)
                                title: modelData.symbol || modelData.label || ""
                                detail: markets.under(modelData)
                                detailLines: 2
                                detailFormat: markets.onMetrics ? Text.PlainText : Text.StyledText
                                detailColor: markets.onMetrics && modelData.anomaly ? markets.toneOf(modelData) : Theme.textMuted
                                opacity: rv.at(index)
                                transform: Translate { y: rv.rise(row.index) }
                                onClicked: markets.pick(markets.idOf(modelData))

                                Sparkline {
                                    readonly property real place: group.y + row.y + (row.height - height) / 2 - list.contentY
                                    visible: !Theme.mini
                                    // Only the ones on screen are drawn: thirty paths under the edge are work for nothing.
                                    opacity: place < list.height && place + height > 0 ? 1 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Theme.tall ? 120 : 200
                                    height: 44
                                    // Today's bars when the agent sent them, else the last prices.
                                    points: row.modelData.tilePoints || row.modelData.history
                                    color: markets.toneOf(row.modelData)
                                    lineWidth: 2.5
                                }
                                Column {
                                    objectName: "marketsPrice"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.ceil(widest.advanceWidth) + 16
                                    spacing: 2
                                    Price { anchors.right: parent.right; row: row.modelData; font.pixelSize: widest.font.pixelSize }
                                    Label {
                                        anchors.right: parent.right
                                        visible: !markets.onMetrics || row.modelData.hasDelta
                                        text: markets.onMetrics ? row.modelData.deltaLabel : row.modelData.pctLabel
                                        color: markets.toneOf(row.modelData)
                                        font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }
                    }
                }
            }
            EmptyState {
                visible: markets.filters.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "chart"
                text: qsTr("No prices yet")
                hint: qsTr("The stocks you follow and the numbers you track, like sales or uptime, show up here.")
                url: "https://mcfly.bot/agents"
                action: qsTr("Add an agent")
                caption: qsTr("Pick what it's for and get the prompt to paste.")
            }
        }

        detail: FocusFlickable {
            id: body
            readonly property var row: markets.current
            readonly property var position: row.position || ({})
            readonly property var day: row.intraday || ({})
            readonly property bool roomy: width > 760
            // The holding in four, or how a metric stands.
            readonly property var facts: (markets.onMetrics ? [
                { label: qsTr("Usually"), value: row.usualLabel },
                { label: qsTr("Updated"), value: row.asOfLabel },
                { label: qsTr("Sent by"), value: row.agentName }
            ] : [
                { label: qsTr("Worth"), value: position.valueLabel },
                { label: qsTr("Today"), value: position.dayChangeLabel, tone: markets.upDown(position.dayUp) },
                { label: markets.withShare(qsTr("Overall"), position.totalPctLabel), value: position.totalChangeLabel, tone: markets.upDown(position.totalUp) },
                { label: qsTr("Average cost"), value: position.avgCostLabel }
            ]).filter(f => !!f.value)
            readonly property var numbers: markets.onMetrics ? [] : [{ label: qsTr("You own"), value: [position.sharesLabel, position.weightLabel].filter(s => !!s).join(", ") }]
                .concat(row.stats || [], [
                    { label: qsTr("Today's move"), value: row.moveLabel },
                    { label: qsTr("Updated"), value: row.asOfLabel },
                    { label: qsTr("Sent by"), value: row.agentName }
                ]).filter(n => !!n.value)
            anchors.fill: parent
            fadeColor: Theme.background
            contentHeight: story.implicitHeight
            ColumnLayout {
                id: story
                width: body.width
                spacing: Theme.mini ? 20 : 28

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 24
                    Price { row: body.row; font.pixelSize: Theme.fontXl; Layout.alignment: Qt.AlignBaseline }
                    Label {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBaseline
                        text: markets.onMetrics ? (body.row.hasDelta ? body.row.deltaLabel : "") : markets.withShare(body.row.changeLabel || "", body.row.pctLabel)
                        color: markets.toneOf(body.row)
                        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }

                // Today's session when the agent sent its bars (the line fills
                // in toward the close; dashed: the previous close), else the
                // last prices.
                IntradayChart {
                    id: session
                    visible: count > 1
                    Layout.fillWidth: true
                    Layout.rightMargin: 4 // room for the dot at its end
                    opacity: body.contentY < y + height ? 1 : 0 // scrolled off, it isn't drawn
                    Layout.preferredHeight: (Theme.mini ? 130 : 240) + labelHeight
                    points: body.day.points || []
                    baseY: body.day.baseY ?? -1
                    color: markets.toneOf(body.row)
                    openLabel: body.day.openLabel ? qsTr("%1, %2").arg(body.day.dayLabel).arg(body.day.openLabel) : ""
                    closeLabel: body.day.closeLabel || ""
                }
                Sparkline {
                    objectName: "marketsHistory"
                    visible: !session.visible && count > 1
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.mini ? 130 : 240
                    Layout.rightMargin: 4
                    opacity: body.contentY < y + height ? 1 : 0
                    points: body.row.history || []
                    color: markets.toneOf(body.row)
                }

                GridLayout {
                    visible: body.facts.length > 0
                    Layout.fillWidth: true
                    columns: body.roomy ? 4 : 2
                    columnSpacing: 24
                    rowSpacing: 20
                    Repeater {
                        model: body.facts
                        delegate: ColumnLayout {
                            id: fact
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 4
                            SectionLabel { Layout.fillWidth: true; text: fact.modelData.label }
                            Label {
                                Layout.fillWidth: true
                                text: fact.modelData.value
                                color: fact.modelData.tone || Theme.text
                                font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
                // One only watched has no holding to tell: where it sits comes first.
                Ranges { list: body.facts.length === 0 ? body.row.ranges || [] : [] }

                ColumnLayout {
                    visible: signalRows.count > 0
                    Layout.fillWidth: true
                    spacing: 0
                    SectionLabel { Layout.fillWidth: true; text: qsTr("Signals") }
                    Repeater {
                        id: signalRows
                        model: body.row.signals || []
                        delegate: ListRow {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            enabled: false // read, not tapped
                            inset: 0
                            last: index === signalRows.count - 1
                            icon: modelData.tone === "up" ? "arrow-up" : modelData.tone === "down" ? "arrow-down" : "info"
                            iconColor: modelData.tone === "watch" ? Theme.warningInk : markets.upDown(modelData.tone === "up")
                            title: modelData.text
                            titleWeight: Font.Normal
                        }
                    }
                }

                ColumnLayout {
                    visible: note.text.length > 0
                    Layout.fillWidth: true
                    spacing: Theme.mini ? 4 : 8
                    SectionLabel { Layout.fillWidth: true; text: qsTr("Note") }
                    Label {
                        id: note
                        Layout.fillWidth: true
                        Layout.maximumWidth: Theme.readWidth
                        text: body.row.note || ""
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                        lineHeight: 1.3
                        wrapMode: Text.WordWrap
                    }
                }

                Ranges { list: body.facts.length > 0 ? body.row.ranges || [] : [] }

                // Every other number, two beside each other where there is room.
                GridLayout {
                    Layout.fillWidth: true
                    columns: body.roomy ? 2 : 1
                    columnSpacing: 2 * Theme.spacing
                    rowSpacing: 0
                    Repeater {
                        id: numberRows
                        model: body.numbers
                        delegate: ListRow {
                            id: number
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            enabled: false // read, not tapped
                            inset: 0
                            // No line under the bottom row, one number or two.
                            last: index >= numberRows.count - (body.roomy && numberRows.count % 2 === 0 ? 2 : 1)
                            title: modelData.label
                            titleSize: Theme.fontSm
                            titleWeight: Font.Normal
                            Label {
                                width: Math.min(implicitWidth, number.width * 0.66)
                                horizontalAlignment: Text.AlignRight
                                text: number.modelData.value
                                color: Theme.text
                                font.pixelSize: Theme.fontSm
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }
}
