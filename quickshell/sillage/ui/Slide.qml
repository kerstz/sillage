import QtQuick
import ".."

// A thin rail; the knob shows under the pointer.
Item {
    id: root
    property real value: 0.5
    property real railHeight: Theme.z.rail
    property color accent: Theme.c.accent
    property real split: -1   // 0..1, <0 = no notch
    signal moved(real v)

    implicitHeight: Theme.z.knob + Theme.px(5)

    Rectangle {
        id: rail
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.railHeight
        radius: height / 2
        color: Theme.c.track
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(root.railHeight, rail.width * Math.max(0, Math.min(1, root.value)))
        height: root.railHeight
        radius: height / 2
        color: root.accent
    }
    Rectangle {
        width: Theme.z.knob
        height: width
        radius: width / 2
        color: Theme.c.play
        opacity: area.containsMouse || area.pressed ? 1 : 0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(rail.width - width, rail.width * root.value - width / 2))
        Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    }
    Rectangle {
        visible: root.split >= 0 && root.split <= 1
        width: Theme.px(2)
        height: root.railHeight + Theme.px(6)
        radius: 1
        color: Theme.c.onDim
        anchors.verticalCenter: rail.verticalCenter
        x: rail.width * root.split - width / 2
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -Theme.px(5)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function pick(mx: real): void {
            root.moved(Math.max(0, Math.min(1, (mx - Theme.px(5)) / Math.max(1, root.width))));
        }
        onPressed: m => pick(m.x)
        onPositionChanged: m => { if (pressed) pick(m.x); }
    }
}
