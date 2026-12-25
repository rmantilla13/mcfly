import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Messages: the people at home write to the person's phone, and read the
// replies. Who's writing is a button each (Messages.names, set in the app or
// on the console; none: the display itself), then a message typed, tapped
// from the quick messages, or a voice note of up to 30 seconds (the mic,
// through the voice service; Send ends it and sends it, × drops it). Home's
// messages sit on the right in the accent; the person's on the left under
// their name. Under home's newest: "Sending…", "Sent", "On Dad's phone",
// "Seen by Dad"; one that didn't go says why, and a tap tries it again.
// With names listed and none picked, Send (or the mic) asks who's writing
// first, the names lighting up, and goes on once someone taps theirs. A
// voice note plays with its ▶; the person's own notes too. "I'm heading out"
// turns away mode on from here (for a few hours, or till they're back).
//
// Away mode is the whole window (Main hides the rail and keeps everything
// else away): a header counts down to when they're back, with "I'm home" to
// end it (held for two seconds, so a passing tap doesn't give the rest of the
// display back), and the chat is all there is.
//
// Who's writing and the quick messages have a column of their own beside the
// thread on the landscape tiers, and sit between it and the box on tall; mini
// has a row for each. The names stay while the keyboard is up, on every tier:
// that is when someone has to say who they are.
Item {
    id: screen
    property bool shown: true
    property bool isCurrent: true
    // What the on-screen keyboard covers of this page.
    property real keyboardHeight: 0
    readonly property bool typing: keyboardHeight > 0

    // A message waiting for someone to say who wrote it, or a voice note
    // waiting to start.
    property string waiting: ""
    property bool waitingToRecord: false
    readonly property bool asking: waiting !== "" || waitingToRecord
    // "I'm heading out" was tapped: how long?
    property bool choosingAway: false
    readonly property bool choosing: choosingAway && !Messages.away && !typing
    readonly property bool needsWriter: Messages.names.length > 0 && Messages.writer === ""
    // Landscape: who's writing and the quick messages in a column beside the thread.
    readonly property bool side: !Theme.mini && !Theme.tall
    // The away header as one line: the keyboard is up, or there's no room.
    readonly property bool shortHeader: Theme.mini || typing

    readonly property var writers: Messages.names.map(n => ({ id: n, label: n }))
    readonly property var quick: Messages.quickMessages.map(t => ({ id: t, label: t }))
    // The same name again: nobody.
    function pickWriter(name) { Messages.writer = Messages.writer === name ? "" : name }

    function headOut() {
        Qt.inputMethod.hide()
        choosingAway = true
    }

    // Who's writing?, and the prompt when Send or the mic is waiting for a name.
    component WhoLabel: SectionLabel {
        text: screen.waiting !== "" ? qsTr("Who's writing? Tap a name")
              : screen.waitingToRecord ? qsTr("Who's talking? Tap a name")
                                       : qsTr("Who's writing?")
        color: screen.asking ? Theme.text : Theme.textMuted
        wrapMode: Text.Wrap
    }

    // "I'm heading out", in the header, or on mini at the end of the names.
    component HeadingOut: PillButton {
        icon.name: "home"
        text: qsTr("I'm heading out")
        fill: Theme.surface
        ink: Theme.text
        onClicked: screen.headOut()
    }

    // "I'm home": held for two seconds, the button filling as it goes; let go
    // early and nothing happens.
    component HoldToEnd: PillButton {
        id: hold
        property real progress: 0
        icon.name: "home"
        text: pressed ? qsTr("Keep holding") : qsTr("Hold: I'm home")
        onPressedChanged: {
            progress = 0
            if (pressed)
                filling.restart()
            else
                filling.stop()
        }
        NumberAnimation {
            id: filling
            target: hold
            property: "progress"
            from: 0
            to: 1
            duration: 2000
            onFinished: if (hold.pressed) Messages.setAway(false)
        }
        Rectangle {
            width: Math.max(height, parent.width * hold.progress)
            height: parent.height
            radius: height / 2
            visible: hold.progress > 0
            color: Qt.rgba(1, 1, 1, 0.28)
        }
    }

    // Big buttons of one width in columns, for small hands: their words wrap
    // and are never cut, and a row is as tall as its tallest. One may be
    // chosen; `calling` lights them all, when a name is what's missing. With
    // `oneLine`, words too long for a column take the whole row instead, so a
    // name isn't broken in two.
    component ButtonGrid: GridLayout {
        property var model: []
        property string current: ""
        property bool calling: false
        property bool oneLine: false
        property int fontSize: Theme.fontSm
        property int buttonHeight: 72
        signal picked(string id)
        Layout.fillWidth: true
        Layout.fillHeight: false
        columns: 2
        columnSpacing: 10
        rowSpacing: 10
        Repeater {
            model: parent.model
            delegate: Item {
                id: cell
                required property var modelData
                // The grid (a delegate's parent): an inline component's ids
                // don't reach its delegates.
                readonly property Item grid: parent
                readonly property bool chosen: grid !== null && grid.current === modelData.id
                readonly property bool lit: grid !== null && grid.calling
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                Layout.columnSpan: grid && grid.oneLine && words.implicitWidth + 24 > (grid.width + grid.columnSpacing) / grid.columns - grid.columnSpacing
                                   ? grid.columns : 1
                implicitHeight: Math.max(grid ? grid.buttonHeight : 0, words.implicitHeight + 20)
                scale: tap.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: Theme.quick } }
                Lens {
                    anchors.fill: parent
                    radius: Theme.radius
                    kind: cell.chosen ? "active" : cell.lit ? "primary" : "rest"
                    fill: cell.lit ? Glass.primary : Theme.surface
                    shadow: 0
                }
                Label {
                    id: words
                    objectName: "buttonWords"
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12
                    width: parent.width - 24
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: cell.modelData.label
                    color: cell.chosen ? Glass.ink : cell.lit ? "white" : Theme.text
                    font.pixelSize: cell.grid ? cell.grid.fontSize : Theme.fontSm
                    font.weight: Font.DemiBold
                }
                TapHandler { id: tap; onTapped: cell.grid.picked(cell.modelData.id) }
            }
        }
    }

    // The mic: a voice note, once whoever's writing has said who they are.
    function record() {
        if (screen.needsWriter) {
            screen.waitingToRecord = true
            return
        }
        Qt.inputMethod.hide()
        screen.waitingToRecord = false
        Messages.startRecording()
    }

    function send(text, typed) {
        const t = (text || "").trim()
        if (!t)
            return
        if (screen.needsWriter) {
            screen.waiting = t
            return
        }
        if (Messages.send(t) && typed)
            Messages.draft = ""
        screen.waiting = ""
    }

    Connections {
        target: Messages
        function onWriterChanged() {
            if (Messages.writer !== "" && screen.waiting !== "") {
                const typed = screen.waiting === Messages.draft.trim()
                screen.send(screen.waiting, typed)
            }
            if (Messages.writer !== "" && screen.waitingToRecord)
                screen.record()
        }
    }
    onIsCurrentChanged: {
        if (!isCurrent) {
            waiting = ""
            waitingToRecord = false
            choosingAway = false
            Messages.cancelRecording()
        }
    }
    // How long the voice note being recorded has run, in seconds.
    property int recordedSeconds: 0
    Timer {
        interval: 250
        repeat: true
        running: Messages.recording
        property double started: 0
        onRunningChanged: { started = Date.now(); screen.recordedSeconds = 0 }
        onTriggered: screen.recordedSeconds = Math.min(30, Math.floor((Date.now() - started) / 1000))
    }

    // Away, the rail that says "Offline" is gone: the header says it, in place of the time.
    readonly property string awayWhen: [Store.mode === "live" && !Store.online ? qsTr("Offline, so messages can't arrive") : "", Messages.awayBack].filter(s => !!s).join(". ")

    Reveal { id: rv; shown: screen.isCurrent }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        anchors.bottomMargin: screen.typing ? screen.keyboardHeight + (Theme.mini ? 8 : 16) : Theme.pageMargin
        spacing: Theme.mini ? 10 : Theme.spacing

        // Mini's 400 px go to the thread: the bar already says Messages. On
        // the 10" panel it gives way to the thread while the keyboard is up.
        ScreenHeader {
            Layout.fillWidth: true
            visible: !Theme.mini && !Messages.away && !(screen.typing && Theme.tier === "compact")
            title: screen.choosing ? qsTr("How long will you be out?") : qsTr("Messages")
            subtitle: screen.choosing ? qsTr("This screen stays on Messages till you're back")
                    : !Messages.available ? ""
                    : Messages.personName && Messages.personName !== "Parent" ? qsTr("Write to %1's phone").arg(Messages.personName)
                                                                              : qsTr("Write to the phone")
            opacity: rv.at(0)
            HeadingOut {
                objectName: Theme.mini ? "" : "awayStart"
                visible: Messages.available && !Messages.away && !screen.choosing
            }
            PillButton {
                objectName: Theme.mini ? "" : "awayChooserClose"
                visible: screen.choosing
                text: qsTr("Cancel")
                fill: Theme.surface
                ink: Theme.text
                onClicked: screen.choosingAway = false
            }
        }

        // Away mode: the countdown to when they're back, and "I'm home". On
        // mini it gives its place to the names while the keyboard is up:
        // there isn't room for both and the thread.
        GradientTile {
            id: awayHeader
            objectName: "awayBanner"
            Layout.fillWidth: true
            visible: Messages.away && !(Theme.mini && screen.typing && Messages.names.length > 0)
            active: screen.shown
            rings: 1
            radius: Theme.radius
            implicitHeight: (screen.shortHeader ? awayLine.implicitHeight : awayFull.implicitHeight) + 2 * awayPad
            readonly property int awayPad: Theme.mini ? 4 : screen.shortHeader ? 8 : Theme.wide ? 28 : 20
            opacity: rv.at(0)

            // The whole of it: how long, till when, and why.
            GridLayout {
                id: awayFull
                visible: !screen.shortHeader
                anchors.fill: parent
                anchors.margins: awayHeader.awayPad
                anchors.leftMargin: awayHeader.awayPad + 12
                columns: Theme.tall ? 2 : 3
                columnSpacing: 28
                rowSpacing: 4
                Label {
                    objectName: "awayCountdown"
                    Layout.columnSpan: Theme.tall ? 2 : 1
                    Layout.maximumWidth: awayFull.width * (Theme.tall ? 1 : 0.5)
                    // No time: who's out instead.
                    text: Messages.awayCountdown || qsTr("%1 is out").arg(Messages.awayName)
                    color: awayHeader.ink
                    font.pixelSize: Messages.awayCountdown ? Theme.fontHuge : Theme.fontXl
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        text: Messages.awayCountdown ? qsTr("till %1's back").arg(Messages.awayName)
                                                     : qsTr("Messages go to %1's phone").arg(Messages.awayName)
                        color: awayHeader.ink
                        font.pixelSize: Theme.fontMd
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: screen.awayWhen
                        color: awayHeader.inkMuted
                        font.pixelSize: Theme.fontSm
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: Messages.awayNote
                        color: awayHeader.inkMuted
                        font.pixelSize: Theme.fontSm
                        wrapMode: Text.Wrap
                    }
                }
                HoldToEnd {
                    objectName: "awayEnd"
                    fill: awayHeader.glassFill
                    ink: awayHeader.ink
                }
            }

            // One line, while the keyboard is up (and on mini).
            RowLayout {
                id: awayLine
                visible: screen.shortHeader
                anchors.fill: parent
                anchors.margins: awayHeader.awayPad
                anchors.leftMargin: awayHeader.awayPad + 16
                spacing: 14
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Label {
                        Layout.fillWidth: true
                        text: Messages.awayCountdown ? qsTr("%1 is out, back in %2").arg(Messages.awayName).arg(Messages.awayCountdown)
                                                     : qsTr("%1 is out").arg(Messages.awayName)
                        color: awayHeader.ink
                        font.pixelSize: Theme.fontMd - 2
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.Wrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: Messages.awayNote ? qsTr("%1. %2").arg(screen.awayWhen).arg(Messages.awayNote) : screen.awayWhen
                        color: awayHeader.inkMuted
                        font.pixelSize: Theme.fontXs
                        wrapMode: Text.Wrap
                    }
                }
                HoldToEnd {
                    objectName: "awayEndShort"
                    fill: awayHeader.glassFill
                    ink: awayHeader.ink
                }
            }
        }

        // Mini's row: who's writing, and "I'm heading out".
        RowLayout {
            Layout.fillWidth: true
            visible: Theme.mini && Messages.available && !screen.choosing && (Messages.names.length > 0 || !Messages.away)
            spacing: 12
            opacity: rv.at(0)
            WhoLabel {
                visible: Messages.names.length > 0
                Layout.maximumWidth: 230
            }
            ChipRow {
                objectName: Theme.mini ? "messageWriters" : ""
                visible: Messages.names.length > 0
                Layout.fillWidth: true
                chipHeight: 56
                // A dot on each when a name is what's missing.
                model: screen.writers.map(w => ({ id: w.id, label: w.label, color: screen.asking ? Theme.accent : undefined }))
                current: Messages.writer
                onPicked: id => screen.pickWriter(id)
            }
            Label {
                Layout.fillWidth: true
                visible: Messages.names.length === 0
                text: qsTr("Messages")
                color: Theme.text
                font.pixelSize: Theme.fontLg
                font.weight: Font.DemiBold
            }
            HeadingOut {
                objectName: Theme.mini ? "awayStart" : ""
                visible: !Messages.away && !screen.asking
            }
        }

        // How long: then the away header takes over.
        RowLayout {
            objectName: "awayChooser"
            Layout.fillWidth: true
            visible: screen.choosing
            spacing: 12
            SectionLabel {
                visible: Theme.mini
                text: qsTr("How long?")
            }
            ButtonGrid {
                objectName: "awayChoices"
                columns: Theme.tall ? 3 : 5
                buttonHeight: Theme.touchTarget
                model: [{ id: "0", label: qsTr("Till I'm back") }, { id: "60", label: qsTr("1 hour") },
                        { id: "120", label: qsTr("2 hours") }, { id: "240", label: qsTr("4 hours") },
                        { id: "480", label: qsTr("8 hours") }]
                onPicked: id => {
                    screen.choosingAway = false
                    Messages.setAway(true, Number(id))
                }
            }
            IconButton {
                objectName: Theme.mini ? "awayChooserClose" : ""
                visible: Theme.mini
                icon: "close"
                onClicked: screen.choosingAway = false
            }
        }

        // The thread over the box, with who's writing and the quick messages
        // beside them, or between them.
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: screen.side ? 2 : 1
            columnSpacing: Theme.wide ? 48 : 32
            rowSpacing: Theme.mini ? 10 : 16

            // The thread, newest at the bottom.
            Item {
                Layout.row: 0
                Layout.column: 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                opacity: rv.at(1)

                ListView {
                    id: list
                    objectName: "messageThread"
                    anchors.fill: parent
                    clip: true
                    spacing: 6
                    model: Messages.thread
                    boundsBehavior: Flickable.StopAtBounds
                    // At the newest, and staying there: until someone scrolls up to read.
                    property bool following: true
                    // Where someone reading back is: the row at the top, and how
                    // far into it. Every change is a whole new list (one line
                    // under a message is enough), so it's put back by hand.
                    property int had: 0
                    property int topRow: 0
                    property real topOffset: 0
                    function remember() {
                        following = atYEnd
                        // In the gap between two rows, the one under it.
                        const y = itemAt(0, contentY) ? contentY : contentY + spacing
                        const item = itemAt(0, y)
                        topRow = item ? indexAt(0, y) : 0
                        topOffset = item ? contentY - item.y : 0
                    }
                    function settle() {
                        if (following)
                            return positionViewAtEnd()
                        positionViewAtIndex(topRow, ListView.Beginning)
                        contentY += topOffset
                    }
                    onMovementStarted: following = false
                    onMovementEnded: remember()
                    // A short thread sits at the bottom, by the box, as a chat does.
                    // Set after layout, not bound: the margin moves the content,
                    // which would ask for the margin again.
                    function fitTop() { topMargin = Math.max(0, height - contentHeight) }
                    onContentHeightChanged: {
                        Qt.callLater(fitTop)
                        // The last row's height (a line under it) comes after the row.
                        if (following)
                            Qt.callLater(settle)
                    }
                    // The list guesses the height of rows it hasn't made, and
                    // moves its start once it knows better.
                    onOriginYChanged: {
                        if (following)
                            Qt.callLater(settle)
                    }
                    // New ones (and a keyboard rising) bring the newest in sight.
                    onModelChanged: {
                        if (count !== had)
                            following = true
                        had = count
                        Qt.callLater(settle)
                    }
                    onHeightChanged: {
                        following = true
                        Qt.callLater(fitTop)
                        Qt.callLater(settle)
                    }
                    Component.onCompleted: positionViewAtEnd()
                    readonly property real bubbleMax: Math.min(width * 0.86, Theme.readWidth)

                    delegate: Column {
                        id: row
                        required property var modelData
                        required property int index
                        width: list.width
                        spacing: 6
                        bottomPadding: modelData.status ? 8 : 0
                        topPadding: index === 0 ? 0 : modelData.dayLabel ? 24 : modelData.runStart ? 18 : 0
                        readonly property bool home: !!modelData.home

                        Label {
                            visible: !!row.modelData.dayLabel
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: row.modelData.dayLabel || ""
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                        }
                        Label {
                            visible: !!row.modelData.runStart
                            x: row.home ? parent.width - width - 8 : 8
                            text: row.modelData.name ? qsTr("%1 · %2").arg(row.modelData.name).arg(row.modelData.timeLabel)
                                                     : row.modelData.timeLabel
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontXs
                        }
                        Rectangle {
                            id: bubble
                            objectName: "messageBubble"
                            readonly property bool audio: !!row.modelData.hasAudio
                            readonly property real textMax: list.bubbleMax - 2 * 22
                            readonly property bool showsText: !audio || !!row.modelData.caption
                            readonly property color ink: row.home ? "white" : Theme.text
                            x: row.home ? parent.width - width : 0
                            width: Math.max(audio ? noteRow.implicitWidth : 0,
                                            showsText ? Math.ceil(bodyText.contentWidth) : 0) + 2 * 22
                            height: content.implicitHeight + 2 * (audio ? 10 : 14)
                            radius: 26
                            // Lighter while it's on its way.
                            color: !row.home ? Theme.surface : Qt.alpha(Glass.primary, row.modelData.pending ? 0.6 : 1)
                            border.width: row.modelData.failed ? 2 : 0
                            border.color: Theme.danger
                            Column {
                                id: content
                                x: 22
                                // The line height's extra sits under the words.
                                y: bubble.audio ? 10 : 16
                                spacing: 6
                                // A voice note: ▶ (■ while it plays) and how long it is.
                                Row {
                                    id: noteRow
                                    objectName: "voiceNote"
                                    visible: bubble.audio
                                    spacing: 14
                                    IconButton {
                                        icon: Messages.playingId === row.modelData.id ? "pause" : "play"
                                        iconSize: 26
                                        fill: row.home ? Qt.rgba(1, 1, 1, 0.22) : Theme.accentSoft
                                        ink: row.home ? "white" : Glass.ink
                                        onClicked: Messages.play(row.modelData.id)
                                    }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Label {
                                            text: qsTr("Voice note")
                                            color: bubble.ink
                                            font.pixelSize: Theme.fontMd - 2
                                            font.weight: Font.Medium
                                        }
                                        Label {
                                            text: row.modelData.audioLabel || ""
                                            color: row.home ? Qt.rgba(1, 1, 1, 0.8) : Theme.textMuted
                                            font.pixelSize: Theme.fontXs
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                                Text {
                                    id: bodyText
                                    visible: bubble.showsText
                                    width: Math.min(implicitWidth, bubble.textMax)
                                    text: bubble.audio ? (row.modelData.caption || "") : row.modelData.body
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    color: bubble.ink
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontMd - 2
                                    lineHeight: 1.2
                                }
                            }
                        }
                        Label {
                            visible: !!row.modelData.status
                            x: row.home ? parent.width - width - 8 : 8
                            width: Math.min(implicitWidth, list.bubbleMax)
                            horizontalAlignment: row.home ? Text.AlignRight : Text.AlignLeft
                            wrapMode: Text.Wrap
                            text: row.modelData.failed ? qsTr("%1\nTap to try again").arg(row.modelData.status) : (row.modelData.status || "")
                            color: row.modelData.failed ? Theme.danger : Theme.textMuted
                            font.pixelSize: Theme.fontXs
                        }
                        // One that didn't go: a tap on it, or on the line that says so, tries again.
                        TapHandler {
                            enabled: !!row.modelData.failed
                            onTapped: Messages.retry(row.modelData.id)
                        }
                    }
                }
                // Older ones fade out under the top edge, as every list does.
                Rectangle {
                    width: parent.width
                    height: 24
                    visible: list.contentY > list.originY + 1.5
                    gradient: Gradient {
                        GradientStop { position: 0; color: Theme.background }
                        GradientStop { position: 1; color: Qt.alpha(Theme.background, 0) }
                    }
                }

                EmptyState {
                    anchors.fill: parent
                    visible: list.count === 0
                    icon: "chat"
                    text: Messages.available ? qsTr("Say hi") : qsTr("Messages aren't set up yet")
                    hint: Messages.available ? qsTr("What you write here goes to the phone, and the answers show up here.")
                                             : qsTr("McFly's server needs an update before you can write from here.")
                    // No room for it on mini, or over the keyboard.
                    url: Messages.available && !Theme.mini && !screen.typing ? "https://mcfly.bot/messages" : ""
                    action: qsTr("Answer from a phone")
                    caption: qsTr("Opens these messages, and who writes here")
                }
            }

            // Mini: the quick messages in a row that scrolls.
            ChipRow {
                objectName: Theme.mini ? "quickMessages" : ""
                Layout.row: 1
                Layout.column: 0
                Layout.fillWidth: true
                visible: Theme.mini && !screen.typing && Messages.available
                chipHeight: 56
                model: screen.quick
                onPicked: id => screen.send(id, false)
                opacity: rv.at(2)
            }

            // Who's writing, then the quick messages: beside the thread, where
            // they scroll if they must, or under it on tall.
            FocusFlickable {
                id: helpers
                objectName: screen.side ? "messageSide" : ""
                Layout.row: screen.side ? 0 : 1
                Layout.column: screen.side ? 1 : 0
                Layout.rowSpan: screen.side ? 2 : 1
                Layout.fillWidth: !screen.side
                Layout.fillHeight: screen.side
                Layout.preferredWidth: Theme.wide ? 520 : 420
                Layout.preferredHeight: screen.side ? 0 : contentHeight
                Layout.topMargin: Theme.tall ? 8 : 0
                visible: !Theme.mini && Messages.available && contentHeight > 0
                fadeColor: Theme.background
                contentHeight: helpersCol.implicitHeight
                opacity: rv.at(2)
                ColumnLayout {
                    id: helpersCol
                    width: helpers.width
                    spacing: 12
                    WhoLabel {
                        Layout.fillWidth: true
                        visible: Messages.names.length > 0
                    }
                    ButtonGrid {
                        objectName: Theme.mini ? "" : "messageWriters"
                        visible: Messages.names.length > 0
                        columns: Theme.tall ? 3 : 2
                        fontSize: Theme.fontMd - 2
                        calling: screen.asking
                        oneLine: true
                        model: screen.writers
                        current: Messages.writer
                        onPicked: id => screen.pickWriter(id)
                    }
                    SectionLabel {
                        Layout.fillWidth: true
                        Layout.topMargin: Messages.names.length > 0 ? 16 : 0
                        visible: quickGrid.visible
                        text: qsTr("Quick messages")
                    }
                    ButtonGrid {
                        id: quickGrid
                        objectName: Theme.mini ? "" : "quickMessages"
                        // Tall has the thread to think of while the keyboard is up.
                        visible: screen.side || !screen.typing
                        oneLine: true
                        buttonHeight: 64
                        model: screen.quick
                        onPicked: id => screen.send(id, false)
                    }
                }
            }

            // Type it, or record it.
            Rectangle {
                Layout.row: screen.side ? 1 : 2
                Layout.column: 0
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.mini ? 72 : 80
                visible: Messages.available
                radius: height / 2
                color: Theme.surface
                border.color: Theme.accent
                border.width: input.activeFocus || Messages.recording ? 2 : 0
                opacity: rv.at(3)

                // Recording a voice note: × drops it, the level and the time, Send sends it.
                Item {
                    objectName: "recordingBar"
                    anchors.left: parent.left
                    anchors.right: buttons.left
                    anchors.leftMargin: buttons.anchors.rightMargin
                    anchors.rightMargin: 20
                    height: parent.height
                    visible: Messages.recording
                    IconButton {
                        id: dropNote
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "close"
                        fill: Theme.surfaceAlt
                        onClicked: Messages.cancelRecording()
                    }
                    Rectangle {
                        id: recDot
                        anchors.left: dropNote.right
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14; radius: 7
                        color: Theme.danger
                    }
                    Label {
                        id: recLabel
                        anchors.left: recDot.right
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Recording 0:%1").arg(String(screen.recordedSeconds).padStart(2, "0"))
                        color: Theme.text
                        font.pixelSize: Theme.fontMd - 2
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                    // How loud, so a kid can see it's hearing them.
                    Rectangle {
                        anchors.left: recLabel.right
                        anchors.leftMargin: 20
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 10
                        radius: 5
                        color: Theme.sunken
                        Rectangle {
                            width: parent.width * Math.min(1, Voice.level * 1.4)
                            height: parent.height
                            radius: 5
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.quick } }
                        }
                    }
                }

                TextField {
                    id: input
                    objectName: "messageInput"
                    visible: !Messages.recording
                    anchors.left: parent.left
                    anchors.right: buttons.left
                    anchors.leftMargin: 20
                    anchors.rightMargin: 8
                    // As tall as the box: a tap anywhere on it is a tap on the field.
                    height: parent.height
                    text: Messages.draft
                    onTextEdited: {
                        Messages.draft = text
                        // Writing on: what was waiting for a name isn't it any more.
                        screen.waiting = ""
                    }
                    maximumLength: 500
                    placeholderText: Messages.writer ? qsTr("Write a message, %1").arg(Messages.writer)
                                                     : qsTr("Write a message")
                    font.pixelSize: Theme.fontMd - 2
                    color: Theme.text
                    placeholderTextColor: Theme.textMuted
                    background: null
                    // As the Ask panel's: a word still being predicted isn't in `text` yet.
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onAccepted: {
                        Qt.inputMethod.commit()
                        screen.send(text, true)
                    }
                }
                Row {
                    id: buttons
                    anchors.right: parent.right
                    anchors.rightMargin: (parent.height - height) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    // A voice note (there's no mic without the voice service).
                    IconButton {
                        objectName: "messageRecord"
                        visible: Messages.canRecord && !Messages.recording
                        icon: "mic"
                        fill: Theme.surfaceAlt
                        onClicked: screen.record()
                    }
                    IconButton {
                        objectName: "messageSend"
                        // Lit once there's something to send; before that a tap
                        // on it starts the message.
                        readonly property bool ready: Messages.recording || input.text.trim().length > 0 || input.preeditText.length > 0
                        icon: "send"
                        kind: ready ? "primary" : "rest"
                        fill: ready ? Glass.primary : Theme.surfaceAlt
                        ink: ready ? "white" : Theme.text
                        onClicked: {
                            if (Messages.recording) {
                                Messages.finishRecording()
                                return
                            }
                            if (!ready) {
                                input.forceActiveFocus()
                                Qt.inputMethod.show()
                                return
                            }
                            Qt.inputMethod.commit()
                            screen.send(input.text, true)
                        }
                    }
                }
            }
        }
    }
}
