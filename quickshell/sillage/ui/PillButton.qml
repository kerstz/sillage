import QtQuick
import ".."

// A button with words. Three weights: primary (one per page), the plain pill,
// and quiet, which has no ground until the pointer is on it.
Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    property bool primary: false
    property bool quiet: false
    property bool marked: false            // reached by the arrow keys of the page
    signal activated()

    implicitWidth: row.implicitWidth + Theme.px(root.quiet ? 24 : 32)
    implicitHeight: Theme.px(36)
    radius: height / 2
    color: root.primary ? Theme.c.play : ma.containsMouse ? Theme.c.surface3 : root.quiet ? "transparent" : Theme.c.surface2
    opacity: root.primary && ma.containsMouse ? 0.88 : 1
    scale: ma.pressed ? 0.97 : 1
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label.text
    Accessible.onPressAction: root.activated()
    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    FocusRing { shown: root.activeFocus || root.marked }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.px(8)
        Icon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            size: Theme.px(16)
            color: root.primary ? Theme.c.playInk : Theme.c.accent
        }
        Label {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: Tr.t(root.text)
            font.weight: root.quiet ? Font.Medium : Font.DemiBold
            color: root.primary ? Theme.c.playInk : root.quiet && !ma.containsMouse ? Theme.c.onDim : Theme.c.on
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
