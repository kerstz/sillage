import QtQuick
import ".."

// Minimal input field, slightly lighter fill, outlined in the accent on focus.
Rectangle {
    id: root
    property alias text: input.text
    property string placeholder: ""
    property alias focused: input.activeFocus
    property bool secret: false
    property bool passEscape: false
    property real inset: Theme.px(12)      // where the text starts (after an icon, for example)
    property bool keepHint: false          // the hint stays until a letter, even with the focus
    signal committed(string value)

    // Emitted only on Enter. committed also fires on focus loss,
    // which is not suitable to trigger an action.
    signal submitted(string value)
    signal escaped()

    function clear(): void { input.text = ""; }
    function takeFocus(): void { input.forceActiveFocus(); }
    function selectAll(): void { input.forceActiveFocus(); input.selectAll(); }

    implicitWidth: Theme.px(150)
    implicitHeight: Theme.px(32)
    radius: Theme.r.card
    color: Theme.c.surface3
    border.width: input.activeFocus ? Math.max(2, Theme.px(2)) : 0
    border.color: Theme.c.accent

    Behavior on border.color { ColorAnimation { duration: Theme.fast } }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: root.inset
        anchors.rightMargin: Theme.px(12)
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.c.on
        font.family: Theme.f.sans
        font.pixelSize: Theme.f.body
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        selectByMouse: true
        selectionColor: Theme.c.accent
        clip: true
        onEditingFinished: root.committed(text)
        onAccepted: {
            root.committed(text);
            root.submitted(text);
        }
        Keys.onEscapePressed: (event) => {
            root.escaped();
            event.accepted = !root.passEscape;
        }
    }

    Label {
        id: ph
        text: Tr.t(root.placeholder)
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.right: parent.right
        anchors.rightMargin: Theme.px(8)
        elide: Text.ElideRight
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === "" && (root.keepHint || !input.activeFocus)
        color: Theme.c.onDim
        font.pixelSize: Theme.f.body
    }
}
