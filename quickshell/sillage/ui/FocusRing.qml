import QtQuick
import ".."

// The keyboard focus, outside the shape it surrounds.
Rectangle {
    property bool shown: parent?.activeFocus ?? false
    property real around: (parent as Rectangle)?.radius ?? 0
    anchors.fill: parent
    anchors.margins: -Theme.px(3)
    visible: shown
    radius: around + Theme.px(3)
    color: "transparent"
    border.width: Math.max(2, Theme.px(2))
    border.color: Theme.c.accent
}
