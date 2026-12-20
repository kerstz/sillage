import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// What is playing, over the whole window: the cover, the title, the controls,
// and the words beside it when the source has them. The ground takes its
// colours from the cover.
FocusScope {
    id: root
    signal closed()

    readonly property var now: Music.now
    readonly property var lines: Music.lyrics?.lignes ?? []
    readonly property bool synced: Music.lyrics?.synchro === true
    readonly property bool hasLyrics: root.lines.length > 0
    property bool wantLyrics: true
    readonly property bool words: root.hasLyrics && root.wantLyrics

    // Over a cover the page is dark in both themes; without one it is plain.
    readonly property bool tinted: back.tinted
    readonly property color ink: root.tinted ? "#ffffff" : Theme.c.on
    readonly property color inkDim: root.tinted ? "#ccffffff" : Theme.c.onDim
    readonly property color over: root.tinted ? "#2effffff" : Theme.c.surface3
    readonly property color rail: root.tinted ? "#47ffffff" : Theme.c.track

    Keys.onEscapePressed: root.closed()
    Keys.onSpacePressed: Music.playPause()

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

    component Control: CircleButton {
        ink: lit ? (root.tinted ? "#ffffff" : Theme.c.accent) : root.ink
        ground: lit ? (root.tinted ? "#3dffffff" : Theme.c.wash) : "transparent"
        groundOver: root.over
    }

    Backdrop {
        id: back
        anchors.fill: parent
        source: root.now?.art ?? ""
    }
    MouseArea { anchors.fill: parent }

    Control {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: Theme.px(16)
        z: 1
        icon: "chevron-down"
        name: Tr.t("Close")
        size: Theme.px(36)
        onActivated: root.closed()
    }
    Control {
        visible: root.hasLyrics
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.px(16)
        z: 1
        icon: "lyrics"
        name: Tr.t("Lyrics")
        size: Theme.px(36)
        lit: root.wantLyrics
        onActivated: root.wantLyrics = !root.wantLyrics
    }

    Empty {
        anchors.centerIn: parent
        visible: root.now === null
        width: Math.min(root.width, Theme.px(440))
        icon: "note"
        text: Tr.t("No song is playing.")
        actionText: Tr.t("Open the library")
        onActivated: Music.go("library")
    }

    // ── The cover and the controls ───────────────────────────────────
    ColumnLayout {
        id: main
        visible: root.now !== null
        readonly property real art: Math.max(Theme.px(180), Math.min(Theme.px(440), root.height - Theme.px(330), root.width * (root.words ? 0.36 : 0.6)))
        width: Math.max(main.art, Theme.px(320))
        anchors.verticalCenter: parent.verticalCenter
        x: root.words ? Math.max(Theme.px(64), root.width * 0.28 - width / 2) : (root.width - width) / 2
        spacing: 0
        Behavior on x { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: main.art
            Layout.preferredHeight: main.art
            Layout.bottomMargin: Theme.px(24)
            // A paused title steps back a little.
            scale: Music.playing ? 1 : 0.94
            Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }
            Shadow { anchors.fill: parent; drop: Theme.px(18); radius: Theme.r.card; strength: 0.5 }
            MusicCover {
                anchors.fill: parent
                source: root.now?.art ?? ""
                kind: "song"
                load: 720
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.px(12)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.px(2)
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.now?.title ?? ""
                    font.pixelSize: Theme.f.head
                    font.weight: Font.Bold
                    color: root.ink
                }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                        const n = root.now;
                        if (!n) return "";
                        return [n.sub, n.album].filter(x => (x ?? "") !== "").join(", ");
                    }
                    font.pixelSize: Theme.f.lead
                    color: root.inkDim
                }
            }
            Control {
                visible: Music.canLike(root.now?.src ?? "")
                icon: Music.nowLiked ? "heart" : "heart-outline"
                name: Tr.t("Like")
                size: Theme.px(36)
                onActivated: Music.likeNow()
            }
        }

        Slide {
            Layout.fillWidth: true
            Layout.topMargin: Theme.px(16)
            name: Tr.t("Position")
            accent: root.ink
            track: root.rail
            value: Music.length > 0 ? Math.min(1, root.shown / Music.length) : 0
            onMoved: v => { if (Music.length > 0) Music.seek(Music.length * v); }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: Theme.px(16)
            Label { text: root.clock(root.shown); color: root.inkDim; font.pixelSize: Theme.f.tiny }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: Music.qualityText(root.now?.q ?? null); color: root.inkDim; font.pixelSize: Theme.f.tiny }
            Label { anchors.right: parent.right; text: Music.length > 0 ? root.clock(Music.length) : ""; color: root.inkDim; font.pixelSize: Theme.f.tiny }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Theme.px(8)
            spacing: Theme.px(16)
            Control { visible: Music.canShuffle; icon: "shuffle"; name: Tr.t("Shuffle"); size: Theme.px(36); glyph: Theme.px(20); lit: Music.shuffled; onActivated: Music.setShuffle(!Music.shuffled) }
            Control { icon: "previous"; name: Tr.t("Previous"); size: Theme.px(48); onActivated: Music.previous() }
            Control {
                icon: Music.playing ? "pause" : "play"
                name: Music.playing ? Tr.t("Pause") : Tr.t("Play")
                busy: Music.source === "apple" && MusicApple.snap?.etat === "loading"
                size: Theme.px(64)
                glyph: Theme.px(44)
                onActivated: Music.playPause()
            }
            Control { icon: "next"; name: Tr.t("Next"); size: Theme.px(48); onActivated: Music.next() }
            Control {
                visible: Music.canShuffle
                icon: Music.repeat === 2 ? "repeat-one" : "repeat"
                name: Tr.t("Repeat")
                size: Theme.px(36)
                glyph: Theme.px(20)
                lit: Music.repeat > 0
                onActivated: Music.cycleRepeat()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.px(8)
            spacing: Theme.px(12)
            Icon { text: "volume"; color: root.inkDim }
            Slide {
                Layout.fillWidth: true
                name: Tr.t("Volume")
                accent: root.inkDim
                track: root.rail
                value: Music.volume
                onMoved: v => Music.setVolume(v)
            }
        }
    }

    // ── The words ────────────────────────────────────────────────────
    ListView {
        id: words
        visible: opacity > 0
        opacity: root.words ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }
        x: main.x + main.width + Theme.px(72)
        width: root.width - x - Theme.px(64)
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.px(56)
        anchors.bottomMargin: Theme.px(56)
        clip: true
        spacing: Theme.px(24)
        boundsBehavior: Flickable.StopAtBounds
        model: root.lines
        // Room at both ends, so the first and the last line reach that place too.
        header: Item { width: 1; height: root.synced ? words.height * 0.36 : 0 }
        footer: Item { width: 1; height: root.synced ? words.height * 0.5 : 0 }
        // The line being sung sits above the middle of the page.
        preferredHighlightBegin: height * 0.4 - Theme.px(24)
        preferredHighlightEnd: height * 0.4 + Theme.px(24)
        highlightRangeMode: root.synced ? ListView.ApplyRange : ListView.NoHighlightRange
        highlightMoveDuration: Theme.slow
        currentIndex: Math.max(0, root.sung)
        delegate: Label {
            id: line
            required property var modelData
            required property int index
            readonly property int away: Math.abs(line.index - root.sung)
            // Lines go out before they meet the edge of the page.
            readonly property real edge: Math.max(0, Math.min(1, (line.y - words.contentY + line.height) / Theme.px(80), (words.contentY + words.height - line.y) / Theme.px(80)))
            property real weight: !root.synced ? 0.85 : line.away === 0 ? 1 : line.away === 1 ? 0.5 : 0.36
            width: ListView.view.width
            wrapMode: Text.WordWrap
            text: modelData.l
            font.pixelSize: Theme.f.title
            font.weight: Font.Bold
            color: root.ink
            opacity: line.weight * line.edge
            Behavior on weight { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }
            MouseArea {
                anchors.fill: parent
                enabled: root.synced
                cursorShape: root.synced ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: Music.seek(line.modelData.t)
            }
        }
    }
}
