import QtQuick
import "services"
import "ui"

// A cover on a shelf or in a grid, with its name and what it is under it.
Item {
    id: root
    required property var item
    property real size: Theme.px(160)
    signal activated()

    readonly property string kind: root.item?.kind ?? "song"
    readonly property string title: (root.item?.title ?? "") !== "" ? root.item.title
        : root.kind === "artist" ? Tr.t("Unknown artist") : Tr.t("Untitled")

    width: root.size
    height: col.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    Column {
        id: col
        width: root.size
        spacing: Theme.px(2)
        MusicCover {
            id: cover
            width: root.size
            height: root.size
            source: root.item?.art ?? ""
            kind: root.kind
            load: 360
            // The picture gets darker under the pointer, so the play button reads on any cover.
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: over.hovered ? 0.22 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
            }
        }
        Item { width: 1; height: Theme.px(6) }
        Label {
            width: root.size
            horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
            elide: Text.ElideRight
            text: root.title
            font.weight: Font.Medium
        }
        Label {
            width: root.size
            horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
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
            color: Theme.c.onDim
        }
    }

    FocusRing {
        anchors.fill: undefined
        width: root.size + Theme.px(6)
        height: width
        x: -Theme.px(3)
        y: -Theme.px(3)
        around: cover.radius
    }

    HoverHandler { id: over }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    // Play without opening: shown on hover, bottom left of the art.
    CircleButton {
        x: Theme.px(10)
        y: root.size - height - Theme.px(10)
        visible: root.kind !== "artist" && opacity > 0
        opacity: over.hovered || root.activeFocus || activeFocus ? 1 : 0
        icon: "play"
        name: Tr.t("Play")
        filled: true
        fill: "#f5f5f7"
        ink: "#18181a"
        size: Theme.px(36)
        onActivated: root.kind === "album" || root.kind === "playlist" ? Music.playWhole(root.item, false) : root.activated()
        Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    }
}
