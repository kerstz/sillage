import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// A row of a list: a title (its cover, or its number in an album), who made
// it, its length. Under the pointer the number becomes a play button; the one
// playing carries the bars instead.
Rectangle {
    id: root
    required property var item
    property bool numbered: false
    property bool striped: false
    property bool current: false
    property bool isNow: false
    property bool canAdd: true
    property bool canDownload: false        // a live recording its band lets download
    signal activated()
    signal added()
    signal downloaded()

    readonly property bool song: (root.item?.kind ?? "") === "song"
    readonly property bool playable: root.song || (root.item?.kind ?? "") === "station"
    readonly property bool lead: hover.hovered || root.current

    implicitHeight: Theme.px(root.numbered ? 44 : 56)
    radius: Theme.r.card
    color: root.lead ? Theme.c.surface3 : root.isNow ? Theme.c.surface2 : root.striped ? Theme.c.stripe : "transparent"
    Accessible.role: Accessible.ListItem
    Accessible.name: root.item?.title ?? ""
    Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
    HoverHandler { id: hover }

    FocusRing { shown: root.current; anchors.margins: 0; around: root.radius - Theme.px(3) }

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : String(m)) + ":" + String(sec).padStart(2, "0");
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.z.bleed
        anchors.rightMargin: Theme.z.bleed
        spacing: Theme.px(12)

        Item {
            visible: root.numbered
            Layout.preferredWidth: Theme.px(24)
            Layout.preferredHeight: Theme.px(24)
            Label {
                anchors.centerIn: parent
                visible: !root.isNow && !root.lead
                text: (root.item?.n ?? 0) > 0 ? String(root.item.n) : ""
                color: Theme.c.onDim
            }
        }
        MusicCover {
            id: cover
            visible: !root.numbered
            Layout.preferredWidth: Theme.px(40)
            Layout.preferredHeight: Theme.px(40)
            radius: (root.item?.kind ?? "") === "artist" ? width / 2 : Theme.r.thumb
            source: root.item?.art ?? ""
            kind: root.item?.kind ?? "song"
            load: 120
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: root.playable && (root.lead || root.isNow) ? 0.5 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.px(2)
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.item?.title ?? ""
                font.weight: root.isNow ? Font.DemiBold : Font.Medium
            }
            Label {
                Layout.fillWidth: true
                visible: !root.numbered && text !== ""
                elide: Text.ElideRight
                color: Theme.c.onDim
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
            name: Tr.t("Download")
            size: Theme.px(28)
            groundOver: Theme.c.surface2
            opacity: hover.hovered || activeFocus ? 1 : 0
            onActivated: root.downloaded()
        }
        CircleButton {
            visible: root.song && root.canAdd
            icon: "plus"
            name: Tr.t("Add to queue")
            size: Theme.px(28)
            groundOver: Theme.c.surface2
            opacity: hover.hovered || activeFocus ? 1 : 0
            onActivated: root.added()
        }
        Label {
            visible: root.song && text !== ""
            Layout.minimumWidth: Theme.px(40)
            horizontalAlignment: Text.AlignRight
            text: (root.item?.dur ?? 0) > 0 ? root.clock(root.item.dur) : (root.item?.durText ?? "")
            color: Theme.c.onDim
        }
    }

    // Over the number or over the small cover, the same place.
    Item {
        x: Theme.z.bleed
        width: Theme.px(root.numbered ? 24 : 40)
        height: parent.height
        visible: root.playable
        Bars {
            anchors.centerIn: parent
            visible: root.isNow && !root.lead
            moving: Music.playing
            color: root.numbered ? Theme.c.accent : "#ffffff"
        }
        Icon {
            anchors.centerIn: parent
            visible: root.lead
            text: root.isNow && Music.playing ? "pause" : "play"
            size: Theme.px(16)
            color: root.numbered ? Theme.c.on : "#ffffff"
        }
    }
}
