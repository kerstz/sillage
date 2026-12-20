import QtQuick
import "ui"
import Quickshell
import Quickshell.Io
import "services"

// The window and the IPC target. No item is built while the window is shut.
Scope {
    id: root
    property int windowWidth: 1200
    property int windowHeight: 780
    LazyLoader {
        active: Music.open
        FloatingWindow {
            title: "Sillage"
            implicitWidth: Theme.px(root.windowWidth)
            implicitHeight: Theme.px(root.windowHeight)
            minimumSize: Qt.size(Theme.px(860), Theme.px(560))
            color: Theme.c.bg
            onVisibleChanged: if (!visible) Music.hide()
            MusicSheet { anchors.fill: parent }
        }
    }

    // qs ipc call sillage toggle | open | hide | play <words> | search <words>
    IpcHandler {
        target: "sillage"
        function toggle(): void { Music.toggle(); }
        function open(): void { Music.show(); }
        function hide(): void { Music.hide(); }
        function search(text: string): void { Music.show(); Music.search(text); }
        function play(text: string): void { Music.playText(text); }
        function pause(): void { Music.pause(); }
        function next(): void { Music.next(); }
        function previous(): void { Music.previous(); }
        function state(): string { return Music.stateText(); }
    }
}
