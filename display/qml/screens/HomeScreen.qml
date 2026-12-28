import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Home: what you'd want to know from across the room, and little else.
//
// The time; what is waiting on you (Store.needs); the next thing planned and
// what follows it (Store.ahead); one place to ask McFly; and one line each
// from the newest brief, the markets and the news. Each opens its page.
// Landscape has the moment on the left, the day on the right and the three
// glances in a strip along the bottom. Mini leaves the ask to the nav and the
// glances to More; Tall stacks it all (docs/LAYOUTS.md).
Item {
    id: home
    signal openScreen(int index, var row)
    signal openAssistant(string question)
    signal pushToTalk()
    // An agent's question, to answer (Main.qml's sheet).
    signal openAsk()

    // On screen and not covered (set by Main.qml).
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true

    Reveal { id: rv; shown: home.isCurrent }

    property date now: new Date()
    // Counting down goes by the minute, not every second.
    readonly property real minuteMs: Math.floor(now.getTime() / 60000) * 60000
    Timer { objectName: "clockTick"; interval: 1000; running: home.visible; repeat: true; triggeredOnStart: true; onTriggered: home.now = new Date() }

    readonly property var rest: Store.ahead.rest
    readonly property bool calm: Store.needs.length === 0

    // ---- The regions.

    // The date over the time. With nothing waiting on you it has the column to
    // itself, and is larger still.
    component Clock: ColumnLayout {
        id: clockFace
        property int size: home.calm && !Theme.tall ? Math.round(Theme.fontClock * 1.25) : Theme.fontClock
        Behavior on size { enabled: home.shown; NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
        spacing: 0
        Label {
            Layout.fillWidth: true
            text: Qt.formatDate(home.now, Theme.mini ? "ddd, MMMM d" : "dddd, MMMM d") + (Store.mode === "demo" ? qsTr(" · Demo") : "")
            color: Theme.textMuted
            font.pixelSize: Theme.fontMd
            elide: Text.ElideRight
        }
        Label {
            Layout.fillWidth: true
            // The digits' own side bearing, and their height without the room
            // the line keeps for letters that hang below it.
            Layout.leftMargin: -Math.round(clockFace.size * 0.05)
            Layout.preferredHeight: Math.round(clockFace.size * 0.96)
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatTime(home.now, "h:mm AP").split(" ")[0]
            color: Theme.text
            font.pixelSize: clockFace.size
            renderTypeQuality: Text.VeryHighRenderTypeQuality
            font.weight: Font.Light
            font.letterSpacing: -0.045 * clockFace.size
        }
    }

    // What's next, then the rest of today and tomorrow: the rows that fit in
    // `room`, and how many more the calendar has.
    component Day: ColumnLayout {
        id: day
        property real room: 99999
        spacing: Theme.mini ? 4 : 12
        readonly property real _left: room - nextCard.implicitHeight - spacing
        readonly property int _fits: Math.max(Theme.tall ? 2 : 0, Math.floor(_left / Theme.rowHeight))
        readonly property int _rows: home.rest.length <= _fits ? home.rest.length : Math.max(0, _fits - 1)
        NextCard {
            id: nextCard
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            minuteMs: home.minuteMs
            active: home.shown
            sweep: rv.at(1)
            onClicked: home.openScreen(6, Store.ahead.next)
            opacity: rv.at(1)
            transform: Translate { y: rv.rise(1) }
        }
        Column {
            id: rows
            objectName: "dayRows"
            Layout.fillWidth: true
            Repeater {
                model: home.rest.slice(0, day._rows)
                delegate: ListRow {
                    required property var modelData
                    required property int index
                    width: rows.width
                    inset: 4
                    last: index === day._rows - 1 && more.count === 0
                    title: modelData.title
                    titleLines: 2
                    opacity: rv.at(2 + index)
                    onClicked: home.openScreen(modelData.target, modelData)
                    leading: Column {
                        width: Math.round(when.font.pixelSize * 4.8)
                        Label {
                            id: when
                            text: modelData.when
                            color: Theme.textMuted
                            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                            font.features: ({ "tnum": 1 })
                        }
                        Label {
                            visible: modelData.day !== Store.today
                            text: modelData.dayLabel
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontXs
                        }
                    }
                }
            }
            ListRow {
                id: more
                objectName: "moreRows"
                readonly property int count: home.rest.length - day._rows
                visible: count > 0 && day._fits > 0
                width: rows.width
                inset: 4
                last: true
                readonly property int today: home.rest.slice(day._rows).filter(r => r.day === Store.today).length
                title: today === 0 ? qsTr("%1 more tomorrow").arg(count)
                     : today === count ? qsTr("%1 more today").arg(count)
                     : qsTr("%1 more today, %2 tomorrow").arg(today).arg(count - today)
                chevron: true
                onClicked: home.openScreen(6, home.rest[day._rows])
            }
        }
        Item { Layout.fillHeight: true }
    }

    // Nothing planned at all: what lands here, and a code to scan for each way
    // to set it up, one at a time.
    component EmptyDay: ColumnLayout {
        id: emptyDay
        property string pick: "calendars"
        readonly property var ways: ({
            calendars: { title: qsTr("Add a calendar"), caption: qsTr("Google, iCloud or Outlook, read every 15 minutes.") },
            bots: { title: qsTr("Make a Grok bot"), caption: qsTr("Briefs and a Daily Pulse, written on a schedule.") },
            agents: { title: qsTr("Connect an agent"), caption: qsTr("Your own scripts and tools, each with its own key.") }
        })
        spacing: Theme.mini ? 8 : 16
        Label {
            Layout.fillWidth: true
            text: Store.calendarSources.length > 0 ? qsTr("Nothing planned") : qsTr("Your day shows up here")
            color: Theme.text
            font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
        }
        Label {
            Layout.fillWidth: true
            text: Store.calendarSources.length > 0 ? qsTr("Today and tomorrow are free.") : qsTr("Set it up from your phone.")
            color: Theme.textMuted
            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
            wrapMode: Text.WordWrap
        }
        ChipRow {
            visible: way.visible
            Layout.fillWidth: true
            model: [{ id: "calendars", label: qsTr("Calendars") }, { id: "bots", label: qsTr("Grok bots") }, { id: "agents", label: qsTr("Agents") }]
            current: emptyDay.pick
            onPicked: id => emptyDay.pick = id
        }
        QrPanel {
            id: way
            visible: Store.mode !== "pairing" && Store.calendarSources.length === 0
            Layout.fillWidth: true
            url: "https://mcfly.bot/" + emptyDay.pick
            title: emptyDay.ways[emptyDay.pick].title
            caption: Theme.mini ? "" : emptyDay.ways[emptyDay.pick].caption
            domain: "mcfly.bot/" + emptyDay.pick
            codeSize: Theme.mini ? 88 : 148
        }
        Item { Layout.fillHeight: true }
    }

    // ---- Landscape.
    ColumnLayout {
        visible: !Theme.tall
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        spacing: Theme.spacing + (Theme.mini ? 0 : 8)

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            // What the glances leave it, never what its lists would like.
            Layout.minimumHeight: 0
            Layout.preferredHeight: 0
            spacing: Theme.mini ? 24 : Theme.wide ? 88 : 56

            ColumnLayout {
                id: moment
                objectName: "moment"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                Layout.preferredWidth: 1
                spacing: Theme.mini ? 10 : 20
                // The time at the top, or in the middle of the quiet.
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: clock.implicitHeight
                    Clock {
                        id: clock
                        width: parent.width
                        y: home.calm ? Math.round((parent.height - implicitHeight) / 2) : 0
                        opacity: rv.at(0)
                        transform: Translate { y: rv.rise(0) }
                    }
                }
                NeedsList {
                    Layout.fillWidth: true
                    room: moment.height - clock.implicitHeight - moment.spacing - (askPill.visible ? askPill.implicitHeight + moment.spacing : 0)
                    onOpenAsk: home.openAsk()
                    onOpenScreen: (index, row) => home.openScreen(index, row)
                    opacity: rv.at(2)
                    transform: Translate { y: rv.rise(2) }
                }
                AskPill {
                    id: askPill
                    visible: !Theme.mini
                    Layout.fillWidth: true
                    onType: home.openAssistant("")
                    onTalk: home.pushToTalk()
                    opacity: rv.at(3)
                    transform: Translate { y: rv.rise(3) }
                }
            }

            Item {
                id: dayRoom
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                Loader {
                    anchors.fill: parent
                    active: !Theme.tall
                    sourceComponent: Store.ahead.next.title ? dayHere : emptyHere
                }
                Component { id: dayHere; Day { room: dayRoom.height } }
                Component { id: emptyHere; EmptyDay { } }
            }
        }
        Glances {
            visible: !Theme.mini && rows.length > 0
            Layout.fillWidth: true
            onOpenScreen: index => home.openScreen(index, null)
            opacity: rv.at(4)
            transform: Translate { y: rv.rise(4) }
        }
    }

    // ---- Portrait: the same, stacked, without the ask (the bar has it). The
    // day gets what the rest leaves it.
    FocusFlickable {
        visible: Theme.tall
        anchors.fill: parent
        fadeColor: Theme.background
        contentHeight: stack.implicitHeight + 2 * Theme.pageMargin
        ColumnLayout {
            id: stack
            readonly property int gap: Theme.spacing + 8
            x: Theme.pageMargin
            y: Theme.pageMargin
            width: parent.width - 2 * Theme.pageMargin
            spacing: gap
            Clock { id: tallClock; Layout.fillWidth: true; opacity: rv.at(0) }
            NeedsList { id: tallNeeds; Layout.fillWidth: true; onOpenAsk: home.openAsk(); onOpenScreen: (index, row) => home.openScreen(index, row); opacity: rv.at(2) }
            Loader {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(item ? item.implicitHeight : 0, room)
                active: Theme.tall
                sourceComponent: Store.ahead.next.title ? dayTall : emptyTall
                readonly property real room: home.height - 2 * Theme.pageMargin - tallClock.implicitHeight - tallGlances.implicitHeight - 2 * stack.gap
                                             - (tallNeeds.visible ? tallNeeds.implicitHeight + stack.gap : 0)
                Component { id: dayTall; Day { room: parent ? parent.room : 0 } }
                Component { id: emptyTall; EmptyDay { } }
            }
            Glances { id: tallGlances; vertical: true; Layout.fillWidth: true; onOpenScreen: index => home.openScreen(index, null); opacity: rv.at(4) }
        }
    }
}
