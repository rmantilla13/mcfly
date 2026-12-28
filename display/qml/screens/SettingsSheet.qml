import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Display settings, from Settings on More, in tabs:
//   Screen   Home's layout, dark mode, the screen saver and what is behind it
//   Voice    the wake word, McFly's voice, who answers, the speakers and mic
//   Wi-Fi    on or off, the network and address, joining another
//   Account  agents, calendars, memory, re-pairing
//   System   sleep, restart and reboot, about this display
//   Admin    switches for working on McFly
// A tab is groups of rows, each with its value. A setting with more than two
// choices opens a page of its own inside the sheet (`page`), and a choice
// applies at once. The setup screen opens the sheet on Wi-Fi; until the
// display is paired the re-pairing row and the codes to scan stay hidden.
Popup {
    id: sheet
    modal: true
    // While the Wi-Fi password keyboard is up, the sheet fits in the room
    // above it. (Settable so a test can stand in for the keyboard.)
    property real keyboardHeight: Qt.inputMethod.visible ? Qt.inputMethod.keyboardRectangle.height : 0
    // The small tiers give it the whole window. Any lower, and the first letter
    // of the page's title shows at the sheet's round corner.
    readonly property int edge: Theme.paned ? 28 : 0
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: edge
    width: Math.min(parent ? parent.width - 2 * edge : 960, !Theme.paned ? 10000 : Theme.wide ? 1200 : 960)
    height: (parent ? parent.height : 800) - keyboardHeight - 2 * edge
    Behavior on height { enabled: sheet.opened; NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    padding: Theme.mini ? 16 : Theme.tall ? 24 : Theme.compact ? 28 : 36
    topPadding: Theme.compact && Theme.paned ? 24 : padding
    bottomPadding: Theme.mini ? 0 : 12   // the rows scroll out at the edge
    closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

    property string tab: "screen"         // one of `tabs`
    readonly property var tabs: [{ id: "screen", label: qsTr("Screen"), icon: "frame" },
                                 { id: "voice", label: qsTr("Voice"), icon: "mic" },
                                 { id: "wifi", label: qsTr("Wi-Fi"), icon: "wifi" },
                                 { id: "account", label: qsTr("Account"), icon: "link" },
                                 { id: "system", label: qsTr("System"), icon: "power" },
                                 { id: "admin", label: qsTr("Admin"), icon: "chart" }]
    // The page open over the tab (a key of pageLoader's map), "" for none.
    property string page: ""
    readonly property Item currentPage: page !== "" ? pageLoader.item : tabLoader.item
    readonly property bool typing: keyboardHeight > 0
    readonly property bool paired: Store.mode !== "pairing"

    // Where the tab was scrolled to, for the way back.
    property real tabY: 0
    function openPage(id) {
        if (page === "")
            tabY = body.contentY
        page = id
    }
    function back() {
        joinSsid = ""
        page = ({ addAgent: "agents", addCalendar: "calendars", addMemory: "memory" })[page] || ""
    }
    onPageChanged: {
        if (page !== "join")
            joinSsid = ""
        body.contentY = page === "" ? tabY : 0
        settle.restart()
    }
    onTabChanged: {
        tabY = 0
        page = ""
        body.contentY = 0
        settle.restart()
        if (tab === "wifi")
            whenFree("scan", () => System.scanWifi())
    }
    // Opens on a tab (an id in `tabs`; Screen for any other).
    function openTab(id) {
        tab = tabs.some(t => t.id === id) ? id : "screen"
        open()
    }
    function openWifi() { openTab("wifi") }
    function openAdmin() { openTab("admin") }
    onOpened: System.refresh()
    onClosed: {
        page = ""
        tab = "screen"
        Qt.inputMethod.hide()
    }

    // The network whose password is being asked for: its page is open for as
    // long as there is one. Once there isn't (back, joined, another tab) the
    // keyboard goes, and with it the room it took.
    property string joinSsid: ""
    onJoinSsidChanged: {
        if (joinSsid !== "") {
            openPage("join")
        } else {
            if (page === "join")
                page = ""
            toldAbout = ""
            Qt.inputMethod.hide()
        }
    }
    function join(ssid, password, saved) {
        whenFree("join " + ssid, () => System.connectWifi(ssid, password, saved))
    }

    // The system does one thing at a time and drops what it is asked in the
    // meantime, and looking for networks can take half a minute: a tap waits
    // here for its turn. `asked` is what the last one was for, until it is done.
    property var waiting: []
    property string asked: ""
    // What the system's last message is about. The message is shown where that
    // was asked, unless it only says that it worked: the rows show that.
    property string toldAbout: ""
    readonly property bool wentWell: toldAbout === "wifi on" ? System.wifiEnabled : toldAbout === "wifi off" ? !System.wifiEnabled
                                     : toldAbout === "reboot" ? System.busy : toldAbout === "join " + System.wifiSsid
    function whenFree(what, action) {
        asked = what
        waiting = waiting.filter(w => w.what !== what).concat([{ what: what, action: action }])
        next()
    }
    function next() {
        if (System.busy)
            return
        if (waiting.length === 0) {
            asked = ""
            return
        }
        const first = waiting[0]
        waiting = waiting.slice(1)
        first.action()
        Qt.callLater(next)
    }
    Connections {
        target: System
        function onBusyChanged() { Qt.callLater(sheet.next) }
        function onMessageChanged() { sheet.toldAbout = sheet.asked }
        function onWifiChanged() {
            if (sheet.joinSsid !== "" && System.wifiSsid === sheet.joinSsid)
                sheet.joinSsid = ""
        }
        function onPasswordNeeded(ssid) {
            if (sheet.tab === "wifi")
                sheet.joinSsid = ssid
        }
    }

    // Like every dialog and sheet, it closes when the display goes idle.
    Connections {
        target: Device
        function onIdleChanged() {
            if (Device.idle)
                sheet.close()
        }
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.smooth }
            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Theme.smooth; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Theme.smooth } }

    background: Rectangle {
        radius: Theme.paned ? 32 : 0
        color: Theme.surface
        // A row's handler lets a press through, and a modal popup doesn't stop
        // it: without this the page behind takes the tap too.
        TapHandler { gesturePolicy: TapHandler.WithinBounds }
    }
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.35) }

    // ---- The choices: a row shows the name of the one in use, its page all.
    readonly property var homes: [{ id: "today", label: qsTr("Today") },
                                  { id: "bento", label: qsTr("Bento") },
                                  { id: "assistant", label: qsTr("Assistant") }]
    readonly property var savers: [{ id: "ambient", label: qsTr("Ambient") },
                                   { id: "headlines", label: qsTr("Headlines") },
                                   { id: "clock", label: qsTr("Clock") },
                                   { id: "poster", label: qsTr("Poster") },
                                   { id: "split", label: qsTr("Split") },
                                   { id: "dayline", label: qsTr("Day line") },
                                   { id: "bento", label: qsTr("Bento") },
                                   { id: "dial", label: qsTr("Dial") },
                                   { id: "ticker", label: qsTr("Ticker") }]
    readonly property var backdrops: [{ id: "mesh", label: qsTr("Mesh") },
                                      { id: "arc", label: qsTr("Arc") },
                                      { id: "ribbons", label: qsTr("Ribbons") },
                                      { id: "dawn", label: qsTr("Dawn") },
                                      { id: "silk", label: qsTr("Silk") },
                                      { id: "pillars", label: qsTr("Pillars") }]
    // What falls over the backdrop: by the season where the display is
    // (DisplayController::weatherFor), or one all year.
    readonly property var weathers: [{ id: "off", label: qsTr("Off") }, { id: "season", label: qsTr("By the season") },
                                     { id: "snow", label: qsTr("Snow") }, { id: "petals", label: qsTr("Petals") },
                                     { id: "fireflies", label: qsTr("Fireflies") }, { id: "leaves", label: qsTr("Leaves") }]
    readonly property var voices: [{ id: "af_heart", label: qsTr("Heart"), detail: qsTr("A woman's voice") },
                                   { id: "af_bella", label: qsTr("Bella"), detail: qsTr("A woman's voice") },
                                   { id: "am_michael", label: qsTr("Michael"), detail: qsTr("A man's voice") },
                                   { id: "am_fenrir", label: qsTr("Fenrir"), detail: qsTr("A man's voice") }]
    readonly property string accountAnswers: Store.assistantProvider === "grok" ? "Grok" : "Claude"
    readonly property var answerers: [{ id: "", label: qsTr("Your account's choice"), detail: qsTr("%1 at the moment").arg(accountAnswers) },
                                      { id: "claude", label: "Claude", detail: qsTr("Always, on this display") },
                                      { id: "grok", label: "Grok", detail: qsTr("Always, on this display") }]
    // In seconds; 0 is never. The console can set one that isn't in the list:
    // it is listed too while it is the one in use.
    readonly property var offChoices: [0, 300, 600, 900, 1800, 3600, 7200, 14400]
    readonly property int offExtra: offChoices.includes(Device.offAfterSec) ? -1 : Device.offAfterSec
    readonly property var offTimes: offChoices.concat(offExtra < 0 ? [] : [offExtra]).sort((a, b) => a - b).map(
                                        sec => ({ id: sec, label: durationLabel(sec), detail: sec === 0 ? qsTr("The screen saver stays on") : "" }))

    function nameOf(options, id) { return (options.find(o => o.id === id) || { label: "" }).label }
    function durationLabel(sec) {
        if (sec <= 0)
            return qsTr("Never")
        if (sec < 3600)
            return qsTr("%1 minutes").arg(Math.round(sec / 60))
        const hours = Math.round(sec / 360) / 10
        return hours === 1 ? qsTr("1 hour") : qsTr("%1 hours").arg(hours)
    }
    function clockLabel(minuteOfDay) {
        return Qt.formatTime(new Date(2000, 0, 1, Math.floor(minuteOfDay / 60), minuteOfDay % 60), "h:mm ap")
    }

    // ---- The parts a page is made of.

    // A page: groups under one another. One opened from a row has a title.
    component SheetPage: ColumnLayout {
        property string title: ""
        property string subtitle: ""
        spacing: Theme.spacing
    }

    // Rows in one block, with a quiet line over it.
    component Group: ColumnLayout {
        id: group
        property string label: ""
        default property alias rows: rows.data
        Layout.fillWidth: true
        spacing: Theme.mini ? 6 : 8
        SectionLabel { visible: text.length > 0; Layout.fillWidth: true; text: group.label }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: rows.implicitHeight
            radius: 24
            color: Theme.surfaceAlt
            Column { id: rows; width: parent.width }
        }
    }

    // One setting: its name, a line where it needs one, its value or a control.
    // Lower than a list's row on a page: there are more of them to look down.
    component SettingRow: ListRow {
        id: setting
        width: parent ? parent.width : 0
        height: detail.length > 0 || implicitHeight > Theme.rowHeight ? implicitHeight
                : Math.max(Theme.touchTarget, Theme.rowHeight - 16)
        detailLines: 3
        valueColor: Theme.textMuted
        last: !parent || y + height >= parent.height - 0.5
        pressedColor: Theme.sunken
    }

    // A setting that is on or off. The whole row flips it.
    component SwitchRow: SettingRow {
        id: switchRow
        property bool on: false
        signal flipped(bool on)
        onClicked: flipped(!on)
        Toggle { checked: switchRow.on; onToggled: on => switchRow.flipped(on) }
    }

    // A status: read, not tapped.
    component FactRow: SettingRow { enabled: false }

    component Words: Label {
        Layout.fillWidth: true
        Layout.maximumWidth: Theme.readWidth
        color: Theme.text
        font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
        lineHeight: 1.3
        wrapMode: Text.WordWrap
    }

    // What the system said went wrong with something asked for on this page.
    component Trouble: Words {
        property var about    // matches the names whenFree() was given
        visible: System.message.length > 0 && about.test(sheet.toldAbout) && !sheet.wentWell
        text: System.message
        color: Theme.danger
    }

    // A setting's choices, a check on the one in use. A tap applies it.
    component PickPage: SheetPage {
        id: pick
        property var options: []
        property var current
        signal picked(var id)
        Group {
            Repeater {
                model: pick.options
                delegate: SettingRow {
                    required property var modelData
                    readonly property bool inUse: pick.current === modelData.id
                    objectName: "choice-" + modelData.id
                    title: modelData.label
                    detail: modelData.detail || ""
                    onClicked: pick.picked(modelData.id)
                    Icon { visible: parent.parent !== null; opacity: inUse ? 1 : 0; name: "check"; size: Theme.mini ? 24 : 30; strokeWidth: 2.5; color: Theme.accent }
                }
            }
        }
    }

    // The same for a look: pictures of each, to pick by eye. They are drawn by the
    // display itself from the demo data (scripts/previews.sh), light and dark.
    component LookPage: SheetPage {
        id: looks
        property string kind: ""
        property var options: []
        property var current
        signal picked(var id)
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: Theme.mini ? 0 : 8
            rowSpacing: Theme.mini ? 8 : 14
            Repeater {
                model: looks.options
                delegate: Item {
                    id: look
                    required property var modelData
                    readonly property bool inUse: looks.current === modelData.id
                    // "By the season" is all four.
                    readonly property var pictures: modelData.id === "season" ? ["snow", "petals", "fireflies", "leaves"] : [modelData.id]
                    objectName: "choice-" + modelData.id
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    implicitHeight: name.y + name.height
                    scale: tap.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.quick } }
                    Grid {
                        id: shot
                        x: 6 // room for the rounding and the ring
                        y: 6
                        width: parent.width - 12
                        height: Math.round(width * 10 / 16)
                        columns: look.pictures.length > 1 ? 2 : 1
                        Repeater {
                            model: look.pictures
                            delegate: Image {
                                required property string modelData
                                objectName: "picture"
                                width: shot.width / shot.columns
                                height: shot.height / shot.columns
                                source: "qrc:/McFly/resources/previews/%1-%2-%3.jpg".arg(looks.kind).arg(modelData).arg(Theme.dark ? "dark" : "light")
                                asynchronous: true
                            }
                        }
                    }
                    // Rounds the picture's corners in the sheet's own colour, without a layer each.
                    Rectangle {
                        anchors.fill: shot
                        anchors.margins: -border.width
                        color: "transparent"
                        radius: 12 + border.width
                        border.width: 6
                        border.color: Theme.surface
                    }
                    Rectangle {
                        anchors.fill: shot
                        anchors.margins: look.inUse ? -4 : 0
                        color: "transparent"
                        radius: look.inUse ? 16 : 12
                        border.width: look.inUse ? 3 : 1
                        border.color: look.inUse ? Theme.accent : Theme.divider
                    }
                    Label {
                        id: name
                        anchors.top: shot.bottom
                        anchors.topMargin: Theme.mini ? 6 : 10
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: look.modelData.label
                        color: look.inUse ? Theme.accent : Theme.text
                        font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                    TapHandler { id: tap; onTapped: looks.picked(look.modelData.id) }
                }
            }
        }
    }

    // A time of day, moved half an hour at a time.
    component TimePage: SheetPage {
        id: timePage
        property int minutes: 0
        signal moved(int minutes)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Theme.mini ? 112 : 176
            radius: 24
            color: Theme.surfaceAlt
            RowLayout {
                anchors.centerIn: parent
                spacing: Theme.mini ? 20 : 40
                IconButton {
                    objectName: "earlier"
                    implicitWidth: Theme.mini ? 64 : 80; implicitHeight: implicitWidth
                    icon: "minus"; iconSize: 30; fill: Theme.surface
                    onClicked: timePage.moved(timePage.minutes - 30)
                }
                Label {
                    Layout.preferredWidth: widest.advanceWidth + 8
                    horizontalAlignment: Text.AlignHCenter
                    text: sheet.clockLabel(timePage.minutes)
                    color: Theme.text
                    font.pixelSize: Theme.fontXl
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    TextMetrics { id: widest; font.pixelSize: Theme.fontXl; font.weight: Font.DemiBold; text: "00:00 pm" }
                }
                IconButton {
                    objectName: "later"
                    implicitWidth: Theme.mini ? 64 : 80; implicitHeight: implicitWidth
                    icon: "plus"; iconSize: 30; fill: Theme.surface
                    onClicked: timePage.moved(timePage.minutes + 30)
                }
            }
        }
    }

    // The second step before something that can't be taken back.
    component ConfirmPage: SheetPage {
        id: confirm
        property string text: ""
        property string action: ""    // "" where it can't be done: the words say why
        signal confirmed()
        Words { text: confirm.text }
        RowLayout {
            visible: confirm.action.length > 0
            spacing: 16
            PillButton { text: qsTr("Cancel"); fill: Theme.surfaceAlt; ink: Theme.text; onClicked: sheet.back() }
            PillButton { objectName: "confirm"; text: confirm.action; fill: Theme.danger; ink: Theme.surface; onClicked: confirm.confirmed() }
        }
    }

    // The code that opens the page on mcfly.bot where something is set up.
    component CodePanel: QrPanel {
        Layout.fillWidth: true
        radius: 24
        color: Theme.surfaceAlt
        title: qsTr("Scan it with your phone")
        domain: url.replace(/^https?:\/\//, "")
        codeSize: Theme.mini ? 148 : Theme.tall ? 200 : 240
    }

    contentItem: ColumnLayout {
        spacing: Theme.mini ? 8 : Theme.compact ? 12 : 16

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.mini ? 12 : 20
            IconButton { objectName: "settingsBack"; visible: sheet.page !== ""; icon: "left"; fill: Theme.surfaceAlt; onClicked: sheet.back() }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label {
                    objectName: "settingsTitle"
                    Layout.fillWidth: true
                    text: sheet.page !== "" && sheet.currentPage ? sheet.currentPage.title : qsTr("Settings")
                    color: Theme.text
                    font.pixelSize: Theme.fontLg
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }
                Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: sheet.page !== "" && sheet.currentPage ? sheet.currentPage.subtitle : ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.WordWrap
                }
            }
            IconButton { icon: "close"; fill: Theme.surfaceAlt; onClicked: sheet.close() }
        }

        TabStrip {
            objectName: "settingsTabs"
            visible: sheet.page === "" && !sheet.typing
            Layout.fillWidth: true
            model: sheet.tabs
            current: sheet.tab
            onPicked: id => sheet.tab = id
        }

        // The tab's rows, and over them the page opened from one. The tab
        // stays as it was under the page, so the way back finds its place.
        FocusFlickable {
            id: body
            objectName: "settingsBody"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Theme.mini ? 0 : sheet.page === "" ? 4 : 8
            contentHeight: sheet.currentPage ? sheet.currentPage.implicitHeight : 0

            Item {
                id: pages
                width: body.width
                height: body.contentHeight
                NumberAnimation on opacity { id: settle; from: 0; to: 1; duration: Theme.smooth; running: false }
                Loader {
                    id: tabLoader
                    width: parent.width
                    visible: sheet.page === ""
                    active: sheet.visible
                    sourceComponent: ({ screen: screenTab, voice: voiceTab, wifi: wifiTab, account: accountTab,
                                        system: systemTab, admin: adminTab })[sheet.tab]
                }
                Loader {
                    id: pageLoader
                    width: parent.width
                    active: sheet.visible && sheet.page !== ""
                    sourceComponent: ({ home: homePage, saver: saverPage, backdrop: backdropPage, weather: weatherPage,
                                        wakeword: wakewordPage, voice: voicePage, answers: answersPage, join: joinPage,
                                        agents: agentsPage, addAgent: addAgentPage, calendars: calendarsPage,
                                        addCalendar: addCalendarPage, memory: memoryPage, addMemory: addMemoryPage,
                                        repair: repairPage, off: offPage, bedtime: bedtimePage, wake: wakePage,
                                        restart: restartPage, reboot: rebootPage })[sheet.page] || null
                }
            }
        }
    }

    // ---- Screen
    Component {
        id: screenTab
        SheetPage {
            Group {
                label: qsTr("Display")
                SettingRow { objectName: "row-home"; title: qsTr("Home screen"); value: sheet.nameOf(sheet.homes, Device.homeLayout); chevron: true; onClicked: sheet.openPage("home") }
                SwitchRow { objectName: "row-dark"; title: qsTr("Dark mode"); on: Device.darkMode; onFlipped: on => Device.darkMode = on }
                SwitchRow { title: qsTr("Animated tiles and glows"); on: Device.animatedTiles; onFlipped: on => Device.animatedTiles = on }
            }
            Group {
                label: qsTr("When nobody is using it")
                SettingRow { objectName: "row-saver"; title: qsTr("Screen saver"); value: sheet.nameOf(sheet.savers, Device.screensaver); chevron: true; onClicked: sheet.openPage("saver") }
                SettingRow { objectName: "row-backdrop"; title: qsTr("Backdrop"); value: sheet.nameOf(sheet.backdrops, Device.backdrop); chevron: true; onClicked: sheet.openPage("backdrop") }
                SettingRow { objectName: "row-weather"; title: qsTr("Weather over it"); value: sheet.nameOf(sheet.weathers, Device.weather); chevron: true; onClicked: sheet.openPage("weather") }
            }
        }
    }
    Component { id: homePage; LookPage { kind: "home"; title: qsTr("Home screen"); options: sheet.homes; current: Device.homeLayout; onPicked: id => Device.homeLayout = id } }
    Component { id: saverPage; LookPage { kind: "saver"; title: qsTr("Screen saver"); options: sheet.savers; current: Device.screensaver; onPicked: id => Device.screensaver = id } }
    Component {
        id: backdropPage
        LookPage { kind: "backdrop"; title: qsTr("Backdrop"); subtitle: qsTr("Behind most screen savers and the assistant"); options: sheet.backdrops; current: Device.backdrop; onPicked: id => Device.backdrop = id }
    }
    Component {
        id: weatherPage
        LookPage {
            kind: "weather"
            title: qsTr("Weather")
            subtitle: Device.weather === "season" ? qsTr("The season here now: %1").arg(sheet.nameOf(sheet.weathers, Device.weatherKind))
                                                  : qsTr("Falls over the backdrop")
            options: sheet.weathers; current: Device.weather; onPicked: id => Device.weather = id
        }
    }

    // ---- Voice
    Component {
        id: voiceTab
        SheetPage {
            Group {
                label: qsTr("Wake word")
                FactRow { visible: !Voice.available; title: qsTr("Listen for the wake word"); detail: qsTr("Needs the voice service, which isn't running") }
                SwitchRow {
                    visible: Voice.available
                    title: qsTr("Listen for the wake word")
                    detail: Voice.micName ? qsTr("Ask a quick question, hands-free") : qsTr("It can't hear you yet: there is no microphone")
                    on: Voice.wakewordEnabled
                    onFlipped: on => Voice.setWakewordEnabled(on)
                }
                SettingRow { objectName: "row-wakeword"; visible: Voice.available; title: qsTr("What to say"); value: Voice.wakewordLabel; chevron: true; onClicked: sheet.openPage("wakeword") }
            }
            Group {
                label: qsTr("Answers")
                SwitchRow { title: qsTr("Spoken replies"); detail: qsTr("Answer out loud when asked by voice"); on: Voice.speakReplies; onFlipped: on => Voice.speakReplies = on }
                // Only with spoken replies: the mic opens once an answer has been read out.
                SwitchRow { visible: Voice.speakReplies; title: qsTr("Follow-up questions"); detail: qsTr("Keep listening after an answer, no wake word needed"); on: Voice.followUp; onFlipped: on => Voice.followUp = on }
                // When the service speaks with Kokoro, the voices McFly has everywhere.
                SettingRow { visible: Voice.available && Voice.voiceId.length > 0; title: qsTr("McFly's voice"); value: sheet.nameOf(sheet.voices, Voice.voiceId) || Voice.voiceId; chevron: true; onClicked: sheet.openPage("voice") }
                SettingRow { objectName: "row-answers"; title: qsTr("Answers from"); value: sheet.nameOf(sheet.answerers, AI.provider); chevron: true; onClicked: sheet.openPage("answers") }
            }
            Group {
                visible: System.volumeAvailable
                label: qsTr("Speakers")
                SwitchRow {
                    title: qsTr("Screen speakers")
                    detail: System.muted ? qsTr("Off, which stops the hiss from the screen") : qsTr("The screen's own buttons change the volume too")
                    on: !System.muted
                    onFlipped: on => sheet.whenFree("speakers", () => System.setMuted(!on))
                }
                SettingRow {
                    objectName: "row-volume"
                    visible: !System.muted
                    pressedColor: Theme.surfaceAlt // the block's own: the slider takes the touch
                    title: qsTr("Volume")
                    detail: qsTr("Lower it if you hear a hiss")
                    value: Math.round(volume.value) + "%"
                    Slider {
                        id: volume
                        from: 0
                        to: 100
                        stepSize: 1
                        value: System.volume < 0 ? 0 : System.volume
                        implicitWidth: Theme.mini ? 260 : Theme.tall ? 240 : 360
                        implicitHeight: Theme.touchTarget
                        onPressedChanged: {
                            const to = Math.round(value)
                            if (!pressed)
                                sheet.whenFree("volume", () => System.setVolume(to))
                        }
                        background: Rectangle {
                            x: volume.leftPadding
                            y: volume.topPadding + volume.availableHeight / 2 - 5
                            width: volume.availableWidth
                            height: 10
                            radius: 5
                            color: Theme.divider
                            Rectangle {
                                width: volume.handle.x + volume.handle.width / 2
                                height: parent.height
                                radius: 5
                                color: Theme.accent
                            }
                        }
                        handle: Rectangle {
                            x: volume.leftPadding + volume.visualPosition * (volume.availableWidth - width)
                            y: volume.topPadding + volume.availableHeight / 2 - height / 2
                            width: 36
                            height: 36
                            radius: 18
                            color: "white"
                            border.color: Theme.divider
                        }
                    }
                }
            }
            Trouble { about: /^(volume|speakers)$/ }
            Group {
                label: qsTr("Status")
                FactRow { title: qsTr("Voice service"); value: Voice.available ? qsTr("Connected") : qsTr("Not running") }
                FactRow {
                    visible: Voice.available
                    title: qsTr("Microphone")
                    detail: Voice.micName ? "" : qsTr("Plug in a USB one. It is picked up within 10 seconds.")
                    value: Voice.micName || qsTr("Not found")
                    valueColor: Voice.micName ? Theme.textMuted : Theme.danger
                }
            }
        }
    }
    Component { id: wakewordPage; PickPage { title: qsTr("What to say"); options: Voice.wakewords; current: Voice.wakewordModel; onPicked: id => Voice.setVoiceOptions("", 0, id) } }
    Component {
        id: voicePage
        PickPage { title: qsTr("McFly's voice"); subtitle: qsTr("Your phone and the web use it too"); options: sheet.voices; current: Voice.voiceId; onPicked: id => Voice.setVoiceOptions(id, 0, "") }
    }
    Component { id: answersPage; PickPage { title: qsTr("Answers from"); options: sheet.answerers; current: AI.provider; onPicked: id => AI.provider = id } }

    // ---- Wi-Fi
    component NetworkRow: SettingRow {
        property int strength: -1
        value: strength >= 0 ? strength + "%" : ""
        Icon { visible: strength >= 0; name: "wifi"; size: Theme.mini ? 20 : 24; color: Theme.textMuted }
    }
    Component {
        id: wifiTab
        SheetPage {
            readonly property var others: System.networks.filter(n => !n.inUse)
            Group {
                FactRow { visible: !System.wifiAvailable; title: qsTr("Wi-Fi"); detail: qsTr("It is set on the Pi. Run the display install again, then open this tab.") }
                SwitchRow {
                    visible: System.wifiAvailable
                    title: qsTr("Wi-Fi")
                    detail: sheet.asked === "wifi on" ? qsTr("Turning on") : sheet.asked === "wifi off" ? qsTr("Turning off")
                          : System.wifiEnabled ? "" : qsTr("Turn it on to look for networks")
                    on: System.wifiEnabled
                    onFlipped: on => sheet.whenFree(on ? "wifi on" : "wifi off", () => System.setWifiEnabled(on))
                }
                NetworkRow {
                    enabled: false
                    visible: System.wifiAvailable && System.wifiEnabled
                    title: System.wifiSsid || qsTr("Not on a network")
                    detail: System.wifiSsid ? qsTr("Connected") : ""
                    strength: System.wifiSsid ? System.wifiSignal : -1
                }
                FactRow { title: qsTr("Address"); value: System.ipAddress || qsTr("None") }
            }
            Trouble { about: /^(wifi|join|scan)/ }
            ColumnLayout {
                visible: System.wifiAvailable && System.wifiEnabled
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    SectionLabel { Layout.fillWidth: true; text: System.busy ? qsTr("Looking for other networks") : qsTr("Other networks") }
                    IconButton { icon: "refresh"; fill: Theme.surfaceAlt; onClicked: sheet.whenFree("scan", () => System.scanWifi()) }
                }
                Group {
                    Layout.topMargin: 10
                    visible: others.length > 0 || !System.busy
                    FactRow { visible: others.length === 0; title: qsTr("No others found"); titleWeight: Font.Normal }
                    Repeater {
                        model: others
                        delegate: NetworkRow {
                            required property var modelData
                            title: modelData.ssid
                            detail: sheet.asked === "join " + modelData.ssid ? qsTr("Joining")
                                  : !modelData.secure ? qsTr("Open") : modelData.saved ? qsTr("Saved") : qsTr("Needs a password")
                            strength: modelData.signal
                            onClicked: {
                                if (modelData.secure && !modelData.saved)
                                    sheet.joinSsid = modelData.ssid
                                else
                                    sheet.join(modelData.ssid, "", modelData.saved)
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: joinPage
        SheetPage {
            title: qsTr("Join %1").arg(sheet.joinSsid)
            readonly property bool joining: sheet.asked === "join " + sheet.joinSsid
            property bool blank: false
            function submit() {
                blank = wifiPassword.text.length === 0
                if (!blank && !joining)
                    sheet.join(sheet.joinSsid, wifiPassword.text, false)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.touchTarget
                    radius: height / 2
                    color: Theme.surfaceAlt
                    border.color: wifiPassword.activeFocus ? Theme.accent : Theme.divider
                    border.width: wifiPassword.activeFocus ? 2 : 1
                    TextField {
                        id: wifiPassword
                        objectName: "wifiPassword"
                        anchors.fill: parent
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        placeholderText: qsTr("Password, 8 characters or more")
                        font.pixelSize: Theme.fontSm
                        color: Theme.text
                        placeholderTextColor: Theme.textMuted
                        background: null
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        onAccepted: submit()
                        onTextEdited: blank = false
                        Component.onCompleted: forceActiveFocus()
                    }
                }
                PillButton { objectName: "joinButton"; text: joining ? qsTr("Joining") : qsTr("Join"); onClicked: submit() }
            }
            Words {
                visible: text.length > 0
                text: blank ? qsTr("Type the password first.") : sheet.toldAbout === "join " + sheet.joinSsid ? System.message : ""
                color: Theme.danger
            }
        }
    }

    // ---- Account
    Component {
        id: accountTab
        SheetPage {
            readonly property int agentCount: Store.agents.filter(a => a.active).length
            Group {
                label: qsTr("What McFly reads")
                SettingRow { objectName: "row-agents"; title: qsTr("Agents"); value: agentCount > 0 ? agentCount : qsTr("None yet"); chevron: true; onClicked: sheet.openPage("agents") }
                SettingRow {
                    objectName: "row-calendars"
                    title: qsTr("Calendars")
                    detail: Store.calendarTrouble
                    detailColor: Theme.danger
                    value: Store.calendarSources.length > 0 ? Store.calendarSources.length : qsTr("None yet")
                    chevron: true
                    onClicked: sheet.openPage("calendars")
                }
                SettingRow { objectName: "row-memory"; title: qsTr("What McFly knows about you"); value: Store.memories.length === 0 ? qsTr("Nothing yet") : Store.memories.length === 1 ? qsTr("1 note") : qsTr("%1 notes").arg(Store.memories.length); chevron: true; onClicked: sheet.openPage("memory") }
            }
            Group {
                visible: sheet.paired
                label: qsTr("This display")
                SettingRow { objectName: "row-repair"; title: qsTr("Re-pair this display"); detail: qsTr("For another account, or after a reset"); chevron: true; onClicked: sheet.openPage("repair") }
            }
        }
    }
    // Who feeds this screen, how recently, and what each may read. Adding or
    // changing one happens on the web.
    Component {
        id: agentsPage
        SheetPage {
            readonly property var agents: Store.agents.filter(a => a.active)
            title: qsTr("Agents")
            subtitle: agents.length > 0 ? qsTr("The time is when each last sent something") : ""
            Words {
                visible: agents.length === 0
                text: sheet.paired ? qsTr("No agents yet. They send the briefs, news and projects you see here.")
                                   : qsTr("Once this display is paired, agents are added on mcfly.bot/agents.")
            }
            Group {
                visible: sheet.paired && agents.length > 0
                SettingRow { title: qsTr("Add or change an agent"); chevron: true; onClicked: sheet.openPage("addAgent") }
            }
            AgentCode { visible: sheet.paired && agents.length === 0 }
            Group {
                visible: agents.length > 0
                Repeater {
                    model: agents
                    delegate: FactRow {
                        required property var modelData
                        title: modelData.name
                        detail: (modelData.scopeLabels || []).map((s, i) => i > 0 ? s.charAt(0).toLowerCase() + s.slice(1) : s).join(", ")
                        value: modelData.seenLabel
                        leading: Rectangle {
                            width: Theme.mini ? 36 : 44; height: width; radius: width / 2
                            color: modelData.color
                            Label { anchors.centerIn: parent; text: modelData.initial; color: "white"; font.pixelSize: Theme.fontSm; font.weight: Font.DemiBold }
                        }
                        // Green: something came in the last few hours.
                        Rectangle { width: 12; height: 12; radius: 6; color: modelData.seenRecently ? Theme.success : Theme.divider }
                    }
                }
            }
        }
    }
    component AgentCode: CodePanel { url: "https://mcfly.bot/agents"; caption: qsTr("Pick what the agent is for, and it gives you the prompt to paste.") }
    Component { id: addAgentPage; SheetPage { title: qsTr("Add or change an agent"); AgentCode {} } }

    // The subscriptions McFly reads every 15 minutes.
    Component {
        id: calendarsPage
        SheetPage {
            title: qsTr("Calendars")
            subtitle: Store.calendarSources.length > 0 ? qsTr("The time is when each was last read") : ""
            Words { visible: Store.calendarSources.length === 0; text: qsTr("No calendars yet. Add Google, iCloud or Outlook on mcfly.bot/calendars.") }
            Group {
                visible: sheet.paired && Store.calendarSources.length > 0
                SettingRow { title: qsTr("Add a calendar"); chevron: true; onClicked: sheet.openPage("addCalendar") }
            }
            CalendarCode { visible: sheet.paired && Store.calendarSources.length === 0 }
            Group {
                visible: Store.calendarSources.length > 0
                Repeater {
                    model: Store.calendarSources
                    delegate: FactRow {
                        required property var modelData
                        readonly property bool broken: modelData.enabled && !!modelData.error
                        title: modelData.name
                        detail: !modelData.enabled ? qsTr("Paused") : broken ? qsTr("Didn't sync: %1").arg(modelData.error)
                              : modelData.eventCount === 1 ? qsTr("1 event") : qsTr("%1 events").arg(modelData.eventCount)
                        detailLines: 99
                        detailColor: broken ? Theme.danger : Theme.textMuted
                        value: modelData.syncedLabel
                        leading: Rectangle { width: 16; height: 16; radius: 8; color: modelData.color }
                    }
                }
            }
        }
    }
    component CalendarCode: CodePanel { url: "https://mcfly.bot/calendars"; caption: qsTr("Paste your calendar's iCal link on your phone. The link stays on the server.") }
    Component { id: addCalendarPage; SheetPage { title: qsTr("Add a calendar"); CalendarCode {} } }

    // The notes the assistant, and the agents allowed to, read.
    Component {
        id: memoryPage
        SheetPage {
            title: qsTr("What McFly knows about you")
            subtitle: Store.memories.length > 0 ? qsTr("The assistant reads these, and agents you allow") : ""
            Words { visible: Store.memories.length === 0; text: qsTr("Nothing yet. Add where you live, what you follow and how you like your briefs.") }
            Group {
                visible: sheet.paired && Store.memories.length > 0
                SettingRow { title: qsTr("Add a note"); chevron: true; onClicked: sheet.openPage("addMemory") }
            }
            MemoryCode { visible: sheet.paired && Store.memories.length === 0 }
            Group {
                visible: Store.memories.length > 0
                Repeater {
                    model: Store.memories
                    delegate: FactRow {
                        required property var modelData
                        title: modelData.text
                        titleWeight: Font.Normal
                        Icon { visible: modelData.pinned; name: "star"; size: 24; color: Theme.accent }
                    }
                }
            }
        }
    }
    component MemoryCode: CodePanel { url: "https://mcfly.bot/memory"; caption: qsTr("Write notes on your phone. The assistant reads them, and agents you allow.") }
    Component { id: addMemoryPage; SheetPage { title: qsTr("Add a note"); MemoryCode {} } }
    Component {
        id: repairPage
        ConfirmPage {
            title: qsTr("Re-pair this display")
            text: Store.mode === "live" ? qsTr("It forgets your account and shows a new code to enter from your phone or mcfly.bot.")
                                        : qsTr("This is the demo, with sample data. There is no account to pair again.")
            action: Store.mode === "live" ? qsTr("Re-pair") : ""
            onConfirmed: { sheet.close(); Store.unpair() }
        }
    }

    // ---- System
    Component {
        id: systemTab
        SheetPage {
            Group {
                label: qsTr("Sleep")
                SettingRow { objectName: "row-off"; title: qsTr("Turn screen off after"); value: sheet.durationLabel(Device.offAfterSec); chevron: true; onClicked: sheet.openPage("off") }
                SwitchRow {
                    objectName: "row-night"
                    title: qsTr("Off overnight")
                    detail: Device.offAtNight ? qsTr("Once nobody is using it. A tap still wakes it.")
                                              : qsTr("From %1 to %2").arg(sheet.clockLabel(Device.bedtime)).arg(sheet.clockLabel(Device.wakeTime))
                    on: Device.offAtNight
                    onFlipped: on => Device.offAtNight = on
                }
                SettingRow { objectName: "row-bedtime"; visible: Device.offAtNight; title: qsTr("Bedtime"); value: sheet.clockLabel(Device.bedtime); chevron: true; onClicked: sheet.openPage("bedtime") }
                SettingRow { objectName: "row-wake"; visible: Device.offAtNight; title: qsTr("Wake up"); value: sheet.clockLabel(Device.wakeTime); chevron: true; onClicked: sheet.openPage("wake") }
                SettingRow {
                    title: qsTr("Turn the screen off now")
                    detail: qsTr("Until someone taps it")
                    onClicked: { sheet.close(); Device.turnOffNow() }
                    PillButton { text: qsTr("Turn off"); fill: Theme.surface; ink: Theme.text; onClicked: { sheet.close(); Device.turnOffNow() } }
                }
            }
            Group {
                label: qsTr("Power")
                SettingRow { objectName: "row-restart"; title: qsTr("Restart McFly"); chevron: true; onClicked: sheet.openPage("restart") }
                SettingRow { visible: System.canReboot; title: qsTr("Reboot the Pi"); chevron: true; onClicked: sheet.openPage("reboot") }
            }
            Trouble { about: /^reboot$/ }
            Group {
                label: qsTr("About")
                FactRow { visible: sheet.paired; title: qsTr("This display"); value: Store.displayName || qsTr("No name") }
                FactRow {
                    title: qsTr("Mode")
                    value: Store.mode === "demo" ? qsTr("Demo") : Store.mode === "pairing" ? qsTr("Waiting to be paired")
                         : Store.online ? qsTr("Live, online") : qsTr("Live, offline")
                }
                FactRow { visible: sheet.paired; title: qsTr("Feeds"); value: Store.lastSyncLabel }
                FactRow { title: qsTr("Version"); value: Qt.application.version }
            }
        }
    }
    Component {
        id: offPage
        PickPage { title: qsTr("Turn screen off after"); subtitle: qsTr("Without a touch. A tap turns it back on."); options: sheet.offTimes; current: Device.offAfterSec; onPicked: id => Device.offAfterSec = id }
    }
    Component { id: bedtimePage; TimePage { title: qsTr("Bedtime"); subtitle: qsTr("The screen turns off"); minutes: Device.bedtime; onMoved: to => Device.bedtime = to } }
    Component { id: wakePage; TimePage { title: qsTr("Wake up"); subtitle: qsTr("The screen saver comes back on"); minutes: Device.wakeTime; onMoved: to => Device.wakeTime = to } }
    Component {
        id: restartPage
        ConfirmPage {
            title: qsTr("Restart McFly"); text: qsTr("The screen goes blank for a few seconds."); action: qsTr("Restart")
            onConfirmed: { sheet.close(); System.restartApp() }
        }
    }
    Component {
        id: rebootPage
        ConfirmPage {
            title: qsTr("Reboot the Pi"); text: qsTr("The screen stays dark for about a minute."); action: qsTr("Reboot")
            onConfirmed: { sheet.close(); sheet.whenFree("reboot", () => System.reboot()) }
        }
    }

    // ---- Admin
    Component {
        id: adminTab
        SheetPage {
            Group {
                label: qsTr("Performance")
                SwitchRow {
                    title: qsTr("Performance overlay")
                    detail: Perf.forced ? qsTr("Frames, GPU, CPU and temperature, top right. On at every start: MCFLY_PERF_HUD is set in display.env.")
                                        : qsTr("Frames, GPU, CPU and temperature, top right, once a second")
                    on: Perf.enabled
                    onFlipped: on => Perf.enabled = on
                }
                // It goes off with the overlay, so it is only there with it.
                SwitchRow {
                    objectName: "row-stress"
                    visible: Perf.enabled
                    title: qsTr("Draw every frame")
                    detail: qsTr("Shows what this screen can keep up: 60 is its most, under 30 is too slow. It heats the Pi.")
                    on: Perf.stress
                    onFlipped: on => Perf.stress = on
                }
                FactRow { title: qsTr("From a computer"); detail: qsTr("display/scripts/pi-perf.sh shows the same and the rest of the Pi. See docs/PI_SETUP.md.") }
            }
        }
    }
}
