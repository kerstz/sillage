pragma Singleton

import QtQuick
import Quickshell

// Where the programs beside the interface live (scripts/, engine/, plugins/)
// and where the sockets go. SILLAGE_HOME points at a checkout.
Singleton {
    readonly property string data: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/sillage"
    readonly property string home: Quickshell.env("SILLAGE_HOME") || data
    readonly property string run: (Quickshell.env("XDG_RUNTIME_DIR") ?? "") + "/sillage"
}
