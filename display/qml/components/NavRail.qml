import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import McFly
import McFly.Core

// The navigation: five places, on every panel. A rail down the left (Wide and
// Compact) or, with `horizontal`, a bar along the bottom (Mini and Tall); the
// same five slots share its length, an icon over its word in each, and a slot
// takes taps across all of it. A page that isn't one of the five is reached
// through More, which stays lit while it shows. The lit place is a glass pill
// (Lens) that glides along. While McFly is `thinking` (an answer on its way,
// the assistant shut), a ring in the voice glow's colours turns round Ask.
Rectangle {
    id: rail
    // The page showing (Main.qml's indexes).
    property int currentIndex: 0
    property bool horizontal: false
    property bool thinking: false
    // The assistant is up: Ask is the lit place.
    property bool asking: false
    // Counts by page index (Messages' unread, Home's open questions). Not
    // drawn on the lit place, which says it itself.
    property var badges: ({})
    signal selected(int index)
    signal askRequested()

    // `screen` is a page index; Ask has none.
    readonly property var items: [
        { screen: 0,  icon: "home",     label: qsTr("Home") },
        { screen: 6,  icon: "calendar", label: qsTr("Calendar") },
        { screen: 8,  icon: "chat",     label: qsTr("Messages") },
        { screen: -1, icon: "sparkle",  label: qsTr("Ask") },
        { screen: 9,  icon: "grid",     label: qsTr("More") }
    ]
    readonly property int lit: {
        const at = items.findIndex(i => i.screen === (asking ? -1 : currentIndex))
        return at >= 0 ? at : items.length - 1
    }

    // The slots: an equal share of the bar, or of the rail up to a comfortable
    // reach apart, the group in its middle.
    readonly property real slot: horizontal ? width / items.length
                                            : Math.min(Theme.wide ? 168 : 140, (height - 2 * 16) / items.length)
    readonly property real start: horizontal ? 0 : (height - slot * items.length) / 2
    readonly property size plate: horizontal ? Qt.size(Math.min(slot - 12, 132), height - 12)
                                             : Theme.wide ? Qt.size(136, 112) : Qt.size(104, 96)

    color: Theme.background

    Lens {
        kind: "active"
        width: rail.plate.width
        height: rail.plate.height
        radius: rail.horizontal ? 22 : 28
        x: rail.horizontal ? rail.slot * (rail.lit + 0.5) - width / 2 : (rail.width - width) / 2
        y: rail.horizontal ? (rail.height - height) / 2 : rail.start + rail.slot * (rail.lit + 0.5) - height / 2
        Behavior on y { enabled: !rail.horizontal; SpringAnimation { spring: 5; damping: 0.36; epsilon: 0.4 } }
        Behavior on x { enabled: rail.horizontal; SpringAnimation { spring: 5; damping: 0.36; epsilon: 0.4 } }
    }

    // A ring that fades from nothing into the voice spectrum, turning once
    // every couple of seconds: a spinner that doesn't nag. It turns as a
    // whole (an Animator), so nothing is redrawn but its angle; with
    // Settings → Animated tiles off it holds still.
    component ThinkingRing: Item {
        id: thinkingRing
        objectName: "thinkingRing"
        readonly property real thickness: 3
        opacity: rail.thinking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.enter; easing.type: Easing.InOutSine } }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillRule: ShapePath.OddEvenFill
                fillGradient: ConicalGradient {
                    centerX: thinkingRing.width / 2
                    centerY: thinkingRing.height / 2
                    angle: 90
                    GradientStop { position: 0.0; color: Qt.rgba(0.56, 0.34, 0.90, 0) }
                    GradientStop { position: 0.45; color: Qt.rgba(0.56, 0.34, 0.90, 0.55) }
                    GradientStop { position: 0.75; color: Theme.spectrum[2] }
                    GradientStop { position: 1.0; color: Theme.spectrum[3] }
                }
                PathAngleArc {
                    centerX: thinkingRing.width / 2; centerY: thinkingRing.height / 2
                    radiusX: thinkingRing.width / 2; radiusY: radiusX
                    startAngle: 0; sweepAngle: 360
                }
                PathAngleArc {
                    centerX: thinkingRing.width / 2; centerY: thinkingRing.height / 2
                    radiusX: thinkingRing.width / 2 - thinkingRing.thickness; radiusY: radiusX
                    startAngle: 0; sweepAngle: 360
                }
            }
        }
        RotationAnimator on rotation {
            objectName: "spin"
            running: thinkingRing.visible && Device.animatedTiles && !Device.idle
            from: 0
            to: 360
            duration: 2400
            loops: Animation.Infinite
        }
    }

    Repeater {
        model: rail.items
        delegate: Item {
            id: place
            required property var modelData
            required property int index
            readonly property bool active: index === rail.lit
            readonly property bool ask: modelData.screen < 0
            readonly property color ink: active ? Glass.ink : Theme.textMuted
            objectName: ask ? "railAsk" : "navItem"
            x: rail.horizontal ? rail.slot * index : 0
            y: rail.horizontal ? 0 : rail.start + rail.slot * index
            width: rail.horizontal ? rail.slot : rail.width
            height: rail.horizontal ? rail.height : rail.slot
            scale: tap.pressed ? 0.95 : 1
            Behavior on scale { NumberAnimation { duration: Theme.quick } }

            Column {
                id: face
                anchors.centerIn: parent
                spacing: rail.horizontal ? 3 : Theme.wide ? 10 : 7
                Icon {
                    id: glyph
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: place.modelData.icon
                    size: rail.horizontal ? 26 : Theme.wide ? 36 : 30
                    color: place.ink
                    Behavior on color { ColorAnimation { duration: Theme.quick } }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: place.modelData.label
                    color: place.ink
                    font.pixelSize: rail.horizontal && Theme.mini ? Theme.fontXs : Theme.wide ? Theme.fontSm : 18
                    font.weight: place.active ? Font.DemiBold : Font.Medium
                    Behavior on color { ColorAnimation { duration: Theme.quick } }
                }
            }
            Loader {
                active: place.ask
                x: face.x + glyph.x + glyph.width / 2 - width / 2
                y: face.y + glyph.y + glyph.height / 2 - height / 2
                width: glyph.width + 22
                height: width
                sourceComponent: ThinkingRing {}
            }
            // The count, on the glyph's top right corner.
            Rectangle {
                objectName: "badge"
                readonly property int count: place.ask || place.active ? 0 : rail.badges[place.modelData.screen] || 0
                visible: count > 0
                x: face.x + glyph.x + glyph.width - 8
                y: face.y - 10
                width: Math.max(height, badgeLabel.implicitWidth + 14)
                height: 26
                radius: height / 2
                color: Theme.danger
                Label {
                    id: badgeLabel
                    anchors.centerIn: parent
                    text: parent.count > 9 ? "9+" : parent.count
                    color: Theme.surface // white on the day's red, dark on the night's coral
                    font.pixelSize: Math.max(16, Theme.fontXs)
                    font.weight: Font.Bold
                }
            }
            TapHandler { id: tap; onTapped: place.ask ? rail.askRequested() : rail.selected(place.modelData.screen) }
        }
    }

    // A hairline over the bar, so it reads as a shelf under the page.
    Rectangle {
        visible: rail.horizontal
        width: parent.width
        height: 1
        color: Theme.divider
    }
}
