import QtQuick
import "services"
import "ui"
import Quickshell.Widgets

// A cover: the picture when there is one, else the plain surface with the
// glyph of what it is (a title, an album, a list, an artist).
ClippingRectangle {
    id: root
    property string source: ""
    property string kind: "song"
    property int load: 300
    radius: root.kind === "artist" ? width / 2 : Theme.r.card
    color: img.status === Image.Ready ? "transparent" : Theme.c.surface2

    Icon {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        size: Math.max(Theme.z.iconM, root.width * 0.3)
        color: Theme.c.onFaint
        text: root.kind === "album" ? "album" : root.kind === "playlist" ? "playlist" : root.kind === "artist" ? "artist" : "note"
    }

    Image {
        id: img
        anchors.fill: parent
        source: root.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: Theme.px(root.load)
        sourceSize.height: Theme.px(root.load)
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    }
}
