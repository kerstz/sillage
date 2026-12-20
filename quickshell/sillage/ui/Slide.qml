import QtQuick
import ".."

// A thin rail that thickens under the pointer. Arrow keys move it by a step.
Item {
    id: root
    property real value: 0.5
    property real step: 0.05
    property string name: ""
    property color accent: Theme.c.accent
    property color track: Theme.c.track
    readonly property bool over: area.containsMouse || area.pressed || root.activeFocus
    signal moved(real v)

    implicitHeight: Theme.px(16)
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: root.name
    Keys.onLeftPressed: root.moved(Math.max(0, root.value - root.step))
    Keys.onRightPressed: root.moved(Math.min(1, root.value + root.step))

    Rectangle {
        id: rail
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.over ? Theme.z.railWide : Theme.z.rail
        radius: height / 2
        color: root.track
        Behavior on height { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
        Rectangle {
            width: root.value > 0 ? Math.max(height, parent.width * Math.min(1, root.value)) : 0
            height: parent.height
            radius: height / 2
            color: root.accent
        }
        FocusRing { shown: root.activeFocus; around: rail.radius }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -Theme.px(4)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function pick(mx: real): void {
            root.moved(Math.max(0, Math.min(1, (mx - Theme.px(4)) / Math.max(1, root.width))));
        }
        onPressed: m => pick(m.x)
        onPositionChanged: m => { if (pressed) pick(m.x); }
    }
}
