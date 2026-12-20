import QtQuick
import Quickshell
import "services"

// Sillage on its own: `qs -p <this folder>`. To host it inside your own
// shell, import the folder and add `Sillage {}` instead.
ShellRoot {
    Sillage {}
    Component.onCompleted: Music.show()
}
