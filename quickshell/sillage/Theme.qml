pragma Singleton

import QtQuick
import Quickshell

// Every colour, size and duration of Sillage. Dark by default;
// SILLAGE_THEME=light for the light set, SILLAGE_SCALE to enlarge.
Singleton {
    id: root

    readonly property real s: Math.max(0.75, Math.min(2.5, Number(Quickshell.env("SILLAGE_SCALE") ?? 1) || 1))
    function px(v: real): int { return Math.round(v * root.s); }

    readonly property bool light: Quickshell.env("SILLAGE_THEME") === "light"

    readonly property QtObject c: QtObject {
        readonly property color accent:   root.light ? "#e0431f" : "#ff5533"
        readonly property color bg:       root.light ? "#ffffff" : "#121212"
        readonly property color surface:  root.light ? "#f5f5f7" : "#1c1c1e"
        readonly property color surface2: root.light ? "#0a000000" : "#0fffffff"
        readonly property color surface3: root.light ? "#14000000" : "#1affffff"
        readonly property color on:       root.light ? "#1d1d1f" : "#f5f5f7"
        readonly property color onDim:    root.light ? "#99000000" : "#99ffffff"
        readonly property color onFaint:  root.light ? "#59000000" : "#59ffffff"
        readonly property color outline:  root.light ? "#1a000000" : "#1affffff"
        readonly property color track:    root.light ? "#24000000" : "#29ffffff"
        readonly property color wash:     root.light ? "#24e0431f" : "#24ff5533"
        readonly property color focus:    root.light ? "#61e0431f" : "#61ff5533"
        readonly property color play:     root.light ? "#1d1d1f" : "#ffffff"
        readonly property color playInk:  root.light ? "#ffffff" : "#000000"
    }

    // The system's own font; times use tabular figures (see ui/Label.qml).
    readonly property QtObject f: QtObject {
        readonly property string sans: Qt.application.font.family
        readonly property int tiny:  root.px(11)
        readonly property int note:  root.px(12)
        readonly property int body:  root.px(13)
        readonly property int text:  root.px(13)
        readonly property int head:  root.px(17)
        readonly property int title: root.px(28)
    }

    readonly property QtObject r: QtObject {
        readonly property int pill: 999
        readonly property int sheet: root.px(16)
        readonly property int card: root.px(10)
        readonly property int row: root.px(8)
        readonly property int tiny: root.px(8)
    }

    readonly property QtObject z: QtObject {
        readonly property int iconM: root.px(16)
        readonly property int iconL: root.px(20)
        readonly property int side: root.px(228)
        readonly property int bar: root.px(72)
        readonly property int pageSide: root.px(32)
        readonly property int bleed: root.px(12)
        readonly property real rail: root.px(4)
        readonly property real knob: root.px(12)
    }

    readonly property int fast: 150
    readonly property int ease: Easing.InOutQuad
}
