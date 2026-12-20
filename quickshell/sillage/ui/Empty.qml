import QtQuick
import ".."

// A page with nothing on it: what is missing, and one thing to do about it.
Column {
    id: root
    property string icon: "note"
    property string text: ""
    property string actionText: ""
    property bool marked: false
    property color ink: Theme.c.on
    signal activated()
    spacing: Theme.px(16)

    Icon {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.icon
        size: Theme.px(44)
        color: Theme.c.onFaint
    }
    Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: root.ink
        text: root.text
        font.pixelSize: Theme.f.head
        font.weight: Font.DemiBold
    }
    PillButton {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.actionText !== ""
        text: root.actionText
        marked: root.marked
        onActivated: root.activated()
    }
}
