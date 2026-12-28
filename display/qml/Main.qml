import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

ApplicationWindow {
    id: window
    // Fill the panel; in a window, start at the 10.1" panel's logical size.
    width: startWindowed ? startWidth : Screen.width
    height: startWindowed ? startHeight : Screen.height
    visible: true
    visibility: startWindowed ? Window.Windowed : Window.FullScreen
    title: "McFly"
    color: Theme.background
    font.family: Theme.fontFamily

    readonly property var screenNames: ["home", "briefs", "markets", "news", "projects", "boards", "calendar", "games", "messages", "more"]
    readonly property int messagesScreen: 8
    property int currentScreen: Math.max(0, screenNames.indexOf(startScreen))
    readonly property real keyboardHeight: keyboard.item ? keyboard.item.visibleHeight : 0
    // "chat" while push-to-talk is feeding the assistant panel; the wake word
    // and the mic on Home go to the voice card (QuickAnswer). Messages' mic
    // records a voice note, through MessageStore, not here.
    property string voiceTarget: ""
    // --screen setup / saver / ask / settings (settings/<tab>) / admin / away (the
    // demo, away for two hours) / update (an update at 40%): for pictures and checks.
    readonly property bool forceSetup: startScreen === "setup"

    function showToast(message) {
        if (Device.screenOff)
            return // nobody would see it, and it would redraw a sleeping panel
        toastLabel.text = message
        toastAnim.restart()
    }

    // The mic on Home: a spoken conversation on the voice card, as with the
    // wake word. The service answers `listen` with `wake`, which opens it.
    function talk() {
        if (!Voice.available) {
            showToast(qsTr("Voice needs the McFly voice service (see docs/VOICE.md)"))
            return false
        }
        if (!Voice.canTranscribe) {
            showToast(qsTr("Voice needs a microphone (see docs/VOICE.md)"))
            return false
        }
        dismissKeyboard()
        Voice.listen()
        return true
    }

    // Push-to-talk in the assistant panel. A second tap stops it.
    function pushToTalk() {
        if (!Voice.available) {
            showToast(qsTr("Voice needs the McFly voice service (see docs/VOICE.md)"))
            return false
        }
        if (voiceTarget === "chat") {
            Voice.cancel()
            voiceTarget = ""
            return true
        }
        if (!Voice.canTranscribe) {
            showToast(qsTr("Voice needs a microphone (see docs/VOICE.md)"))
            return false
        }
        dismissKeyboard()
        AI.markSpeechCutShort() // what comes next may change the answer being read out
        Voice.stopSpeaking()
        voiceTarget = "chat"
        pttWatchdog.restart()
        Voice.listen()
        return true
    }
    // The service ends a turn within ~12 s; never leave the mic stuck "on".
    Timer { id: pttWatchdog; interval: 25000; onTriggered: window.voiceTarget = "" }

    // Leaving a screen or going idle closes the on-screen keyboard.
    function dismissKeyboard() {
        window.contentItem.forceActiveFocus()
        Qt.inputMethod.hide()
    }
    onCurrentScreenChanged: dismissKeyboard()

    // Whatever a screen pushed over its list (a reader, a story, a tile).
    function closeDetails() {
        briefs.closeDetail()
        markets.closeDetail()
        news.closeStory()
        projects.closeDetail()
        dashboards.closeDetail()
        calendar.closeDetail()
        games.closeDetail()
    }
    // A page from Home or More, as it begins and not as it was left; from a row of
    // Home, at the day, the board or the metric the row is about.
    function openPage(index, row) {
        closeDetails()
        dashboards.openBoard(row && row.board >= 0 ? row.board : 0)
        currentScreen = index
        if (row && row.day) {
            calendar.pick(row.day === Store.today ? "" : row.day)
            calendar.settle(row.id)
        } else if (row && row.segment === "metrics") {
            markets.filter = "metrics"
            markets.pick(row.itemId)
        }
    }

    // The frame and the size, from the window (docs/LAYOUTS.md).
    Binding {
        target: Theme; property: "tier"
        value: window.height > window.width ? "tall"
             : window.width < 1000 ? "mini"
             : window.width < 1600 ? "compact" : "wide"
    }
    Binding { target: Theme; property: "shortSide"; value: Math.min(window.width, window.height) }

    Component.onCompleted: {
        if (startScreen === "saver")
            Device.sleepNow()
        else if (startScreen === "ask")
            assistant.open = true
        else if (startScreen === "question")
            answering = true
        else if (startScreen === "settings")
            settings.open()
        else if (startScreen.startsWith("settings/"))
            settings.openTab(startScreen.slice(9))
        else if (startScreen === "admin")
            settings.openAdmin()
        else if (startScreen === "away" && Store.mode === "demo")
            Messages.setAway(true, 125)
    }

    // Drop back to the home screen after the screen saver has been up.
    Connections {
        target: Device
        function onIdleChanged() {
            if (Device.idle) {
                window.dismissKeyboard()
                assistant.open = false
                window.answering = false
                window.closeDetails()
                // Away mode: whoever wakes the screen finds Messages.
                window.currentScreen = Messages.away ? window.messagesScreen : 0
                // The next one to write says who they are again; what's typed stays.
                Messages.writer = ""
            }
        }
    }

    // Re-pairing (or a lost session) starts over behind the setup screen.
    Connections {
        target: Store
        function onModeChanged() {
            if (Store.mode === "pairing") {
                assistant.open = false
                window.answering = false
                quick.dismiss(true)
                settings.close()
            }
        }
    }

    // Voice: the wake word or the Home mic -> the voice card; push-to-talk in
    // the panel -> the chat. Either way a spoken question gets a spoken answer.
    Connections {
        target: Voice
        function onWoke(source) {
            // Away mode: the chat is all there is, the voice card too.
            if (window.voiceTarget === "chat" || Store.mode === "pairing" || window.awayFocus)
                return
            // A follow-up the card asked for itself: it's already listening.
            if (quick.followingUp && quick.phase === "listening") {
                Device.wake() // a long conversation keeps the screen up
                return
            }
            Device.wake()
            window.dismissKeyboard()
            settings.close()
            quick.start()
        }
        function onHeard(text) {
            if (window.voiceTarget === "chat") {
                window.voiceTarget = ""
                pttWatchdog.stop()
                if (AI.busy)
                    AI.stop()
                AI.askQuick(text) // asked out loud: a short answer, read out
            } else if (quick.phase === "listening") {
                quick.hear(text)
            }
        }
        function onHeardNothing() {
            if (window.voiceTarget === "chat") {
                window.voiceTarget = ""
                pttWatchdog.stop()
                window.showToast(qsTr("Sorry, I didn't catch that"))
            } else if (quick.phase === "listening") {
                quick.miss()
            }
        }
        function onAvailableChanged() {
            if (!Voice.available)
                window.voiceTarget = ""
        }
        function onErrorOccurred(message) { window.showToast(message) }
    }

    readonly property bool inSetup: (Store.mode === "pairing" || window.forceSetup) && !sleepCover.covering
    readonly property bool navBar: Theme.navMode === "bar"
    // Away mode is the whole window: Messages and nothing else, no rail or
    // bar, no assistant, no wake-word card, no settings. "I'm home" on its
    // header (or the phone) gives the rest back.
    readonly property bool awayFocus: Messages.away && !window.inSetup
    onAwayFocusChanged: {
        if (!awayFocus)
            return
        dismissKeyboard()
        assistant.open = false
        answering = false
        settings.close()
        quick.dismiss(true)
        closeDetails()
        currentScreen = messagesScreen
    }
    // Under the screen saver (once it has faded all the way in) or the sleep
    // cover nothing of the nav or the pages shows. Opacity 0 leaves them out
    // of every frame the saver draws; `visible` stays as it was, so what
    // binds to it (Home's clock, the day list) carries on underneath.
    readonly property bool covered: saverLayer.opacity === 1 || sleepCover.covering

    // The nav: a rail down the left, or a bar along the bottom. Plain
    // geometry, not anchors: an anchor that once set the height would
    // leave it stuck when the shape changes.
    NavRail {
        id: nav
        visible: !window.inSetup && !window.awayFocus
        opacity: window.covered ? 0 : 1
        horizontal: window.navBar
        x: 0
        y: window.navBar ? window.height - Theme.navHeight : 0
        width: window.navBar ? window.width : Theme.navWidth
        height: window.navBar ? Theme.navHeight : window.height
        currentIndex: window.currentScreen
        asking: assistant.open
        // What agents are waiting for an answer to, on Home; replies from the
        // person not yet seen, on Messages.
        badges: ({ 0: Store.asks.length, 8: Messages.unread })
        // McFly is working on an answer nobody is watching (the panel is shut).
        thinking: AI.busy && !assistant.open
        onSelected: index => {
            assistant.open = false
            window.dismissKeyboard()
            if (index === window.currentScreen)
                window.closeDetails() // the item tapped again: back to its list
            window.currentScreen = index
        }
        // The keyboard waits for a tap on the field: most of the time it's a
        // question from the list, or the mic.
        onAskRequested: { window.dismissKeyboard(); assistant.open = true }
    }

    // The pages: right of the rail, or above the bar.
    Item {
        id: pages
        visible: !window.inSetup
        opacity: window.covered ? 0 : 1
        anchors.fill: parent
        anchors.leftMargin: window.awayFocus ? 0 : Theme.navWidth
        anchors.bottomMargin: window.awayFocus ? 0 : Theme.navHeight

        Page {
            anchors.fill: parent; index: 0; current: window.currentScreen
            HomeLayouts {
                anchors.fill: parent
                shown: window.currentScreen === 0 && !assistant.open
                isCurrent: window.currentScreen === 0
                onOpenScreen: (index, row) => window.openPage(index, row)
                onOpenAssistant: question => {
                    assistant.open = true
                    // A question Home offered (a chip, an insight), not one
                    // typed: it never answers an agent's question.
                    if (question) AI.askSuggested(question)
                    else assistant.focusInput()
                }
                onPushToTalk: {
                    if (window.talk())
                        return
                    assistant.open = true // no voice service: type instead
                    assistant.focusInput()
                }
                onOpenAsk: window.answering = true
            }
        }
        Page {
            anchors.fill: parent; index: 1; current: window.currentScreen
            BriefsScreen { id: briefs; anchors.fill: parent; shown: window.currentScreen === 1 && !assistant.open; isCurrent: window.currentScreen === 1 }
        }
        Page {
            anchors.fill: parent; index: 2; current: window.currentScreen
            MarketsScreen { id: markets; anchors.fill: parent; shown: window.currentScreen === 2 && !assistant.open; isCurrent: window.currentScreen === 2 }
        }
        Page {
            anchors.fill: parent; index: 3; current: window.currentScreen
            NewsScreen { id: news; anchors.fill: parent; shown: window.currentScreen === 3 && !assistant.open; isCurrent: window.currentScreen === 3 }
        }
        Page {
            anchors.fill: parent; index: 4; current: window.currentScreen
            ProjectsScreen { id: projects; anchors.fill: parent; shown: window.currentScreen === 4 && !assistant.open; isCurrent: window.currentScreen === 4 }
        }
        Page {
            anchors.fill: parent; index: 5; current: window.currentScreen
            DashboardsScreen { id: dashboards; anchors.fill: parent; shown: window.currentScreen === 5 && !assistant.open; isCurrent: window.currentScreen === 5 }
        }
        Page {
            anchors.fill: parent; index: 6; current: window.currentScreen
            CalendarScreen { id: calendar; anchors.fill: parent; shown: window.currentScreen === 6 && !assistant.open; isCurrent: window.currentScreen === 6 }
        }
        Page {
            anchors.fill: parent; index: 7; current: window.currentScreen
            GamesScreen { id: games; anchors.fill: parent; shown: window.currentScreen === 7 && !assistant.open; isCurrent: window.currentScreen === 7 }
        }
        Page {
            anchors.fill: parent; index: 8; current: window.currentScreen
            MessagesScreen {
                id: messagesPage
                anchors.fill: parent
                shown: window.currentScreen === 8 && !assistant.open
                isCurrent: window.currentScreen === 8
                // The keyboard rises over the bar: only what shows above it
                // counts (away, there's no bar).
                keyboardHeight: window.awayFocus ? window.keyboardHeight : Math.max(0, window.keyboardHeight - Theme.navHeight)
            }
        }
        Page {
            anchors.fill: parent; index: 9; current: window.currentScreen
            MoreScreen {
                anchors.fill: parent
                shown: window.currentScreen === 9 && !assistant.open
                isCurrent: window.currentScreen === 9
                onOpenScreen: index => window.openPage(index, null)
                onOpenSettings: settings.open()
            }
        }
    }
    // Messages on screen, awake and uncovered: the person's replies count as seen.
    Binding {
        target: Messages; property: "open"
        value: window.currentScreen === window.messagesScreen && !assistant.open && !Device.idle && !window.covered && !window.inSetup
    }

    AssistantPanel {
        id: assistant
        anchors.fill: parent
        anchors.leftMargin: Theme.navWidth
        anchors.bottomMargin: Theme.navHeight
        // The keyboard rises over the bar: only what shows above it counts.
        keyboardHeight: Math.max(0, window.keyboardHeight - Theme.navHeight)
        listening: window.voiceTarget === "chat"
        // The screen behind it: its own question comes first among the chips.
        context: window.currentScreen === 2 && markets.segment === "metrics" ? "metrics"
                                                                            : window.screenNames[window.currentScreen]
        onCloseRequested: {
            window.dismissKeyboard()
            if (window.voiceTarget === "chat") window.pushToTalk() // stop listening
            open = false
        }
        onPushToTalk: window.pushToTalk()
    }

    SetupScreen {
        anchors.fill: parent
        visible: window.inSetup
        sample: window.forceSetup && Store.mode !== "pairing"
        keyboardHeight: window.keyboardHeight
        onWifiRequested: { window.dismissKeyboard(); settings.openWifi() }
    }

    SettingsSheet { id: settings }

    // Dialogs and sheets (Controls popups, z 0) are drawn over everything in
    // the window. What has to stay above them sits in Layers, bottom to top:
    // the keyboard (z 2, in KeyboardPanel), the toast (3), the screen saver
    // (4), the wake-word card (5) and the black of a sleeping screen (6).

    // On-screen keyboard (QT_IM_MODULE=qtvirtualkeyboard on the device).
    Loader {
        id: keyboard
        anchors.fill: parent
        active: Qt.application.arguments.indexOf("--no-keyboard") < 0
        source: "components/KeyboardPanel.qml"
    }

    // Notes (the toast, Undo) go at the top where the foot of the window is
    // taken: the wake-word card, or a field to type in.
    readonly property bool notesOnTop: quick.shown || assistant.open || currentScreen === messagesScreen

    // Toasts from the store (connected, errors, ...). The Layer is just the
    // point at the top centre of the pill, so it takes no taps.
    Layer {
        id: toast
        z: 3
        x: Math.round(window.width / 2)
        // Clear of Undo, when that is up.
        y: undoBar.y + (undoBar.visible ? (window.notesOnTop ? 1 : -1) * (pill.height + 16) : 0)
        width: 0
        height: 0
        opacity: 0
        visible: opacity > 0
        Rectangle {
            id: pill
            x: -Math.round(width / 2)
            radius: height / 2
            color: Theme.text
            width: Math.min(toastLabel.implicitWidth + 64, window.width - 32)
            height: 72
            Label {
                id: toastLabel
                anchors.centerIn: parent
                width: Math.min(implicitWidth, pill.width - 48)
                elide: Text.ElideRight
                color: Theme.background
                font.pixelSize: Theme.fontMd
            }
        }
        SequentialAnimation {
            id: toastAnim
            NumberAnimation { target: toast; property: "opacity"; to: 1; duration: Theme.quick }
            PauseAnimation { duration: 2500 }
            NumberAnimation { target: toast; property: "opacity"; to: 0; duration: Theme.quick }
        }
        Connections {
            target: Store
            function onNotify(message) { window.showToast(message) }
        }
    }

    // A dismissal's or an answer's few seconds to change your mind
    // (Store.dismiss, Store.answer): what went, and Undo. After them it
    // reaches every screen, or the agent.
    Item {
        id: undoBar
        z: 3
        readonly property bool answering: !!Store.pendingAnswer.id
        readonly property var pending: answering ? Store.pendingAnswer : Store.pendingDismissal
        width: Math.min(undoRow.implicitWidth + 44, window.width - 32)
        height: 72
        x: Math.round((window.width - width) / 2)
        // Above the keyboard, or the bar, whichever is up.
        y: window.notesOnTop ? 48 : askCard.shown ? window.height - height - 16 : window.height - Math.max(window.keyboardHeight, Theme.navHeight) - height - 48
        opacity: undoBar.pending.id ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.text
            // The bar keeps its taps: the page under it takes none of them.
            TapHandler { gesturePolicy: TapHandler.WithinBounds }
        }
        RowLayout {
            id: undoRow
            anchors.centerIn: parent
            spacing: 16
            Label {
                Layout.maximumWidth: window.width - 240
                text: undoBar.answering ? (undoBar.pending.agentName ? qsTr("Told %1: %2").arg(undoBar.pending.agentName).arg(undoBar.pending.choice)
                                                                    : qsTr("Answered: %1").arg(undoBar.pending.choice))
                      : undoBar.pending.label ? qsTr("Dismissed: %1").arg(undoBar.pending.label) : qsTr("Dismissed")
                color: Theme.background
                font.pixelSize: Theme.fontMd - 2
                elide: Text.ElideRight
            }
            Item {
                implicitWidth: undoLabel.implicitWidth + 40
                implicitHeight: Theme.touchTarget
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 48
                    radius: 24
                    color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.18)
                }
                Label {
                    id: undoLabel
                    anchors.centerIn: parent
                    text: qsTr("Undo")
                    color: Theme.background
                    font.pixelSize: Theme.fontMd - 2
                    font.weight: Font.DemiBold
                }
                TapHandler {
                    gesturePolicy: TapHandler.WithinBounds
                    onTapped: undoBar.answering ? Store.undoAnswer() : Store.undoDismiss()
                }
            }
        }
    }

    // Answering an agent's question (Store.asks): the card in the middle of a
    // dimmed page, opened from Home's row or the banner. A tap beside it, or
    // ×, leaves the question on Home. With the last one answered it goes.
    property bool answering: false
    property string askFirst: "" // the banner's, when it was opened from there
    onAnsweringChanged: if (!answering) askFirst = ""
    // Not where whoever has the screen isn't who the agent asked, or is busy.
    readonly property bool canAsk: !window.inSetup && !window.awayFocus && !assistant.open && window.currentScreen !== window.messagesScreen
                                   && !(window.currentScreen === 7 && games.openIndex >= 0)
    Item {
        id: askLayer
        z: 2
        anchors.fill: parent
        opacity: window.covered ? 0 : 1
        visible: askCard.opacity > 0
        Rectangle { anchors.fill: parent; color: "black"; opacity: askCard.shown ? 0.62 : 0; Behavior on opacity { NumberAnimation { duration: Theme.smooth } } }
        MouseArea { anchors.fill: parent; enabled: askCard.shown; onClicked: if (!askCard.settling) window.answering = false }
        AskCard {
            id: askCard
            objectName: "askCard"
            // Over the undo bar's place at the foot, there or not, so it never moves under a finger.
            readonly property real room: parent.height - undoBar.height - 16
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((room - height) / 2)
            width: Math.min(parent.width - 2 * Theme.pageMargin, Theme.wide ? 960 : 820)
            height: implicitHeight
            maxHeight: room - 2 * (Theme.mini ? 16 : 40)
            asks: !window.answering || !window.canAsk ? []
                  : Store.asks.filter(a => a.id === window.askFirst).concat(Store.asks.filter(a => a.id !== window.askFirst))
            onClosed: window.answering = false
        }
    }
    // A new one, while another page is up: a line at the top for a moment,
    // then only the count on the nav's Home. It never wakes the screen or
    // speaks, and gives way to a reminder or a message.
    // The ids it has seen; null until the first data, whose questions aren't new.
    property var knownAsks: null
    onCanAskChanged: if (!canAsk) answering = false
    Connections {
        target: Store
        function onDataChanged() {
            if (window.knownAsks === null)
                window.knownAsks = Store.asks.map(a => a.id)
        }
        function onAsksChanged() {
            if (Store.asks.length === 0)
                window.answering = false
            if (window.knownAsks === null)
                return
            const fresh = Store.asks.filter(a => !window.knownAsks.includes(a.id))
            window.knownAsks = Store.asks.map(a => a.id)
            if (fresh.length > 0 && window.canAsk && !window.answering && window.currentScreen !== 0 && !Device.idle
                && !reminderCard.shown && !messageCard.shown && !settings.visible)
                askBanner.show(fresh[0])
            else if (askBanner.shown && !window.knownAsks.includes(askBanner.ask.id))
                askBanner.shown = false // answered elsewhere
        }
    }
    Item {
        z: 2
        x: Theme.navWidth + Math.round((window.width - Theme.navWidth - width) / 2)
        y: Theme.mini ? 12 : 24
        width: Math.min(window.width - Theme.navWidth - 2 * Theme.pageMargin, 820)
        height: askBanner.implicitHeight
        opacity: window.covered ? 0 : 1
        visible: askBanner.opacity > 0
        NoticeCard {
            id: askBanner
            property var ask: ({})
            function show(a) {
                ask = a
                shown = true
                askBannerTimer.restart()
            }
            anchors.fill: parent
            beside: true
            icon: "chat"
            tint: ask.agentColor || Theme.accent
            heading: ask.agentName ? qsTr("%1 asks").arg(ask.agentName) : qsTr("A question for you")
            title: ask.question || ""
            titleSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
            titleLines: Theme.mini ? 2 : 4
            onClosed: shown = false
            Timer { id: askBannerTimer; interval: 12000; onTriggered: askBanner.shown = false }
            PillButton {
                text: qsTr("Answer")
                onClicked: {
                    askBanner.shown = false
                    window.askFirst = askBanner.ask.id
                    window.answering = true
                }
            }
        }
        Connections {
            target: window
            function onCurrentScreenChanged() { askBanner.shown = false }
            function onCanAskChanged() { if (!window.canAsk) askBanner.shown = false }
        }
    }

    // The screen saver covers everything but the wake-word card. It needs no
    // input of its own: DisplayController swallows the waking tap app-wide.
    property bool saverUnderSleep: false
    Connections {
        target: Device
        function onScreenOffChanged() { window.saverUnderSleep = Device.screenOff && saverLayer.opacity > 0 }
    }
    Layer {
        id: saverLayer
        z: 4
        width: window.width
        height: window.height
        visible: opacity > 0
        opacity: Device.idle && !window.inSetup
                 && (!Device.screenOff || (window.saverUnderSleep && !sleepCover.covering)) ? 1 : 0
        // It drifts in when the screen goes idle, and gets out of the way at
        // once when someone touches it.
        Behavior on opacity {
            id: saverFade
            NumberAnimation {
                duration: saverFade.targetValue > 0.5 ? Theme.ambientFade : Theme.smooth
                easing.type: Easing.InOutSine
            }
        }
        ScreenSaver { anchors.fill: parent }
        // Away mode: how to reach the person, over whichever saver. A tap
        // wakes the screen to Messages.
        Rectangle {
            objectName: "awayHint"
            visible: Messages.away
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.mini ? 20 : 44
            width: awayHintRow.width + 56
            height: Theme.mini ? 60 : 76
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.5)
            Row {
                id: awayHintRow
                anchors.centerIn: parent
                spacing: 14
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "chat"; size: Theme.mini ? 22 : 28; color: "white" }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("%1 · tap to send a message").arg(Messages.awayLabel)
                    color: "white"
                    font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, window.width - 32 - 56 - 42)
                }
            }
        }
    }

    // Wake-word answers float above everything, the screen saver included.
    Layer {
        z: 5
        width: window.width
        height: window.height
        visible: quick.opacity > 0
        QuickAnswer {
            id: quick
            anchors.fill: parent
            onOpenChat: {
                quick.dismiss(false)
                assistant.open = true
            }
        }
    }

    // A reminder whose time has come (Store.reminderDue) and a reply from the
    // person (Messages.arrived): cards at the top, one under the other, over
    // everything but the sleep cover, each read out once. A reminder wakes the
    // screen, as the wake word does: the person asked to be told. A reply
    // wakes it unless the screen is asleep: then it waits under the cover,
    // silent, for whoever touches the screen next. On Messages, the thread
    // shows it already.
    Layer {
        z: 5
        x: Math.round((window.width - width) / 2)
        y: Theme.mini ? 12 : 24
        width: Math.min(window.width - 2 * Theme.pageMargin, 820)
        height: notices.implicitHeight
        visible: reminderCard.opacity > 0 || messageCard.opacity > 0
        onVisibleChanged: if (visible) askBanner.shown = false
        Column {
            id: notices
            width: parent.width
            spacing: 16
            ReminderCard { id: reminderCard; width: parent.width; height: implicitHeight }
            MessageCard {
                id: messageCard
                width: parent.width
                height: implicitHeight
                onReply: {
                    messageCard.dismiss()
                    assistant.open = false
                    settings.close()
                    quick.dismiss(true)
                    window.closeDetails()
                    window.currentScreen = window.messagesScreen
                }
            }
        }
    }
    Connections {
        target: Messages
        function onArrived(message) {
            if (Messages.open)
                return
            messageCard.show(message)
            if (Device.screenOff)
                return
            Device.wake()
            // Not played or read out at night: the card is enough, and someone may be asleep.
            if (Device.mood === "night")
                return
            if (message.audio && Messages.canPlay)
                Messages.play(message.id)
            else if (Voice.available)
                Voice.speak(qsTr("Message from %1: %2").arg(message.name).arg(message.body))
        }
        function onNotice(text) { window.showToast(text) }
    }
    Connections {
        target: Store
        function onReminderDue(reminder) {
            Device.wake()
            reminderCard.add(reminder)
            if (Voice.available)
                Voice.speak(qsTr("Reminder: %1").arg(reminder.title))
        }
    }

    // Sleep (Settings → Sleep) covers everything: fade to black, then hide
    // what's under it so nothing redraws while the panel is off (PanelPower).
    Layer {
        z: 6
        width: window.width
        height: window.height
        visible: sleepCover.opacity > 0
        Rectangle {
            id: sleepCover
            readonly property bool covering: Device.screenOff && opacity === 1
            anchors.fill: parent
            color: "black"
            opacity: 0
            states: State {
                name: "off"
                when: Device.screenOff
                PropertyChanges { target: sleepCover; opacity: 1 }
            }
            transitions: [
                Transition { to: "off"; NumberAnimation { property: "opacity"; duration: 800; easing.type: Easing.InOutQuad } },
                Transition { from: "off"; NumberAnimation { property: "opacity"; duration: Theme.smooth } }
            ]
        }
    }

    // The performance overlay (MCFLY_PERF_HUD=1, for development): frames,
    // GPU, this process and the Pi's temperature and clock, in the top right
    // corner over everything, once a second (PerfMonitor). Off, it is never
    // shown and nothing in it changes. Like the toast's, its Layer is a point,
    // so it takes no taps; it hides while the panel sleeps.
    Layer {
        z: 7
        x: window.width - 12
        y: 12
        width: 0
        height: 0
        visible: Perf.enabled && !Device.screenOff
        Rectangle {
            x: -width
            width: perfText.implicitWidth + 24
            height: perfText.implicitHeight + 16
            radius: 12
            color: Qt.rgba(0, 0, 0, 0.85)
            border.width: Perf.warn ? 2 : 0
            border.color: Theme.warning
            Text {
                id: perfText
                x: 12
                y: 8
                text: Perf.lines.join("\n")
                color: "white"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.features: ({ "tnum": 1 })
                lineHeight: 1.15
            }
        }
    }

    // The bench (--bench, or MCFLY_BENCH=1 in display.env): every screen in
    // turn, then the assistant panel and the screen saver. Each is measured
    // twice: as it is, what it delivers (the frames it draws and the GPU's
    // share, the heat it costs; frames, not how often anything moves), then
    // drawn every frame (Perf.stress), what it could keep up: 60 is the
    // panel's most, with the GPU's work under 16.7 ms a frame; under 30 is
    // too slow. A line per screen goes to the log ("bench: …"), then
    // everything is as it was; --bench quits.
    Item {
        id: bench
        visible: false
        readonly property var steps: window.screenNames.map((name, i) => ({ name: name, screen: i }))
                                     .concat([{ name: "assistant", panel: true }, { name: "saver", saver: true }])
        readonly property int settleMs: 2000
        readonly property int measureMs: 4000
        property int step: -1
        // settle → delivered → settle → sustained, per step
        property string phase: ""
        property var acc: ({})
        property var shown: ({})
        property var results: []
        property bool wasEnabled: false

        // After a moment, so the feeds have arrived.
        Timer { interval: 6000; running: startBench; onTriggered: bench.begin() }
        Timer { id: benchTick; onTriggered: bench.advance() }
        Connections {
            target: Perf
            enabled: bench.phase === "delivered" || bench.phase === "sustained"
            function onSampled() { bench.add() }
        }

        function begin() {
            wasEnabled = Perf.enabled
            Perf.enabled = true
            results = []
            console.info("bench: each screen as it is, then drawn every frame, " + measureMs / 1000 + " s each")
            step = -1
            nextStep()
        }
        function wait(ms) {
            benchTick.interval = ms
            benchTick.start()
        }
        function show(s) {
            Device.wake()
            if (s.saver) {
                assistant.open = false
                Device.sleepNow()
            } else if (s.panel) {
                window.currentScreen = 0
                assistant.open = true
            } else {
                assistant.open = false
                window.currentScreen = s.screen
            }
        }
        function nextStep() {
            step++
            if (step >= steps.length) {
                finish()
                return
            }
            shown = {}
            Perf.stress = false
            show(steps[step])
            phase = "settle"
            wait(settleMs)
        }
        function measure(what) {
            acc = { n: 0, skip: 1, fps: 0, gpu: 0, gpuN: 0, busy: 0, busyN: 0, frame: 0, max: 0, temp: -1, throttle: "" }
            phase = what
            wait(measureMs)
        }
        function advance() {
            if (phase === "settle") {
                measure("delivered")
            } else if (phase === "delivered") {
                shown.delivered = summed()
                Perf.stress = true
                phase = "settle2"
                wait(1200)
            } else if (phase === "settle2") {
                measure("sustained")
            } else if (phase === "sustained") {
                shown.sustained = summed()
                Perf.stress = false
                report()
                nextStep()
            }
        }
        // A second's sample; the first of each straddles a change.
        function add() {
            if (Perf.lines.length < 2)
                return // "Measuring…"
            if (acc.skip > 0) {
                acc.skip--
                return
            }
            acc.n++
            acc.fps += Perf.fps
            if (Perf.gpuMsPerFrame >= 0) {
                acc.gpu += Perf.gpuMsPerFrame
                acc.gpuN++
            }
            if (Perf.gpuBusy >= 0) {
                acc.busy += Perf.gpuBusy
                acc.busyN++
            }
            acc.frame += Perf.frameMs
            acc.max = Math.max(acc.max, Perf.frameMaxMs)
            acc.temp = Perf.tempC
            if (Perf.throttle && !Perf.throttle.startsWith("ok"))
                acc.throttle = Perf.throttle
        }
        function summed() {
            const n = Math.max(1, acc.n)
            return { n: acc.n, fps: acc.fps / n, gpu: acc.gpuN ? acc.gpu / acc.gpuN : -1,
                     busy: acc.busyN ? acc.busy / acc.busyN : -1, frame: acc.frame / n, max: acc.max,
                     temp: acc.temp, throttle: acc.throttle }
        }
        function report() {
            const d = shown.delivered, s = shown.sustained
            const r = { name: steps[step].name, delivered: d.fps, sustained: s.fps, gpu: s.gpu, busy: d.busy,
                        temp: s.temp, throttle: s.throttle || d.throttle }
            r.verdict = s.n === 0 ? "no samples" : s.fps >= 55 ? "60" : s.fps >= 28 ? "30+" : "SLOW"
            results.push(r)
            const f = (v, w) => v.toFixed(1).padStart(w)
            console.info("bench: " + r.name.padEnd(10)
                         + " delivers " + f(d.fps, 5) + " fps" + (d.busy >= 0 ? " (GPU " + d.busy.toFixed(0) + "%)" : "")
                         + "   sustains " + f(s.fps, 5) + " fps"
                         + (s.gpu >= 0 ? "   GPU " + f(s.gpu, 4) + " ms/frame" : "")
                         + "   render " + s.frame.toFixed(1) + " ms (max " + s.max.toFixed(1) + ")"
                         + (r.temp >= 0 ? "   " + r.temp.toFixed(0) + " °C" : "")
                         + (r.throttle ? " " + r.throttle : "")
                         + "   " + r.verdict)
        }
        function finish() {
            phase = ""
            const names = list => list.map(r => r.name).join(", ") || "none"
            const by = v => names(results.filter(r => r.verdict === v))
            const gpus = results.filter(r => r.gpu >= 0)
            const worst = gpus.length ? gpus.reduce((a, b) => (b.gpu > a.gpu ? b : a)) : null
            console.info("bench: done. Sustains 60: " + by("60") + ". 30+: " + by("30+") + ". Under 30: " + by("SLOW") + "."
                         + (worst ? " Most GPU a frame: " + worst.name + ", " + worst.gpu.toFixed(1) + " ms." : "")
                         + (results.some(r => r.throttle) ? " The Pi was held back during the run: hot numbers are worse than cool ones." : ""))
            Perf.stress = false
            Perf.enabled = wasEnabled
            assistant.open = false
            Device.wake()
            window.currentScreen = 0
            if (quitAfterBench)
                Qt.quit()
        }
    }

    // The boot clip runs on black (display/deploy/boot), so the kiosk opens
    // on black and fades in rather than flashing the day canvas. Not for
    // pictures, benches or a window. Takes no input.
    Rectangle {
        anchors.fill: parent
        z: 100
        color: "black"
        visible: opacity > 0
        opacity: startWindowed || startScreen !== "" || startBench ? 0 : 1
        SequentialAnimation on opacity {
            running: !startWindowed && startScreen === "" && !startBench
            PauseAnimation { duration: 200 }
            NumberAnimation { to: 0; duration: 700; easing.type: Easing.InOutQuad }
        }
    }

    // An update is installing (install-pi.sh, through System): the whole
    // screen says so, above everything, until the installer is done. The app
    // restarts partway; the new one opens on this. Takes every touch.
    Rectangle {
        id: updateScreen
        objectName: "updateScreen"
        readonly property bool demo: startScreen === "update"
        readonly property int percent: demo ? 40 : System.updatePercent
        readonly property string stage: demo ? qsTr("Building the display") : System.updateStage
        anchors.fill: parent
        z: 200
        visible: demo || System.updating
        color: Theme.background
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.7, 1100)
            spacing: 28
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Updating… %1%").arg(updateScreen.percent)
                color: Theme.text
                font.pixelSize: Theme.fontHuge
                font.weight: Font.DemiBold
            }
            Rectangle {
                width: parent.width
                height: 20
                radius: height / 2
                color: Theme.sunken
                Rectangle {
                    width: Math.max(parent.height, parent.width * updateScreen.percent / 100)
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: text !== ""
                text: updateScreen.stage
                color: Theme.text
                font.pixelSize: Theme.fontLg
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("McFly will be back in a few minutes. Leave it on.")
                color: Theme.textMuted
                font.pixelSize: Theme.fontMd
            }
        }
    }

    // Offline: at the foot of the rail or, with a bar, in the top right corner,
    // clear of a page's title.
    Rectangle {
        x: window.navBar ? window.width - width - 8 : Math.round((Theme.navWidth - width) / 2)
        y: window.navBar ? 6 : window.height - height - 12
        visible: Store.mode === "live" && !Store.online && !window.covered && !window.awayFocus
        color: Theme.warning
        radius: height / 2
        width: offlineLabel.implicitWidth + 24
        height: offlineLabel.implicitHeight + 10
        Label {
            id: offlineLabel
            anchors.centerIn: parent
            text: qsTr("Offline")
            color: "#1D1E22"
            font.pixelSize: Theme.fontXs
            font.weight: Font.DemiBold
        }
    }
}
