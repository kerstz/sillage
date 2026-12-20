import QtQuick
import ".."

// One choice among a few, side by side in one track. Slides when the window is
// too narrow for all of them.
Flickable {
    id: root
    property var model: []                 // [{ id, label }]
    property string value: ""
    signal chosen(string id)

    implicitWidth: track.width
    implicitHeight: Theme.px(32)
    contentWidth: track.width
    contentHeight: height
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentWidth > width
    clip: interactive

    Rectangle {
        id: track
        width: row.width + Theme.px(4)
        height: root.height
        radius: Theme.r.card
        color: Theme.c.surface2
        Row {
            id: row
            x: Theme.px(2)
            y: Theme.px(2)
            Repeater {
                model: root.model
                Rectangle {
                    id: seg
                    required property var modelData
                    readonly property bool on: root.value === seg.modelData.id
                    width: text.implicitWidth + Theme.px(24)
                    height: track.height - Theme.px(4)
                    radius: Theme.r.card - Theme.px(2)
                    color: seg.on ? Theme.c.chosen : "transparent"
                    border.width: seg.on && Theme.light ? 1 : 0
                    border.color: Theme.c.outline
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: seg.modelData.label
                    Accessible.checked: seg.on
                    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
                    Keys.onReturnPressed: root.chosen(seg.modelData.id)
                    Keys.onSpacePressed: root.chosen(seg.modelData.id)
                    Label {
                        id: text
                        anchors.centerIn: parent
                        text: seg.modelData.label
                        font.weight: Font.Medium
                        color: seg.on || area.containsMouse ? Theme.c.on : Theme.c.onDim
                    }
                    FocusRing { anchors.margins: 0; around: seg.radius - Theme.px(3) }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.chosen(seg.modelData.id)
                    }
                }
            }
        }
    }
}
