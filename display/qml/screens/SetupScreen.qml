import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// First run: a full-screen, slowly drifting colour field (the same mesh
// gradient as the Home tiles, with its glass rings) and the voice glow along
// the bottom. Two steps, one at a time on a glass card: join Wi-Fi, then
// connect this screen to your account with the 6-digit code, typed into the
// phone app or mcfly.bot/pair, or by scanning the code. The step not in view
// is one quiet line at the top.
Item {
    id: setup
    signal wifiRequested()
    // For pictures and checks (--screen setup): shows a sample code.
    property bool sample: false
    property real keyboardHeight: 0

    readonly property bool online: !!(System.ipAddress || System.wifiSsid)
    readonly property string code: sample ? "123456" : Store.pairingCode
    readonly property bool haveCode: code.length === 6
    readonly property int step: !setup.online && System.wifiAvailable ? 1 : 2
    readonly property string pairUrl: "https://mcfly.bot/pair?code=" + code

    // A network came up (e.g. Wi-Fi joined here): ask for a code right away
    // instead of waiting for the next retry.
    Connections {
        target: System
        function onWifiChanged() { setup.retry() }
        function onIpChanged() { setup.retry() }
        // A saved network's password changed: ask for the new one.
        function onPasswordNeeded(ssid) {
            if (setup.step === 1)
                setup.askPassword(ssid)
        }
    }
    function retry() {
        if (Store.mode === "pairing" && setup.online)
            Store.refresh()
    }
    // The network whose password is being typed ("" shows the list), and the
    // one being joined.
    property string joinSsid: ""
    property string trying: ""
    property bool passwordMissing: false
    onJoinSsidChanged: if (joinSsid === "") Qt.inputMethod.hide()
    onStepChanged: {
        joinSsid = ""
        queued = null
        Qt.callLater(whenFree)
    }
    function askPassword(ssid) {
        joinSsid = ssid
        passwordMissing = false
        wifiPassword.text = ""
        wifiPassword.forceActiveFocus()
        page.contentY = 0
    }
    // The Pi does one thing at a time: a join asked for while it is busy (a
    // scan takes seconds) goes in as soon as it is free.
    // The first free moment with Wi-Fi on goes to looking for networks.
    property var queued: null
    property bool looked: false
    readonly property bool busyWifi: System.busy
    onBusyWifiChanged: Qt.callLater(whenFree)
    function whenFree() {
        if (System.busy)
            return
        const next = queued
        queued = null
        if (step !== 1 || !visible)
            return
        if (next) {
            join(next.ssid, next.password, next.saved)
        } else if (!looked && System.wifiEnabled && System.networks.length === 0) {
            looked = true
            look()
        }
    }
    function look() {
        trying = ""
        System.scanWifi()
    }
    function join(ssid, password, saved) {
        trying = ssid
        if (System.busy)
            queued = { ssid: ssid, password: password, saved: saved }
        else
            System.connectWifi(ssid, password, saved)
    }
    function joinTyped() {
        passwordMissing = wifiPassword.text.length === 0
        if (passwordMissing)
            wifiPassword.forceActiveFocus()
        else
            join(joinSsid, wifiPassword.text, false)
    }
    // The one line under step 1's title: what the Pi said last, or what it is
    // doing, or what to do.
    readonly property string wifiLine: {
        if (joinSsid && passwordMissing)
            return qsTr("Type the password first.")
        const doing = System.busy ? (trying ? qsTr("Joining %1.").arg(trying) : qsTr("Looking for networks."))
            : joinSsid ? qsTr("Type its password.")
            : !System.wifiEnabled ? qsTr("Wi-Fi is off. Turn it on to see your networks.")
            : System.networks.length === 0 ? qsTr("No networks found. Move the screen closer to the router, or look again.")
            : System.networks.length === 1 ? qsTr("Pick your network.")
            : qsTr("Pick your network, %1 found.").arg(System.networks.length)
        if (!System.message || queued)
            return doing
        return System.busy && System.networks.length === 0 ? System.message + " " + doing : System.message
    }
    onVisibleChanged: if (visible) System.refresh()

    // The drifting lights, the card's float and the digits' wave keep the
    // ambient clock's 30 updates a second (MotionClock), not every frame the
    // panel draws. Stopped, each holds where it is, as its Animation did; a
    // light rises from below the screen again each time the drift starts.
    readonly property bool drifting: setup.visible && !Device.idle && Device.animatedTiles
    readonly property bool waving: setup.visible && setup.haveCode && Device.animatedTiles
    property real riseFrom: 0
    onDriftingChanged: if (drifting) riseFrom = lightsClock.time
    MotionClock { id: lightsClock; objectName: "lights"; playing: setup.drifting }
    MotionClock { id: floatClock; objectName: "float"; playing: setup.drifting && setup.keyboardHeight === 0 }
    MotionClock { id: waveClock; objectName: "wave"; playing: setup.waving }

    // The colour field.
    GradientTile {
        // Full screen: shaded at half its pixels (GradientTile.resolution).
        resolution: 0.5
        id: field
        anchors.fill: parent
        radius: 0
        colors: [Theme.glowBlue, Theme.glowCoral, Theme.glowAmber, Theme.glowCream]
        active: setup.visible
        seed: 2.2
        period: 42000
        ringScale: 1.35
        ringBias: 0.76
        grain: 0.02
    }
    // Floating light: slow, soft discs drifting up, from below the screen to
    // above it in 26 s and 5 s more per disc, eased in and out, again and
    // again. Each waits 1.8 s per disc, fades in to 0.22 over 4 s and down to
    // 0.06 over 6 s, again and again (from nothing the first time).
    Repeater {
        model: 6
        delegate: Rectangle {
            objectName: "light"
            required property int index
            readonly property real size: 120 + index * 46
            readonly property real rise: 26 + index * 5
            readonly property real wait: index * 1.8
            width: size; height: size; radius: size / 2
            color: index % 2 === 0 ? Theme.glowCream : Theme.glowAmber
            x: setup.width * (0.08 + 0.15 * index)
            y: setup.height + 100 - (setup.height + 300) * (1 - Math.cos(Math.PI * ((lightsClock.time - setup.riseFrom) % rise) / rise)) / 2
            opacity: {
                const n = Math.floor(lightsClock.time / (wait + 10))
                const s = lightsClock.time - n * (wait + 10) - wait
                const low = n === 0 ? 0 : 0.06
                return s < 0 ? low : s < 4 ? low + (0.22 - low) * s / 4 : 0.22 - 0.16 * (s - 4) / 6
            }
        }
    }
    SpectrumGlow {
        objectName: "glow"
        anchors.fill: parent
        // The whole screen too, and most of a frame's GPU work: shaded at
        // half its pixels as well (SpectrumGlow.resolution).
        resolution: 0.5
        ambient: true
        intensity: 0.75
        cornerRadius: 0
        active: setup.visible
        processing: Store.mode === "pairing" && !setup.haveCode && setup.online
    }

    // The card.
    Rectangle {
        id: card
        objectName: "card"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        // A gentle float: up from -10 to -16 over 5 s, then down to -4 and
        // back, 5 s each way, eased in and out.
        anchors.verticalCenterOffset: -setup.keyboardHeight / 2 - 10 + (setup.keyboardHeight > 0 ? 0
            : floatClock.time < 5 ? -3 * (1 - Math.cos(Math.PI * floatClock.time / 5))
            : -6 * Math.cos(Math.PI * (floatClock.time - 5) / 5))
        width: Math.min(parent.width - 2 * Theme.pageMargin, Theme.compact ? 1120 : 1600)
        // The full-height card leaves the float its room at the top.
        height: Math.min(parent.height - 2 * Theme.pageMargin - (setup.keyboardHeight || 16), content.implicitHeight + 2 * pad)
        readonly property int pad: Theme.mini ? 20 : Theme.compact ? 36 : 56
        radius: Theme.mini ? 28 : 40
        // Dark enough at night for the small print over the glow's brightest part.
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.55)
        border.color: Qt.rgba(1, 1, 1, Theme.dark ? 0.16 : 0.75)
        border.width: 1
        Behavior on height { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }

        // Squeezed (a long list of networks, the keyboard up, a short panel),
        // it scrolls, right up to the card's edges.
        FocusFlickable {
            id: page
            objectName: "page"
            anchors.fill: parent
            contentHeight: content.implicitHeight + 2 * card.pad
            fadeColor: "transparent"

            ColumnLayout {
                id: content
                x: card.pad
                y: card.pad
                width: page.width - 2 * card.pad
                spacing: Theme.mini ? 12 : Theme.compact ? 24 : 36

                // The mark, and the step that isn't in view. Both go while the
                // keyboard is up: the room is for what is typed.
                GridLayout {
                    visible: setup.keyboardHeight === 0
                    Layout.fillWidth: true
                    columns: Theme.tall ? 1 : 3
                    rowSpacing: 16
                    columnSpacing: 24
                    RowLayout {
                        spacing: 14
                        FluxMark {
                            Layout.preferredWidth: Theme.mini ? 40 : 52
                            Layout.preferredHeight: Layout.preferredWidth
                        }
                        Wordmark { color: field.ink; font.pixelSize: Theme.fontLg }
                    }
                    Item { visible: !Theme.tall; Layout.fillWidth: true }
                    RowLayout {
                        Layout.fillWidth: Theme.tall
                        // The same height with and without the button.
                        Layout.preferredHeight: Theme.mini ? -1 : Theme.touchTarget
                        spacing: 12
                        Rectangle {
                            visible: setup.step === 2 && setup.online
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: 16
                            color: Theme.success
                            Icon { anchors.centerIn: parent; name: "check"; size: 18; color: "white" }
                        }
                        Label {
                            objectName: "otherStep"
                            Layout.fillWidth: true
                            Layout.maximumWidth: Theme.tall ? -1 : Math.ceil(implicitWidth)
                            text: setup.step === 1 ? qsTr("Next: connect to your account")
                                : System.wifiSsid ? qsTr("Wi-Fi: joined %1").arg(System.wifiSsid)
                                : !System.wifiAvailable ? (setup.online ? qsTr("Connected") : qsTr("This computer has no Wi-Fi controls"))
                                : System.wifiEnabled ? qsTr("Connected without Wi-Fi") : qsTr("Connected, Wi-Fi is off")
                            color: field.inkMuted
                            font.pixelSize: Theme.fontSm
                            wrapMode: Text.Wrap
                        }
                        PillButton {
                            visible: System.wifiAvailable && setup.step === 2
                            text: qsTr("Change")
                            fill: Qt.rgba(1, 1, 1, Theme.dark ? 0.12 : 0.7)
                            ink: field.ink
                            onClicked: setup.wifiRequested()
                        }
                    }
                }

                // What to do now.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.mini ? 2 : 8
                        Label {
                            Layout.fillWidth: true
                            text: setup.step === 2 ? qsTr("Connect this screen to your account")
                                : setup.joinSsid ? qsTr("Join %1").arg(setup.joinSsid) : qsTr("Join your Wi-Fi")
                            color: field.ink
                            font.pixelSize: Theme.fontLg
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }
                        Label {
                            objectName: "stepHelp"
                            Layout.fillWidth: true
                            text: setup.step === 1 ? setup.wifiLine
                                : setup.haveCode ? qsTr("Open McFly on your phone, or mcfly.bot/pair, and enter this code.")
                                : qsTr("A 6-digit code shows up here.")
                            color: field.inkMuted
                            font.pixelSize: Theme.fontSm
                            wrapMode: Text.WordWrap
                        }
                    }
                    IconButton {
                        visible: setup.step === 1 && !setup.joinSsid && System.wifiEnabled
                        icon: "refresh"
                        fill: Qt.rgba(1, 1, 1, Theme.dark ? 0.12 : 0.7)
                        ink: field.ink
                        onClicked: setup.look()
                    }
                }

                // Step 1: the networks, or the password of the one picked.
                PillButton {
                    visible: setup.step === 1 && !System.wifiEnabled
                    text: qsTr("Turn Wi-Fi on")
                    onClicked: {
                        setup.trying = ""
                        System.setWifiEnabled(true)
                    }
                }
                Column {
                    id: networks
                    visible: setup.step === 1 && !setup.joinSsid && System.networks.length > 0
                    Layout.fillWidth: true
                    // A pressed row has room round its words.
                    Layout.leftMargin: -bleed
                    Layout.rightMargin: -bleed
                    readonly property int bleed: Theme.mini ? 8 : 16
                    Repeater {
                        model: System.networks
                        delegate: ListRow {
                            objectName: "network"
                            required property var modelData
                            required property int index
                            width: networks.width
                            inset: networks.bleed
                            last: index === System.networks.length - 1
                            icon: "wifi"
                            iconColor: field.inkMuted
                            title: modelData.ssid
                            value: (modelData.saved ? qsTr("Saved") : modelData.secure ? qsTr("Password") : qsTr("Open")) + ", " + modelData.signal + "%"
                            valueColor: field.inkMuted
                            onClicked: {
                                if (modelData.secure && !modelData.saved)
                                    setup.askPassword(modelData.ssid)
                                else
                                    setup.join(modelData.ssid, "", modelData.saved)
                            }
                        }
                    }
                }
                ColumnLayout {
                    visible: setup.step === 1 && setup.joinSsid.length > 0
                    Layout.fillWidth: true
                    spacing: Theme.mini ? 10 : 20
                    FormField {
                        id: wifiPassword
                        objectName: "wifiPassword"
                        placeholderText: qsTr("Password")
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        onTextChanged: setup.passwordMissing = false
                        onAccepted: setup.joinTyped()
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        PillButton {
                            Layout.fillWidth: true
                            text: qsTr("Cancel")
                            fill: Qt.rgba(1, 1, 1, Theme.dark ? 0.12 : 0.7)
                            ink: field.ink
                            onClicked: setup.joinSsid = ""
                        }
                        PillButton { objectName: "join"; Layout.fillWidth: true; text: System.busy && setup.trying === setup.joinSsid ? qsTr("Joining") : qsTr("Join"); onClicked: setup.joinTyped() }
                    }
                }

                // Step 2: the code, as large as the card is wide.
                RowLayout {
                    id: digits
                    visible: setup.step === 2
                    Layout.fillWidth: true
                    spacing: Theme.mini ? 8 : Theme.compact ? 14 : 20
                    Repeater {
                        model: setup.haveCode ? setup.code.split("") : ["", "", "", "", "", ""]
                        delegate: Rectangle {
                            objectName: "digit"
                            required property string modelData
                            required property int index
                            Layout.preferredWidth: Math.floor((content.width - 5 * digits.spacing) / 6)
                            Layout.preferredHeight: Math.round(Layout.preferredWidth * (Theme.mini ? 0.94 : 1.2))
                            radius: Math.round(width * 0.2)
                            color: Qt.rgba(1, 1, 1, setup.haveCode ? (Theme.dark ? 0.1 : 0.72) : (Theme.dark ? 0.05 : 0.35))
                            border.color: Qt.rgba(1, 1, 1, Theme.dark ? 0.3 : 0.8)
                            Label {
                                anchors.centerIn: parent
                                text: modelData
                                color: field.ink
                                font.pixelSize: Math.round(parent.width * 0.82)
                                renderTypeQuality: Text.VeryHighRenderTypeQuality
                                font.weight: Font.DemiBold
                            }
                            // Each digit lights up in turn while the code is fresh:
                            // to 1.06 and back, 420 ms each way, eased in and out,
                            // 220 ms after the one before, every 4.24 s, from the
                            // first digit each time it starts and for each new code.
                            readonly property bool waves: setup.waving
                            property real waveFrom: 0
                            onWavesChanged: if (waves) waveFrom = waveClock.time
                            Component.onCompleted: waveFrom = waveClock.time
                            readonly property real wavePhase: (waveClock.time - waveFrom) % 4.24 - index * 0.22
                            scale: wavePhase > 0 && wavePhase < 0.84 ? 1.03 - 0.03 * Math.cos(Math.PI * wavePhase / 0.42) : 1
                        }
                    }
                }
                // Under it: the same code to scan, or the wait for one, in the same room.
                RowLayout {
                    visible: setup.step === 2
                    Layout.fillWidth: true
                    Layout.minimumHeight: scan.Layout.preferredHeight
                    spacing: Theme.mini ? 16 : 28
                    Rectangle {
                        id: scan
                        objectName: "scan"
                        visible: setup.haveCode
                        Layout.preferredWidth: Theme.mini ? 128 : Theme.wide ? 260 : Theme.tall ? 220 : 188
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: Theme.radiusSm
                        color: "white"
                        Image {
                            anchors.centerIn: parent
                            width: parent.width - 16; height: width
                            source: setup.haveCode ? "image://qr/" + encodeURIComponent(setup.pairUrl) : ""
                            sourceSize: Qt.size(width, width)
                            smooth: false
                        }
                    }
                    // Waiting for a code: ten dots round a ring fill one by
                    // one over a second, then empty over the next. This was
                    // the Basic style's BusyIndicator, drawn the same, which
                    // redrew every frame the panel drew for dots that change
                    // every 100 ms. On the ambient clock the screen draws
                    // only when a dot changes.
                    Item {
                        id: busy
                        objectName: "busy"
                        visible: !setup.haveCode
                        implicitWidth: 60
                        implicitHeight: 60
                        MotionClock { id: busyClock; objectName: "busyClock"; playing: busy.visible && !Device.screenOff }
                        readonly property real cycle: (busyClock.time % 2) / 2
                        Repeater {
                            model: 10
                            delegate: Rectangle {
                                objectName: "busyDot"
                                required property int index
                                readonly property real angle: 2 * Math.PI * index / 10
                                readonly property bool filled: busy.cycle <= 0.5 ? 2 * busy.cycle > index / 10
                                                                                 : 2 * busy.cycle - 1 < index / 10
                                width: 8; height: 8; radius: 4
                                x: 30 + 20 * Math.sin(angle) - 4
                                y: 30 - 20 * Math.cos(angle) - 4
                                color: filled ? field.inkMuted : "transparent"
                                border.color: field.inkMuted
                                border.width: 1
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.mini ? 4 : 8
                        Label {
                            Layout.fillWidth: true
                            text: setup.haveCode ? qsTr("Or scan it with your phone")
                                : Store.mode === "demo" ? qsTr("This is the demo")
                                : Store.lastError ? qsTr("Can't reach McFly yet") : qsTr("Getting a code")
                            color: field.ink
                            font.pixelSize: Theme.fontMd
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                        }
                        Label {
                            Layout.fillWidth: true
                            text: setup.haveCode ? qsTr("Sign in, and the screen connects by itself. Your briefs, markets and news show up right after.")
                                : Store.mode === "demo" ? qsTr("No account is set up for it (display.env), so there is no code.")
                                : Store.lastError ? (setup.online ? qsTr("The internet or McFly may be down. It keeps trying by itself; if this lasts, check the router.")
                                                                  : qsTr("This screen isn't online. Check its network. It keeps trying by itself."))
                                : qsTr("It takes a few seconds.")
                            color: field.inkMuted
                            font.pixelSize: Theme.fontSm
                            wrapMode: Text.WordWrap
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: setup.haveCode
                            text: qsTr("The code changes every 10 minutes.")
                            color: field.inkMuted
                            font.pixelSize: Theme.fontSm
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }
    }
}
