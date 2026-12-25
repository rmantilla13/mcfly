import QtQuick
import QtQuick.Controls
import McFly

// The quiet line over a group: sentence case, one size on every page.
Label {
    color: Theme.textMuted
    font.pixelSize: Theme.fontSm
    font.weight: Font.Medium
    elide: Text.ElideRight
}
