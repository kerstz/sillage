import QtQuick
import "services"
import "ui"

// The bar under the window: what is playing on the left, the controls and the
// progress in the middle, the volume on the right.
Rectangle {
    id: root
    visible: Music.now !== null && Music.page !== "playing"
    height: Theme.z.bar
    color: Theme.c.surface

    readonly property bool waiting: Music.source === "apple" && MusicApple.snap?.etat === "loading"

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    MouseArea { anchors.fill: parent }

    Rectangle {
        width: parent.width
        height: 0.5
        color: Theme.c.outline
    }

    MusicCover {
        id: art
        x: Theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.px(48)
        height: width
        radius: Theme.r.row
        source: Music.now?.art ?? ""
        load: 160
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Music.go("playing")
        }
    }

    Column {
        anchors.left: art.right
        anchors.leftMargin: Theme.px(12)
        anchors.right: middle.left
        anchors.rightMargin: Theme.px(16)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.px(2)
        Label {
            width: parent.width
            elide: Text.ElideRight
            text: Music.now?.title ?? ""
            font.weight: Font.Medium
        }
        Label {
            width: parent.width
            elide: Text.ElideRight
            text: Music.source === "apple" && MusicApple.playError !== "" ? MusicApple.playError : (Music.now?.sub ?? "")
            font.pixelSize: Theme.f.note
            color: Theme.c.onDim
        }
    }

    Column {
        id: middle
        anchors.centerIn: parent
        width: Math.min(Theme.px(460), root.width * 0.42)
        spacing: Theme.px(2)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.px(12)
            CircleButton { icon: "previous"; size: Theme.px(30); anchors.verticalCenter: parent.verticalCenter; onActivated: Music.previous() }
            CircleButton { icon: Music.playing ? "pause" : "play"; filled: true; size: Theme.px(36); onActivated: Music.playPause() }
            CircleButton { icon: "next"; size: Theme.px(30); anchors.verticalCenter: parent.verticalCenter; onActivated: Music.next() }
        }
        Item {
            width: parent.width
            height: progress.implicitHeight
            Label {
                anchors.right: progress.left
                anchors.rightMargin: Theme.px(8)
                anchors.verticalCenter: parent.verticalCenter
                text: root.waiting ? Tr.t("Loading…") : root.clock(Music.time)
                font.pixelSize: Theme.f.tiny
                color: Theme.c.onDim
            }
            Slide {
                id: progress
                x: Theme.px(44)
                width: parent.width - Theme.px(88)
                value: Music.length > 0 ? Math.min(1, Music.time / Music.length) : 0
                onMoved: v => { if (Music.length > 0) Music.seek(Music.length * v); }
            }
            Label {
                anchors.left: progress.right
                anchors.leftMargin: Theme.px(8)
                anchors.verticalCenter: parent.verticalCenter
                visible: Music.length > 0
                text: root.clock(Music.length)
                font.pixelSize: Theme.f.tiny
                color: Theme.c.onDim
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Theme.px(20)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.px(8)
        Icon { text: "volume"; color: Theme.c.onDim; anchors.verticalCenter: parent.verticalCenter }
        Slide {
            width: Theme.px(96)
            anchors.verticalCenter: parent.verticalCenter
            accent: Theme.c.on
            value: Music.volume
            onMoved: v => Music.setVolume(v)
        }
    }
}
