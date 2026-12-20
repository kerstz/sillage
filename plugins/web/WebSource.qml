import QtQuick
import Quickshell
import Quickshell.Io

// One web source (docs/sources.md). Searching runs web.py once; playing
// keeps one mpv while there is a queue. No program runs before the first use.
QtObject {
    id: root

    property string sourceId: ""
    property string name: ""
    property string provider: ""
    property string runDir: ""

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("web.py").toString().replace("file://", ""))
    readonly property string socketPath: root.runDir + "/web-" + root.provider + ".sock"

    property var results: []          // null while a search runs
    property string error: ""
    property var queue: []
    property int pos: -1
    property bool paused: true
    property real time: 0
    property real length: 0
    property real volume: 0.7
    property var pending: null
    property bool playFound: false

    readonly property var now: root.pos >= 0 && root.pos < root.queue.length ? root.queue[root.pos] : null
    readonly property bool alive: root.now !== null
    readonly property bool playing: root.alive && !root.paused
    readonly property var quality: null

    function search(text: string): void {
        root.results = null;
        root.error = "";
        searcher.running = false;
        searcher.command = ["python3", "-I", root.script, "search", root.provider, text];
        searcher.running = true;
    }
    function playFirst(text: string): void { root.playFound = true; root.search(text); }

    function play(list: var, index: int): void {
        if (list.length === 0) return;
        root.queue = list.slice(0, 300);
        root.pending = Math.max(0, Math.min(root.queue.length - 1, index));
        if (link.connected) root.start();
        else { player.running = true; dial.restart(); }
    }
    function add(list: var): void {
        if (!root.alive) { root.play(list, 0); return; }
        for (const it of list) root.send(["loadfile", it.id, "append"]);
        root.queue = root.queue.concat(list);
    }
    function start(): void {
        const at = root.pending;
        root.pending = null;
        root.queue.forEach((it, i) => root.send(["loadfile", it.id, i === 0 ? "replace" : "append"]));
        root.send(["set_property", "playlist-pos", at]);
        root.send(["set_property", "volume", Math.round(root.volume * 100)]);
        root.send(["set_property", "pause", false]);
    }

    function pause(): void { root.send(["set_property", "pause", true]); }
    function resume(): void { root.send(["set_property", "pause", false]); }
    function toggle(): void { root.send(["cycle", "pause"]); }
    function next(): void { root.send(["playlist-next"]); }
    function previous(): void { root.send(["playlist-prev"]); }
    function seek(seconds: real): void { root.send(["set_property", "time-pos", Math.max(0, seconds)]); }
    function jump(index: int): void { root.send(["set_property", "playlist-pos", index]); }
    function setVolume(v: real): void { root.volume = v; root.send(["set_property", "volume", Math.round(v * 100)]); }
    function stop(): void { root.send(["quit"]); }
    function send(command: var): void {
        if (!link.connected) return;
        link.write(JSON.stringify({ command: command }) + "\n");
        link.flush();
    }

    property Process searcher: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                let d = null;
                try { d = JSON.parse(text); } catch (e) {}
                if (!d) return;
                root.error = d.ok ? "" : String(d.error);
                root.results = (d.items ?? []).map(x => Object.assign(x, { src: root.sourceId, kind: "song" }));
                if (root.playFound) { root.playFound = false; root.play(root.results, 0); }
            }
        }
    }

    property Process player: Process {
        command: ["setpriv", "--pdeathsig", "TERM", "--", "python3", "-I", root.script, "player", root.provider, root.socketPath]
    }

    property Timer dial: Timer {
        interval: 100
        repeat: true
        property int tries: 0
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            if (link.connected || ++tries > 80) { stop(); return; }
            link.connected = true;
        }
    }

    property Socket link: Socket {
        path: root.socketPath
        onConnectionStateChanged: {
            if (connected) {
                ["pause", "playlist-pos", "duration"].forEach((n, i) => root.send(["observe_property", i + 1, n]));
                if (root.pending !== null) root.start();
            } else {
                root.pos = -1; root.paused = true; root.time = 0; root.length = 0;
            }
        }
        parser: SplitParser {
            onRead: line => {
                let m = null;
                try { m = JSON.parse(line); } catch (e) { return; }
                if (m.event === "property-change") {
                    if (m.name === "pause") root.paused = m.data !== false;
                    else if (m.name === "playlist-pos") { root.pos = typeof m.data === "number" ? m.data : -1; root.time = 0; }
                    else if (m.name === "duration") root.length = typeof m.data === "number" ? m.data : 0;
                } else if (m.request_id === 11 && typeof m.data === "number") {
                    root.time = m.data;
                }
            }
        }
    }

    property Timer clock: Timer {
        interval: 1000
        repeat: true
        running: root.playing
        onTriggered: {
            link.write(JSON.stringify({ command: ["get_property", "time-pos"], request_id: 11 }) + "\n");
            link.flush();
        }
    }
}
