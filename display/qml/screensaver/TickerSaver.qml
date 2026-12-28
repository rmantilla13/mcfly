import QtQuick
import QtQuick.Controls
import McFly
import McFly.Core

// Ticker: the clock in the middle with the date and what's next, over a band
// that rolls the markets and today's headlines from right to left. The band
// moves on the saver's clock (MotionClock), on the frames the backdrop
// already draws, so it eases off with the rest. With no quotes and no
// stories there is no band.
SaverBase {
    id: s
    readonly property var items: Store.quotes.slice(0, 8).map(q => ({ text: q.symbol + "  " + q.priceLabel, tail: q.pctLabel, up: q.up }))
        .concat(Store.stories.slice(0, 6).map(n => ({ text: n.headline, tail: "", up: true })))
    readonly property int speed: 30   // px a second
    readonly property int gap: Theme.mini ? 36 : 56

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: band.visible ? -band.height / 2 : 0
        spacing: Theme.mini ? 2 : 8
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: s.dateText
            color: s.ink
            font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
            font.weight: Font.Medium
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: s.clockText
            color: s.ink
            readonly property real px: Math.min(s.room.height * 0.42, s.room.width * 0.24)
            font.pixelSize: px
            renderTypeQuality: Text.VeryHighRenderTypeQuality
            font.weight: Font.DemiBold
            font.letterSpacing: -px * 0.04
            rightPadding: px * 0.04 // the spacing after the last digit, or the time sits right of the middle
            lineHeight: 0.95
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: text.length > 0
            text: s.nextLine
            color: s.ink
            font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    Rectangle {
        id: band
        visible: s.items.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.mini ? 56 : 84
        radius: height / 2
        color: s.cardFill

        MotionClock { id: roll; objectName: "roll"; playing: band.visible; fps: s.fps }
        // Short of the round ends, where the words would run past the band.
        Item {
            anchors.fill: parent
            anchors.leftMargin: band.radius * 0.6
            anchors.rightMargin: band.radius * 0.6
            clip: true
            Row {
                id: strip
                // Enough copies of the items to cover the band and one more to roll into.
                readonly property int copies: Math.ceil(band.width / Math.max(1, s.items.length * 140)) + 1
                readonly property real period: (width + spacing) / copies
                anchors.verticalCenter: parent.verticalCenter
                x: period > 0 ? -Math.round((roll.time * s.speed) % period) : 0
                spacing: s.gap
                Repeater {
                    model: strip.copies * s.items.length
                    delegate: Row {
                        required property int index
                        readonly property var item: s.items[index % s.items.length]
                        spacing: 12
                        Label { text: parent.item.text; color: s.cardInk; font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd; font.weight: Font.Medium }
                        Label {
                            visible: text.length > 0
                            text: parent.item.tail
                            color: parent.item.up ? s.gain : s.loss
                            font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }
}
