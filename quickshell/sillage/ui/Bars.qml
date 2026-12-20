import QtQuick
import ".."

// The title being played: three bars that move with the player and rest with it.
Row {
    id: root
    property bool moving: false
    property real size: Theme.px(14)
    property color color: Theme.c.accent
    height: size
    spacing: Math.round(size / 7)

    Repeater {
        model: [{ low: 0.35, high: 0.9, t: 420 }, { low: 0.5, high: 1, t: 340 }, { low: 0.25, high: 0.75, t: 480 }]
        Rectangle {
            id: one
            required property var modelData
            property real level: modelData.high
            anchors.bottom: parent.bottom
            width: Math.round(root.size / 5)
            height: Math.max(width, root.size * level)
            radius: width / 2
            color: root.color
            SequentialAnimation on level {
                running: root.moving && root.visible && !Theme.still
                loops: Animation.Infinite
                NumberAnimation { to: one.modelData.low; duration: one.modelData.t; easing.type: Easing.InOutSine }
                NumberAnimation { to: one.modelData.high; duration: one.modelData.t; easing.type: Easing.InOutSine }
            }
        }
    }
}
