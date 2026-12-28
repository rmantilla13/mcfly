import QtQuick
import McFly
import McFly.Core

// A question an agent is waiting on (Store.asks), to answer: the question and
// its detail in full and a button per choice, the first the main one. A tap
// answers (Store.answer, with an undo on the bar). Later puts it off for half
// an hour (Store.putOffAsk); × only shuts the card, and it stays on Home.
// Several at once: the oldest first, then the next. Main.qml puts it over a
// dimmed page.
NoticeCard {
    id: card
    property var asks: []
    // The one showing, kept while the card fades away.
    property var ask: null
    onAsksChanged: {
        if (asks.length === 0)
            return
        // Its agent can send one again with other choices: those have just come up too.
        const asked = a => [a.id, a.question, a.choices].join()
        if (ask && asked(ask) !== asked(asks[0]))
            settle.restart()
        ask = asks[0]
    }
    // What has just come up takes no answer for a moment: a double tap can't give one unread,
    // nor shut it from beside the card (Main.qml).
    readonly property bool settling: settle.running
    onShownChanged: if (shown) settle.restart()
    Timer { id: settle; interval: 600 }

    shown: asks.length > 0
    icon: "chat"
    tint: ask && ask.agentColor ? ask.agentColor : Theme.accent
    heading: !ask ? "" : [ask.agentName ? qsTr("%1 asks").arg(ask.agentName) : qsTr("A question for you"),
                          ask.expiresLabel ? qsTr("open %1").arg(ask.expiresLabel) : ask.askedLabel,
                          asks.length > 1 ? qsTr("%1 more").arg(asks.length - 1) : ""].filter(s => !!s).join(" · ")
    title: ask ? ask.question : ""
    detail: ask ? ask.detail : ""
    url: ask ? ask.url || "" : ""

    Repeater {
        model: card.ask ? card.ask.choices : []
        delegate: PillButton {
            required property string modelData
            required property int index
            objectName: "askChoice" + index
            text: modelData
            fill: index === 0 ? Glass.primary : card.quiet
            ink: index === 0 ? "white" : Theme.text
            onClicked: if (!card.settling) Store.answer(card.ask.id, modelData)
        }
    }
    PillButton {
        objectName: "askLater"
        text: qsTr("Later")
        fill: card.face
        ink: Theme.textMuted
        onClicked: if (!card.settling) Store.putOffAsk(card.ask.id)
    }
}
