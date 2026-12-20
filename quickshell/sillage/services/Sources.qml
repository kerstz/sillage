pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../ui"

// The sources of the window. Three are built in (apple, files, archive);
// every other one is a plugin, created only when sources.json turns it on.
// The core knows the plugin interface only (docs/sources.md).
Singleton {
    id: root

    property var enabled: ({ apple: true, files: true, archive: true })
    property var plugins: []          // the created source objects
    property bool ready: false
    signal claimed(string id)         // a plugin started playing

    function on(id: string): bool { return root.enabled[id] === true; }
    function byId(id: string): var { return root.plugins.find(p => p.sourceId === id) ?? null; }

    function load(found: var): void {
        const made = [];
        for (const p of found) {
            const component = Qt.createComponent(p.component);
            if (component.status !== Component.Ready) {
                console.warn("source " + p.id + ": " + component.errorString());
                continue;
            }
            const object = component.createObject(root, Object.assign({}, p.properties, {
                sourceId: p.id, name: p.name, runDir: Paths.run
            }));
            if (!object) continue;
            object.playingChanged.connect(() => { if (object.playing) root.claimed(object.sourceId); });
            made.push(object);
        }
        root.plugins = made;
    }

    LoggedProcess {
        running: true
        command: ["python3", "-I", Paths.home + "/scripts/sources.py", Paths.home + "/plugins"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = null;
                try { d = JSON.parse(text); } catch (e) {}
                if (d?.enabled) {
                    root.enabled = d.enabled;
                    root.load(d.plugins ?? []);
                }
                root.ready = true;
            }
        }
    }
}
