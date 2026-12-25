import QtQuick
import QtQuick.Controls
import McFly
import McFly.Core

// The way to ask McFly from Home: the words open the assistant to type, the
// mic talks (there only with the voice service).
Item {
    id: pill
    signal type()
    signal talk()
    implicitWidth: 320
    implicitHeight: Theme.mini ? Theme.touchTarget : 76

    Lens { anchors.fill: parent; fill: tap.pressed ? Theme.surfaceAlt : Theme.surface }
    Icon { id: spark; x: 28; anchors.verticalCenter: parent.verticalCenter; name: "sparkle"; size: 26; color: Theme.text }
    Label {
        anchors.left: spark.right
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: qsTr("Ask McFly")
        color: Theme.textMuted
        font.pixelSize: Theme.fontMd - 2
    }
    TapHandler { id: tap; onTapped: pill.type() }
    IconButton {
        visible: Voice.available
        anchors.right: parent.right
        anchors.rightMargin: (parent.height - height) / 2
        anchors.verticalCenter: parent.verticalCenter
        icon: "mic"
        fill: Theme.surfaceAlt
        onClicked: pill.talk()
    }
}
