import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// News: what happened, the lead story first and the rest as rows under their
// sections. A tap opens a story as a page: its summary and key points or the
// full article (Reader), with the page's pictures and videos, and a code that
// opens it on a phone. The other reports, and whose they are, are one tap
// away behind "Older reports".
Item {
    id: news
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true
    property var story: ({})
    readonly property bool storyOpen: !!story.headline
    property bool reportsOpen: false
    readonly property var hero: Store.news.hero || ({})
    readonly property var others: Store.news.others || []
    readonly property bool older: Store.newsSource !== "" || (Store.newsReports.length > 0 && Store.newsReports[0].id !== Store.news.id)

    // Idle, or the nav item tapped again: the newest report, nothing over it.
    function closeStory() {
        story = ({})
        reportsOpen = false
        Store.showSource("")
        Store.showReport("")
        list.contentY = 0
    }
    // Home and the savers read the same report: an older one goes with the page.
    onIsCurrentChanged: if (!isCurrent && older) closeStory()
    // The newest is asked for as "", so the page follows the next one that arrives.
    function pickReport(id) {
        Store.showReport(id === Store.newsReports[0].id ? "" : id)
        reportsOpen = false
        list.contentY = 0
    }

    // --story: the lead story opens once the report is in, the first time.
    property bool leadPending: typeof startStory !== "undefined" && startStory === true
    function openLead() {
        if (leadPending && hero.headline) {
            leadPending = false
            story = hero
        }
    }
    onHeroChanged: openLead()
    Component.onCompleted: openLead()

    Reveal { id: rv; shown: news.isCurrent }

    // A picture with round corners. They are covered in the colour behind it
    // (a ring, thick enough to reach past each corner): a rounded clip would
    // take a layer per picture.
    component Photo: Item {
        id: photo
        property alias source: image.source
        property alias status: image.status
        // Width over height, once the picture is in.
        readonly property real shape: image.status === Image.Ready && image.implicitHeight > 0 ? image.implicitWidth / image.implicitHeight : 0
        // Decoded near the size it is drawn at, not the source's.
        property int decodeWidth: Math.max(1, Math.round(width * 1.5))
        property int radius: Theme.radiusSm
        property color behind: Theme.background
        clip: true
        Rectangle { anchors.fill: parent; color: Theme.surface }
        Image {
            id: image
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: photo.decodeWidth
        }
        Rectangle {
            readonly property int reach: Math.ceil(photo.radius / 2)
            anchors.fill: parent
            anchors.margins: -reach
            radius: photo.radius + reach
            color: "transparent"
            border.width: reach
            border.color: photo.behind
        }
    }

    // The lead story: its picture beside the words (over them on Tall), or
    // the words alone on a surface.
    component Lead: Item {
        id: lead
        property var story: ({})
        readonly property bool pictured: Theme.pictures && !!story.imageUrl && cover.status !== Image.Error
        signal clicked()
        readonly property int pad: pictured ? 0 : Theme.mini ? 16 : 28
        implicitHeight: face.implicitHeight + 2 * pad
        scale: leadTap.pressed ? 0.985 : 1
        Behavior on scale { NumberAnimation { duration: Theme.quick } }
        Rectangle { visible: !lead.pictured; anchors.fill: parent; radius: Theme.radius; color: Theme.surface }
        GridLayout {
            id: face
            x: lead.pad
            y: lead.pad
            width: parent.width - 2 * lead.pad
            columns: Theme.tall ? 1 : 2
            columnSpacing: 32
            rowSpacing: 20
            Photo {
                id: cover
                visible: lead.pictured
                Layout.alignment: Qt.AlignTop // a headline taller than the picture starts level with it
                Layout.preferredWidth: Theme.tall ? lead.width : Math.round(lead.width * 0.52)
                Layout.preferredHeight: Math.round(Layout.preferredWidth * 9 / 16)
                source: Theme.pictures ? lead.story.imageUrl || "" : ""
                radius: Theme.radius
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.mini ? 4 : 10
                SectionLabel { Layout.fillWidth: true; text: lead.story.sectionName || "" }
                Label {
                    Layout.fillWidth: true
                    text: lead.story.headline || ""
                    color: Theme.text
                    font.pixelSize: Theme.fontLg
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                    lineHeight: 1.05
                }
                Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: lead.story.takeaway || ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSm
                    wrapMode: Text.WordWrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    lineHeight: 1.2
                }
                SectionLabel { Layout.fillWidth: true; text: lead.story.sourceDomain || "" }
            }
        }
        TapHandler { id: leadTap; onTapped: lead.clicked() }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin
        spacing: Theme.mini ? 8 : 16
        ScreenHeader {
            Layout.fillWidth: true
            title: Store.news.agentName || qsTr("News")
            subtitle: Store.stories.length > 0 ? qsTr("%1, %2").arg(Store.news.dayLabel || Store.news.displayDate).arg(Store.news.countLabel) : ""
            backVisible: news.older
            onBack: news.closeStory()
            PillButton {
                visible: Store.newsReports.length > 1 || Store.newsSources.length > 1
                text: Store.newsSources.length > 1 ? qsTr("All reports") : qsTr("Older reports")
                fill: Theme.surface
                ink: Theme.text
                onClicked: news.reportsOpen = true
            }
        }
        RowList {
            id: list
            objectName: "storyList"
            visible: Store.stories.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Lead {
                objectName: "leadStory"
                x: list.bleed
                width: list.width - 2 * list.bleed
                story: news.hero
                opacity: rv.at(0)
                transform: Translate { y: rv.rise(0) }
                onClicked: news.story = news.hero
            }
            Repeater {
                model: news.others
                delegate: Column {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property var next: news.others[index + 1]
                    width: list.width
                    opacity: rv.at(index + 1)
                    transform: Translate { y: rv.rise(entry.index + 1) }
                    // The section's name, where it changes.
                    SectionLabel {
                        visible: entry.index === 0 || news.others[entry.index - 1].sectionName !== entry.modelData.sectionName
                        x: list.bleed
                        width: entry.width - 2 * list.bleed
                        topPadding: Theme.mini ? 16 : 32
                        text: entry.modelData.sectionName || ""
                    }
                    ListRow {
                        objectName: "storyRow"
                        width: entry.width
                        inset: list.bleed
                        last: !entry.next || entry.next.sectionName !== entry.modelData.sectionName
                        title: entry.modelData.headline || ""
                        detail: entry.modelData.sourceDomain || ""
                        onClicked: news.story = entry.modelData
                        leading: Photo {
                            visible: Theme.pictures && !!entry.modelData.imageUrl && status !== Image.Error
                            width: 128
                            height: 84
                            source: Theme.pictures ? entry.modelData.imageUrl || "" : ""
                        }
                    }
                }
            }
        }
        EmptyState {
            visible: Store.stories.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon: "news"
            text: qsTr("Today's report hasn't arrived yet")
            hint: qsTr("A Grok bot can write you one every morning.")
            url: "https://mcfly.bot/bots"
            action: qsTr("Make a Grok bot")
            caption: qsTr("Scan to make one on your phone: what to ask Grok, and when.")
        }
    }

    // ---- Every report, newest first, and whose. A page over the list on every
    // panel, as a story is: beside it, even Wide would leave one too narrow.

    PushedPage {
        open: news.reportsOpen
        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.mini ? 8 : 16
            ScreenHeader {
                Layout.fillWidth: true
                title: qsTr("Reports")
                backVisible: true
                onBack: news.reportsOpen = false
            }
            ChipRow {
                visible: Store.newsSources.length > 1
                Layout.fillWidth: true
                model: [{ id: "", label: qsTr("All") }].concat(Store.newsSources.map(s => ({ id: s.id, label: s.name })))
                current: Store.newsSource
                onPicked: id => { Store.showSource(id); reports.contentY = 0; list.contentY = 0 }
            }
            RowList {
                id: reports
                objectName: "reportList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Repeater {
                    model: Store.newsReports
                    delegate: ListRow {
                        objectName: "reportRow"
                        required property var modelData
                        required property int index
                        width: reports.width
                        inset: reports.bleed
                        last: index === Store.newsReports.length - 1
                        chosen: modelData.id === Store.news.id
                        readonly property string day: modelData.dayLabel || modelData.displayDate || ""
                        readonly property bool named: Store.newsSources.length > 1 && !!modelData.agentName
                        title: named ? modelData.agentName : day
                        detail: named ? day : ""
                        value: modelData.countLabel
                        valueColor: Theme.textMuted
                        onClicked: news.pickReport(modelData.id)
                    }
                }
            }
        }
    }

    // ---- A story.

    // Its article, from Reader (C++): the assistant's summary and key points
    // with the page's pictures and videos, or the full story with them in
    // place. Summary or full story lasts the session.
    property string readMode: "summary"
    readonly property var article: Reader.article
    readonly property bool fullShown: readMode === "full" && !!article.hasFullStory
    readonly property int textSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
    onReadModeChanged: reader.contentY = 0
    // The story on the page: the last one opened, while it fades out too.
    property var told: ({})
    onStoryChanged: {
        codeShown = false
        reader.contentY = 0
        if (story.headline) {
            told = story
            Reader.open(story)
        } else {
            Reader.close()
        }
    }

    // The code for a phone: the article's, or the video's last tapped. It
    // stands at the top; putting it away goes back to where one was reading.
    property bool codeShown: false
    property string qrUrl: ""
    property real place: 0
    function showCode(url) {
        if (!codeShown)
            place = reader.contentY
        qrUrl = url
        codeShown = true
        reader.contentY = 0
    }
    function hideCode() {
        codeShown = false
        reader.contentY = place
    }
    // "Scan the code to read it": then it is there to scan.
    readonly property string note: article.note || ""
    onNoteChanged: if (note.length > 0 && told.url) showCode("")

    // The page's picture, or with the summary Grok's picture of the story.
    readonly property bool drawn: !fullShown && !!article.illustration
    readonly property string leadImage: article.leadImage || told.imageUrl || ""
    readonly property string picture: !Theme.pictures ? "" : drawn ? article.illustration
        : fullShown && (article.blocks || []).some(b => b.url === leadImage) ? "" : leadImage
    readonly property var media: fullShown || !Theme.pictures ? []
        : (article.media || []).filter(m => m.type === "video" || m.url !== picture).slice(0, Theme.wide ? 3 : 2)

    // White words on a picture.
    component Caption: Label {
        color: "white"
        font.pixelSize: Theme.fontXs
        font.weight: Font.DemiBold
        leftPadding: 12; rightPadding: 12; topPadding: 5; bottomPadding: 5
        background: Rectangle { radius: height / 2; color: Qt.rgba(0, 0, 0, 0.55) }
    }
    component Prose: Label {
        color: Theme.text
        font.pixelSize: news.textSize
        wrapMode: Text.WordWrap
        lineHeight: 1.3
    }
    component Quiet: Label {
        visible: text.length > 0
        color: Theme.textMuted
        font.pixelSize: Theme.fontXs
        wrapMode: Text.WordWrap
    }
    // A video: its poster with a play mark. Tapped, the code opens it on a phone.
    component VideoTile: Item {
        id: tile
        property var block: ({})
        readonly property bool onCode: news.codeShown && news.qrUrl.length > 0 && news.qrUrl === block.url
        Photo {
            anchors.fill: parent
            source: Theme.pictures ? tile.block.poster || "" : ""
        }
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSm
            color: Qt.rgba(0, 0, 0, 0.22)
            border.width: tile.onCode ? 3 : 0
            border.color: Theme.accent
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(76, parent.height * 0.5); height: width; radius: width / 2
            color: Qt.rgba(0, 0, 0, 0.5)
            Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; name: "play"; size: parent.width * 0.42; color: "white" }
        }
        Caption {
            anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 12
            text: tile.onCode ? qsTr("On the code") : tile.block.label || qsTr("Video")
        }
        TapHandler { onTapped: news.showCode(tile.block.url || "") }
    }

    PushedPage {
        open: news.storyOpen
        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.mini ? 8 : 16
            ScreenHeader {
                Layout.fillWidth: true
                title: news.told.sectionName || news.told.sourceDomain || ""
                backVisible: true
                onBack: news.story = ({})
                PillButton {
                    visible: !!news.told.url
                    text: news.codeShown ? qsTr("Hide the code") : qsTr("On your phone")
                    fill: Theme.surface
                    ink: Theme.text
                    onClicked: news.codeShown ? news.hideCode() : news.showCode("")
                }
                PillButton {
                    visible: !!news.article.hasFullStory
                    text: news.fullShown ? qsTr("Summary") : qsTr("Full story")
                    fill: news.fullShown ? Theme.surface : Glass.primary
                    ink: news.fullShown ? Theme.text : "white"
                    onClicked: news.readMode = news.fullShown ? "summary" : "full"
                }
            }
            FocusFlickable {
                id: reader
                objectName: "storyReader"
                Layout.fillWidth: true
                Layout.fillHeight: true
                fadeColor: Theme.background
                contentHeight: page.implicitHeight
                ColumnLayout {
                    id: page
                    width: reader.width
                    spacing: Theme.mini ? 12 : 24

                    QrPanel {
                        objectName: "storyCode"
                        visible: news.codeShown
                        Layout.fillWidth: true
                        url: news.qrUrl || news.told.url || ""
                        title: news.qrUrl ? qsTr("Watch it on your phone") : qsTr("Read it on your phone")
                        caption: news.qrUrl ? qsTr("Point the camera at the code to open the video.")
                               : news.note || qsTr("Point the camera at the code to open the article.")
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.mini ? 4 : 12
                        Label {
                            objectName: "storyHeadline"
                            Layout.fillWidth: true
                            text: news.told.headline || ""
                            color: Theme.text
                            font.pixelSize: Theme.mini || Theme.tall ? Theme.fontLg : Theme.fontXl
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                            lineHeight: 1.05
                        }
                        Quiet {
                            Layout.fillWidth: true
                            text: [news.article.byline || news.told.sourceDomain || "", news.article.readingTime || ""].filter(t => t.length > 0).join(" · ")
                            font.pixelSize: Theme.fontSm
                        }
                    }
                    // The words, and the picture at their right (over them on Tall).
                    GridLayout {
                        Layout.fillWidth: true
                        columns: Theme.paned ? 2 : 1
                        columnSpacing: 40
                        rowSpacing: 24
                        Photo {
                            id: art
                            visible: news.picture.length > 0 && status !== Image.Error
                            Layout.column: Theme.paned ? 1 : 0
                            Layout.row: 0
                            Layout.alignment: Qt.AlignTop
                            // On Wide, all the words leave it.
                            Layout.preferredWidth: Theme.paned ? Math.max(Math.round(reader.width * 0.37), reader.width - Theme.readWidth - 40) : reader.width
                            Layout.preferredHeight: Math.round(Layout.preferredWidth * (news.drawn ? 3 / 4 : 9 / 16))
                            source: news.picture
                            radius: Theme.radius
                            Caption {
                                anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 14
                                visible: news.drawn
                                text: news.article.illustrationBy || ""
                            }
                        }
                        ColumnLayout {
                            Layout.column: 0
                            Layout.row: Theme.paned ? 0 : 1
                            Layout.alignment: Qt.AlignTop
                            Layout.fillWidth: true
                            Layout.maximumWidth: Theme.readWidth
                            spacing: Theme.mini ? 12 : 20

                            // The summary, or the takeaway until there's one.
                            Prose {
                                Layout.fillWidth: true
                                visible: !news.fullShown && text.length > 0
                                text: news.article.summary || news.told.takeaway || ""
                                font.pixelSize: Theme.fontMd
                            }
                            Quiet {
                                Layout.fillWidth: true
                                text: Reader.state === "loading" ? qsTr("Reading the article…") : news.article.working || ""
                                font.pixelSize: Theme.fontSm
                            }
                            ColumnLayout {
                                visible: !news.fullShown && points.count > 0
                                Layout.fillWidth: true
                                spacing: Theme.mini ? 6 : 12
                                SectionLabel { Layout.fillWidth: true; text: qsTr("Key points") }
                                Repeater {
                                    id: points
                                    model: news.article.points || []
                                    delegate: RowLayout {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        spacing: Theme.mini ? 12 : 16
                                        Rectangle {
                                            Layout.alignment: Qt.AlignTop
                                            Layout.topMargin: Math.round(news.textSize * 0.65) - 4
                                            implicitWidth: 8; implicitHeight: 8; radius: 4
                                            color: Theme.textMuted
                                        }
                                        Prose { Layout.fillWidth: true; text: parent.modelData }
                                    }
                                }
                            }
                            // The page's pictures and videos, a row of them.
                            RowLayout {
                                visible: news.media.length > 0
                                Layout.fillWidth: true
                                spacing: 12
                                Repeater {
                                    model: news.media
                                    delegate: Loader {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        Layout.maximumWidth: 420
                                        Layout.preferredHeight: Math.round(width * 9 / 16)
                                        sourceComponent: modelData.type === "video" ? videoThumb : imageThumb
                                        onLoaded: item.block = modelData
                                    }
                                }
                            }
                            // The full story, block by block.
                            Repeater {
                                model: news.fullShown ? news.article.blocks || [] : []
                                delegate: Loader {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    visible: status !== Loader.Null
                                    sourceComponent: modelData.type === "h" ? headingBlock
                                                   : modelData.type === "quote" ? quoteBlock
                                                   : modelData.type === "image" ? (Theme.pictures ? imageBlock : null)
                                                   : modelData.type === "video" ? videoBlock
                                                   : textBlock
                                    onLoaded: item.block = modelData
                                }
                            }
                            Quiet { Layout.fillWidth: true; text: news.article.summaryBy || "" }
                            // On the code's panel while that is up.
                            Quiet { Layout.fillWidth: true; visible: text.length > 0 && !news.codeShown; text: news.note }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: textBlock
        Prose {
            property var block: ({})
            text: block.text || ""
        }
    }
    Component {
        id: headingBlock
        Prose {
            property var block: ({})
            text: block.text || ""
            font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontMd + 2
            font.weight: Font.DemiBold
            lineHeight: 1.1
            topPadding: 12
        }
    }
    Component {
        id: quoteBlock
        Item {
            id: quote
            property var block: ({})
            implicitHeight: quoteWords.implicitHeight
            Rectangle { width: 4; height: parent.height; radius: 2; color: Theme.divider }
            ColumnLayout {
                id: quoteWords
                anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 20
                spacing: 4
                Prose { Layout.fillWidth: true; text: quote.block.text || ""; font.italic: true }
                Quiet { Layout.fillWidth: true; text: quote.block.cite || "" }
            }
        }
    }
    Component {
        id: imageBlock
        ColumnLayout {
            id: figure
            property var block: ({})
            spacing: 8
            visible: inline.status !== Image.Error
            // Whole, in its own shape; nothing until it's in.
            Photo {
                id: inline
                readonly property real wide: Math.min(figure.width, reader.height * 0.8 * shape)
                Layout.preferredWidth: wide
                Layout.preferredHeight: shape > 0 ? wide / shape : 0
                decodeWidth: 1200
                source: figure.block.url || ""
            }
            Quiet { Layout.fillWidth: true; text: figure.block.caption || "" }
        }
    }
    Component {
        id: videoBlock
        ColumnLayout {
            id: clipBlock
            property var block: ({})
            spacing: 8
            VideoTile {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.pictures ? Math.min(width * 9 / 16, 340) : 72
                block: clipBlock.block
            }
            Quiet { Layout.fillWidth: true; text: clipBlock.block.caption || "" }
        }
    }
    Component {
        id: imageThumb
        Photo { property var block: ({}); source: block.url || "" }
    }
    Component {
        id: videoThumb
        VideoTile {}
    }
}
