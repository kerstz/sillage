pragma Singleton

import QtQuick
import Quickshell

// Every colour, size and duration of Sillage. Dark by default;
// SILLAGE_THEME=light for the light set, SILLAGE_SCALE to enlarge,
// SILLAGE_MOTION=0 to stop the transitions.
//
// The accent is for icons, what plays, the focus and the progress, never for a
// text: at small sizes it would fall under a 4.5 to 1 contrast.
Singleton {
    id: root

    readonly property real s: Math.max(0.75, Math.min(2.5, Number(Quickshell.env("SILLAGE_SCALE") ?? 1) || 1))
    function px(v: real): int { return Math.round(v * root.s); }

    readonly property bool light: Quickshell.env("SILLAGE_THEME") === "light"
    readonly property bool still: Quickshell.env("SILLAGE_MOTION") === "0"

    readonly property QtObject c: QtObject {
        readonly property color accent:   root.light ? "#e0431f" : "#ff5533"
        readonly property color bg:       root.light ? "#ffffff" : "#18181a"
        readonly property color side:     root.light ? "#f5f5f7" : "#212124"
        readonly property color raised:   root.light ? "#ffffff" : "#2b2b2f"
        readonly property color stripe:   root.light ? "#06000000" : "#07ffffff"
        readonly property color surface2: root.light ? "#0d000000" : "#12ffffff"
        readonly property color surface3: root.light ? "#17000000" : "#20ffffff"
        readonly property color on:       root.light ? "#1d1d1f" : "#f5f5f7"
        readonly property color onDim:    root.light ? "#a6000000" : "#a6ffffff"
        readonly property color onFaint:  root.light ? "#59000000" : "#59ffffff"
        readonly property color outline:  root.light ? "#17000000" : "#14ffffff"
        readonly property color track:    root.light ? "#21000000" : "#2effffff"
        readonly property color chosen:   root.light ? "#ffffff" : "#33ffffff"
        readonly property color wash:     root.light ? "#1fe0431f" : "#29ff5533"
        readonly property color play:     root.light ? "#1d1d1f" : "#f5f5f7"
        readonly property color playInk:  root.light ? "#ffffff" : "#18181a"
        readonly property color shade:    root.light ? "#2e000000" : "#80000000"
    }

    // The system's own font; times use tabular figures (see ui/Label.qml).
    readonly property QtObject f: QtObject {
        readonly property string sans: Qt.application.font.family
        readonly property int tiny:    root.px(11)
        readonly property int body:    root.px(13)
        readonly property int lead:    root.px(15)
        readonly property int head:    root.px(20)
        readonly property int title:   root.px(28)
        readonly property int display: root.px(34)
    }

    // Two radii and the pill. A thumbnail is too small for the first one.
    readonly property QtObject r: QtObject {
        readonly property int pill: 999
        readonly property int panel: root.px(16)
        readonly property int card: root.px(10)
        readonly property int thumb: root.px(6)
    }

    readonly property QtObject z: QtObject {
        readonly property int iconM: root.px(18)
        readonly property int iconL: root.px(20)
        readonly property int side: root.px(232)
        readonly property int bar: root.px(72)
        readonly property int pageSide: root.px(32)
        readonly property int bleed: root.px(12)
        readonly property real rail: root.px(4)
        readonly property real railWide: root.px(8)
    }

    readonly property int fast: root.still ? 0 : 150
    readonly property int slow: root.still ? 0 : 250
    readonly property int ease: Easing.OutCubic
}
