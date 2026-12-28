import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import McFly
import McFly.Core

// Dial: the next twelve hours as a clock face. Each event is an arc where
// the hour hand will be while it lasts, in its calendar's colour; a mark on
// the ring is now. The time and the date sit in the middle, the events named
// beside it (under it on a portrait panel). The arcs are Shapes, rebuilt on
// the minute.
SaverBase {
    id: s
    readonly property real horizon: minuteMs + 12 * 3600000
    readonly property var arcs: Store.events.filter(e => !e.all_day && e.endMs > minuteMs && e.startMs < horizon).slice(0, 6)
    function angle(ms) { const d = new Date(ms); return ((d.getHours() % 12) + d.getMinutes() / 60) * 30 }

    GridLayout {
        anchors.fill: parent
        columns: Theme.tall ? 1 : 2
        columnSpacing: Theme.mini ? 24 : 56
        rowSpacing: 24

        Item {
            id: face
            readonly property real size: Math.min(s.room.height, Theme.tall ? s.room.width : s.room.width * 0.52)
            readonly property real line: Math.max(8, size * 0.045)
            readonly property real r: (size - line) / 2
            Layout.preferredWidth: size
            Layout.preferredHeight: size
            Layout.alignment: Qt.AlignCenter

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(s.ink.r, s.ink.g, s.ink.b, 0.12)
                    strokeWidth: face.line
                    fillColor: "transparent"
                    PathAngleArc { centerX: face.size / 2; centerY: face.size / 2; radiusX: face.r; radiusY: face.r; startAngle: 0; sweepAngle: 360 }
                }
            }
            Repeater {
                model: s.arcs
                delegate: Shape {
                    required property var modelData
                    readonly property real from: Math.max(modelData.startMs, s.minuteMs)
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: modelData.color
                        strokeWidth: face.line
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: face.size / 2; centerY: face.size / 2
                            radiusX: face.r; radiusY: face.r
                            // PathAngleArc counts from 3 o'clock.
                            startAngle: s.angle(from) - 90
                            sweepAngle: Math.max(3, (Math.min(modelData.endMs, s.horizon) - from) / 3600000 * 30)
                        }
                    }
                }
            }
            // The hours, inside the ring.
            Repeater {
                model: 12
                delegate: Item {
                    required property int index
                    anchors.fill: parent
                    rotation: index * 30
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: face.line + 8
                        width: 3; height: index % 3 === 0 ? 14 : 7; radius: 1.5
                        color: s.inkMuted
                        opacity: 0.6
                    }
                }
            }
            // Now.
            Item {
                anchors.fill: parent
                rotation: s.angle(s.minuteMs)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -6
                    width: 5; height: face.line + 12; radius: 2.5
                    color: s.ink
                }
            }
            Column {
                anchors.centerIn: parent
                width: face.size * 0.66
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: s.clockText
                    color: s.ink
                    readonly property real px: face.size * 0.26
                    font.pixelSize: px
                    renderTypeQuality: Text.VeryHighRenderTypeQuality
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 32
                    font.weight: Font.DemiBold
                    font.letterSpacing: -px * 0.04
                    rightPadding: px * 0.04 // the spacing after the last digit, or the time sits right of the middle
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDate(s.now, "ddd, MMM d")
                    color: s.ink
                    font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                    font.weight: Font.Medium
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.mini ? 10 : 22
            Repeater {
                model: s.arcs.slice(0, Theme.mini ? 3 : Theme.tall ? 3 : 5)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: false   // as tall as its words: the bar fills it
                    spacing: 14
                    Rectangle { width: 6; Layout.fillHeight: true; Layout.topMargin: 4; Layout.bottomMargin: 4; radius: 3; color: modelData.color }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label { Layout.fillWidth: true; text: modelData.title; color: s.ink; font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg; font.weight: Font.DemiBold; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Label {
                            Layout.fillWidth: true
                            text: modelData.startMs <= s.minuteMs ? qsTr("until %1").arg(s.timeLabel(modelData.endMs)) : s.untilLabel(modelData.startMs)
                            color: s.inkMuted
                            font.pixelSize: Theme.mini ? Theme.fontSm : Theme.fontMd
                            elide: Text.ElideRight
                        }
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                visible: s.arcs.length === 0
                text: qsTr("Nothing in the next twelve hours")
                color: s.inkMuted
                font.pixelSize: Theme.mini ? Theme.fontMd : Theme.fontLg
                wrapMode: Text.WordWrap
            }
        }
    }
}
