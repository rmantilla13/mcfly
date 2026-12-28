import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import McFly
import McFly.Core

// Projects: what the agents are working on, a row each with the one line that
// matters about it (the store's `line`). It opens on the few that matter now
// (Store.currentProjects); a chip per status has the rest. A tap opens one:
// the stage it is in, what comes next in full, and what happened, newest first.
Item {
    id: projects
    property bool shown: true
    // The page picked, under the assistant panel too: it settles in as
    // this turns true, not again when the panel goes.
    property bool isCurrent: true

    // "now", or a status with projects in it.
    property string filter: "now"
    readonly property var filters: (Store.currentProjects.length > 0 ? [{ id: "now", label: qsTr("Now") }] : []).concat(
        Store.projectGroups.filter(g => g.count > 0).map(g => ({ id: g.status, label: g.label + " " + g.count,
                                                                 color: g.status === "blocked" ? Theme.danger : undefined })))
    readonly property string showing: filters.some(f => f.id === filter) ? filter : filters.length > 0 ? filters[0].id : ""
    readonly property var rows: showing === "now" ? Store.currentProjects
                                                  : (Store.projectGroups.find(g => g.status === showing) || { projects: [] }).projects

    // The one open; read beside the list, so a sync brings it up to date.
    property string selected: ""
    readonly property var current: Store.projects.length > 0 && Store.project(selected).id ? Store.project(selected) : rows[0] || ({})
    onCurrentChanged: if (selected.length > 0 && current.id !== selected) md.closeDetail() // it left the feed: back to the list
    property bool codeShown: false
    function pick(id) {
        selected = id
        codeShown = false
        body.contentY = 0
        md.open()
    }
    function closeDetail() { md.closeDetail(); filter = "now"; list.contentY = 0 }

    Reveal { id: rv; shown: projects.isCurrent }

    // A project's stages as steps (the console's StageSteps): a node per
    // stage with its name under it, joined by a line drawn in the project's
    // colour once the next one is reached too. Done stages are ticked, the
    // one it is in is ringed (blocked and paused say so), the rest are
    // numbered. Too many to fit side by side, it flicks, opening on the one
    // it is in.
    component StageSteps: Flickable {
        id: stepper
        property var project: ({})
        readonly property var track: project.track || ({})
        readonly property var steps: track.steps || []
        readonly property int here: track.index === undefined ? -1 : track.index
        readonly property color tint: project.color || Theme.accent
        readonly property color faint: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        readonly property int node: Theme.mini ? 32 : 40
        readonly property real stepWidth: Math.max(Theme.mini ? 104 : 134, width / Math.max(1, steps.length))
        function fill(phase) {
            if (phase === "blocked" || phase === "paused")
                return project.statusColor
            return phase === "next" ? faint : tint
        }
        function settle() {
            contentX = Math.max(0, Math.min(contentWidth - width, (here + 0.5) * stepWidth - width / 2))
        }
        implicitHeight: row.implicitHeight
        contentWidth: steps.length * stepWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width + 1
        clip: true
        onWidthChanged: settle()
        onContentWidthChanged: settle()
        onHereChanged: settle()
        Row {
            id: row
            Repeater {
                model: stepper.steps
                Item {
                    id: step
                    required property var modelData
                    required property int index
                    readonly property string phase: modelData.state
                    readonly property bool reached: phase !== "next"
                    readonly property bool onward: index < stepper.steps.length - 1 && stepper.steps[index + 1].state !== "next"
                    width: stepper.stepWidth
                    height: stepWord.y + stepWord.height
                    Rectangle {
                        visible: step.index < stepper.steps.length - 1
                        x: (step.width + stepper.node) / 2 + 6
                        y: stepper.node / 2 - 1
                        width: step.width - stepper.node - 12
                        height: 2
                        radius: 1
                        color: step.onward ? stepper.tint : stepper.faint
                        opacity: step.onward ? 0.55 : 1
                    }
                    Item {
                        id: dot
                        width: stepper.node
                        height: width
                        x: (step.width - width) / 2
                        // The one it is in wears a soft ring.
                        Rectangle {
                            visible: step.index === stepper.here
                            anchors.centerIn: parent
                            width: parent.width + 10
                            height: width
                            radius: width / 2
                            color: Qt.rgba(dotFill.color.r, dotFill.color.g, dotFill.color.b, 0.22)
                        }
                        Rectangle {
                            id: dotFill
                            anchors.fill: parent
                            radius: width / 2
                            color: step.phase === "paused" ? Theme.background : step.reached ? stepper.fill(step.phase) : "transparent"
                            opacity: step.phase === "done" ? 0.8 : 1
                            border.width: step.phase === "paused" ? 3 : step.reached ? 0 : 2
                            border.color: step.phase === "paused" ? stepper.project.statusColor : stepper.faint
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: name.length > 0
                            name: step.phase === "done" ? "check" : step.phase === "blocked" ? "info" : step.phase === "paused" ? "pause" : ""
                            size: Math.round(stepper.node * 0.5)
                            color: step.phase === "paused" ? Theme.warningInk : Theme.accentInk
                        }
                        Rectangle {
                            visible: step.phase === "current"
                            anchors.centerIn: parent
                            width: Math.round(stepper.node * 0.32)
                            height: width
                            radius: width / 2
                            color: Theme.accentInk
                        }
                        Label {
                            visible: !step.reached
                            anchors.centerIn: parent
                            text: step.index + 1
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                    Label {
                        id: stepName
                        x: 4
                        y: dot.height + 8
                        width: step.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: step.modelData.name
                        color: step.reached ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Label {
                        id: stepWord
                        x: 4
                        y: stepName.y + stepName.height + 2
                        width: step.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: step.reached ? step.modelData.word || "" : ""
                        color: step.phase === "blocked" ? Theme.danger : step.phase === "paused" ? Theme.warningInk
                             : step.phase === "current" ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.fontXs
                        font.weight: step.phase === "next" || step.phase === "done" ? Font.Normal : Font.DemiBold
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    MasterDetail {
        id: md
        anchors.fill: parent
        hasDetail: !!projects.current.id
        detailTitle: projects.current.name || ""
        detailSubtitle: projects.current.byline || ""
        detailControls: PillButton {
            visible: !!projects.current.link
            text: projects.codeShown ? qsTr("Hide the code") : qsTr("On your phone")
            fill: Theme.surface
            ink: Theme.text
            onClicked: projects.codeShown = !projects.codeShown
        }

        master: ColumnLayout {
            anchors.fill: parent
            spacing: Theme.mini ? 8 : 16
            ScreenHeader { Layout.fillWidth: true; title: qsTr("Projects") }
            ChipRow {
                visible: Store.projects.length > 0
                Layout.fillWidth: true
                model: projects.filters
                current: projects.showing
                onPicked: id => { projects.filter = id; list.contentY = 0 }
            }
            RowList {
                id: list
                objectName: "projectsList"
                visible: Store.projects.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                Repeater {
                    model: projects.rows
                    delegate: ListRow {
                        required property var modelData
                        required property int index
                        objectName: "project-" + modelData.id
                        width: list.width
                        inset: list.bleed
                        last: index === projects.rows.length - 1
                        chosen: md.paned && modelData.id === projects.current.id
                        title: modelData.name || ""
                        detail: modelData.line || ""
                        detailLines: 2
                        detailColor: modelData.status === "blocked" ? Theme.danger : Theme.textMuted
                        value: modelData.updatedLabel || ""
                        valueColor: Theme.textMuted
                        opacity: rv.at(index)
                        transform: Translate { y: rv.rise(index) }
                        onClicked: projects.pick(modelData.id)
                    }
                }
            }
            EmptyState {
                visible: Store.projects.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "chores"
                text: qsTr("No projects yet")
                hint: qsTr("A code or task agent reports what it's working on here.")
                url: "https://mcfly.bot/agents"
                action: qsTr("Add an agent")
                caption: qsTr("Pick what it's for and get the prompt to paste.")
            }
        }

        detail: FocusFlickable {
            id: body
            readonly property var project: projects.current
            readonly property var track: project.track || ({})
            // Blocked or paused: said first, in its colour.
            readonly property bool held: project.status === "blocked" || project.status === "paused"
            readonly property color tone: !held ? Theme.text : project.status === "blocked" ? Theme.danger : Theme.warningInk
            anchors.fill: parent
            fadeColor: Theme.background
            contentHeight: story.implicitHeight
            ColumnLayout {
                id: story
                width: body.width
                spacing: Theme.mini ? 20 : 36

                QrPanel {
                    visible: projects.codeShown && !!body.project.link
                    Layout.fillWidth: true
                    url: body.project.link || ""
                    title: qsTr("Open it on your phone")
                    caption: qsTr("Point the camera at the code.")
                    domain: (body.project.link || "").replace(/^https?:\/\//, "")
                }

                // The stage it is in and the way through them, or how far along it is.
                ColumnLayout {
                    visible: !!body.project.hasStages || !!body.project.hasProgress || body.held
                    Layout.fillWidth: true
                    spacing: Theme.mini ? 12 : 20
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        Label {
                            Layout.fillWidth: true
                            text: body.project.hasStages && (body.track.current || !body.held)
                                  ? (body.project.stageFor ? qsTr("%1 for %2").arg(body.track.headline).arg(body.project.stageFor) : body.track.headline)
                                  : [body.held ? body.project.statusLabel : "", body.project.hasProgress ? qsTr("%1% done").arg(body.project.progress) : ""].filter(s => s).join(", ")
                            color: body.tone
                            font.pixelSize: Theme.fontMd
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                        }
                        SectionLabel { visible: !!body.project.hasStages; text: body.track.position || "" }
                    }
                    StageSteps {
                        visible: !!body.project.hasStages
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        project: body.project
                    }
                    Rectangle {
                        visible: !body.project.hasStages && !!body.project.hasProgress
                        Layout.fillWidth: true
                        implicitHeight: 12
                        radius: 6
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, (body.project.progress || 0) / 100))
                            height: parent.height
                            radius: 6
                            color: body.held ? body.tone : body.project.color || Theme.accent
                        }
                    }
                }

                Words { heading: qsTr("Next"); text: body.project.status === "done" ? "" : body.project.next_step || "" }
                Words { heading: qsTr("About"); text: body.project.summary || ""; ink: Theme.textMuted }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    SectionLabel { Layout.fillWidth: true; text: qsTr("Updates") }
                    Repeater {
                        id: updates
                        model: body.project.updates || []
                        delegate: ListRow {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            enabled: false // read, not tapped
                            inset: 0
                            last: index === updates.count - 1
                            icon: modelData.icon || "chat"
                            iconColor: modelData.kind === "alert" ? Theme.danger : Theme.textMuted
                            title: modelData.text || ""
                            titleWeight: Font.Normal
                            value: modelData.whenLabel || ""
                            valueColor: Theme.textMuted
                        }
                    }
                    Label {
                        visible: updates.count === 0
                        Layout.topMargin: 12
                        text: qsTr("Nothing reported yet")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSm
                    }
                }
            }
        }
    }

    // A heading and a paragraph; gone without the words.
    component Words: ColumnLayout {
        id: words
        property string heading: ""
        property string text: ""
        property color ink: Theme.text
        visible: text.length > 0
        Layout.fillWidth: true
        spacing: Theme.mini ? 4 : 8
        SectionLabel { Layout.fillWidth: true; text: words.heading }
        Label {
            Layout.fillWidth: true
            text: words.text
            color: words.ink
            font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd - 2
            lineHeight: 1.2
            wrapMode: Text.WordWrap
        }
    }
}
