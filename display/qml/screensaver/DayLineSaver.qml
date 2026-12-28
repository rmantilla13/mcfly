import QtQuick
import QtQuick.Controls
import McFly

// Day line: today as one ribbon from 8 am to 10 pm (wider when the day or
// the hour runs past it), its events as blocks on it, the ones over faded,
// the next in the accent, and a marker for now. The clock and the date over
// it, what's next under it. Names sit above and below the ribbon in turn, and
// on lines further up where the events are too close together for that, so
// neighbours don't run into each other and none is cut.
SaverBase {
    id: s
    readonly property var evs: dayEvents
    readonly property real dayStart: { const d = new Date(minuteMs); d.setHours(0, 0, 0, 0); return d.getTime() }
    function hour(ms) { return (ms - dayStart) / 3600000 }
    readonly property int h0: Math.max(0, Math.floor(Math.min(8, hour(minuteMs), evs.length > 0 ? hour(evs[0].startMs) : 8)))
    readonly property int h1: Math.min(24, Math.ceil(Math.max(22, hour(minuteMs) + 1, ...evs.map(e => hour(e.endMs)))))
    function at(ms) { return Math.max(0, Math.min(1, (hour(ms) - h0) / (h1 - h0))) }
    readonly property int nameSize: Theme.mini ? Theme.fontXs : Theme.fontSm
    readonly property int bar: Theme.mini ? 12 : 18
    // In the names' own family, which is the window's: a FontMetrics by itself has the system's.
    FontMetrics { id: nameMetrics; font.family: clock.font.family; font.pixelSize: s.nameSize; font.weight: Font.DemiBold }
    // Where each event's name goes: its left edge, its width and its line
    // (0 just above the ribbon, 1 just below, 2 and up further above). The
    // first line with room, starting from the event's own side.
    readonly property var names: {
        const room = track.width, ends = []
        nameMetrics.font   // advanceWidth is a call: naming the font has them measured again when it changes
        return evs.map((e, i) => {
            const width = Math.min(room, Math.ceil(nameMetrics.advanceWidth(e.title)) + 2)
            const x = Math.min(at(e.startMs) * room, room - width)
            let line = i % 2
            if (ends[line] > x)
                line = 1 - line
            if (ends[line] > x)
                for (line = 2; ends[line] > x; ++line) {}
            ends[line] = x + width + 12
            return { x: x, width: width, line: line }
        })
    }

    Label {
        id: clock
        anchors.left: parent.left
        anchors.top: parent.top
        text: s.clockText
        color: s.ink
        readonly property real px: Math.min(parent.height * 0.3, parent.width * 0.16)
        font.pixelSize: px
        renderTypeQuality: Text.VeryHighRenderTypeQuality
        font.weight: Font.DemiBold
        font.letterSpacing: -px * 0.04
        lineHeight: 0.9
    }
    Label {
        id: date
        // Beside the clock; a portrait panel only has room under it.
        x: Theme.tall ? 0 : parent.width - width
        y: Theme.tall ? clock.height + 8 : 0
        text: s.dateText
        color: s.ink
        font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
        font.weight: Font.Medium
    }

    Item {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: Theme.tall ? date.bottom : clock.bottom
        anchors.bottom: next.top
        readonly property real mid: height / 2

        Rectangle {
            y: track.mid - s.bar / 2
            width: parent.width; height: s.bar; radius: s.bar / 2
            color: Qt.rgba(s.ink.r, s.ink.g, s.ink.b, 0.12)
        }
        Repeater {
            model: s.evs
            delegate: Item {
                id: ev
                required property var modelData
                required property int index
                readonly property bool past: modelData.endMs <= s.minuteMs
                readonly property bool isNext: s.nextEvent !== null && modelData.startMs === s.nextEvent.startMs && modelData.title === s.nextEvent.title
                readonly property var place: s.names[index] || ({ x: 0, width: 0, line: 0 })
                x: s.at(modelData.startMs) * track.width
                width: Math.max(s.bar, s.at(modelData.endMs) * track.width - x)
                y: track.mid - height / 2
                height: s.bar * 1.8
                Rectangle {
                    anchors.fill: parent
                    radius: s.bar * 0.6
                    color: ev.isNext ? Theme.accent : ev.past ? s.ink : modelData.color
                    opacity: ev.past ? 0.25 : 1
                }
                Label {
                    x: ev.place.x - ev.x
                    y: ev.place.line === 1 ? ev.height + 8
                       : -height - 8 - Math.max(0, ev.place.line - 1) * (height + 4)
                    width: ev.place.width
                    text: modelData.title
                    color: s.ink
                    opacity: ev.past ? 0.5 : 1
                    font.pixelSize: s.nameSize
                    font.weight: ev.isNext ? Font.DemiBold : Font.Medium
                    elide: Text.ElideRight
                }
            }
        }
        // Now.
        Rectangle {
            x: s.at(s.minuteMs) * track.width - width / 2
            y: track.mid - height / 2
            // Short of the names above and below, and in the ink: the event it
            // runs over is in the accent.
            width: 4; height: s.bar * 2.6; radius: 2
            color: s.ink
        }
        // The hours, every other one.
        Repeater {
            model: Math.floor((s.h1 - s.h0) / 2) + 1
            delegate: Label {
                required property int index
                readonly property int h: s.h0 + index * 2
                readonly property real step: 2 / (s.h1 - s.h0) * track.width
                readonly property real edge: track.width - width
                x: Math.min(index * step, edge)
                // The last one is held at the ribbon's end: one it would run into goes.
                visible: h >= s.h1 - 1 || index * step + width + 12 < Math.min(Math.floor((s.h1 - s.h0) / 2) * step, edge)
                // Under the names below the ribbon.
                y: track.mid + s.bar * 0.9 + s.nameSize + 30
                text: (h % 12 === 0 ? 12 : h % 12) + (h % 24 < 12 ? " am" : " pm")
                color: s.inkMuted
                font.pixelSize: Theme.fontXs
            }
        }
    }

    NextLine {
        id: next
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        // Kept in the layout when empty, so the ribbon doesn't jump.
        visible: true
        opacity: text.length > 0 ? 1 : 0
        text: s.nextLine
        color: s.ink
    }
}
