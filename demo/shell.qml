import QtQuick
import Quickshell
import "sillage"
import "sillage/services"

// The window on its own, against the fake engine. SILLAGE_DEMO_PAGE picks the
// page shown (home, library, playlists, queue, downloads, album, playing),
// SILLAGE_DEMO_SIZE the size of the window (1200x750).
ShellRoot {
    id: demo
    readonly property string page: Quickshell.env("SILLAGE_DEMO_PAGE") || "home"
    readonly property var size: (Quickshell.env("SILLAGE_DEMO_SIZE") || "1200x750").split("x")
    property int step: 0

    Sillage {
        windowWidth: Number(demo.size[0])
        windowHeight: Number(demo.size[1])
    }

    Component.onCompleted: Music.show()

    // Opens an album, plays its third title from the middle, then shows the page.
    Timer {
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            if (MusicApple.state !== "ready" || !MusicApple.home) return;
            const albums = Music.fromAppleList((MusicApple.home.find(r => r.cle === "top_albums") ?? {}).items);
            if (demo.step === 0) {
                Music.openItem(albums[0]);
            } else if (demo.step === 1) {
                Music.playItem(Music.itemTracks[2], Music.itemTracks, 2, false);
            } else if (demo.step === 2) {
                Music.seek(88);
            } else if (demo.step === 3) {
                if (demo.page !== "album") Music.go(demo.page);
                console.log("demo ready");
                running = false;
            }
            demo.step++;
        }
    }
}
