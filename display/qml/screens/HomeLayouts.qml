import QtQuick
import McFly
import McFly.Core

// Home in the layout this display chose (Settings → Screen, or the console's
// Customize; Device.homeLayout): today (HomeScreen, the time and what's next),
// bento (HomeBento, a grid of tiles) or assistant (HomeAssistant, McFly's
// summary first). Main.qml puts this where Home goes. Every layout takes
// `shown` and raises the same signals, so Main.qml doesn't know which one is
// up. Only the chosen layout exists; switching builds the new one.
Item {
    id: layouts

    property bool shown: true
    // Picked (Main.qml): the screens animate in on it (Reveal.qml).
    property bool isCurrent: true
    signal openScreen(int index, var row)
    signal openAssistant(string question)
    signal pushToTalk()
    signal openAsk()

    Loader {
        anchors.fill: parent
        sourceComponent: Device.homeLayout === "bento" ? bento
                       : Device.homeLayout === "assistant" ? assistantFirst
                       : today
    }

    Component {
        id: today
        HomeScreen {
            shown: layouts.shown
            isCurrent: layouts.isCurrent
            onOpenScreen: (index, row) => layouts.openScreen(index, row)
            onOpenAssistant: question => layouts.openAssistant(question)
            onPushToTalk: layouts.pushToTalk()
            onOpenAsk: layouts.openAsk()
        }
    }
    Component {
        id: bento
        HomeBento {
            shown: layouts.shown
            isCurrent: layouts.isCurrent
            onOpenScreen: (index, row) => layouts.openScreen(index, row)
            onOpenAssistant: question => layouts.openAssistant(question)
            onPushToTalk: layouts.pushToTalk()
            onOpenAsk: layouts.openAsk()
        }
    }
    Component {
        id: assistantFirst
        HomeAssistant {
            shown: layouts.shown
            isCurrent: layouts.isCurrent
            onOpenScreen: (index, row) => layouts.openScreen(index, row)
            onOpenAssistant: question => layouts.openAssistant(question)
            onPushToTalk: layouts.pushToTalk()
            onOpenAsk: layouts.openAsk()
        }
    }
}
