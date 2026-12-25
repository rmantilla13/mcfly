import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Briefs: what McFly and the agents wrote, newest first. The latest is the one
// big thing, with its first lines; the earlier ones are rows under their day. A
// tap opens one as a page; on Wide it reads beside the list instead. The reader
// sets a brief's points ("- " lines) apart, each on a dot, where they fall in
// the body.
Item {
    id: briefs
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true

    // The one open, by id: a sync that adds one on top doesn't swap the text
    // being read. None picked: the latest.
    property string selected: ""
    readonly property var current: Store.briefs.find(b => b.id === selected) || Store.briefs[0] || ({})
    onCurrentChanged: {
        if (selected.length > 0 && current.id !== selected) // it expired: back to the list
            md.closeDetail()
    }
    function pick(index) {
        selected = Store.briefs[index].id
        reader.contentY = 0
        md.open()
    }
    function closeDetail() {
        md.closeDetail()
        list.contentY = 0
        if (md.paned)
            selected = ""
    }
    // Arrived in the last hour. Store.nowAngle moves each minute, so it is asked again then.
    function isNew(brief) { return Store.nowAngle >= 0 && Date.now() - (brief.publishedMs || 0) < 3600000 }

    Reveal { id: rv; shown: briefs.isCurrent }

    // A brief's words in order: paragraphs, and runs of points, each on a dot.
    // Its Markdown (bold, headings) is kept.
    component BriefWords: ColumnLayout {
        id: words
        property var brief: ({})
        property int size: Theme.mini ? Theme.fontSm : Theme.fontMd
        spacing: Theme.mini ? 12 : 20
        Repeater {
            model: words.brief.blocks || []
            delegate: ColumnLayout {
                id: block
                required property var modelData
                Layout.fillWidth: true
                spacing: Theme.mini ? 8 : 12
                Prose {
                    visible: block.modelData.kind === "paragraph"
                    text: block.modelData.text || ""
                    font.pixelSize: words.size
                }
                Repeater {
                    model: block.modelData.items || []
                    delegate: RowLayout {
                        id: point
                        required property string modelData
                        Layout.fillWidth: true
                        spacing: Theme.mini ? 12 : 16
                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: Math.round(words.size * 0.68) - 4
                            implicitWidth: 8; implicitHeight: 8; radius: 4
                            color: Theme.textMuted
                        }
                        Prose { text: point.modelData; font.pixelSize: words.size }
                    }
                }
            }
        }
    }
    component Prose: Text {
        Layout.fillWidth: true
        textFormat: Text.MarkdownText
        color: Theme.text
        linkColor: Theme.text // a link leads nowhere on this panel
        font.family: Theme.fontFamily
        lineHeight: 1.35
        wrapMode: Text.WordWrap
    }
    // Where more is under an edge, it fades into what is behind it.
    component Fade: Rectangle {
        property color into: Theme.background
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(into.r, into.g, into.b, 0) }
            GradientStop { position: 1; color: into }
        }
    }

    MasterDetail {
        id: md
        anchors.fill: parent
        masterFixed: true
        hasDetail: !!briefs.current.id
        detailTitle: briefs.current.title || ""
        detailSubtitle: [briefs.current.agentName, briefs.current.kindLabel, briefs.current.dayLabel, briefs.current.timeLabel].filter(t => !!t).join(" · ")

        master: ColumnLayout {
            anchors.fill: parent
            spacing: Theme.mini ? 8 : 16
            ScreenHeader { Layout.fillWidth: true; title: qsTr("Briefs") }
            Item {
                visible: Store.briefs.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                // Past the margins, as RowList: a pressed row has room round its words.
                readonly property int bleed: Theme.mini ? 12 : 16
                Layout.leftMargin: -bleed
                Layout.rightMargin: -bleed
                ListView {
                    id: list
                    objectName: "briefList"
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Store.briefs
                    delegate: Column {
                        id: entry
                        required property var modelData
                        required property int index
                        // The latest, large; on Wide it is already open beside the list.
                        readonly property bool lead: index === 0 && !md.paned
                        readonly property bool chosen: md.paned && modelData.id === briefs.current.id
                        readonly property bool fresh: briefs.isNew(modelData)
                        readonly property bool firstOfDay: index === (md.paned ? 0 : 1)
                                                           || index > 0 && Store.briefs[index - 1].dayLabel !== modelData.dayLabel
                        width: ListView.view.width
                        opacity: rv.at(index)
                        transform: Translate { y: rv.rise(entry.index) }
                        SectionLabel {
                            visible: !entry.lead && entry.firstOfDay
                            x: list.parent.bleed
                            width: entry.width - 2 * x
                            topPadding: entry.index === 0 ? 0 : Theme.mini ? 16 : 32
                            text: entry.modelData.dayLabel
                        }
                        Loader {
                            active: entry.lead
                            visible: active
                            x: list.parent.bleed
                            width: entry.width - 2 * x
                            sourceComponent: Lead { brief: entry.modelData; fresh: entry.fresh }
                        }
                        ListRow {
                            objectName: "briefRow"
                            visible: !entry.lead
                            width: entry.width
                            inset: list.parent.bleed
                            last: entry.index === list.count - 1 || Store.briefs[entry.index + 1].dayLabel !== entry.modelData.dayLabel
                            chosen: entry.chosen
                            title: entry.modelData.title
                            detail: entry.modelData.summary
                            value: entry.fresh ? qsTr("New, %1").arg(entry.modelData.timeLabel) : entry.modelData.timeLabel
                            valueColor: entry.fresh ? Glass.ink : Theme.textMuted
                            onClicked: briefs.pick(entry.index)
                            Label {
                                visible: entry.modelData.kind === "alert"
                                text: qsTr("Alert")
                                color: Theme.danger
                                font.pixelSize: Theme.mini ? Theme.fontXs : Theme.fontSm
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
                Fade { width: parent.width; height: 24; rotation: 180; visible: !list.atYBeginning }
                Fade { width: parent.width; height: 24; anchors.bottom: parent.bottom; visible: !list.atYEnd }
            }
            EmptyState {
                visible: Store.briefs.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "brief"
                text: qsTr("No briefs yet")
                hint: qsTr("A Grok bot writes one on a schedule, and any agent can send them.")
                url: "https://mcfly.bot/bots"
                action: qsTr("Make a Grok bot")
                caption: qsTr("Scan to make one on your phone: what to ask Grok, and when.")
            }
        }

        detail: FocusFlickable {
            id: reader
            objectName: "briefReader"
            anchors.fill: parent
            fadeColor: Theme.background
            contentHeight: body.implicitHeight
            BriefWords {
                id: body
                width: Math.min(parent.width, Theme.readWidth)
                brief: briefs.current
            }
        }
    }

    // The latest brief: what it is and when, then about five lines of it.
    component Lead: Rectangle {
        id: lead
        objectName: "latestBrief"
        property var brief: ({})
        property bool fresh: false
        readonly property int pad: Theme.mini ? 16 : 28
        readonly property int room: Math.round((Theme.mini ? Theme.fontSm : Theme.fontMd) * 1.35 * 1.25 * 5)
        implicitHeight: glimpse.y + glimpse.height + pad
        radius: Theme.radius
        color: Theme.surface
        scale: leadTap.pressed ? 0.985 : 1
        Behavior on scale { NumberAnimation { duration: Theme.quick } }
        RowLayout {
            id: line
            x: lead.pad
            y: lead.pad
            width: parent.width - 2 * lead.pad
            spacing: 20
            // On the title's first line, however many it takes.
            Label {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignBaseline
                text: lead.brief.title || ""
                color: Theme.text
                font.pixelSize: Theme.fontMd
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Label {
                Layout.alignment: Qt.AlignBaseline
                visible: lead.brief.kind === "alert"
                text: qsTr("Alert")
                color: Theme.danger
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
            }
            Label {
                Layout.alignment: Qt.AlignBaseline
                text: lead.fresh ? qsTr("New, %1").arg(lead.brief.timeLabel) : lead.brief.whenLabel || ""
                color: lead.fresh ? Glass.ink : Theme.textMuted
                font.pixelSize: Theme.fontSm
            }
        }
        Item {
            id: glimpse
            x: lead.pad
            y: line.y + line.height + (Theme.mini ? 8 : 16)
            width: parent.width - 2 * lead.pad
            height: Math.min(words.implicitHeight, lead.room)
            clip: true
            BriefWords {
                id: words
                width: parent.width
                brief: lead.brief
            }
            Fade { visible: words.implicitHeight > lead.room; into: lead.color; width: parent.width; height: 48; anchors.bottom: parent.bottom }
        }
        TapHandler { id: leadTap; onTapped: briefs.pick(0) }
    }
}
