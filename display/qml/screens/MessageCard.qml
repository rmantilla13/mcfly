import QtQuick
import McFly
import McFly.Core

// A reply from the person (Messages.arrived): a card at the top of the
// screen, over whatever is showing, as a reminder is. Reply opens Messages;
// × puts it away. It stays for ten minutes, and a newer reply takes its
// place. Main.qml wakes the screen for it and reads it out, unless the
// screen is asleep: then it waits under the sleep cover for the next touch.
NoticeCard {
    id: card
    objectName: "messageCard"
    property var message: ({})
    signal reply()

    shown: !!message.id
    icon: "chat"
    heading: [message.name, message.timeLabel].filter(s => !!s).join(", ")
    title: message.body || ""
    titleLines: 4
    onClosed: {
        Voice.stopSpeaking()
        Messages.markRead()
        dismiss()
    }

    function show(m) {
        message = m
        hideTimer.restart()
    }
    function dismiss() {
        message = ({})
        hideTimer.stop()
    }

    Timer { id: hideTimer; interval: 10 * 60 * 1000; onTriggered: card.dismiss() }

    PillButton {
        text: qsTr("Reply")
        onClicked: {
            Voice.stopSpeaking()
            card.reply()
        }
    }
    // A voice note: play it (again), or stop it.
    PillButton {
        visible: !!card.message.audio && Messages.canPlay
        text: Messages.playingId === card.message.id ? qsTr("Stop") : qsTr("Play")
        fill: card.quiet
        ink: Theme.text
        onClicked: Messages.play(card.message.id)
    }
}
