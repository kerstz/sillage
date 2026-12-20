pragma Singleton

import QtQuick
import Quickshell
import "lang/fr.js" as Fr

// Texts are written in English where they are used and passed through t().
// French follows the system language; SILLAGE_LANG=en|fr overrides it.
Singleton {
    id: root

    readonly property string wanted: Quickshell.env("SILLAGE_LANG") ?? ""
    readonly property bool fr: root.wanted === "fr" || (root.wanted !== "en" && Qt.locale().name.substring(0, 2) === "fr")

    function t(s: string): string {
        const v = root.fr ? Fr.table[s] : undefined;
        return v === undefined ? s : v;
    }

    // One word, two senses: the sense is tried first.
    function tc(sense: string, s: string): string {
        const v = root.fr ? Fr.table[sense + "::" + s] : undefined;
        return v === undefined ? root.t(s) : v;
    }
}
