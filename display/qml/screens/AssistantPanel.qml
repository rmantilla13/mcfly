import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Ask: the conversation with McFly, as a page beside the nav. Before the first
// question it offers a few to tap and a large mic; then the answers stream in
// word by word. The mic is push-to-talk, there only with the voice service.
Rectangle {
    id: panel
    property bool open: false
    property real keyboardHeight: 0
    // Push-to-talk is feeding this conversation (set by Main).
    property bool listening: false
    // The screen it opened over (a Main.qml screen name, or "metrics"): that
    // screen's own question leads the suggestions.
    property string context: ""
    signal closeRequested()
    signal pushToTalk()

    color: Theme.background
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: panel.open ? 0 : 40
        Behavior on y { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
    }

    // `suggested`: picked from the chips, not typed, so it never answers an
    // agent's question (AI.askSuggested).
    function send(text, suggested) {
        // While a reply streams the message would be dropped: keep it typed.
        if (!text || !text.trim() || AI.busy) return
        if (suggested) AI.askSuggested(text)
        else AI.ask(text)
        input.text = ""
    }
    function focusInput() { input.forceActiveFocus() }

    // Swallow taps so nothing underneath reacts.
    MouseArea { anchors.fill: parent }

    // The display's backdrop (Settings → Backdrop, Device.backdrop), the one
    // the screen savers draw: the moving gradient, or one of Backdrop's
    // skies, light or dark with the theme. Only built while the panel shows,
    // and its clock only runs while it is open.
    Loader {
        anchors.fill: parent
        active: panel.visible
        sourceComponent: Device.backdrop === "mesh" ? meshBackdrop : skyBackdrop
    }
    Component {
        id: meshBackdrop
        GradientTile {
            // Full screen: shaded at the skies' size (Theme.backdropResolution).
            resolution: Theme.backdropResolution / Math.max(1, Screen.devicePixelRatio)
            radius: 0
            colors: [Theme.glowBlue, Theme.glowCoral, Theme.glowAmber, Theme.glowCream]
            active: panel.open
            maxFps: Theme.motionFps
            rings: 2
            ringScale: 1.3
        }
    }
    Component {
        id: skyBackdrop
        Backdrop {
            style: Device.backdrop
            active: panel.open
        }
    }

    // Quietens the backdrop, so words straight on it read as on any page.
    Rectangle { anchors.fill: parent; color: Theme.background; opacity: 0.6 }
    // It fades out toward the rail, where the panel ends, instead of being cut.
    Rectangle {
        visible: Theme.navMode === "rail"
        width: Theme.pageMargin
        height: parent.height
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.background }
            GradientStop { position: 1; color: Qt.alpha(Theme.background, 0) }
        }
    }

    readonly property bool asked: messages.count > 0
    // What the mic is doing, while it feeds this conversation.
    readonly property string micState: Voice.state === "listening" ? qsTr("Listening. Tap the mic to stop.") : qsTr("Thinking…")
    // Questions to offer: the screen's own first, without the ones asked
    // already. suggestionsFor doesn't notify: a sync changes AI.suggestions, a
    // question the count.
    readonly property var questions: AI.suggestions.length > 0 && messages.count >= 0 ? AI.suggestionsFor(panel.context) : []

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        anchors.bottomMargin: (panel.keyboardHeight > 0 ? Theme.spacing : Theme.pageMargin) + panel.keyboardHeight
        spacing: Theme.mini ? 8 : 20

        ScreenHeader {
            // The small panel has no room for it over the keyboard.
            visible: !(Theme.mini && panel.keyboardHeight > 0)
            Layout.fillWidth: true
            title: qsTr("McFly")
            subtitle: Store.mode === "demo" ? qsTr("Demo: answers come from sample data")
                    : !Store.online ? qsTr("Offline: answers will have to wait") : ""
            PillButton {
                objectName: "newChat"
                visible: panel.asked
                text: qsTr("New chat")
                fill: Theme.surface
                ink: Theme.text
                onClicked: AI.reset()
            }
            IconButton { objectName: "panelClose"; icon: "close"; onClicked: panel.closeRequested() }
        }

        Item {
            id: stage
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Nothing asked yet: questions to tap, and the mic.
            Column {
                id: start
                width: parent.width
                topPadding: panel.keyboardHeight > 0 || Theme.mini ? 0 : Theme.spacing
                spacing: Theme.mini ? 12 : 24
                visible: !panel.asked && offers.height <= stage.height
                Label {
                    objectName: "panelHeading"
                    width: parent.width
                    // The keyboard leaves room for the questions alone.
                    visible: stage.height >= height + 2 * start.spacing + offers.height
                    text: qsTr("What do you want to know?")
                    color: Theme.text
                    font.pixelSize: Theme.mini ? Theme.fontLg : Theme.fontXl
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                }
                SuggestionChips {
                    id: offers
                    objectName: "panelChips"
                    width: parent.width
                    columns: Theme.tall ? 1 : 2
                    // Over the keyboard there is room for two of any length.
                    items: panel.keyboardHeight > 0 ? panel.questions.slice(0, 2) : panel.questions
                    onPicked: text => panel.send(text, true)
                }
            }
            Item {
                id: talk
                objectName: "panelTalk"
                readonly property real room: stage.height - start.height
                readonly property int disc: Theme.wide ? 168 : 128
                visible: Voice.available && !panel.asked && room >= disc + 100
                anchors.horizontalCenter: parent.horizontalCenter
                y: start.height + (room - height) / 2
                width: parent.width
                height: disc + 24 + talkHint.height
                Rectangle {
                    // Swells with the voice while listening.
                    anchors.centerIn: talkDisc
                    width: talk.disc; height: width; radius: width / 2
                    color: Theme.accent
                    opacity: panel.listening ? 0.3 : 0
                    scale: 1 + (panel.listening ? Math.min(1, Voice.level * 1.6) * 0.3 : 0)
                    Behavior on scale { NumberAnimation { duration: Theme.quick } }
                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                }
                IconButton {
                    id: talkDisc
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: talk.disc; height: width
                    icon: "mic"
                    iconSize: Math.round(width * 0.38)
                    kind: "primary"
                    fill: Glass.primary
                    ink: "white"
                    onClicked: panel.pushToTalk()
                }
                Label {
                    id: talkHint
                    y: talk.disc + 24
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: panel.listening ? panel.micState
                          : Voice.wakewordEnabled && Voice.wakewordLabel ? qsTr("Tap to talk, or say “%1”").arg(Voice.wakewordLabel)
                          : qsTr("Tap to talk")
                    color: panel.listening ? Theme.text : Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.WordWrap
                }
            }

            ListView {
                id: messages
                objectName: "panelMessages"
                anchors.fill: parent
                visible: panel.asked
                clip: true
                spacing: Theme.mini ? 16 : 28
                model: AI.messages
                boundsBehavior: Flickable.StopAtBounds

                // Stay pinned to the newest text while a reply grows, unless
                // someone scrolls up to read.
                property bool follow: true
                onMovementEnded: follow = atYEnd
                onCountChanged: { follow = true; Qt.callLater(positionViewAtEnd) }
                onContentHeightChanged: if (follow) Qt.callLater(positionViewAtEnd)
                onHeightChanged: if (follow) Qt.callLater(positionViewAtEnd)

                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.smooth } }

                // The question in a bubble at the right, the answer as text on the page.
                delegate: Column {
                    id: row
                    required property string role
                    required property string text
                    required property var actions
                    required property bool streaming
                    required property bool failed
                    readonly property bool mine: role === "user"
                    width: ListView.view.width
                    spacing: 12

                    Rectangle {
                        objectName: "question"
                        visible: row.mine
                        anchors.right: parent.right
                        width: Math.min(said.implicitWidth + 48, row.width * 0.85, Theme.readWidth)
                        height: said.implicitHeight + 32
                        radius: Theme.radius
                        color: Theme.accentSoft
                        Label {
                            id: said
                            x: 24
                            y: 16
                            width: parent.width - 48
                            text: row.mine ? row.text : ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.text
                            font.pixelSize: Theme.fontMd - 2
                        }
                    }
                    Label {
                        objectName: "answer"
                        visible: !row.mine
                        width: Math.min(row.width, Theme.readWidth)
                        text: row.mine ? "" : row.text || (row.streaming ? qsTr("Thinking…") : "")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: row.text ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.fontMd - 2
                        lineHeight: 1.35
                    }
                    // What it did when asked to: "Added Dentist, Friday at 3".
                    Repeater {
                        model: row.actions || []
                        delegate: RowLayout {
                            required property var modelData
                            width: Math.min(row.width, Theme.readWidth)
                            spacing: 12
                            Icon { Layout.alignment: Qt.AlignTop; name: "check"; size: 26; color: Theme.gain }
                            Label {
                                objectName: "action"
                                Layout.fillWidth: true
                                text: modelData.summary || ""
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: Theme.fontSm
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                    Label {
                        objectName: "cutShort"
                        visible: row.failed
                        width: row.width
                        text: qsTr("The answer was cut short. Try asking again.")
                        color: Theme.warningInk
                        font.pixelSize: Theme.fontSm
                        wrapMode: Text.WordWrap
                    }
                }

                // Under the last answer, once it is all there: what to ask next.
                footer: Item {
                    width: ListView.view.width
                    height: next.visible ? next.height + messages.spacing + 8 : 0
                    SuggestionChips {
                        id: next
                        objectName: "followUps"
                        visible: !AI.busy && panel.questions.length > 0
                        y: messages.spacing
                        width: Math.min(parent.width, Theme.readWidth)
                        items: panel.questions.slice(0, 2)
                        onPicked: text => panel.send(text, true)
                    }
                }
            }
        }

        // The field, and one button beside it: the mic, or Send once there
        // is something to send.
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {
                id: field
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.mini ? Theme.touchTarget : 76
                radius: height / 2
                color: Theme.surface
                // Listening shows here too when the mic is the one beside it.
                readonly property bool hears: panel.listening && !talk.visible
                border.color: input.activeFocus || hears ? Theme.accent : Theme.divider
                border.width: input.activeFocus || hears ? 2 : 1
                TextField {
                    id: input
                    objectName: "panelInput"
                    // The whole pill takes the tap.
                    anchors.fill: parent
                    leftPadding: 28
                    rightPadding: 28
                    verticalAlignment: TextInput.AlignVCenter
                    placeholderText: field.hears ? panel.micState : qsTr("Type a question")
                    font.pixelSize: Theme.fontMd - 2
                    color: Theme.text
                    placeholderTextColor: field.hears ? Theme.text : Theme.textMuted
                    background: null
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onAccepted: panel.send(text)
                }
            }
            Item {
                id: beside
                // Not while a reply streams: what's typed waits in the field.
                readonly property bool sends: input.text.trim().length > 0 && !AI.busy && !panel.listening
                visible: sends || (Voice.available && !talk.visible)
                implicitWidth: Theme.mini ? Theme.touchTarget : 76
                implicitHeight: implicitWidth
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.accent
                    opacity: panel.listening ? 0.3 : 0
                    scale: 1 + (panel.listening ? Math.min(1, Voice.level * 1.6) * 0.3 : 0)
                    Behavior on scale { NumberAnimation { duration: Theme.quick } }
                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                }
                IconButton {
                    objectName: "panelButton"
                    anchors.fill: parent
                    icon: beside.sends ? "send" : "mic"
                    iconSize: 28
                    kind: "primary"
                    fill: Glass.primary
                    ink: "white"
                    onClicked: beside.sends ? panel.send(input.text) : panel.pushToTalk()
                }
            }
        }
    }
}
