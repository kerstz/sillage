pragma Singleton

import QtQuick
import Quickshell
import "../ui"
import Quickshell.Io
import ".."

// Music: one window for Apple Music, the files of this computer, the live
// archive and the optional sources.
//
// Each keeps its own service (MusicApple, MusicFiles, MusicArchive, and the
// plugins listed by Sources); this one owns the window (open, which page,
// which source is shown), puts what they answer into one shape, and makes sure
// only one of them plays. It stays idle while the window is shut and silent.
Singleton {
    id: root

    property bool open: false
    function show(): void { root.open = true; }
    function hide(): void { root.open = false; }
    function toggle(): void { root.open = !root.open; }

    // ── Pages ────────────────────────────────────────────────────────
    // home, library, playlists, queue, downloads, search, item, playing
    property string page: "home"
    property string back: "home"
    // all, a source id, or archive (the live recordings: home and search only)
    property string filter: "all"
    property string query: ""

    function wants(src: string): bool { return Sources.on(src) && (root.filter === "all" || root.filter === src); }

    function go(p: string): void {
        if (["home", "library", "playlists", "queue", "downloads", "search", "playing"].indexOf(p) < 0)
            return;
        if (p === "search" && root.query === "")
            return;
        if (root.filter === "archive" && p !== "home" && p !== "search")
            root.filter = "all";
        root.page = p;
        root.load();
    }

    function setFilter(f: string): void {
        if (f !== "all" && !Sources.on(f))
            return;
        root.filter = f;
        if (root.page === "search") root.searchAll(root.query);
        root.load();
    }

    // What the page in front needs, from the sources it shows.
    function load(): void {
        if (!root.open)
            return;
        const p = root.page;
        if (root.wants("apple") || (p === "queue" && root.active === "apple")) MusicApple.ensure();
        if (root.wants("files")) MusicFiles.wake();
        if (p === "home") {
            if (root.filter === "archive") MusicArchive.loadPopular();
            if (root.wants("apple") && MusicApple.state === "ready" && MusicApple.home === null) MusicApple.loadHome();
        } else if (p === "library") {
            if (root.wants("apple") && MusicApple.state === "ready") MusicApple.loadLibrary();
            if (root.wants("files")) { MusicFiles.loadArtists(); MusicFiles.loadAlbums(); }
        } else if (p === "playlists") {
            if (root.wants("apple") && MusicApple.state === "ready") MusicApple.loadPlaylists();
            if (root.wants("files")) MusicFiles.loadPlaylists();
        } else if (p === "queue") {
            if (root.active === "apple") MusicApple.loadQueue();
        } else if (p === "downloads") {
            MusicArchive.loadTasks();
            MusicArchive.loadFolder();
        }
    }

    // The engine answers its first words a little after the sheet asked:
    // the page in front is asked again once it is there.
    Connections {
        target: MusicApple
        function onStateChanged(): void { if (MusicApple.state === "ready") root.load(); }
        function onSignedInChanged(): void { root.load(); }
        function onPlayingChanged(): void { if (MusicApple.playing) root.claim("apple"); }
    }
    Connections {
        target: MusicFiles
        function onPlayingChanged(): void { if (MusicFiles.playing) root.claim("files"); }
    }
    Connections {
        target: Sources
        function onClaimed(id: string): void { root.claim(id); }
        function onReadyChanged(): void { if (root.open) root.load(); }
    }

    onOpenChanged: {
        MusicApple.sheetOpen = root.open;
        MusicFiles.watching = root.open;
        MusicArchive.watching = root.open;
        if (root.open) {
            if (root.page === "item" && root.item === null) root.page = "home";
            root.load();
            root.lyricsFor = "";
            root.refreshNow();
        }
    }
    onPageChanged: MusicFiles.closeWatch = root.page === "playing"


    // ── Picking up where it was ──────────────────────────────────────
    // The last list played from the files or Apple Music, the place in it and
    // the volume, kept by library.py in a private file (0600). After a shell
    // restart or a reboot it shows paused in the window, and play
    // goes on from there. Read once, a few seconds after the shell starts;
    // written when the title changes, on pause, and once a minute while playing.
    property var played: null
    property var memory: null
    readonly property bool resumable: root.source === "" && root.memory !== null
        && ((root.memory.items ?? []).length > 0 || !!root.memory.whole)
    readonly property var memoryItem: {
        const m = root.memory;
        if (!m) return null;
        const l = m.items ?? [];
        return l.length ? l[Math.max(0, Math.min(l.length - 1, m.index ?? 0))] : (m.whole ?? null);
    }

    function slim(x: var): var {
        const o = { src: String(x.src ?? ""), kind: "song", id: String(x.id ?? "").substring(0, 400),
                    title: root.clean(x.title ?? "", 200), sub: root.clean(x.sub ?? "", 200), album: root.clean(x.album ?? "", 200),
                    art: String(x.art ?? "").substring(0, 800), dur: Number(x.dur ?? 0) || 0 };
        if (typeof x.p === "string") o.p = x.p.substring(0, 4096);
        if (x.albumId) o.albumId = String(x.albumId).substring(0, 32);
        if (x.q) o.q = x.q;
        return o;
    }

    function snapshot(): var {
        const vol = { apple: MusicApple.snap?.volume ?? (root.memory?.vol?.apple ?? -1), files: MusicFiles.volume / 100 };
        if (root.source === "files" && MusicFiles.queue.length > 0) {
            const at = Math.max(0, MusicFiles.pos), from = Math.max(0, at - 100);
            return { src: "files", items: MusicFiles.queue.slice(from, from + 300).map(root.slim), index: at - from,
                     time: Math.floor(MusicFiles.time), vol: vol };
        }
        if (root.source === "apple" && root.played?.src === "apple") {
            const i = MusicApple.snap?.index ?? -1;
            return { src: "apple", items: (root.played.items ?? []).map(root.slim), whole: root.played.whole ?? null,
                     index: i >= 0 ? i : (root.played.index ?? 0), time: Math.floor(MusicApple.time), vol: vol };
        }
        return null;
    }

    function remember(): void {
        const m = root.snapshot();
        if (m === null || keeper.running) return;
        const text = JSON.stringify(m);
        if (text.length > 120000) return;
        keeper.command = ["python3", "-I", MusicFiles.script, "reprise", "ecrire", text];
        keeper.running = true;
    }

    function resumeMemory(): void {
        const m = root.memory;
        if (!m) return;
        root.memory = null;
        const t = Number(m.time ?? 0) || 0;
        if (m.src === "files") {
            root.claim("files");
            MusicFiles.play(m.items ?? [], m.index ?? 0, false, t);
        } else if (m.src === "apple") {
            root.claim("apple");
            if ((m.vol?.apple ?? -1) >= 0) MusicApple.volumeWanted = m.vol.apple;
            if ((m.items ?? []).length) MusicApple.play("songs", m.items.map(x => x.id), m.index ?? 0, false, t, m.items);
            else MusicApple.play(m.whole.kind + "s", [m.whole.id], m.index ?? 0, false, t);
            root.played = m;
        }
    }

    Process {
        id: keeper
    }
    Process {
        id: recall
        command: ["python3", "-I", MusicFiles.script, "reprise"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = root.parse(text);
                if (!d || ["files", "apple"].indexOf(d.src) < 0 || root.source !== "") return;
                if (d.items !== undefined && (!Array.isArray(d.items) || d.items.length > 300)) return;
                d.items = (d.items ?? []).filter(x => x && typeof x.id === "string" && (x.src === d.src || (d.src === "files" && x.src === "archive")));
                if (d.src === "apple" && d.whole && !["album", "playlist"].includes(d.whole.kind)) d.whole = null;
                d.index = Math.max(0, Math.floor(Number(d.index) || 0));
                root.memory = d;
            }
        }
    }
    Timer { interval: 4000; running: true; onTriggered: recall.running = true }

    Timer { id: saveLater; interval: 3000; onTriggered: root.remember() }
    Timer { interval: 60000; repeat: true; running: root.playing; onTriggered: root.remember() }
    onPlayingChanged: saveLater.restart()
    property string nowKey: root.now ? root.now.src + ":" + root.now.id : ""
    onNowKeyChanged: if (root.nowKey !== "" && !root.resumable) saveLater.restart()

    // ── Search ───────────────────────────────────────────────────────
    function search(text: string): void {
        const q = root.clean(text, 200);
        if (q === "")
            return;
        root.query = q;
        root.page = "search";
        root.searchAll(q);
    }

    function searchAll(q: string): void {
        if (root.wants("apple")) { MusicApple.ensure(); MusicApple.search(q); }
        for (const w of Sources.plugins) if (root.wants(w.sourceId)) w.search(q);
        if (root.wants("files")) { MusicFiles.wake(); MusicFiles.search(q); }
        if (root.wants("archive")) MusicArchive.search(q);
    }

    // A text from outside (IPC, the field): one line, bounded, no hidden characters.
    function clean(text: string, n: int): string {
        return String(text ?? "").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g, " ").trim().substring(0, n);
    }

    // ── An album, a playlist, an artist ─────────────────────────────
    property var item: null
    property var itemTracks: []
    property var itemAlbums: []
    property bool itemBusy: false
    property string itemError: ""
    property int itemSerial: 0

    function openItem(it: var): void {
        if (!it || !it.id)
            return;
        if (root.page !== "item")
            root.back = root.page;
        root.item = it;
        root.itemTracks = [];
        root.itemAlbums = [];
        root.itemError = "";
        root.itemBusy = true;
        root.page = "item";
        const serial = ++root.itemSerial;
        const done = (head, tracks, albums, err) => {
            if (serial !== root.itemSerial) return;
            root.itemBusy = false;
            if (head) root.item = Object.assign({}, root.item, head, { src: it.src, kind: it.kind, id: it.id });
            root.itemTracks = tracks ?? [];
            root.itemAlbums = albums ?? [];
            root.itemError = err ?? "";
        };
        if (it.src === "files") {
            MusicFiles.fetch([({ playlist: "liste", artist: "artiste" })[it.kind] ?? "album", it.id], d => {
                if (d && d.ok) done(d.entete, d.items, d.albums ?? [], "");
                else done(null, [], [], Tr.t("This could not be opened."));
            });
        } else if (it.src === "apple") {
            MusicApple.contents(it.kind + "s", it.id, (d, err) => {
                if (!d) { done(null, [], [], err === "non_connecte" ? Tr.t("Sign in to Apple Music to open this.") : Tr.t("This could not be opened.")); return; }
                const h = root.fromApple(d.entete);
                done({ title: h.title, sub: h.sub, art: h.art, y: h.y }, (d.items ?? []).map(root.fromApple), (d.albums ?? []).map(root.fromApple), "");
            });
        } else if (it.src === "archive") {
            MusicArchive.fetch(["concert", it.id], d => {
                if (d && d.ok) done(d.entete, d.items, [], "");
                else done(null, [], [], d?.erreur === "network" ? Tr.t("archive.org cannot be reached right now.") : Tr.t("This could not be opened."));
            });
        }
    }

    function leave(): void {
        root.page = root.back === "item" || root.back === "playing" ? "home" : root.back;
        root.load();
    }

    // ── One shape for every source ───────────────────────────────────
    // { src, kind: song|album|playlist|artist|station, id, title, sub,
    //   art, dur (seconds) or durText, q (format), raw (the source's own) }
    function fromApple(x: var): var {
        if (!x) return null;
        const t = String(x.type ?? "");
        const kind = t.indexOf("songs") >= 0 ? "song" : t.indexOf("albums") >= 0 ? "album"
            : t.indexOf("playlists") >= 0 ? "playlist" : t.indexOf("artists") >= 0 ? "artist"
            : t.indexOf("stations") >= 0 ? "station" : "";
        return { src: "apple", kind: kind, id: String(x.id ?? ""), title: x.nom ?? "", sub: x.artiste ?? "",
                 album: x.album ?? "", art: x.art ?? "", dur: x.duree ?? 0, y: x.annee ?? "", n: x.n ?? 0,
                 cid: x.cid ?? "", raw: x };
    }

    function fromAppleList(list: var): var { return (list ?? []).map(root.fromApple).filter(i => i && i.kind !== "" && i.id !== ""); }

    // ── What is playing, and only one at a time ──────────────────────
    property string active: ""

    function parse(text: string): var {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    // playerctld follows the last player that played, so the media keys
    // (playerctl) reach the right one: Apple's engine, the files' mpv or a
    // plugin's. It is started by the session bus (D-Bus activation), once.
    property bool keysTold: false

    function claim(src: string): void {
        if (!root.keysTold) {
            root.keysTold = true;
            Quickshell.execDetached(["dbus-send", "--session", "--type=method_call", "--dest=org.freedesktop.DBus", "/org/freedesktop/DBus",
                                     "org.freedesktop.DBus.StartServiceByName", "string:org.mpris.MediaPlayer2.playerctld", "uint32:0"]);
        }
        if (src !== "apple" && MusicApple.playing) MusicApple.pause();
        if (src !== "files" && MusicFiles.playing) MusicFiles.setPause(true);
        for (const w of Sources.plugins) if (w.sourceId !== src && w.alive) w.pause();
        root.active = src;
        root.memory = null;
    }

    // The source in front: the one claimed last, else any that still has a title.
readonly property string source: {
        const own = Sources.byId(root.active);
        if (root.active === "apple" && MusicApple.alive) return "apple";
        if (root.active === "files" && MusicFiles.now !== null) return "files";
        if (own && own.alive) return own.sourceId;
        if (MusicApple.playing) return "apple";
        if (MusicFiles.playing) return "files";
        const other = Sources.plugins.find(w => w.playing);
        if (other) return other.sourceId;
        if (MusicFiles.now !== null) return "files";
        if (MusicApple.alive) return "apple";
        return Sources.plugins.find(w => w.alive)?.sourceId ?? "";
    }
    // The plugin in front, when the title comes from one.
    readonly property var web: Sources.byId(root.source)

    readonly property var now: {
        const s = root.source;
        // (each checked again: the source and its title do not change in one step)
        const a = MusicApple.snap, f = MusicFiles.now, y = root.web?.now ?? null;
        if (s === "apple" && a) {
            return { src: "apple", id: a.cid ?? a.id, title: a.titre ?? "", sub: a.artiste ?? "", album: a.album ?? "",
                     art: a.art ?? "", q: MusicApple.quality };
        }
        if (s === "files" && f) {
            return { src: f.src === "archive" ? "archive" : "files", id: f.id, title: f.title, sub: f.sub, album: f.album ?? "", art: f.art ?? "", q: f.q, albumId: f.albumId };
        }
        if (root.web && y) {
            return { src: s, id: y.id, title: y.title ?? "", sub: y.sub ?? "", album: "",
                     art: y.art ?? "", q: root.web.quality, raw: y };
        }
        const m = root.resumable ? root.memoryItem : null;
        if (m) {
            return { src: root.memory.src, id: m.id, title: m.title ?? "", sub: m.sub ?? "", album: m.album ?? "",
                     art: m.art ?? "", q: m.q ?? null, albumId: m.albumId, resumed: true };
        }
        return null;
    }

    readonly property bool playing: root.source === "apple" ? MusicApple.playing
        : root.source === "files" ? MusicFiles.playing : root.web?.playing ?? false
    readonly property real time: root.source === "apple" ? MusicApple.time
        : root.source === "files" ? MusicFiles.time : root.web ? root.web.time
        : root.resumable ? (Number(root.memory.time) || 0) : 0
    readonly property real length: root.source === "apple" ? MusicApple.length
        : root.source === "files" ? MusicFiles.length : root.web ? root.web.length
        : root.resumable ? (Number(root.memoryItem?.dur) || 0) : 0
    readonly property bool canShuffle: root.source === "apple" || root.source === "files"
    readonly property bool shuffled: root.source === "apple" ? (MusicApple.snap?.aleatoire ?? 0) === 1 : MusicFiles.shuffled
    // 0 no, 1 the list, 2 the title
    readonly property int repeat: root.source === "apple"
        ? ({ 0: 0, 2: 1, 1: 2 })[MusicApple.snap?.repetition ?? 0] ?? 0 : (root.source === "files" ? MusicFiles.repeat : 0)
    readonly property real volume: root.source === "apple" ? (MusicApple.snap?.volume ?? 1)
        : root.source === "files" ? MusicFiles.volume / 100 : root.web?.volume ?? 0.7
    readonly property int queueCount: root.source === "apple" ? (MusicApple.snap?.taille ?? 0)
        : root.source === "files" ? MusicFiles.queue.length : root.web?.queue.length ?? 0

    function playPause(): void {
        const s = root.source;
        if (s === "" && root.resumable) { root.resumeMemory(); return; }
        if (s === "apple") { root.claim("apple"); MusicApple.toggle(); }
        else if (s === "files") { if (MusicFiles.paused) root.claim("files"); MusicFiles.toggle(); }
        else if (root.web) { if (!root.web.playing) root.claim(s); root.web.toggle(); }
    }
    function pause(): void {
        const s = root.source;
        if (s === "apple" && MusicApple.playing) MusicApple.pause();
        else if (s === "files") MusicFiles.setPause(true);
        else root.web?.pause();
    }
    function resume(): void {
        const s = root.source;
        if (s === "" && root.resumable) { root.resumeMemory(); return; }
        root.claim(s);
        if (s === "apple") MusicApple.resume();
        else if (s === "files") MusicFiles.setPause(false);
        else root.web?.resume();
    }
    function next(): void {
        const s = root.source;
        if (s === "apple") MusicApple.next(); else if (s === "files") MusicFiles.next(); else root.web?.next();
    }
    function previous(): void {
        const s = root.source;
        if (s === "apple") MusicApple.previous(); else if (s === "files") MusicFiles.previous(); else root.web?.previous();
    }
    function seek(sec: real): void {
        const s = root.source;
        if (s === "apple") MusicApple.seek(sec); else if (s === "files") MusicFiles.seek(sec); else root.web?.seek(sec);
    }
    function setVolume(v: real): void {
        const s = root.source, x = Math.max(0, Math.min(1, v));
        if (s === "apple") MusicApple.setVolume(x);
        else if (s === "files") MusicFiles.setVolume(x * 100);
        else root.web?.setVolume(x);
    }
    function setShuffle(on: bool): void {
        if (root.source === "apple") MusicApple.setShuffle(on); else if (root.source === "files") MusicFiles.setShuffle(on);
    }
    function cycleRepeat(): void {
        if (root.source === "apple") MusicApple.cycleRepeat(); else if (root.source === "files") MusicFiles.cycleRepeat();
    }

    // A title, an album, a list, from any page.
    function playItem(it: var, list: var, index: int, mix: bool): void {
        if (!it) return;
        if (it.kind !== "song" && it.kind !== "station") {
            root.playWhole(it, mix);
            return;
        }
        const songs = (list ?? [it]).filter(x => x && x.src === it.src && x.kind === "song");
        const at = Math.max(0, songs.indexOf(it));
        root.claim(it.src === "archive" ? "files" : it.src);
        if (it.src === "apple") {
            if (it.kind === "station") MusicApple.play("stations", [it.id], 0, false, 0);
            else {
                const from = Math.max(0, at - 100);
                const ids = songs.slice(from, from + 300);
                MusicApple.play("songs", ids.map(s => s.id), at - from, mix, 0, ids);
                root.played = { src: "apple", items: ids, index: at - from };
            }
        } else if (it.src === "files" || it.src === "archive") {
            MusicFiles.play(songs, at, mix, 0);
        } else {
            Sources.byId(it.src)?.play(songs, at);
        }
    }

    // An album or a list without opening it, or the one opened.
    function playWhole(it: var, mix: bool): void {
        if (!it) return;
        if (root.page === "item" && root.item && root.item.id === it.id && root.itemTracks.length > 0) {
            root.playItem(root.itemTracks[0], root.itemTracks, mix ? Math.floor(Math.random() * root.itemTracks.length) : 0, mix);
            return;
        }
        if (it.src === "apple" && (it.kind === "album" || it.kind === "playlist")) {
            root.claim("apple");
            MusicApple.play(it.kind + "s", [it.id], 0, mix, 0);
            root.played = { src: "apple", whole: { kind: it.kind, id: it.id, title: it.title, sub: it.sub, art: it.art }, items: [], index: 0 };
        } else {
            root.openItem(it);
        }
    }

    function addToQueue(it: var): void {
        if (!it) return;
        if (it.src === "apple") {
            if (["song", "album", "playlist"].indexOf(it.kind) >= 0) MusicApple.add(it.kind + "s", it.id, it);
        } else if (it.src === "files" || it.src === "archive") {
            const songs = it.kind === "song" ? [it] : (root.item && root.item.id === it.id ? root.itemTracks : []);
            if (!MusicFiles.alive) { root.claim("files"); MusicFiles.play(songs, 0, false, 0); return; }
            for (const s of songs.filter(MusicFiles.playable)) { MusicFiles.send(["loadfile", s.p, "append-play"]); MusicFiles.queue = MusicFiles.queue.concat([s]); }
        } else {
            Sources.byId(it.src)?.add(it.kind === "song" ? [it] : []);
        }
    }

    function jump(i: int): void {
        const s = root.source;
        if (s === "apple") MusicApple.jump(i); else if (s === "files") MusicFiles.jump(i); else root.web?.jump(i);
    }

    // The heart: Apple's favourites. Files and web sources have none.
    property bool nowLiked: false
    function canLike(src: string): bool {
        return src === "apple" && MusicApple.signedIn;
    }
    function likeNow(): void {
        const n = root.now;
        if (!n || !root.canLike(n.src)) return;
        const on = !root.nowLiked;
        root.nowLiked = on;
        if (n.src === "apple") MusicApple.like(n.id, on, ok => { if (!ok) root.nowLiked = !on; });
    }

    // ── Lyrics ───────────────────────────────────────────────────────
    property var lyrics: null              // { synchro, lignes: [{ t, l }] }
    property string lyricsFor: ""
    onNowChanged: root.refreshNow()
    function refreshNow(): void {
        const n = root.now;
        const key = n ? n.src + ":" + n.id : "";
        if (key === root.lyricsFor)
            return;
        root.lyricsFor = key;
        root.lyrics = null;
        root.nowLiked = false;
        if (!n || !root.open) return;
        if (n.src === "files")
            MusicFiles.fetch(["paroles", n.id], d => { if (root.lyricsFor === key && d && d.ok) root.lyrics = d; });
        else if (n.src === "apple" && MusicApple.signedIn) {
            MusicApple.lyrics(n.id, d => { if (root.lyricsFor === key) root.lyrics = d; });
            MusicApple.rating(n.id, on => { if (root.lyricsFor === key) root.nowLiked = on; });
        }
    }

    // ── The format, as it is ─────────────────────────────────────────
    // "FLAC 24-bit 96 kHz", "ALAC 16-bit 44.1 kHz", "AAC 256 kbps",
    // "Opus 160 kbps". Lossless is never claimed: the codec says it.
    function rate(r: int): string {
        const k = r / 1000;
        const s = Number.isInteger(k) ? String(k) : k.toFixed(1);
        return (Tr.fr ? s.replace(".", ",") : s) + " kHz";
    }
    // A licence link, said short: "CC BY-NC-SA 4.0", "Public domain".
    function licenceText(url: string): string {
        const u = String(url ?? "");
        const cc = u.match(/creativecommons\.org\/licenses\/([a-z-]{2,12})\/(\d\.\d)/);
        if (cc) return "CC " + cc[1].toUpperCase() + " " + cc[2];
        if (/creativecommons\.org\/(publicdomain|licenses\/zero)/.test(u)) return Tr.t("Public domain");
        return "";
    }

    function qualityText(q: var): string {
        if (!q) return "";
        if (q.preview) return Tr.t("Preview");
        const f = String(q.f ?? "");
        if (f === "") return "";
        if (["FLAC", "ALAC", "WAV", "AIFF"].indexOf(f) >= 0)
            return f + (q.b > 0 ? " " + q.b + Tr.t("-bit") : "") + (q.r > 0 ? " " + root.rate(q.r) : "");
        return f + (q.k > 0 ? " " + q.k + " kbps" : (q.r > 0 ? " " + root.rate(q.r) : ""));
    }

    function sourceName(src: string): string {
        return src === "apple" ? "Apple Music" : Sources.byId(src) ? Sources.byId(src).name : src === "files" ? Tr.t("My files")
            : src === "archive" ? Tr.t("Live archive") : "";
    }

    // ── For IPC ──────────────────────────────────────────────────────
    function stateText(): string {
        const n = root.now;
        return JSON.stringify({
            source: root.source, playing: root.playing,
            title: n ? n.title.substring(0, 300) : "", artist: n ? n.sub.substring(0, 300) : "", album: n ? n.album.substring(0, 300) : "",
            position: Math.round(root.time), length: Math.round(root.length), quality: n ? root.qualityText(n.q) : "",
            apple: MusicApple.state, signedIn: MusicApple.signedIn, open: root.open
        });
    }

// "Play me this": the first title found, from the files first, then
    // Apple Music (signed in), then the first optional source that is on.
    property string pendingPlay: ""
    function playText(text: string): void {
        const q = root.clean(text, 200);
        if (q === "") { root.resume(); return; }
        root.pendingPlay = q;
        root.query = q;
        MusicFiles.wake();
        MusicFiles.search(q);
        MusicApple.ensure();
        playWait.appleAsked = MusicApple.state === "ready";
        if (playWait.appleAsked) MusicApple.search(q);
        playWait.restart();
    }
    Timer {
        id: playWait
        interval: 400
        repeat: true
        property int ticks: 0
        property bool appleAsked: false
        onRunningChanged: if (running) ticks = 0
        onTriggered: {
            ticks++;
            const q = root.pendingPlay;
            if (q === "") { stop(); return; }
            const st = MusicApple.state;
            if (!appleAsked && st === "ready") { appleAsked = true; MusicApple.search(q); }
            const files = MusicFiles.results?.titres ?? null;
            const apple = appleAsked && MusicApple.results ? root.fromAppleList(MusicApple.results.songs ?? []) : null;
            if (files && files.length > 0) { root.pendingPlay = ""; stop(); root.playItem(files[0], files, 0, false); return; }
            const filesDone = files !== null || !MusicFiles.folderExists;
            if (filesDone && MusicApple.signedIn && apple && apple.length > 0) {
                root.pendingPlay = ""; stop(); root.playItem(apple[0], apple, 0, false); return;
            }
            // Apple counts as done once it answered, or when it cannot play whole titles (not signed in, off, broken).
            const appleDone = st === "error" || st === "off" || (st === "ready" && (!MusicApple.signedIn || apple !== null));
            if ((filesDone && appleDone) || ticks > 75) {
                root.pendingPlay = ""; stop();
                const w = Sources.plugins[0];
                if (w) { root.claim(w.sourceId); w.playFirst(q); }
            }
        }
    }
}
