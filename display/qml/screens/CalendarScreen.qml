import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Calendar: one day at a time, today first. The week is a button a day along
// the top; what comes after it is behind Later, a row a day. A day reads as a
// list (when, whose calendar by its colour, what and where, then its reminders
// and to-dos) or as hours, with what overlaps side by side.
Item {
    id: calendar
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true

    // "" is today, so midnight moves it on by itself; "later" is the list of
    // days after the week; else a day, yyyy-MM-dd, until it is over.
    property string picked: ""
    property bool hours: false
    readonly property var week: Store.eventDays.slice(0, 7)
    readonly property var laterDays: Store.eventDays.slice(7)
    readonly property bool laterOpen: picked === "later" && laterDays.length > 0
    readonly property var info: Store.eventDays.find(d => d.day === picked) || week[0] || ({})
    readonly property string day: info.day || ""
    readonly property bool beyond: laterDays.some(d => d.day === day)
    readonly property var events: info.events || []
    readonly property var tasks: info.tasks || []
    readonly property bool free: !info.countLabel
    // By the hour or as a list; a day with only to-dos has no hours to show.
    readonly property bool byHour: hours && events.length > 0
    // Anything to show at all: a subscription, or what an agent put here.
    readonly property bool hasCalendar: Store.calendarSources.length > 0 || Store.events.length > 0 || Store.eventDays.some(d => !!d.countLabel)

    // The store's clock, on the minute (nowAngle is a quarter degree a minute).
    readonly property real nowMs: {
        const d = new Date(Store.today + "T00:00:00")
        d.setMinutes(Store.nowAngle * 4)
        return d.getTime()
    }
    function isPast(event) { return event.endMs <= nowMs }
    function isNow(event) { return day === Store.today && !event.all_day && event.startMs <= nowMs && event.endMs > nowMs }

    function pick(what) { picked = what; settle("") }
    function closeDetail() { hours = false; pick("") }
    // Where a day opens: at one event, or at now on today, or at its first.
    // Not on a sync, which leaves the page where it was.
    property string target: ""
    function settle(id) {
        target = id
        Qt.callLater(place)
        placeAgain.restart()
    }
    // Rows that wrap find their height a frame later, a page just made its own.
    Timer { id: placeAgain; interval: Theme.smooth; onTriggered: calendar.place() }
    function place() {
        const next = target ? events.findIndex(e => e.id === target) : events.findIndex(e => !e.all_day && !isPast(e))
        const at = next < 0 && events.length > 0 && !target ? events.length - 1 : next
        // A target that is no event is one of the reminders and to-dos, under them.
        const row = laterOpen ? null : at >= 0 ? rows.itemAt(at) : taskRows.itemAt(tasks.findIndex(t => t.id === target))
        if (row)
            row.parent.forceLayout()
        // The first with a time comes after the all-day ones: keep those in view too.
        const top = !row || (!target && events.slice(0, at).every(e => e.all_day)) ? 0 : row.y - 10 // clear of the fade
        list.contentY = Math.max(0, Math.min(top, list.contentHeight - list.height))
        const timed = events.filter(e => !e.all_day)
        const ahead = timed.find(e => !isPast(e))
        const now = day === Store.today ? grid.hourOf(nowMs) : 0
        const start = ahead ? grid.hourOf(ahead.startMs) : 0
        // At now, or at what is next when that is too far down to show with it.
        const from = now > 0 && (!ahead || (start - now + 2) * grid.perHour < gridView.height) ? now : start
        // From a whole hour a little before, its label clear of the fade.
        gridView.contentY = Math.max(0, Math.min(grid.yOf(Math.floor(from - 0.25)) - gridView.fadeHeight - 10,
                                                 gridView.contentHeight - gridView.height))
    }
    onIsCurrentChanged: if (isCurrent) settle("")
    onHoursChanged: settle(target)
    Component.onCompleted: settle("")

    Reveal { id: rv; shown: calendar.isCurrent }
    TextMetrics { id: timeSize; text: "12:30 pm"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSm; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }

    // One button of the row along the top: a word over a number (or a glyph),
    // and a dot when something is on.
    component DayButton: Item {
        id: button
        property string word: ""
        property string number: ""
        property string glyph: ""
        property bool chosen: false
        property color dot: "transparent"
        readonly property color ink: chosen ? Glass.ink : Theme.text
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: Theme.mini ? Theme.touchTarget : Theme.wide ? 116 : 100
        Lens {
            anchors.fill: parent
            kind: button.chosen ? "active" : "rest"
            shadow: 0
            radius: Theme.radiusSm
        }
        Column {
            anchors.centerIn: parent
            // Room under the number for the dot, there or not.
            anchors.verticalCenterOffset: Theme.mini ? -4 : -7
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: button.word
                color: button.chosen ? Glass.ink : Theme.textMuted
                font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                font.weight: Font.Medium
            }
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(number.implicitWidth, 28)
                height: number.implicitHeight
                Label {
                    id: number
                    anchors.centerIn: parent
                    text: button.number
                    color: button.ink
                    font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontMd + 4
                    font.weight: Font.DemiBold
                }
                Icon { anchors.centerIn: parent; visible: button.glyph.length > 0; name: button.glyph; size: Theme.mini ? 20 : 26; color: button.ink }
            }
        }
        Rectangle {
            objectName: "dayDot"
            visible: button.dot.a > 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - height - (Theme.mini ? 6 : 12)
            width: Theme.mini ? 6 : 8
            height: width
            radius: width / 2
            color: button.dot
        }
        TapHandler { onTapped: button.clicked() }
    }

    // Another day as a row: what is on it, and a tap opens it.
    component DayRow: ListRow {
        property var info: ({})
        inset: list.bleed
        title: info.heading || ""
        detail: info.line || ""
        value: info.countLabel || ""
        valueColor: Theme.textMuted
        chevron: true
        onClicked: calendar.pick(info.day)
    }

    // One thing on the day: when, a bar in its calendar's colour, what it is
    // and where or whose. Read, not tapped.
    component Entry: ListRow {
        id: entry
        property string from: ""
        property string until: ""
        property color bar: "transparent"
        width: list.width
        inset: list.bleed
        enabled: false
        detailLines: 4
        leading: [
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.ceil(timeSize.width) + 4
                Label { text: entry.from; color: Theme.text; font: timeSize.font }
                Label {
                    visible: text.length > 0
                    text: entry.until
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontXs
                    font.features: ({ "tnum": 1 })
                }
            },
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: Theme.mini ? 40 : 52
                radius: 2.5
                color: entry.bar
            }
        ]
    }

    // One day as hours down the side and its events as blocks where they
    // fall, so what's when and what's free reads at a glance. Blocks that
    // would overlap share the width. No block is shorter than a line of its
    // title, so a short event takes a little more room than its time.
    component DayGrid: Item {
        id: grid
        property var events: [] // the day's timed events, by start
        property string day: "" // yyyy-MM-dd
        signal picked(string id)

        readonly property int perHour: Theme.wide ? 92 : Theme.tall ? 88 : Theme.mini ? 64 : 76
        readonly property int pad: 14 // half an hour's label, above and below
        readonly property int gutter: Math.ceil(hourSize.width) + 16
        readonly property int margin: Theme.mini ? 5 : 6 // a block's, above and below its words
        readonly property int minBlock: Math.ceil(titleSize.height) + 2 * margin

        function hourOf(ms) { // by the clock: a day the clocks change isn't 24 hours long
            const d = new Date(ms), on = Qt.formatDate(d, "yyyy-MM-dd")
            return on < day ? 0 : on > day ? 24 : d.getHours() + d.getMinutes() / 60
        }
        // 8 am to 8 pm, or wider to take in the first and last events.
        readonly property int firstHour: Math.min(8, ...events.map(e => Math.floor(hourOf(e.startMs))))
        readonly property int lastHour: Math.max(20, ...events.map(e => Math.ceil(hourOf(e.endMs))))
        function yOf(hour) { return pad + (hour - firstHour) * perHour }
        implicitHeight: yOf(lastHour) + pad

        TextMetrics { id: hourSize; text: "12 pm"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs }
        FontMetrics { id: titleSize; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSm; font.weight: Font.DemiBold }
        FontMetrics { id: whenSize; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs }

        // Each block's place: lanes side by side within a run of blocks that
        // overlap, as many lanes as the run needs.
        readonly property var blocks: {
            const out = []
            const laneEnds = []
            let run = []
            let runEnd = -1
            const close = () => {
                const lanes = Math.max(...run.map(b => b.lane)) + 1
                for (const b of run)
                    b.lanes = lanes
            }
            const floor = yOf(lastHour)
            for (const e of events) {
                const top = Math.min(yOf(hourOf(e.startMs)), floor - minBlock)
                const bottom = Math.max(top + minBlock, yOf(hourOf(e.endMs)))
                if (run.length > 0 && top >= runEnd) {
                    close()
                    run = []
                    laneEnds.length = 0
                    runEnd = -1
                }
                let lane = laneEnds.findIndex(end => end <= top + 0.5)
                if (lane < 0) {
                    lane = laneEnds.length
                    laneEnds.push(bottom)
                } else {
                    laneEnds[lane] = bottom
                }
                const block = { event: e, top: top, height: bottom - top, lane: lane, lanes: 1 }
                out.push(block)
                run.push(block)
                runEnd = Math.max(runEnd, bottom)
            }
            if (run.length > 0)
                close()
            // A short block grows to fit its words where nothing sits right
            // under it; its top stays at its start.
            for (const b of out) {
                let limit = floor
                for (const o of out) {
                    const beside = o.lane / o.lanes >= (b.lane + 1) / b.lanes || b.lane / b.lanes >= (o.lane + 1) / o.lanes
                    if (o.top > b.top && !beside)
                        limit = Math.min(limit, o.top)
                }
                const room = Math.max(40, (width - gutter) / b.lanes - 36)
                const title = titleSize.advanceWidth(b.event.title)
                const beside = words => title + 16 + whenSize.advanceWidth(words) <= room
                const lines = title <= room ? 1 : Math.ceil(title / room * 1.15) // words don't fill a line
                b.when = [b.event.timeLabel, b.event.place].filter(s => !!s).join(", ")
                const need = 2 * margin + 4 + lines * titleSize.height + (beside(b.when) ? 0 : whenSize.height)
                b.height = Math.max(b.height, Math.min(need, limit - b.top))
                // No second line: the time alone, where that fits beside the title.
                if (b.height < need && beside(b.event.timeLabel))
                    b.when = b.event.timeLabel
                b.tight = lines > Math.floor((b.height - margin) / titleSize.height)
            }
            return out
        }

        // The hours.
        Repeater {
            model: grid.lastHour - grid.firstHour + 1
            delegate: Item {
                required property int index
                y: grid.yOf(grid.firstHour + index)
                width: grid.width
                Label {
                    y: -Math.round(height / 2)
                    text: Qt.formatTime(new Date(2000, 0, 1, grid.firstHour + parent.index), "h AP").toLowerCase()
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontXs
                }
                Rectangle { x: grid.gutter; width: grid.width - grid.gutter; height: 1; color: Theme.divider; opacity: 0.6 }
            }
        }

        // Now, on today. Under the events: across one it would strike out its title.
        Rectangle {
            id: nowLine
            objectName: "nowLine"
            readonly property real hour: grid.hourOf(calendar.nowMs)
            visible: grid.day === Store.today && hour >= grid.firstHour && hour <= grid.lastHour
            x: grid.gutter - 6
            y: grid.yOf(hour) - 1
            width: grid.width - x
            height: 3
            radius: 1.5
            color: Theme.accent
            Rectangle { x: -6; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; radius: 6.5; color: Theme.accent }
        }

        // The events. One whose words don't all fit opens in the list, whole.
        Repeater {
            model: grid.blocks
            delegate: Rectangle {
                id: block
                objectName: "hourBlock"
                required property var modelData
                readonly property var event: modelData.event
                readonly property bool past: calendar.isPast(event)
                readonly property real laneWidth: (grid.width - grid.gutter) / modelData.lanes
                x: grid.gutter + modelData.lane * laneWidth
                y: modelData.top + 1
                width: laneWidth - (modelData.lane < modelData.lanes - 1 ? 8 : 0)
                // One that is over stops short of now, so it never reads as on.
                height: (past && grid.day === Store.today
                         ? Math.max(grid.minBlock, Math.min(modelData.height, nowLine.y - 3 - modelData.top)) : modelData.height) - 2
                radius: Math.min(12, height / 3)
                color: tap.pressed ? Theme.surfaceAlt : Theme.surface
                clip: true
                Rectangle { x: 8; y: 8; width: 5; height: block.height - 16; radius: 2.5; color: block.event.color; opacity: block.past ? 0.5 : 1 }
                Flow {
                    id: words
                    x: 24
                    y: grid.margin - 1
                    width: (nowWord.visible ? nowWord.x : block.width) - 34
                    spacing: 0
                    opacity: block.past ? 0.5 : 1
                    Label {
                        id: blockTitle
                        width: Math.min(titleSize.advanceWidth(text) + 16, words.width)
                        text: block.event.title
                        color: Theme.text
                        font.pixelSize: block.modelData.tight ? Theme.fontXs : Theme.fontSm
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        maximumLineCount: Math.max(1, Math.floor((block.height - grid.margin) / titleSize.height))
                        elide: Text.ElideRight
                    }
                    Label {
                        // Gone where it would be cut in half.
                        opacity: words.y + y + height <= block.height ? 1 : 0
                        width: Math.min(implicitWidth, words.width)
                        topPadding: y > 0 ? 0 : blockTitle.baselineOffset - whenSize.ascent
                        text: block.modelData.when
                        color: block.event.clash === "conflict" ? Theme.danger : Theme.textMuted
                        font.pixelSize: Theme.fontXs
                        elide: Text.ElideRight
                    }
                }
                Label {
                    id: nowWord
                    // Not at the cost of the title.
                    visible: calendar.isNow(block.event) && titleSize.advanceWidth(block.event.title) + implicitWidth + 64 <= block.width
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: grid.margin - 1 + blockTitle.baselineOffset - baselineOffset
                    text: qsTr("Now")
                    color: Glass.ink
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.DemiBold
                }
                TapHandler { id: tap; onTapped: grid.picked(block.event.id) }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        spacing: Theme.mini ? 8 : 16

        ScreenHeader {
            Layout.fillWidth: true
            title: !calendar.hasCalendar ? qsTr("Calendar") : calendar.laterOpen ? qsTr("Later") : calendar.info.name || ""
            subtitle: !calendar.hasCalendar ? ""
                : calendar.laterOpen ? qsTr("After %1").arg(calendar.week[6].dateLabel)
                : [calendar.info.dateLabel, calendar.info.countLabel].filter(s => !!s).join(", ")
            backVisible: calendar.hasCalendar && calendar.beyond && !calendar.laterOpen
            onBack: calendar.pick("later")
            // Its room is kept on a day with no hours to show, so the days
            // under it stay where they are.
            Item {
                visible: calendar.hasCalendar
                implicitWidth: views.implicitWidth
                implicitHeight: views.implicitHeight
                SegmentedControl {
                    id: views
                    objectName: "calendarView"
                    visible: !calendar.laterOpen && calendar.events.length > 0
                    options: [qsTr("List"), qsTr("Hours")]
                    currentIndex: calendar.hours ? 1 : 0
                    onSelected: index => { calendar.target = ""; calendar.hours = index === 1 }
                }
            }
        }

        RowLayout {
            visible: calendar.hasCalendar
            Layout.fillWidth: true
            spacing: Theme.mini || Theme.tall ? 8 : 12
            Repeater {
                model: calendar.week
                delegate: DayButton {
                    required property var modelData
                    objectName: "dayButton"
                    word: modelData.short
                    number: modelData.number
                    chosen: !calendar.laterOpen && calendar.day === modelData.day
                    dot: modelData.conflictCount > 0 ? Theme.danger : modelData.countLabel ? Theme.textMuted : "transparent"
                    onClicked: calendar.pick(modelData.day)
                }
            }
            DayButton {
                objectName: "laterButton"
                visible: calendar.laterDays.length > 0
                word: qsTr("Later")
                glyph: "right"
                chosen: calendar.laterOpen || calendar.beyond
                onClicked: calendar.pick("later")
            }
        }

        // A calendar that didn't sync: what is on may be missing here.
        RowLayout {
            visible: Store.calendarTrouble.length > 0 && calendar.hasCalendar
            Layout.fillWidth: true
            spacing: 10
            Icon { Layout.alignment: Qt.AlignTop; Layout.topMargin: 2; name: "info"; size: Theme.small ? 18 : 24; color: Theme.warningInk }
            Label {
                objectName: "calendarTrouble"
                Layout.fillWidth: true
                text: Store.calendarTrouble
                color: Theme.warningInk
                font.pixelSize: Theme.fontSm
                wrapMode: Text.WordWrap
            }
        }

        // A free day says so, and which day is next.
        ColumnLayout {
            visible: calendar.hasCalendar && !calendar.laterOpen && calendar.free
            Layout.fillWidth: true
            Layout.topMargin: Theme.mini ? 4 : 16
            spacing: 0
            Label {
                objectName: "nothingPlanned"
                Layout.fillWidth: true
                Layout.bottomMargin: Theme.mini ? 12 : 32
                text: qsTr("Nothing planned")
                color: Theme.text
                font.pixelSize: Theme.fontMd
                font.weight: Font.DemiBold
            }
            SectionLabel { Layout.fillWidth: true; text: next.visible ? qsTr("Next") : qsTr("Your calendars are free for the next weeks.") }
            DayRow {
                id: next
                visible: !!info.day
                Layout.fillWidth: true
                Layout.leftMargin: -list.bleed
                Layout.rightMargin: -list.bleed
                last: true
                info: Store.eventDays.find(d => d.day > calendar.day && !!d.countLabel) || ({})
            }
        }

        RowList {
            id: list
            objectName: "dayList"
            visible: calendar.hasCalendar && (calendar.laterOpen || !calendar.free && !calendar.byHour)
            Layout.fillWidth: true
            Layout.fillHeight: true
            Repeater {
                model: calendar.laterOpen ? calendar.laterDays : []
                delegate: DayRow {
                    required property var modelData
                    required property int index
                    objectName: "laterRow"
                    width: list.width
                    info: modelData
                    last: index === calendar.laterDays.length - 1
                }
            }
            Repeater {
                id: rows
                model: calendar.laterOpen ? [] : calendar.events
                delegate: Entry {
                    id: eventRow
                    required property var modelData
                    required property int index
                    objectName: "eventRow"
                    from: modelData.startLabel
                    until: modelData.endLabel
                    bar: modelData.color
                    title: modelData.title
                    detail: modelData.line
                    last: index === calendar.events.length - 1
                    opacity: (calendar.isPast(modelData) ? 0.5 : 1) * rv.at(index)
                    transform: Translate { y: rv.rise(eventRow.index) }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Label {
                            anchors.right: parent.right
                            visible: calendar.isNow(eventRow.modelData)
                            text: qsTr("Now")
                            color: Glass.ink
                            font.pixelSize: Theme.fontSm
                            font.weight: Font.DemiBold
                        }
                        Label {
                            objectName: "clashLabel"
                            anchors.right: parent.right
                            width: Math.min(implicitWidth, eventRow.width * 0.4)
                            horizontalAlignment: Text.AlignRight
                            text: eventRow.modelData.clashLabel || ""
                            visible: text.length > 0
                            color: eventRow.modelData.clash === "conflict" ? Theme.danger : Theme.textMuted
                            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2 // the title is whole in its own row
                            elide: Text.ElideRight
                        }
                    }
                }
            }
            SectionLabel {
                objectName: "tasksLabel"
                visible: !calendar.laterOpen && calendar.tasks.length > 0
                x: list.bleed
                topPadding: calendar.events.length > 0 ? Theme.spacing : 8
                text: qsTr("Reminders and to-dos")
            }
            Repeater {
                id: taskRows
                model: calendar.laterOpen ? [] : calendar.tasks
                delegate: Entry {
                    required property var modelData
                    required property int index
                    objectName: "taskRow"
                    from: modelData.when
                    title: modelData.title
                    detail: modelData.line
                    last: index === calendar.tasks.length - 1
                    // A reminder is over once its time has come; a to-do stays to do.
                    opacity: modelData.kind === "reminder" && modelData.startMs <= calendar.nowMs ? 0.5 : 1
                }
            }
        }

        // The hours, under what lasts all day and how full the day is.
        ColumnLayout {
            visible: calendar.hasCalendar && calendar.byHour && !calendar.laterOpen
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            Layout.preferredHeight: 0
            spacing: Theme.mini ? 4 : 10
            Flow {
                visible: allDay.count > 0
                Layout.fillWidth: true
                spacing: 20
                SectionLabel { text: qsTr("All day") }
                Repeater {
                    id: allDay
                    model: calendar.events.filter(e => e.all_day)
                    delegate: Row {
                        required property var modelData
                        spacing: 10
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 5; height: Theme.fontSm; radius: 2.5; color: parent.modelData.color }
                        Label {
                            width: Math.min(implicitWidth, gridView.width - 20)
                            text: parent.modelData.title
                            color: Theme.text
                            font.pixelSize: Theme.fontSm
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
            SectionLabel {
                objectName: "dayLoad"
                visible: text.length > 0
                Layout.fillWidth: true
                text: calendar.info.loadLabel || ""
            }
            FocusFlickable {
                id: gridView
                objectName: "dayHours"
                Layout.fillWidth: true
                Layout.fillHeight: true
                fadeColor: Theme.background
                contentHeight: grid.implicitHeight
                DayGrid {
                    id: grid
                    width: gridView.width
                    height: implicitHeight
                    day: calendar.day
                    events: calendar.events.filter(e => !e.all_day)
                    onPicked: id => { calendar.target = id; calendar.hours = false }
                }
            }
        }

        EmptyState {
            visible: !calendar.hasCalendar
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon: "calendar"
            text: qsTr("No calendars yet")
            hint: qsTr("Your events show up here.")
            url: "https://mcfly.bot/calendars"
            action: qsTr("Add a calendar")
            caption: qsTr("Google, iCloud or Outlook, set up from your phone.")
        }

        // Keeps a free day at the top of the page.
        Item { visible: calendar.hasCalendar && !calendar.laterOpen && calendar.free; Layout.fillHeight: true }
    }
}
