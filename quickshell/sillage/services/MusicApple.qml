pragma Singleton

import QtQuick
import Quickshell
import "../ui"
import Quickshell.Io
import ".."

// Apple Music, for the Music sheet.
//
// The player is Apple's own, in its web page, run without a window by
// engine/engine.py. It is started the first time the
// sheet needs it and stops by itself ten minutes after the last title,
// once the sheet is shut. It dies with the shell (setpriv --pdeathsig), and
// announces itself to the desktop (MPRIS) for the dock and the media keys.
// This file speaks to it on its socket: one JSON line per question, and the
// engine tells back what changes without being asked.
Singleton {
    id: root

    readonly property string script: Quickshell.env("SILLAGE_ENGINE") || Paths.home + "/engine/engine.py"
    readonly property string socketPath: Paths.run + "/apple.sock"

    // off, starting, ready, error
    property string state: "off"
    property string error: ""
    property bool signedIn: false
    property bool loginOpen: false
    property bool sheetOpen: false

    property var snap: null
    property real time: 0
    property real length: 0
    readonly property bool alive: root.state === "ready" && root.snap !== null && !!root.snap.id
    readonly property bool playing: root.alive && ["playing", "loading", "waiting", "seeking", "stalled"].indexOf(root.snap.etat) >= 0
    readonly property var quality: root.snap ? { f: "AAC", k: root.snap.kbps ?? 0, preview: root.snap.apercu === true || root.snap.cdm === false } : null
    // Seen signed in once, signed out now: the session ran out (Apple's sign-in window brings it back).
    readonly property bool expired: root.snap?.expire === true
    // No Widevine module on this computer: previews only, said once on the sheet.
    readonly property bool noCdm: root.snap?.cdm === false
    // The page cannot reach Apple: it comes back by itself, the sheet only says so.
    property bool unreachable: false
    readonly property bool offline: root.unreachable || root.snap?.en_ligne === false
    // The last title Apple refused to play (cleared a little later).
    property string playError: ""
    Timer { id: playErrorLater; interval: 8000; onTriggered: root.playError = "" }

    property var home: null
    property var library: null
    property var playlists: null
    property var results: null
    property var queue: []
    property int queuePos: -1

    // ── Starting and stopping ────────────────────────────────────────
    function ensure(): void {
        if (root.state === "off" || root.state === "error") {
            root.error = "";
            root.state = "starting";
            root.listening = false;
            if (!engine.running) engine.running = true;
            startLimit.restart();
        }
    }

    function retry(): void { root.crashes = 0; root.state = "off"; root.ensure(); }

    // Why the engine went: "fin" (idle, as meant) or asked to quit; anything else is a crash.
    property bool meantToEnd: false
    property bool listening: false
    property int crashes: 0
    property double crashedAt: 0
    // What to play once the engine is up: asked before it was, or what it was on when it went.
    property var pendingPlay: null
    function keepPlace(): void {
        if (root.pendingPlay === null && root.snap?.id && root.snap?.cid)
            root.pendingPlay = { kind: "songs", ids: [String(root.snap.cid)], index: 0, attente: !root.playing, pos: root.snap.pos ?? 0 };
    }

    onSheetOpenChanged: {
        root.tell("presence", { ouvert: root.sheetOpen }, null);
    }

    LoggedProcess {
        id: engine
        label: "sillage-engine"
        // Dies with the shell; a little behind everything else for the CPU.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "nice", "-n", "5", "python3", "-I", root.script]
        stdout: SplitParser {
            onRead: (line) => {
                if (line === "prise" || line === "deja") {
                    root.listening = true;
                    sock.connected = true;
                }
            }
        }
        onExited: (code) => {
            sock.connected = false;
            root.listening = false;
            startLimit.stop();
            const meant = root.meantToEnd;
            root.meantToEnd = false;
            if (meant) { root.state = "off"; return; }
            // Killed or crashed: back by itself, a few times, then the sheet offers to try again.
            const now = Date.now();
            if (now - root.crashedAt > 300000) root.crashes = 0;
            root.crashedAt = now;
            root.crashes++;
            root.keepPlace();
            root.snap = null;
            if (root.crashes <= 3 && (root.sheetOpen || root.pendingPlay !== null)) {
                root.state = "off";
                restartLater.interval = 1500 * root.crashes;
                restartLater.restart();
            } else {
                root.fail(Tr.t("Apple Music could not start."));
            }
        }
    }
    Timer { id: restartLater; onTriggered: root.ensure() }

    // The socket may be a breath late after the engine says it listens.
    Timer {
        interval: 1000
        repeat: true
        running: root.listening && !sock.connected && engine.running
        onTriggered: sock.connected = true
    }

    // A slow machine is given two minutes; then the sheet says so.
    Timer {
        id: startLimit
        interval: 120000
        onTriggered: if (root.state === "starting") root.fail(Tr.t("Apple Music is taking too long to start."))
    }

    function fail(text: string): void {
        root.signInWanted = false;
        root.state = "error";
        root.error = text;
    }

    function stop(): void { root.meantToEnd = true; root.tell("quitter", {}, null); }

    // Asked while the engine is off: said once the socket is there.
    property bool signInWanted: false
    function signIn(): void {
        root.ensure();
        if (sock.connected) root.tell("connexion", {}, null);
        else root.signInWanted = true;
    }

    // ── Questions and answers ────────────────────────────────────────
    property int serial: 0
    property var waiting: ({})

    function tell(cmd: string, args: var, done: var): void {
        if (!sock.connected) {
            if (done) done(null);
            return;
        }
        root.serial = (root.serial % 1000000) + 1;
        const m = Object.assign({}, args ?? {});
        m.cmd = cmd;
        m.rid = root.serial;     // the answer comes back with "id": rid
        if (done) root.waiting[root.serial] = done;
        sock.write(JSON.stringify(m) + "\n");
        sock.flush();
    }

    function settle(d: var): void {
        if (d && d.ok && d.data && d.data.etat !== undefined && d.data.connecte !== undefined)
            root.take(d.data);
    }

    function take(s: var): void {
        root.signedIn = s.connecte === true;
        root.snap = s;
        root.time = s.pos ?? 0;
        root.length = s.duree ?? 0;
    }

    function parse(text: string): var {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    Socket {
        id: sock
        path: root.socketPath
        onConnectionStateChanged: {
            if (connected) {
                root.tell("abonner", {}, d => {
                    if (d?.ok && d.data?.pret) root.ready();
                    root.loginOpen = d?.data?.connexion === true;
                });
                root.tell("presence", { ouvert: root.sheetOpen }, null);
                if (root.signInWanted) {
                    root.signInWanted = false;
                    root.tell("connexion", {}, null);
                }
            } else {
                const w = root.waiting;
                root.waiting = {};
                for (const k in w) w[k](null);
                root.keepPlace();
                if (root.state === "ready") root.state = "off";
                root.snap = null;
            }
        }
        parser: SplitParser {
            onRead: (line) => {
                const m = root.parse(line);
                if (!m) return;
                if (m.event !== undefined) {
                    if (m.event === "pret") root.ready();
                    else if (m.event === "etat") root.take(m);
                    else if (m.event === "position") { root.time = m.pos ?? 0; root.length = m.duree ?? root.length; }
                    else if (m.event === "connexion") root.loginOpen = m.ouverte === true;
                    else if (m.event === "fin") { root.meantToEnd = true; root.state = "off"; }
                    else if (m.event === "reseau") root.unreachable = m.ok !== true;
                    else if (m.event === "recharge") {
                        root.keepPlace();
                        if (root.state === "ready") root.state = "starting";
                    }
                    else if (m.event === "erreur_lecture") { root.playError = Tr.t("Apple Music could not play this title."); playErrorLater.restart(); }
                    return;
                }
                const done = root.waiting[m.id];
                if (done) {
                    delete root.waiting[m.id];
                    done(m);
                }
            }
        }
    }

    function ready(): void {
        const was = root.state;
        root.state = "ready";
        root.unreachable = false;
        startLimit.stop();
        root.tell("etat", {}, d => {
            const before = root.signedIn;
            root.settle(d);
            // Asked while it was starting, or back after a crash or a reload: played now.
            if (root.pendingPlay !== null) {
                const job = root.pendingPlay;
                root.pendingPlay = null;
                if (!(root.snap?.id) || job.attente !== true) root.tell("jouer", job, d => root.settle(d));
            }
            if (root.volumeWanted >= 0) { root.setVolume(root.volumeWanted); root.volumeWanted = -1; }
            // Signed in or out since: what the shelves showed is another account's.
            if (was !== "ready" || before !== root.signedIn) {
                root.home = null; root.library = null; root.playlists = null;
                root.loadHome();
            }
        });
    }

    // ── What the sheet shows ─────────────────────────────────────────
    function loadHome(): void {
        root.tell("accueil", {}, d => { if (d?.ok) root.home = d.data.rangs ?? []; else if (d) root.home = []; });
    }
    function loadLibrary(): void {
        if (!root.signedIn) { root.library = { albums: [], songs: [] }; return; }
        const out = { albums: null, songs: null };
        root.tell("bibliotheque", { type: "albums", limit: 100 }, d => { out.albums = d?.ok ? d.data.items : []; if (out.songs !== null) root.library = out; });
        root.tell("bibliotheque", { type: "songs", limit: 100 }, d => { out.songs = d?.ok ? d.data.items : []; if (out.albums !== null) root.library = out; });
    }
    function loadPlaylists(): void {
        if (!root.signedIn) { root.playlists = []; return; }
        root.tell("listes", {}, d => { root.playlists = d?.ok ? (d.data.items ?? []) : []; });
    }
    function search(text: string): void {
        const q = String(text ?? "").trim().substring(0, 200);
        root.results = null;
        if (q === "") return;
        root.tell("rechercher", { q: q, types: "songs,albums,playlists,artists", limit: 12 }, d => {
            root.results = d?.ok ? d.data : {};
        });
    }
    function loadQueue(): void {
        root.tell("file", {}, d => {
            if (!d?.ok) return;
            root.queue = d.data.items ?? [];
            root.queuePos = d.data.position ?? -1;
        });
    }
    function contents(kind: string, id: string, done: var): void {
        root.tell("contenu", { kind: kind, id: id }, d => done(d?.ok ? d.data : null, d?.erreur ?? ""));
    }
    function lyrics(id: string, done: var): void {
        root.tell("paroles", { id: id }, d => done(d?.ok ? d.data : null));
    }
    function rating(id: string, done: var): void {
        root.tell("note", { id: id }, d => done(d?.ok ? d.data.aime === true : false));
    }
    function like(id: string, on: bool, done: var): void {
        root.tell("aimer", { id: id, v: on ? 1 : 0 }, d => done(d?.ok === true));
    }

    // ── Playing ──────────────────────────────────────────────────────
    // "items" are the titles themselves when the window has them (kept by Music to resume).
    function play(kind: string, ids: var, index: int, mix: bool, pos: real, items: var): void {
        const job = { kind: kind, ids: ids, index: Math.max(0, index), melange: mix === true, pos: pos > 0 ? pos : 0 };
        root.playHere(job);
    }
    function playHere(job: var): void {
        if (root.state !== "ready") {
            root.pendingPlay = job;
            root.ensure();
            return;
        }
        root.tell("jouer", job, d => root.settle(d));
    }
    // The volume kept from the last time, given once the engine is up.
    property real volumeWanted: -1
    function add(kind: string, id: string, item: var): void {
        root.tell("ajouter", { kind: kind, id: id, ou: "fin" }, d => root.settle(d));
    }
    function pause(): void { root.tell("pause", {}, d => root.settle(d)); }
    function resume(): void { root.tell("reprendre", {}, d => root.settle(d)); }
    function toggle(): void { root.tell("basculer", {}, d => root.settle(d)); }
    function next(): void { root.tell("suivant", {}, d => root.settle(d)); }
    function previous(): void { root.tell("precedent", {}, d => root.settle(d)); }
    function seek(s: real): void {
        root.time = s;
        root.tell("aller", { s: Math.max(0, s) }, d => root.settle(d));
    }
    function jump(i: int): void { root.tell("aller_a", { i: i }, d => root.settle(d)); }
    function setVolume(v: real): void {
        root.tell("volume", { v: Math.max(0, Math.min(1, v)) }, d => root.settle(d));
    }
    function setShuffle(on: bool): void { root.tell("aleatoire", { v: on ? 1 : 0 }, d => root.settle(d)); }
    function cycleRepeat(): void {
        // MusicKit: 0 no, 1 the title, 2 the list. The sheet goes no, list, title.
        const r = root.snap?.repetition ?? 0;
        root.tell("repetition", { v: r === 0 ? 2 : (r === 2 ? 1 : 0) }, d => root.settle(d));
    }
}
