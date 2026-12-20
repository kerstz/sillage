import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// A row of a list: a title (its cover, or its number in an album), who
// made it, its length. The one playing is written in the accent.
Rectangle {
    id: root
    required property var item
    property bool numbered: false
    property bool current: false
    property bool isNow: false
    property bool canAdd: true
    property bool canDownload: false        // a live recording its band lets download
    signal activated()
    signal added()
    signal downloaded()

    readonly property bool song: (root.item?.kind ?? "") === "song"

    implicitHeight: Theme.px(root.numbered ? 46 : 58)
    radius: Theme.r.row
    color: root.isNow ? Theme.c.wash : ((ma.containsMouse || root.current) ? Theme.c.surface2 : "transparent")
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    HoverHandler { id: hover }

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : String(m)) + ":" + String(sec).padStart(2, "0");
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.z.bleed
        anchors.rightMargin: Theme.z.bleed
        spacing: Theme.px(12)

        Label {
            visible: root.numbered
            Layout.preferredWidth: Theme.px(22)
            text: (root.item?.n ?? 0) > 0 ? String(root.item.n) : ""
            font.family: Theme.f.sans
            font.pixelSize: Theme.f.note
            color: root.isNow ? Theme.c.accent : Theme.c.onDim
        }

        MusicCover {
            visible: !root.numbered
            Layout.preferredWidth: Theme.px(42)
            Layout.preferredHeight: Theme.px(42)
            radius: (root.item?.kind ?? "") === "artist" ? width / 2 : Theme.r.tiny
            source: root.item?.art ?? ""
            kind: root.item?.kind ?? "song"
            load: 128
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.px(1)
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.item?.title ?? ""
                font.pixelSize: Theme.f.text
                font.weight: Font.Medium
                color: root.isNow ? Theme.c.accent : Theme.c.on
            }
            Label {
                Layout.fillWidth: true
                visible: !root.numbered && text !== ""
                elide: Text.ElideRight
                font.pixelSize: Theme.f.note
                color: root.isNow ? Theme.c.accent : Theme.c.onDim
                text: {
                    const it = root.item;
                    if (!it) return "";
                    if (it.kind === "album") return it.sub !== "" ? Tr.t("Album") + ", " + it.sub : Tr.t("Album");
                    if (it.kind === "playlist") return Tr.tc("music", "Playlist");
                    if (it.kind === "artist") return Tr.t("Artist");
                    if (it.kind === "station") return Tr.tc("music", "Station");
                    return it.sub ?? "";
                }
            }
        }

        CircleButton {
            visible: root.song && root.canDownload
            icon: "download"
            size: Theme.px(28)
            opacity: hover.hovered ? 1 : 0
            onActivated: root.downloaded()
        }

        CircleButton {
            visible: root.song && root.canAdd
            icon: "plus"
            size: Theme.px(28)
            opacity: hover.hovered ? 1 : 0
            onActivated: root.added()
        }

        Label {
            visible: root.song && text !== ""
            text: (root.item?.dur ?? 0) > 0 ? root.clock(root.item.dur) : (root.item?.durText ?? "")
            font.family: Theme.f.sans
            font.pixelSize: Theme.f.note
            color: root.isNow ? Theme.c.accent : Theme.c.onDim
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        anchors.rightMargin: root.song && root.canAdd ? Theme.px(root.canDownload ? 150 : 110) : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
