import QtQuick
import QtQuick.Controls
import McFly
import McFly.Core

// What the Poster, Split, Day line, Bento, Dial and Ticker savers share: the
// backdrop (Settings → Backdrop) with the weather over it, the dusk into
// night, the minute's slide against burn-in, and what there is to say from
// the feeds. A saver is a SaverBase with its layout as children; they land in
// the margins, on the part that slides.
//
//   SaverBase { id: s
//       Label { text: s.clockText; color: s.ink } }
//
// As on the Ambient saver, nothing is tappable: the touch that wakes the
// screen is swallowed (DisplayController).
Item {
    id: base
    // Updates a second for what moves (ScreenSaver's: it eases off after a while).
    property int fps: Theme.saverFps
    property date now: new Date()
    readonly property real minuteMs: Math.floor(now.getTime() / 60000) * 60000
    readonly property bool night: Device.nightMode || Theme.dark

    // The dusk, as AmbientSaver's: 0 by day, 1 at night, eased over a minute,
    // in steps of 1/400.
    property real nightness: night ? 1 : 0
    Behavior on nightness { NumberAnimation { duration: 60000; easing.type: Easing.InOutSine } }
    readonly property real dusk: Math.round(nightness * 400) / 400
    readonly property real inkNight: {
        const x = Math.max(0, Math.min(1, (dusk - 0.44) / 0.12))
        return x * x * (3 - 2 * x)
    }
    function tone(day, nightColor, k) {
        const a = Qt.lighter(day, 1.0), b = Qt.lighter(nightColor, 1.0)   // accepts colours and strings
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k,
                       a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k)
    }

    // Against burn-in the layout slides to a new spot every minute, over
    // 4 s, on the saver's clock (an animation would draw every frame).
    property real _fromX: 0
    property real _fromY: 0
    property real _toX: 0
    property real _toY: 0
    MotionClock {
        id: slide
        objectName: "slide"
        time: 4
        playing: time < 4
        fps: base.fps
    }
    readonly property real _slid: 0.5 - 0.5 * Math.cos(Math.PI * Math.min(1, slide.time / 4))
    readonly property real shiftX: _fromX + (_toX - _fromX) * _slid
    readonly property real shiftY: _fromY + (_toY - _fromY) * _slid
    function _slideTo(x, y) {
        _fromX = shiftX
        _fromY = shiftY
        slide.time = 0
        _toX = x
        _toY = y
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: base.now = new Date() }
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        onTriggered: base._slideTo((Math.random() - 0.5) * (Theme.mini ? 16 : 32),
                                   (Math.random() - 0.5) * (Theme.mini ? 10 : 20))
    }

    // ---- What to say.

    readonly property string clockText: Qt.formatTime(now, "h:mm AP").split(" ")[0]
    readonly property string ampm: Qt.formatTime(now, "ap")
    readonly property string dateText: Qt.formatDate(now, "dddd, MMMM d")
    // Today's timed events, the ones over included (the Day line draws them).
    readonly property var dayEvents: (Store.eventDays[0] || ({ events: [] })).events.filter(e => !e.all_day)
    readonly property var todaysEvents: dayEvents.filter(e => e.endMs > minuteMs)
    readonly property var nextEvent: todaysEvents.length > 0 ? todaysEvents[0] : null
    readonly property var laterEvents: todaysEvents.slice(1, 3)
    readonly property var brief: Store.latestBrief
    readonly property var hero: Store.news.isToday ? (Store.news.hero || ({})) : ({})
    readonly property var blocked: Store.needsYou
    readonly property var tickers: Store.quotes.slice(0, 5)

    function timeLabel(ms) { return Qt.formatTime(new Date(ms), "h:mm AP").toLowerCase() }
    function untilLabel(ms) {
        const m = Math.max(0, Math.round((ms - minuteMs) / 60000))
        if (m < 1) return qsTr("now")
        if (m < 60) return qsTr("in %1 minutes").arg(m)
        return qsTr("at %1").arg(timeLabel(ms))
    }
    readonly property string nextLine: {
        const e = nextEvent
        if (!e) return ""
        if (e.startMs <= minuteMs) return qsTr("%1, until %2").arg(e.title).arg(timeLabel(e.endMs))
        return qsTr("%1 %2").arg(e.title).arg(untilLabel(e.startMs))
    }
    readonly property string thenLine: laterEvents.length === 0 ? ""
        : qsTr("Then %1").arg(laterEvents.map(e => e.title + " at " + timeLabel(e.startMs)).join(" · "))

    // ---- The look.

    readonly property bool mesh: Device.backdrop === "mesh"
    Loader {
        id: backdrop
        anchors.fill: parent
        sourceComponent: base.mesh ? meshBackdrop : skyBackdrop
    }
    Component {
        id: meshBackdrop
        GradientTile {
            // Full screen: shaded at the skies' size (Theme.backdropResolution).
            resolution: Theme.backdropResolution / Math.max(1, Screen.devicePixelRatio)
            radius: 0
            colors: [Theme.glowBlue, Theme.glowCoral, Theme.glowAmber, Theme.glowCream]
            darkness: base.dusk
            whileIdle: true
            maxFps: base.fps
            period: Theme.saverDrift
        }
    }
    Component {
        id: skyBackdrop
        Backdrop {
            style: Device.backdrop
            darkness: base.dusk
            whileIdle: true
            maxFps: base.fps
        }
    }
    Weather {
        anchors.fill: parent
        darkness: base.dusk
        maxFps: base.fps
    }

    // What reads on the backdrop (its own pick), and on a card.
    readonly property color ink: backdrop.item ? backdrop.item.ink : "#1D1B24"
    readonly property color inkMuted: backdrop.item ? backdrop.item.inkMuted : "#4A4555"
    readonly property color nightFill: Qt.rgba(0.08, 0.08, 0.12, 0.55)
    readonly property color cardFill: tone(Qt.rgba(1, 1, 1, 0.86), nightFill, dusk)
    readonly property color cardInk: tone("#1D1B24", Qt.rgba(1, 1, 1, 0.78), inkNight)
    readonly property color cardMuted: tone("#4A4555", Qt.rgba(1, 1, 1, 0.55), inkNight)
    readonly property color gain: tone("#1C7A4E", Theme.gain, inkNight)
    readonly property color loss: tone("#B5432A", Theme.loss, inkNight)
    readonly property int cardRadius: Theme.mini ? 22 : 28
    readonly property int edge: Theme.mini ? 28 : Theme.tall ? 40 : Theme.wide ? 72 : 56

    default property alias content: composition.data
    // The room a layout has, for sizes that follow the panel.
    readonly property alias room: composition
    Item {
        id: composition
        anchors.fill: parent
        anchors.leftMargin: base.edge
        anchors.rightMargin: base.edge
        anchors.topMargin: base.edge * 0.8
        anchors.bottomMargin: base.edge * 0.8
        transform: Translate { x: base.shiftX; y: base.shiftY }
    }
}
