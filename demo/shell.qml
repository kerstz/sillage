import QtQuick
import Quickshell
import "sillage"
import "sillage/services"

// The window on its own, against the fake engine. SILLAGE_DEMO_PAGE picks the
// page shown (home, library, album, playing).
ShellRoot {
    id: demo
    readonly property string page: Quickshell.env("SILLAGE_DEMO_PAGE") || "home"
    property int step: 0

    Sillage {
        windowWidth: 1440
        windowHeight: 900
    }

    Component.onCompleted: Music.show()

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
                Music.playWhole(albums[0], false);
            } else if (demo.step === 3) {
                if (demo.page !== "album") Music.go(demo.page);
                console.log("demo ready");
                running = false;
            }
            demo.step++;
        }
    }
}
