import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// What is playing, large: the cover, the line of the title, the controls,
// and the words beside it when the source has them, the line being sung
// written plain and the others dimmed around it.
Item {
    id: root

    readonly property var now: Music.now
    readonly property var lines: Music.lyrics?.lignes ?? []
    readonly property bool synced: Music.lyrics?.synchro === true
    readonly property bool hasLyrics: root.lines.length > 0

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : String(m)) + ":" + String(sec).padStart(2, "0");
    }

    // Between two readings of the position, time is counted here, so the
    // words move on the beat rather than once a second.
    property real shown: Music.time
    property real stamp: 0
    Connections {
        target: Music
        function onTimeChanged(): void { root.shown = Music.time; root.stamp = Date.now(); }
    }
    Timer {
        interval: 200
        repeat: true
        running: root.visible && Music.playing && root.synced
        onTriggered: root.shown = Music.time + Math.min(1.5, (Date.now() - root.stamp) / 1000)
    }

    readonly property int sung: {
        if (!root.synced) return -1;
        const t = root.shown + 0.25;
        let k = -1;
        for (let i = 0; i < root.lines.length; i++) {
            if (root.lines[i].t <= t) k = i; else break;
        }
        return k;
    }

    // A round button that stays lit while its mode is on.
    component Mode: Rectangle {
        id: mode
        property string icon: ""
        property bool on: false
        signal activated()
        width: Theme.px(34); height: width; radius: width / 2
        color: mode.on ? Theme.c.wash : (mma.containsMouse ? Theme.c.surface3 : "transparent")
        border.width: mode.on ? 0 : 1
        border.color: Theme.c.outline
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Icon { anchors.centerIn: parent; text: mode.icon; size: mode.width * 0.46; color: mode.on ? Theme.c.accent : Theme.c.on }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mode.activated() }
    }

    Label {
        anchors.centerIn: parent
        visible: root.now === null
        text: Tr.t("The queue is empty.")
        color: Theme.c.onDim
        font.pixelSize: Theme.f.text
    }

    RowLayout {
        visible: root.now !== null
        anchors.fill: parent
        anchors.leftMargin: Theme.z.pageSide
        anchors.rightMargin: Theme.px(40)
        anchors.topMargin: Theme.px(40)
        anchors.bottomMargin: Theme.px(40)
        spacing: Theme.px(44)

        Item { visible: !root.hasLyrics; Layout.fillWidth: true }

        ColumnLayout {
            Layout.preferredWidth: Theme.px(360)
            Layout.maximumWidth: Theme.px(360)
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.px(2)

            MusicCover {
                Layout.fillWidth: true
                Layout.preferredHeight: width
                Layout.bottomMargin: Theme.px(18)
                radius: Theme.r.card
                source: root.now?.art ?? ""
                kind: "song"
                load: 720
            }

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.px(2)
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.now?.title ?? ""
                        font.pixelSize: Theme.px(22)
                        font.weight: Font.DemiBold
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            const n = root.now;
                            if (!n) return "";
                            return [n.sub, n.album].filter(x => (x ?? "") !== "").join(", ");
                        }
                        font.pixelSize: Theme.f.text
                        color: Theme.c.onDim
                    }
                }
                CircleButton {
                    visible: Music.canLike(root.now?.src ?? "")
                    icon: Music.nowLiked ? "heart" : "heart-outline"
                    size: Theme.px(32)
                    onActivated: Music.likeNow()
                }
            }

            Rectangle {
                id: track
                Layout.fillWidth: true
                Layout.topMargin: Theme.px(16)
                implicitHeight: Theme.px(3)
                radius: height / 2
                color: Theme.c.surface3
                Rectangle {
                    height: parent.height
                    radius: height / 2
                    width: Music.length > 0 ? parent.width * Math.min(1, root.shown / Music.length) : 0
                    color: Theme.c.accent
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Theme.px(8)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (m) => {
                        if (Music.length > 0)
                            Music.seek(Music.length * Math.max(0, Math.min(1, (m.x - Theme.px(8)) / track.width)));
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Theme.px(4)
                Label { text: root.clock(root.shown); color: Theme.c.onDim; font.family: Theme.f.sans; font.pixelSize: Theme.f.note }
                Item { Layout.fillWidth: true }
                Label { text: Music.qualityText(root.now?.q ?? null); color: Theme.c.onDim; font.pixelSize: Theme.f.note }
                Item { Layout.fillWidth: true }
                Label {
                    text: Music.length > 0 ? root.clock(Music.length) : ""
                    color: Theme.c.onDim; font.family: Theme.f.sans; font.pixelSize: Theme.f.note
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.px(10)
                spacing: Theme.px(14)
                Mode { visible: Music.canShuffle; icon: "shuffle"; on: Music.shuffled; onActivated: Music.setShuffle(!Music.shuffled) }
                CircleButton { icon: "previous"; size: Theme.px(38); onActivated: Music.previous() }
                CircleButton { icon: Music.playing ? "pause" : "play"; filled: true; size: Theme.px(52); onActivated: Music.playPause() }
                CircleButton { icon: "next"; size: Theme.px(38); onActivated: Music.next() }
                Mode {
                    visible: Music.canShuffle
                    icon: Music.repeat === 2 ? "repeat-one" : (Music.repeat === 1 ? "repeat" : "repeat-off")
                    on: Music.repeat > 0
                    onActivated: Music.cycleRepeat()
                }
            }

            RowLayout {
                Layout.topMargin: Theme.px(14)
                spacing: Theme.px(10)
                Icon { text: "volume"; size: Theme.z.iconL; color: Theme.c.onDim }
                Slide {
                    Layout.fillWidth: true
                    value: Music.volume
                    onMoved: (v) => Music.setVolume(v)
                }
            }
        }

        Item { visible: !root.hasLyrics; Layout.fillWidth: true }

        // ── The words ────────────────────────────────────────────────
        ListView {
            id: words
            visible: root.hasLyrics
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Theme.px(18)
            boundsBehavior: Flickable.StopAtBounds
            model: root.lines
            // The line being sung sits in the middle of the page.
            preferredHighlightBegin: height / 2 - Theme.px(30)
            preferredHighlightEnd: height / 2 + Theme.px(30)
            highlightRangeMode: root.synced ? ListView.ApplyRange : ListView.NoHighlightRange
            highlightMoveDuration: Theme.slow
            currentIndex: Math.max(0, root.sung)
            delegate: Label {
                required property var modelData
                required property int index
                width: ListView.view.width
                wrapMode: Text.WordWrap
                text: modelData.l
                font.pixelSize: Theme.px(21)
                font.weight: index === root.sung ? Font.DemiBold : Font.Normal
                color: !root.synced ? Theme.c.onDim
                     : index === root.sung ? Theme.c.on
                     : (index < root.sung ? Theme.c.onFaint : Theme.c.onDim)
                Behavior on color { ColorAnimation { duration: Theme.med } }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.synced
                    cursorShape: root.synced ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: Music.seek(parent.modelData.t)
                }
            }
        }
    }
}
