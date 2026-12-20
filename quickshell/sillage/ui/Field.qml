import QtQuick
import ".."

// Minimal input field, slightly lighter fill, red outline on focus.
Rectangle {
    id: root
    property alias text: input.text
    property string placeholder: ""
    property alias focused: input.activeFocus
    property bool secret: false
    property bool passEscape: false
    signal committed(string value)

    // Emitted only on Enter. committed also fires on focus loss,
    // which is not suitable to trigger an action.
    signal submitted(string value)
    signal escaped()

    function clear(): void { input.text = ""; }
    function takeFocus(): void { input.forceActiveFocus(); }

    implicitWidth: Theme.px(150)
    implicitHeight: Theme.px(26)
    radius: Theme.r.tiny
    color: Theme.c.surface3
    border.width: input.activeFocus ? 3.5 : 0
    border.color: Theme.c.focus

    Behavior on border.color { ColorAnimation { duration: Theme.fast } }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: Theme.px(8)
        anchors.rightMargin: Theme.px(8)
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
        anchors.leftMargin: Theme.px(8)
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === "" && !input.activeFocus
        color: Theme.c.onDim
        font.pixelSize: Theme.f.body
    }
}
