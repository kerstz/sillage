import QtQuick
import ".."

Rectangle {
    id: root
    property string text: ""
    property real maxWidth: 0
    signal activated()

    implicitWidth: root.maxWidth > 0 ? Math.min(root.maxWidth, label.implicitWidth + Theme.px(28)) : label.implicitWidth + Theme.px(28)
    implicitHeight: Theme.px(30)
    radius: height / 2
    color: ma.containsMouse ? Theme.c.surface3 : Theme.c.surface2
    border.width: activeFocus ? 3.5 : 0
    border.color: Theme.c.focus
    activeFocusOnTab: true
    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Keys.onReturnPressed: root.activated()

    Label {
        id: label
        anchors.centerIn: parent
        width: root.maxWidth > 0 ? Math.min(implicitWidth, root.width - Theme.px(20)) : implicitWidth
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: Tr.t(root.text)
        font.weight: Font.Medium
        color: Theme.c.accent
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
