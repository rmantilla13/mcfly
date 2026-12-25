import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// The voice card: floats bottom-centre over any screen, including the screen
// saver. "Hey McFly" or the mic on Home opens it. It listens, shows what it
// heard, streams a short answer and reads it out, then listens again for a
// follow-up, no wake word needed, so one question can turn into a
// conversation. Silence, or "thanks" / "that's all", ends it. With
// follow-ups off it gets out of the way 6 s after it finishes speaking.
// Tapping outside dismisses it and stops the speech; tapping the card while
// McFly talks cuts in and listens.
Item {
    id: quick
    signal openChat()

    // hidden | listening | thinking | answering | done | missed
    property string phase: "hidden"
    readonly property bool shown: phase !== "hidden"
    property string question: ""
    property bool awaitingSpeech: false
    // The answer being read out (Voice.speak's id): its `spoken` is what
    // opens the mic for a follow-up.
    property string speechId: ""
    // This turn is a follow-up: the card opened the mic itself, with no wake
    // word. Main.qml leaves the service's `wake` for it alone.
    property bool followingUp: false
    // Answers so far in this conversation, and the exchange before the
    // current one (what a follow-up is about; the chat has them all).
    property int turns: 0
    property int maxTurns: 6
    property string earlierQuestion: ""
    property string earlierAnswer: ""
    // The last answer was an error ("I couldn't reach McFly cloud…"): say it,
    // but don't keep the mic open after it.
    property bool replyFailed: false
    readonly property bool canFollowUp: Voice.followUp && Voice.available && Voice.canTranscribe
                                        && !replyFailed && turns < maxTurns
    // How long an answer may take to be said before the card stops waiting
    // for `spoken`: a grace period plus some per character. Only a guess: on
    // the Pi, Kokoro speaks slower than real time, so while the service still
    // says it's speaking the card keeps waiting.
    property int speechGraceMs: 10000
    property int speechMsPerChar: 90

    // Why a conversation went on or stopped, for the display's log (never
    // what was said).
    function note(text) { console.info("voice card: " + text) }
    function followUpBlocker() {
        return !Voice.followUp ? "follow-up questions are off"
             : !Voice.available ? "the voice service is gone"
             : !Voice.canTranscribe ? "there is no microphone"
             : replyFailed ? "the answer was an error"
             : turns >= maxTurns ? "it has answered " + turns + " times"
             : "nothing"
    }

    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }

    // Voice.woke: a new conversation starts (also restarts an open card).
    function start() {
        stopTimers()
        question = ""
        awaitingSpeech = false
        speechId = ""
        followingUp = false
        turns = 0
        earlierQuestion = ""
        earlierAnswer = ""
        replyFailed = false
        phase = "listening"
        stallTimer.restart()
        dropPendingAnswer()
    }
    // Listen again, without the wake word: after an answer has been read out,
    // or when the card is tapped (which also cuts a reply short).
    function followUp() {
        if (!Voice.available || !Voice.canTranscribe || turns >= maxTurns)
            return false
        stopTimers()
        earlierQuestion = question
        earlierAnswer = AI.replyText
        question = ""
        awaitingSpeech = false // the reply's `spoken`, if it's cut short, is old news
        speechId = ""
        followingUp = true
        phase = "listening"
        stallTimer.restart()
        startCheck.restart()
        note("listening for a follow-up after answer " + turns)
        AI.markSpeechCutShort() // tapped while it's still talking: what's asked next may change the answer
        Voice.listen()
        return true
    }
    // Voice.heard: ask the assistant for a quick answer.
    function hear(text) {
        stallTimer.stop()
        startCheck.stop()
        // "Thanks", "that's all", or McFly hearing the end of its own answer:
        // nothing to ask, the conversation is over.
        if (followingUp && AI.endsConversation(text)) {
            note("conversation over: a closing remark")
            dismiss(false)
            return
        }
        if (followingUp && AI.echoesReply(text, earlierAnswer)) {
            note("conversation over: it heard the end of its own answer")
            dismiss(false)
            return
        }
        question = text
        phase = "thinking"
        replyFailed = false
        AI.askQuick(text)
    }
    // Voice.heardNothing (or the service went away mid-turn).
    function miss() {
        stallTimer.stop()
        startCheck.stop()
        if (followingUp) {
            note("conversation over: nothing more was said")
            dismiss(false) // nobody said anything more: that's the end of it
            return
        }
        phase = "missed"
        dismissIn(2600)
    }
    function dismiss(stopSpeech) {
        if (!shown)
            return
        // Never leave the mic open behind a closed card.
        if (phase === "listening" && (Voice.state === "listening" || Voice.state === "transcribing"))
            Voice.cancel()
        if (stopSpeech)
            Voice.stopSpeaking()
        phase = "hidden"
        awaitingSpeech = false
        speechId = ""
        followingUp = false
        stopTimers()
        if (stopSpeech)
            dropPendingAnswer()
    }
    function stopTimers() {
        dismissTimer.stop()
        speechTimer.stop()
        stallTimer.stop()
        followUpTimer.stop()
        startCheck.stop()
    }
    // A quick answer still on its way belongs to a question this card no
    // longer shows: stop it so it neither lands here nor gets read out.
    // (Called once the phase has moved on, so its last update is ignored.)
    function dropPendingAnswer() {
        if (AI.busy && AI.replyMode === "quick")
            AI.stop()
    }
    function quoted(text) {
        return "“" + text.charAt(0).toUpperCase() + text.slice(1) + "”"
    }
    function dismissIn(ms) {
        dismissTimer.interval = ms
        dismissTimer.restart()
    }

    // After an answer is read out, the room's echo fades before the mic opens
    // again, or McFly would hear the end of its own sentence.
    function armFollowUp() {
        followUpTimer.waits = 0
        followUpTimer.interval = 700
        followUpTimer.restart()
    }

    Timer { id: dismissTimer; onTriggered: quick.dismiss(false) }
    // If `spoken` never comes (speech failed), don't hang around forever. A
    // service still speaking hasn't failed, though: look again in a moment.
    Timer {
        id: speechTimer
        property int extraWaits: 0
        onTriggered: {
            if (Voice.state === "speaking" && ++extraWaits <= 40) { // two more minutes at most
                interval = 3000
                restart()
                return
            }
            quick.note("stopped waiting: the answer was never reported spoken")
            quick.awaitingSpeech = false
            quick.dismissIn(6000)
        }
    }
    // The service ends a turn within ~12 s; give up quietly if it doesn't.
    Timer { id: stallTimer; interval: 20000; onTriggered: if (quick.phase === "listening") quick.miss() }
    Timer {
        id: followUpTimer
        property int waits: 0
        onTriggered: {
            if (quick.phase !== "done")
                return
            // Only into a quiet room: never over a reminder being read out,
            // and not before the service has said it's done speaking.
            if (Voice.state === "idle") {
                if (!quick.followUp()) {
                    quick.note("no follow-up: " + quick.followUpBlocker())
                    quick.dismissIn(6000)
                }
                return
            }
            if (++waits <= 10) {
                interval = 300
                restart()
                return
            }
            quick.note("no follow-up: the voice service stayed " + Voice.state)
            quick.dismissIn(6000)
        }
    }
    // A follow-up the service never started listening for (it said why in an
    // error): close rather than show "Listening…" to nobody.
    Timer {
        id: startCheck
        interval: 2500
        onTriggered: {
            if (quick.followingUp && quick.phase === "listening" && Voice.state === "idle") {
                quick.note("conversation over: the voice service didn't start listening")
                quick.dismiss(false)
            }
        }
    }

    Connections {
        target: AI
        enabled: quick.shown
        function onReplyChanged() {
            if (quick.phase === "thinking" && AI.busy && AI.replyMode === "quick" && AI.replyText.length > 0)
                quick.phase = "answering"
        }
        function onReplyFinished(text, mode, speechId, error) {
            if (mode !== "quick" || (quick.phase !== "thinking" && quick.phase !== "answering"))
                return
            quick.phase = "done"
            quick.turns += 1
            quick.replyFailed = error === true
            if (speechId) {
                quick.awaitingSpeech = true
                quick.speechId = speechId
                speechTimer.interval = quick.speechGraceMs + text.length * quick.speechMsPerChar
                speechTimer.extraWaits = 0
                speechTimer.restart()
            } else {
                // Nothing to listen to: leave it up long enough to read.
                quick.dismissIn(6000 + Math.min(text.length * 45, 9000))
            }
        }
    }
    Connections {
        target: Voice
        enabled: quick.shown
        function onSpoken(id) {
            // The answer this card shows, even after the speech timer gave up
            // on it: the card is still up for a few seconds, and a follow-up
            // is still welcome. (A follow-up or a new conversation clears
            // speechId, so a reply cut short is ignored.)
            if (!id || id !== quick.speechId || quick.phase !== "done")
                return
            quick.awaitingSpeech = false
            speechTimer.stop()
            dismissTimer.stop()
            if (quick.canFollowUp) {
                quick.armFollowUp()
            } else {
                quick.note("no follow-up: " + quick.followUpBlocker())
                quick.dismissIn(6000)
            }
        }
        function onAvailableChanged() {
            if (!Voice.available && quick.phase === "listening")
                quick.miss()
        }
    }

    readonly property string orbMode: phase === "listening" ? (Voice.state === "listening" ? "listening" : "thinking")
                                    : phase === "thinking" || phase === "answering" ? "thinking"
                                    : Voice.state === "speaking" ? "speaking" : "idle"
    readonly property string stateLabel: phase === "listening" ? (Voice.state === "transcribing" ? qsTr("Thinking…") : qsTr("Listening…"))
                                       : phase === "thinking" ? qsTr("Thinking…") : ""
    // What a tap on the card does now, said beside its buttons.
    readonly property string tapHint: phase !== "done" || followUpTimer.running || !Voice.canTranscribe || turns >= maxTurns ? ""
                                    : Voice.state === "speaking" ? qsTr("Tap this card to cut in") : qsTr("Tap this card to ask more")

    // Two sizes of words. The large ones: what is heard, then the answer. The
    // quiet line over them: the state, then the question the answer is to.
    readonly property bool answered: phase === "answering" || phase === "done"
    readonly property string heard: question || Voice.transcript
    readonly property string words: answered ? AI.replyText
                                  : phase === "missed" ? qsTr("Sorry, I didn't catch that")
                                  : heard ? quoted(heard)
                                  : phase !== "listening" || Voice.state === "transcribing" ? ""
                                  : followingUp ? qsTr("Anything else? Or say “thanks”")
                                  : qsTr("Ask about the markets, the news or your day")

    // Shade toward the card so it reads over busy photos; taps here dismiss.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.05) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.38) }
        }
        MouseArea { anchors.fill: parent; onClicked: quick.dismiss(true) }
    }

    Item {
        id: cardArea
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: (Theme.mini ? 20 : Theme.compact ? 32 : 48) + Theme.navHeight
        width: Math.min(parent.width - 2 * Theme.pageMargin, Theme.wide ? 960 : 820)
        height: Math.max(body.implicitHeight, orbHolder.height - 16) + 2 * pad
        readonly property int pad: Theme.mini ? 18 : Theme.compact ? 24 : 32
        Behavior on height { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }

        transform: Translate {
            y: quick.shown ? 0 : 60
            Behavior on y { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }
        }
        scale: quick.shown ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Theme.smooth; easing.type: Easing.OutCubic } }

        // A soft shadow under the card.
        Rectangle {
            anchors.fill: card
            anchors.margins: -6
            anchors.topMargin: 4
            radius: card.radius + 6
            color: Qt.rgba(0, 0, 0, Theme.dark ? 0.35 : 0.14)
        }

        Rectangle {
            id: card
            anchors.fill: parent
            // The face every notice has (NoticeCard).
            radius: 32
            color: Theme.dark ? Theme.surfaceAlt : Theme.surface
            border.width: Theme.dark ? 1 : 0
            border.color: Theme.divider
            readonly property color quiet: Theme.dark ? Theme.sunken : Theme.surfaceAlt

            // Taps on the card itself don't dismiss it. Once there's an
            // answer they ask a follow-up, cutting McFly short if it's still
            // talking.
            MouseArea {
                anchors.fill: parent
                onClicked: if (quick.phase === "done") quick.followUp()
            }

            // The voice glow in a small dark host, like the phone app's.
            Rectangle {
                id: orbHolder
                x: cardArea.pad - 8
                y: cardArea.pad - 8
                width: Theme.mini ? 120 : Theme.compact ? 150 : 172
                height: Theme.mini ? 88 : Theme.compact ? 108 : 124
                radius: 28
                color: "#1B1A1F"
                clip: true
                SpectrumGlow {
                    anchors.fill: parent
                    kind: "input"
                    cornerRadius: parent.radius
                    level: Voice.level
                    processing: quick.orbMode === "thinking"
                    speaking: quick.orbMode === "speaking"
                    ambient: quick.orbMode === "idle"
                    active: quick.shown
                }
                Icon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -8
                    name: quick.orbMode === "listening" ? "mic" : quick.orbMode === "speaking" ? "speaker" : "sparkle"
                    size: 28
                    color: Qt.rgba(1, 1, 1, 0.85)
                }
            }

            ColumnLayout {
                id: body
                anchors.left: orbHolder.right
                anchors.leftMargin: 24
                anchors.right: parent.right
                anchors.rightMargin: cardArea.pad
                y: cardArea.pad
                spacing: 8

                Label {
                    objectName: "quickQuiet"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: quick.answered ? quick.quoted(quick.question) : quick.stateLabel
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.Wrap
                }
                Label {
                    objectName: "quickWords"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: quick.words
                    textFormat: Text.PlainText
                    color: quick.phase === "listening" && !quick.heard ? Theme.textMuted : Theme.text
                    font.pixelSize: text.length > 260 ? Theme.fontMd : text.length > 140 ? Math.round((Theme.fontMd + Theme.fontLg) / 2) : Theme.fontLg
                    font.weight: Font.Medium
                    lineHeight: 1.12
                    wrapMode: Text.Wrap
                    // A longer answer is whole in the chat, one tap away.
                    maximumLineCount: Theme.mini ? 6 : 8
                    elide: Text.ElideRight
                }

                RowLayout {
                    objectName: "quickButtons"
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    spacing: 12
                    PillButton {
                        objectName: "quickOpenChat"
                        visible: quick.answered
                        text: qsTr("Open chat")
                        fill: card.quiet
                        ink: Theme.text
                        onClicked: quick.openChat()
                    }
                    PillButton {
                        objectName: "quickStop"
                        // Nothing left to stop once it has been said.
                        text: quick.phase === "missed" || (quick.phase === "done" && !quick.awaitingSpeech && Voice.state !== "speaking")
                              ? qsTr("Close") : qsTr("Stop")
                        fill: card.quiet
                        ink: Theme.text
                        onClicked: quick.dismiss(true)
                    }
                    Label {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        text: quick.tapHint
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSm
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
