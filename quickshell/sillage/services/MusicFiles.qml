pragma Singleton

import QtQuick
import Quickshell
import "../ui"
import Quickshell.Io
import ".."

// The music files of this computer, for the Music sheet.
//
// scripts/library.py keeps a small index of the chosen folder (title,
// artist, album, length, format, cover) and answers what the sheet asks;
// it never runs in the background. The player is mpv, started by that
// script on the first title and gone after the last one: from then on
// this file speaks to mpv directly, on its socket, and mpv tells back what
// changes (pause, title, length) without being asked. Only the position is
// asked for, once a second, and only while the sheet is open.
Singleton {
    id: root

    readonly property string script: Paths.home + "/scripts/library.py"
    readonly property string socketPath: Paths.run + "/mpv.sock"

    // ── The index ────────────────────────────────────────────────────
    property string folder: ""
    property bool folderExists: true
    property bool indexing: false
    property bool indexed: false
    property int count: 0
    property real lastIndex: 0
    property var home: null
    property var albums: null
    property var artists: null
    property var playlists: null
    property var results: null
    property string error: ""

    // Looked at when the sheet opens: the index is brought up to date (only
    // what changed is read again), then the shelves.
    property bool lookedBack: false
    function wake(): void {
        // A player from before (a reload of the shell): looked for once.
        if (!root.lookedBack && !sock.connected) {
            root.lookedBack = true;
            sock.connected = true;
        }
        if (root.indexing || Date.now() - root.lastIndex < 120000)
            return;
        root.run(["indexer"], "index");
    }

    function setFolder(path: string): void {
        const p = String(path ?? "").trim();
        if (p === "" || p.length > 1000)
            return;
        root.run(["dossier", p], "folder");
    }

    function loadAlbums(): void { root.run(["albums", "0", "2000"], "albums"); }
    function loadArtists(): void { root.run(["artistes"], "artists"); }
    function loadPlaylists(): void { root.run(["listes"], "playlists"); }

    function search(text: string): void {
        const q = String(text ?? "").trim().substring(0, 200);
        root.results = null;
        if (q !== "")
            root.run(["chercher", q], "search");
    }

    // One question at a time per kind: the last one wins.
    property var askers: ({})
    function run(args: var, kind: string): void {
        if (kind === "index")
            root.indexing = true;
        const p = asker.createObject(root, { kind: kind });
        p.command = ["nice", "-n", "10", "python3", "-I", root.script].concat(args);
        const old = root.askers[kind];
        if (old) { old.stale = true; old.quiet = true; old.running = false; }
        root.askers[kind] = p;
        p.running = true;
    }

    // Album, playlist, lyrics: answered to whoever asked.
    function fetch(args: var, done: var): void {
        const p = asker.createObject(root, { kind: "fetch", done: done });
        p.command = ["python3", "-I", root.script].concat(args);
        p.running = true;
    }

    function parse(text: string): var {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    function answer(kind: string, d: var): void {
        if (kind === "index") {
            root.indexing = false;
            root.lastIndex = Date.now();
            if (!d || !d.ok) { root.error = d?.erreur ?? Tr.t("The index could not be read."); return; }
            root.error = d.tags === false ? Tr.t("Mutagen is not installed: titles come from file names.") : "";
            root.folder = d.dossier ?? "";
            root.folderExists = d.existe === true;
            root.count = d.titres ?? 0;
            root.indexed = true;
            root.run(["accueil"], "home");
            if (root.albums !== null) root.loadAlbums();
            if (root.artists !== null) root.loadArtists();
            if (root.playlists !== null) root.loadPlaylists();
        } else if (kind === "folder") {
            if (d && d.ok) {
                root.folder = d.dossier;
                // emptied, not forgotten: what was asked for is asked again once the new folder is read
                root.home = null;
                if (root.albums !== null) root.albums = [];
                if (root.artists !== null) root.artists = [];
                if (root.playlists !== null) root.playlists = [];
                root.lastIndex = 0;
                root.wake();
            } else {
                root.error = Tr.t("That is not a folder.");
            }
        } else if (kind === "home") {
            root.home = d && d.ok ? (d.rangs ?? []) : [];
        } else if (kind === "albums") {
            root.albums = d && d.ok ? (d.items ?? []) : [];
        } else if (kind === "artists") {
            root.artists = d && d.ok ? (d.items ?? []) : [];
        } else if (kind === "playlists") {
            root.playlists = d && d.ok ? (d.items ?? []) : [];
        } else if (kind === "search") {
            root.results = d && d.ok ? d : { titres: [], albums: [] };
        }
    }

    Component {
        id: asker
        LoggedProcess {
            id: proc
            property string kind: ""
            property var done: null
            property bool stale: false
            stdout: StdioCollector {
                onStreamFinished: {
                    const p = proc;
                    if (p.stale) return;
                    const d = root.parse(text);
                    if (p.kind === "fetch") { if (p.done) p.done(d); }
                    else root.answer(p.kind, d);
                }
            }
            onExited: (code) => {
                if (kind === "index" && code !== 0 && !stale) root.indexing = false;
                destroy(1000);
            }
        }
    }

    // ── The player ───────────────────────────────────────────────────
    property bool alive: sock.connected
    property var queue: []
    property int pos: -1
    property bool paused: true
    property real time: 0
    property real length: 0
    property real volume: 100
    property bool shuffled: false
    property int repeat: 0                  // 0 no, 1 the title, 2 the list
    property bool loop1: false
    property bool loopAll: false
    readonly property bool playing: root.alive && !root.paused && root.pos >= 0
    readonly property var now: (root.alive && root.pos >= 0 && root.pos < root.queue.length) ? root.queue[root.pos] : null
    property var pending: null

    // What mpv may be given: a file of the index (an absolute path), or a
    // live recording streamed from archive.org (that address and no other).
    function playable(i: var): bool {
        if (!i || i.kind !== "song" || typeof i.p !== "string" || i.p.length > 4096) return false;
        if (i.src === "files") return i.p.startsWith("/");
        if (i.src === "archive") return /^https:\/\/archive\.org\/download\/[A-Za-z0-9][A-Za-z0-9._-]{0,99}\/[^\s\u0000-\u001f]+$/.test(i.p);
        return false;
    }

    function play(items: var, index: int, mix: bool, start: real): void {
        const list = (items ?? []).filter(root.playable);
        if (list.length === 0)
            return;
        const at = Math.max(0, Math.min(list.length - 1, index));
        root.pending = { list: list.slice(0, 2000), at: at, mix: mix === true, start: start > 0 && start < 86400 ? start : 0 };
        if (sock.connected) root.load();
        else starter.running = true;
    }

    function load(): void {
        const job = root.pending;
        root.pending = null;
        if (!job) return;
        const list = job.list;
        let at = job.at;
        root.queue = list;
        root.pos = at;
        if (job.start > 0) root.send(["loadfile", list[at].p, "replace", -1, "start=" + job.start.toFixed(1)]);
        else root.send(["loadfile", list[at].p, "replace"]);
        for (let i = at + 1; i < list.length; i++) root.send(["loadfile", list[i].p, "append"]);
        for (let i = 0; i < at; i++) root.send(["loadfile", list[i].p, "insert-at", i]);
        root.send(["set_property", "pause", false]);
        if (job.mix) root.setShuffle(true);
        else if (root.shuffled) { root.shuffled = false; }
        if (list[at].src === "files") root.fetch(["noter", list[at].id], null);
    }

    function send(cmd: var): void { root.ask(cmd, 0); }
    function ask(cmd: var, rid: int): void {
        if (!sock.connected) return;
        sock.write(JSON.stringify(rid > 0 ? { command: cmd, request_id: rid } : { command: cmd }) + "\n");
        sock.flush();
    }

    function setPause(p: bool): void { root.send(["set_property", "pause", p]); }
    function toggle(): void { root.send(["cycle", "pause"]); }
    function next(): void { root.send(["playlist-next", "weak"]); }
    function previous(): void {
        if (root.time > 4) root.send(["seek", 0, "absolute"]);
        else root.send(["playlist-prev", "weak"]);
    }
    function seek(s: real): void { root.send(["seek", Math.max(0, s), "absolute"]); root.time = s; }
    function jump(i: int): void { root.send(["set_property", "playlist-pos", i]); root.setPause(false); }
    function stop(): void { root.send(["quit"]); }
    function setVolume(v: real): void {
        root.volume = Math.max(0, Math.min(100, v));
        root.send(["set_property", "volume", root.volume]);
        volSave.restart();
    }
    function setShuffle(on: bool): void {
        root.send([on ? "playlist-shuffle" : "playlist-unshuffle"]);
        root.shuffled = on;
        root.ask(["get_property", "playlist"], 21);
    }
    function cycleRepeat(): void {
        const r = (root.repeat + 1) % 3;      // no, then the list, then the title
        root.send(["set_property", "loop-playlist", r === 1 ? "inf" : "no"]);
        root.send(["set_property", "loop-file", r === 2 ? "inf" : "no"]);
    }

    Timer {
        id: volSave
        interval: 800
        onTriggered: root.fetch(["volume", String(Math.round(root.volume))], null)
    }

    LoggedProcess {
        id: starter
        command: ["python3", "-I", root.script, "lecteur"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = root.parse(text);
                if (d && d.ok) sock.connected = true;
                else { root.error = d?.erreur ?? Tr.t("The player does not start."); root.pending = null; }
            }
        }
    }

    Socket {
        id: sock
        path: root.socketPath
        onConnectionStateChanged: {
            if (connected) {
                const watch = ["pause", "playlist-pos", "duration", "volume", "loop-file", "loop-playlist", "idle-active"];
                for (let i = 0; i < watch.length; i++)
                    root.ask(["observe_property", i + 1, watch[i]], 0);
                if (root.pending) root.load();
                else root.ask(["get_property", "playlist"], 21);
            } else {
                root.queue = []; root.pos = -1; root.paused = true; root.time = 0; root.length = 0;
            }
        }
        parser: SplitParser {
            onRead: (line) => {
                const m = root.parse(line);
                if (!m) return;
                if (m.event === "property-change") {
                    const v = m.data;
                    switch (m.name) {
                    case "pause": root.paused = v !== false; break;
                    case "playlist-pos": root.pos = typeof v === "number" ? v : -1; root.time = 0; break;
                    case "duration": root.length = typeof v === "number" ? v : 0; break;
                    case "volume": if (typeof v === "number") root.volume = v; break;
                    case "loop-file": root.loop1 = v === "inf" || v === true; root.repeat = root.loop1 ? 2 : (root.loopAll ? 1 : 0); break;
                    case "loop-playlist": root.loopAll = v === "inf" || v === true; root.repeat = root.loop1 ? 2 : (root.loopAll ? 1 : 0); break;
                    }
                } else if (m.request_id === 11 && typeof m.data === "number") {
                    root.time = m.data;
                } else if (m.request_id === 21 && Array.isArray(m.data)) {
                    // mpv's own order (after a shuffle, or a sheet built anew):
                    // the queue follows it, title by title.
                    const byPath = {};
                    for (const it of root.queue) byPath[it.p] = it;
                    const q = [];
                    for (const e of m.data) {
                        const it = byPath[e.filename];
                        q.push(it ?? { src: "files", kind: "song", id: "", title: String(e.filename ?? "").split("/").pop(), sub: "", p: e.filename, art: "", dur: 0, q: null });
                        if (e.current) root.pos = q.length - 1;
                    }
                    root.queue = q;
                }
            }
        }
    }

    // The position, while someone looks at it.
    property bool watching: false
    property bool closeWatch: false
    Timer {
        interval: root.closeWatch ? 250 : 1000
        repeat: true
        running: root.watching && root.alive && !root.paused
        onTriggered: root.ask(["get_property", "time-pos"], 11)
    }

    // A player left paused, with the sheet shut, does not stay forever.
    Timer {
        interval: 600000
        running: root.alive && root.paused && !root.watching
        onTriggered: root.stop()
    }
}
