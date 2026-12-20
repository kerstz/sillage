import QtQuick
import "services"
import "ui"

// The player, over the foot of the page: what is playing on the left, the
// controls and the progress in the middle, the queue and the volume on the right.
Item {
    id: root
    visible: Music.now !== null && Music.page !== "playing"
    implicitHeight: Theme.z.bar

    readonly property bool waiting: Music.source === "apple" && MusicApple.snap?.etat === "loading"
    readonly property bool roomy: root.width > Theme.px(680)

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    Shadow { anchors.fill: parent; radius: Theme.r.panel; drop: Theme.px(8); strength: Theme.light ? 0.22 : 0.5 }
    Rectangle {
        anchors.fill: parent
        radius: Theme.r.panel
        color: Theme.c.raised
        border.width: 1
        border.color: Theme.c.outline
    }
    MouseArea { anchors.fill: parent }

    MouseArea {
        id: open
        anchors.left: parent.left
        anchors.right: middle.left
        anchors.rightMargin: Theme.px(16)
        height: parent.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: Tr.t("Now playing")
        Keys.onReturnPressed: Music.go("playing")
        Keys.onSpacePressed: Music.go("playing")
        onClicked: Music.go("playing")

        MusicCover {
            id: art
            x: Theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.px(48)
            height: width
            radius: Theme.r.thumb
            source: Music.now?.art ?? ""
            load: 160
            scale: open.containsMouse ? 1.04 : 1
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
        }
        FocusRing { anchors.fill: art; shown: open.activeFocus; around: art.radius }
        Column {
            anchors.left: art.right
            anchors.leftMargin: Theme.px(12)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.px(2)
            Label {
                width: parent.width
                elide: Text.ElideRight
                text: Music.now?.title ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                width: parent.width
                elide: Text.ElideRight
                text: Music.source === "apple" && MusicApple.playError !== "" ? MusicApple.playError : (Music.now?.sub ?? "")
                color: Theme.c.onDim
            }
        }
    }

    Column {
        id: middle
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.roomy ? 0 : Theme.px(32)
        width: root.roomy ? Math.min(Theme.px(420), root.width * 0.42) : Theme.px(200)
        spacing: 0
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.px(8)
            CircleButton {
                visible: Music.canShuffle && root.roomy
                anchors.verticalCenter: parent.verticalCenter
                icon: "shuffle"; name: Tr.t("Shuffle"); size: Theme.px(28)
                lit: Music.shuffled
                onActivated: Music.setShuffle(!Music.shuffled)
            }
            CircleButton { icon: "previous"; name: Tr.t("Previous"); size: Theme.px(32); anchors.verticalCenter: parent.verticalCenter; onActivated: Music.previous() }
            CircleButton {
                icon: Music.playing ? "pause" : "play"
                name: Music.playing ? Tr.t("Pause") : Tr.t("Play")
                busy: root.waiting
                glyph: Theme.px(24)
                size: Theme.px(40)
                onActivated: Music.playPause()
            }
            CircleButton { icon: "next"; name: Tr.t("Next"); size: Theme.px(32); anchors.verticalCenter: parent.verticalCenter; onActivated: Music.next() }
            CircleButton {
                visible: Music.canShuffle && root.roomy
                anchors.verticalCenter: parent.verticalCenter
                icon: Music.repeat === 2 ? "repeat-one" : "repeat"; name: Tr.t("Repeat"); size: Theme.px(28)
                lit: Music.repeat > 0
                onActivated: Music.cycleRepeat()
            }
        }
        Item {
            width: parent.width
            height: progress.implicitHeight
            Label {
                visible: root.roomy
                width: Theme.px(40)
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock(Music.time)
                font.pixelSize: Theme.f.tiny
                color: Theme.c.onDim
            }
            Slide {
                id: progress
                x: root.roomy ? Theme.px(48) : 0
                width: parent.width - x * 2
                name: Tr.t("Position")
                value: Music.length > 0 ? Math.min(1, Music.time / Music.length) : 0
                onMoved: v => { if (Music.length > 0) Music.seek(Music.length * v); }
            }
            Label {
                anchors.right: parent.right
                width: Theme.px(40)
                anchors.verticalCenter: parent.verticalCenter
                visible: root.roomy && Music.length > 0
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
        spacing: Theme.px(12)
        CircleButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "queue"; name: Tr.t("Queue"); size: Theme.px(32)
            lit: Music.page === "queue"
            onActivated: Music.go("queue")
        }
        Icon { visible: root.roomy; text: "volume"; color: Theme.c.onDim; anchors.verticalCenter: parent.verticalCenter }
        Slide {
            visible: root.roomy
            width: Theme.px(88)
            anchors.verticalCenter: parent.verticalCenter
            name: Tr.t("Volume")
            accent: Theme.c.on
            value: Music.volume
            onMoved: v => Music.setVolume(v)
        }
    }
}
