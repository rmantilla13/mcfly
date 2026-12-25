import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// The one thing to know: what's on, or next (Store.ahead.next), on a gradient
// in its calendar's colour. On now, a bar fills as it runs; in its last hour, a
// ring empties; before that it says when. Every Home layout has one.
GradientTile {
    id: card
    // The time, by the minute (the layout's clock).
    property real minuteMs: 0
    // 0..1 as the page settles in: the ring and the bar sweep with it.
    property real sweep: 1
    signal clicked()

    readonly property var event: Store.ahead.next
    readonly property bool today: event.day === Store.today
    readonly property bool timed: !!event.title && !event.allDay
    readonly property bool onNow: today && timed && event.startMs <= minuteMs
    readonly property int minutesTo: Math.max(0, Math.round((event.startMs - minuteMs) / 60000))
    readonly property bool countdown: today && timed && !onNow && minutesTo <= 60
    readonly property real elapsed: onNow && event.endMs > event.startMs ? Math.min(1, (minuteMs - event.startMs) / (event.endMs - event.startMs)) : 0
    // In a tall tile: when it is at the top, what it is at the foot.
    property bool spread: false
    readonly property int pad: Theme.mini ? 16 : 28
    // A long name is set smaller, and whole.
    readonly property bool wordy: (event.title || "").length > 32

    implicitHeight: Math.max(words.implicitHeight, countdown ? ring.height : 0) + 2 * pad + (onNow ? 12 : 0)
    baseColor: event.color || Theme.accent
    seed: 2.4
    rings: 1
    ringBias: 0.9

    function untilLabel(ms) {
        const m = Math.max(0, Math.round((ms - minuteMs) / 60000))
        if (m < 1) return qsTr("now")
        if (m < 60) return qsTr("in %1 min").arg(m)
        const h = Math.floor(m / 60), r = m % 60
        return r === 0 ? qsTr("in %1 h").arg(h) : qsTr("in %1 h %2 min").arg(h).arg(r)
    }

    ColumnLayout {
        id: words
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: card.pad
        anchors.rightMargin: card.pad + (card.countdown && !card.spread ? ring.width + 20 : 0)
        y: card.spread ? card.pad : (parent.height - (card.onNow ? 12 : 0) - height) / 2
        height: card.spread ? parent.height - 2 * card.pad - (card.onNow ? 12 : 0) : implicitHeight
        spacing: Theme.mini ? 2 : 6
        Label {
            Layout.fillWidth: true
            Layout.rightMargin: card.spread && card.countdown ? ring.width : 0
            text: card.onNow ? qsTr("Now, ends %1").arg(card.untilLabel(card.event.endMs))
                : card.countdown ? qsTr("Up next")
                : card.today && card.timed ? qsTr("Up next, %1").arg(card.untilLabel(card.event.startMs))
                : card.event.dayLabel || ""
            color: card.inkMuted
            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
            elide: Text.ElideRight
        }
        Item { visible: card.spread; Layout.fillHeight: true }
        Label {
            Layout.fillWidth: true
            text: card.event.title || qsTr("Nothing planned")
            color: card.ink
            font.pixelSize: card.wordy ? (Theme.mini ? Theme.fontSm : Theme.fontMd) : (Theme.mini ? Theme.fontMd : Theme.fontLg)
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            maximumLineCount: !card.spread ? 6 : Theme.mini ? 3 : 5
            elide: Text.ElideRight
        }
        Label {
            Layout.fillWidth: true
            visible: text.length > 0
            text: card.event.detail || (card.event.title || Store.calendarSources.length > 0 ? "" : qsTr("Tap to add a calendar"))
            color: card.inkMuted
            font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
            wrapMode: Text.WordWrap
            maximumLineCount: 2 // a narrow tile, an event of several days
            elide: Text.ElideRight
        }
    }
    Ring {
        id: ring
        objectName: "countdown"
        visible: card.countdown
        width: Theme.mini ? 60 : 96
        height: width
        x: card.width - card.pad - width
        y: card.spread ? card.pad : (card.height - height) / 2
        value: card.minutesTo / 60
        shown: card.sweep
        color: card.ink
        track: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.16)
        lineWidth: Theme.mini ? 4 : 6
        Column {
            anchors.centerIn: parent
            spacing: -4
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.minutesTo
                color: card.ink
                font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("min")
                color: card.inkMuted
                font.pixelSize: Theme.fontXs
            }
        }
    }
    Item {
        objectName: "elapsed"
        visible: card.onNow
        x: card.pad
        y: parent.height - height - (Theme.mini ? 10 : 20)
        width: parent.width - 2 * card.pad
        height: Theme.mini ? 4 : 6
        Rectangle { anchors.fill: parent; radius: height / 2; color: card.ink; opacity: 0.16 }
        Rectangle {
            width: parent.width
            height: parent.height
            radius: height / 2
            color: card.ink
            // Scaled, not resized: the sweep costs no layout.
            transform: Scale { xScale: Math.max(0.02, card.elapsed) * card.sweep }
        }
    }
    TapHandler { onTapped: card.clicked() }
}
