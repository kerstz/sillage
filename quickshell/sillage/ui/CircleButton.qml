import QtQuick
import ".."

// A round button that holds one glyph.
Rectangle {
    id: root
    property string icon: ""
    property string name: ""               // said by a screen reader
    property bool filled: false
    property bool lit: false               // an active toggle
    property bool busy: false
    property real size: Theme.px(32)
    property real glyph: root.size * 0.56
    property color ink: root.filled ? Theme.c.playInk : root.lit ? Theme.c.accent : Theme.c.on
    property color fill: Theme.c.play
    property color ground: root.lit ? Theme.c.wash : "transparent"
    property color groundOver: Theme.c.surface3
    readonly property alias hovered: ma.containsMouse
    signal activated()

    width: size
    height: size
    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: root.filled ? root.fill : (ma.containsMouse ? root.groundOver : root.ground)
    activeFocusOnTab: true
    scale: ma.pressed ? 0.94 : (root.filled && ma.containsMouse ? 1.04 : 1)
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.activated()

    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    FocusRing {}

    Icon {
        anchors.centerIn: parent
        // A triangle looks off when its box is centred: its weight is on the left.
        anchors.horizontalCenterOffset: root.icon === "play" ? root.glyph * 0.04 : 0
        visible: !root.busy
        text: root.icon
        size: root.glyph
        color: root.ink
    }
    Spinner {
        anchors.centerIn: parent
        visible: root.busy
        size: root.glyph
        color: root.ink
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
