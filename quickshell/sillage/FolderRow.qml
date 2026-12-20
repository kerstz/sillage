import QtQuick
import QtQuick.Layouts
import "ui"

// A folder Sillage reads or writes, and the way to change it.
Item {
    id: root
    property string shown: ""
    property string path: ""
    property string hint: ""
    property bool editing: false
    signal editingAsked(bool on)
    signal kept(string path)

    implicitHeight: Theme.px(56)
    function keep(): void { root.kept(field.text); root.editingAsked(false); }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.z.bleed
        anchors.rightMargin: Theme.z.bleed
        spacing: Theme.px(12)
        Icon { text: "folder"; size: Theme.z.iconL; color: Theme.c.onDim }
        Label {
            visible: !root.editing
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: root.shown
            color: Theme.c.onDim
        }
        Field {
            id: field
            visible: root.editing
            Layout.fillWidth: true
            placeholder: root.hint
            text: root.path
            onSubmitted: root.keep()
            onEscaped: root.editingAsked(false)
            onVisibleChanged: if (visible) takeFocus()
            Component.onCompleted: if (visible) takeFocus()
        }
        PillButton {
            text: root.editing ? Tr.t("Keep") : Tr.t("Change folder")
            onActivated: root.editing ? root.keep() : root.editingAsked(true)
        }
    }
}
