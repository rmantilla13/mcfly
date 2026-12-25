import QtQuick
import McFly
import McFly.Core

// A reminder whose time has come (Store.reminderDue): a card at the top of
// the screen, over whatever is showing, read out once by the voice service.
// It stays until it's closed, or for ten minutes. Several at once share the
// one card. The display only reads, so it can't check one off; asking McFly
// ("I called mom") does.
NoticeCard {
    id: card
    property var reminders: []
    readonly property var one: reminders.length === 1 ? reminders[0] : null

    shown: reminders.length > 0
    icon: "clock"
    heading: one ? qsTr("Reminder, %1").arg(one.timeLabel) : qsTr("%1 reminders").arg(reminders.length)
    title: reminders.map(r => one ? r.title : r.timeLabel + ", " + r.title).join("\n")
    detail: reminders.filter(r => r.notes).map(r => one ? r.notes : r.title + ": " + r.notes).join("\n")
    onClosed: {
        Voice.stopSpeaking()
        dismiss()
    }

    function add(reminder) {
        reminders = reminders.filter(r => r.id !== reminder.id).concat([reminder])
        hideTimer.restart()
    }
    function dismiss() {
        reminders = []
        hideTimer.stop()
    }

    Timer { id: hideTimer; interval: 10 * 60 * 1000; onTriggered: card.dismiss() }
}
