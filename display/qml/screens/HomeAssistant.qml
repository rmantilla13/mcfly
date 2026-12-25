import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Home with the assistant first (Settings → Screen → Home screen): McFly speaks
// before you ask. A dark card on the voice glow says what matters now
// (Glance.summary, put together from the feed in HomeGlance.cpp), offers the
// follow-ups to tap, and has the one big button to talk. Beside it, what's
// next and what needs you, or the day's glances with nothing waiting. Who
// answers (Claude or Grok) is in Settings.
//
// Mini: the card alone. Tall: the card on top, the rest under it.
Item {
    id: home
    // On screen and not covered (Main.qml via HomeLayouts): the glow only
    // moves while it is.
    property bool shown: true
    property bool isCurrent: true
    signal openScreen(int index, var row)
    signal openAssistant(string question)
    signal pushToTalk()
    signal openAsk()

    property date now: new Date()
    Timer { interval: 1000; running: home.visible; repeat: true; triggeredOnStart: true; onTriggered: home.now = new Date() }

    // Glance.summary (tests give their own).
    property var summary: Glance.summary

    component SpeakingCard: Rectangle {
        id: card
        objectName: "speakingCard"
        readonly property int pad: Theme.mini ? 20 : 40
        // No NeedsList beside it at Mini: the question is answered from here.
        readonly property bool asked: Theme.mini && Store.asks.length > 0
        radius: Theme.mini ? Theme.radius : 36
        color: "#1B1A1F"
        clip: true

        SpectrumGlow {
            anchors.fill: parent
            kind: "screen"
            cornerRadius: card.radius
            ambient: true
            intensity: 0.7
            active: home.shown
            processing: AI.busy
            level: Voice.level
            speaking: Voice.state === "speaking"
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: card.pad
            spacing: Theme.mini ? 10 : 24

            Label {
                Layout.fillWidth: true
                text: Qt.formatTime(home.now, "h:mm AP") + ", " + Qt.formatDate(home.now, "dddd")
                color: "#B8B5BF"
                font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                elide: Text.ElideRight
            }
            // What matters now, as large as it can be whole in the room the
            // rest leaves it.
            Label {
                objectName: "headline"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: 0
                text: home.summary.headline || ""
                color: "white"
                font.pixelSize: Theme.mini ? Theme.fontLg : Theme.wide ? 56 : 44
                font.weight: Font.Medium
                font.letterSpacing: -0.5
                fontSizeMode: Text.Fit
                minimumPixelSize: Theme.mini ? 18 : 24
                lineHeight: 1.16
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            // The follow-ups.
            Flow {
                Layout.fillWidth: true
                spacing: 12
                Repeater {
                    model: card.asked ? [qsTr("Answer %1").arg(Store.asks[0].agentName)] : (home.summary.chips || []).slice(0, Theme.mini || Theme.tall ? 1 : 2)
                    delegate: Rectangle {
                        id: chip
                        required property string modelData
                        // A long one takes a second line; it is never cut.
                        width: Math.min(chipLabel.implicitWidth + 48, card.width - 2 * card.pad)
                        height: Math.max(Theme.touchTarget, chipLabel.implicitHeight + 24)
                        radius: Theme.touchTarget / 2
                        color: Qt.rgba(1, 1, 1, chipTap.pressed ? 0.2 : 0.1)
                        Label {
                            id: chipLabel
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 48)
                            text: chip.modelData
                            color: "white"
                            font.pixelSize: Theme.fontSm
                            wrapMode: Text.Wrap
                        }
                        TapHandler { id: chipTap; onTapped: card.asked ? home.openAsk() : home.openAssistant(chip.modelData) }
                    }
                }
            }
            // The one button: talk (or type, without the voice service).
            RowLayout {
                Layout.fillWidth: true
                spacing: 20
                Rectangle {
                    objectName: "talkButton"
                    implicitWidth: Theme.mini ? 64 : 92
                    implicitHeight: implicitWidth
                    radius: width / 2
                    color: "white"
                    Icon { anchors.centerIn: parent; name: Voice.available ? "mic" : "chat"; size: Theme.mini ? 26 : 36; color: "#1B1A1F" }
                    TapHandler { onTapped: Voice.available ? home.pushToTalk() : home.openAssistant("") }
                }
                Label {
                    Layout.fillWidth: true
                    text: !Voice.available ? qsTr("Tap to ask McFly")
                          : Voice.wakewordEnabled && Voice.wakewordLabel ? qsTr("Tap to talk, or say “%1”").arg(Voice.wakewordLabel)
                          : qsTr("Tap to talk")
                    color: "#E4E1EA"
                    font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        columns: Theme.tall ? 1 : 2
        columnSpacing: Theme.spacing + 8
        rowSpacing: Theme.spacing

        SpeakingCard { Layout.fillWidth: true; Layout.fillHeight: true }

        ColumnLayout {
            id: beside
            visible: !Theme.mini && (!!Store.ahead.next.title || Store.needs.length > 0 || glances.rows.length > 0)
            Layout.fillWidth: Theme.tall
            Layout.fillHeight: !Theme.tall
            Layout.minimumHeight: 0
            Layout.preferredWidth: Theme.wide ? 640 : 428
            Layout.maximumWidth: Theme.tall ? Infinity : Layout.preferredWidth
            spacing: Theme.spacing
            NextCard {
                id: nextCard
                visible: !!event.title
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                minuteMs: Math.floor(home.now.getTime() / 60000) * 60000
                active: home.shown
                onClicked: home.openScreen(6, Store.ahead.next)
            }
            NeedsList {
                Layout.fillWidth: true
                // What the cards round it leave of the page.
                room: Theme.tall ? 360 : home.height - 2 * Theme.pageMargin - (nextCard.visible ? nextCard.implicitHeight + beside.spacing : 0)
                                         - (glances.visible ? glances.implicitHeight + beside.spacing : 0)
                onOpenAsk: home.openAsk()
                onOpenScreen: (index, row) => home.openScreen(index, row)
            }
            Glances {
                id: glances
                visible: rows.length > 0 && (Theme.wide || Store.needs.length === 0)
                vertical: true
                Layout.fillWidth: true
                onOpenScreen: index => home.openScreen(index, null)
            }
            Item { visible: !Theme.tall; Layout.fillHeight: true }
        }
    }
}
