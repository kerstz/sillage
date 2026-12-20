import QtQuick
import "services"
import "ui"

// A cover on a shelf or in a grid, with its name and what it is under it.
Item {
    id: root
    required property var item
    property var list: []
    property int index: 0
    property real size: Theme.px(148)
    signal activated()

    width: root.size
    height: col.implicitHeight

    Column {
        id: col
        width: root.size
        spacing: Theme.px(3)
        MusicCover {
            width: root.size
            height: root.size
            source: root.item?.art ?? ""
            kind: root.item?.kind ?? "song"
            scale: ma.pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
        }
        Item { width: 1; height: Theme.px(4) }
        Label {
            width: root.size
            elide: Text.ElideRight
            text: (root.item?.title ?? "") !== "" ? root.item.title
                : root.item?.kind === "artist" ? Tr.t("Unknown artist") : Tr.t("Untitled")
            font.pixelSize: Theme.f.text
            font.weight: Font.Medium
        }
        Label {
            width: root.size
            elide: Text.ElideRight
            text: {
                const it = root.item;
                if (!it) return "";
                if (it.src === "files" && it.kind === "album")
                    return it.sub !== "" ? it.sub : Music.qualityText(it.q);
                if (it.kind === "playlist" && (it.sub ?? "") === "") return Tr.tc("music", "Playlist");
                if (it.kind === "artist")
                    return it.src === "files" && (it.n ?? 0) > 0 ? (it.n === 1 ? Tr.t("1 album") : it.n + Tr.t(" albums")) : Tr.t("Artist");
                return it.sub ?? "";
            }
            font.pixelSize: Theme.f.note
            color: Theme.c.onDim
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    // Play without opening: shown on hover, bottom left of the art.
    CircleButton {
        readonly property string kind: root.item?.kind ?? ""
        x: Theme.px(8)
        y: root.size - height - Theme.px(8)
        visible: kind !== "artist"
        opacity: ma.containsMouse || hovered || activeFocus ? 1 : 0
        icon: "play"
        filled: true
        ink: Theme.c.accent
        size: Theme.px(34)
        onActivated: kind === "album" || kind === "playlist" ? Music.playWhole(root.item, false) : root.activated()
        Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    }
}
