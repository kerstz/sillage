import QtQuick
import ".."

Rectangle {
    id: root
    property string icon: ""
    property bool filled: false
    property bool lit: false           // an active toggle: the glyph in the accent
    property real size: Theme.px(28)
    property color ink: Theme.c.playInk
    readonly property alias hovered: ma.containsMouse
    signal activated()

    width: size
    height: size
    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: root.filled ? Theme.c.play : (ma.containsMouse ? Theme.c.surface3 : "transparent")
    border.width: activeFocus ? 3.5 : 0
    border.color: Theme.c.focus
    activeFocusOnTab: true
    scale: ma.pressed ? 0.94 : 1

    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    Icon {
        anchors.centerIn: parent
        text: root.icon
        size: root.size * 0.5
        color: root.filled ? root.ink : root.lit ? Theme.c.accent : Theme.c.on
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
