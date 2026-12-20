pragma Singleton

import QtQuick
import Quickshell
import "../ui"
import Quickshell.Io
import ".."

// Live recordings from archive.org (the etree collection: concerts shared
// by the bands, most of them in FLAC, no account), and the downloads of the
// Music sheet.
//
// scripts/archive.py does the talking (https, archive.org only),
// the downloading (a detached worker per concert: resumed where it stopped,
// every file checked against its sha1, then renamed into place) and, after
// a "Buy a copy", the watching of the browser's downloads folder for
// that album only. This file asks, and looks at the downloads once a second
// while the sheet is open and something is moving: no timer runs otherwise.
Singleton {
    id: root

    readonly property string script: Paths.home + "/scripts/archive.py"

    // ── Search and the shelf of the most played ─────────────────────
    property var results: null
    property var popular: null
    property string error: ""

    function search(text: string): void {
        const q = String(text ?? "").trim().substring(0, 200);
        root.results = null;
        if (q !== "") root.run(["chercher", q], "search");
    }
    function loadPopular(): void {
        if (root.popular === null && !root.askers.popular) root.run(["populaires"], "popular");
    }

    // A concert: answered to whoever asked.
    function fetch(args: var, done: var): void {
        const p = asker.createObject(root, { kind: "fetch", done: done });
        p.command = ["python3", "-I", root.script].concat(args);
        p.running = true;
    }

    // ── Downloads ────────────────────────────────────────────────────
    property var tasks: []
    property var buying: null              // { artiste, album, etat, importes, guette }
    property string folder: ""
    property real free: 0
    property bool roomy: true
    property string downloadError: ""
    readonly property int moving: root.tasks.filter(t => t.etat === "en_cours").length
    readonly property bool any: root.tasks.length > 0 || (root.buying !== null && (root.buying.guette || root.buying.etat === "importe"))
    property bool watching: false          // the sheet is open

    function download(id: string, names: var): void {
        if (!/^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$/.test(id)) return;
        const n = (names ?? []).filter(x => typeof x === "string" && x.length > 0 && x.length <= 300).slice(0, 2000);
        root.downloadError = "";
        root.run(["telecharger", id].concat(n), "download");
    }
    function cancel(n: int): void { root.run(["annuler", String(n)], "act"); }
    function resume(n: int): void { root.downloadError = ""; root.run(["reprendre", String(n)], "act"); }
    function forget(n: int): void { root.run(["oublier", String(n)], "act"); }
    function loadTasks(): void { root.run(["taches"], "tasks"); root.run(["achat-etat"], "buying"); }
    function loadFolder(): void { root.run(["dossier"], "folder"); }
    function setFolder(path: string): void {
        const p = String(path ?? "").trim();
        if (p === "" || p.length > 1000 || !p.startsWith("/")) return;
        root.run(["dossier", p], "folder");
    }

    // "Buy a copy": the album's page at the shop, in the browser; what
    // lands in the browser's downloads folder for that album comes in.
    function buy(shop: string, artist: string, album: string): void {
        if (["qobuz", "bandcamp"].indexOf(shop) < 0) return;
        const a = String(artist ?? "").substring(0, 200), b = String(album ?? "").substring(0, 200);
        if (b.trim() === "") return;
        root.run(["achat", shop, a, b], "buy");
    }
    function stopBuying(): void { root.buying = null; root.run(["achat-oublier"], "act"); }

    function whatWentWrong(code: string): string {
        if (code === "space") return Tr.t("Not enough room: 10 GB must stay free where downloads go.");
        if (code === "stream only") return Tr.t("This recording can be listened to, not downloaded.");
        if (code === "network") return Tr.t("archive.org cannot be reached right now.");
        return Tr.t("The download could not start.");
    }

    // One question at a time per kind: the last one wins.
    property var askers: ({})
    function run(args: var, kind: string): void {
        const p = asker.createObject(root, { kind: kind });
        p.command = ["nice", "-n", "10", "python3", "-I", root.script].concat(args);
        const old = root.askers[kind];
        if (old && kind !== "act") { old.stale = true; old.running = false; }
        root.askers[kind] = p;
        p.running = true;
    }

    function parse(text: string): var {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    // Finished since last look: the files' index is read again, so the
    // concert shows in My files at once.
    property var seenDone: ({})
    function answer(kind: string, d: var): void {
        if (kind === "search") {
            root.results = d && d.ok ? (d.items ?? []) : [];
            root.error = d && d.ok ? "" : Tr.t("archive.org cannot be reached right now.");
        } else if (kind === "popular") {
            root.popular = d && d.ok ? (d.items ?? []) : [];
        } else if (kind === "download") {
            if (d && d.ok) { root.loadTasks(); events.reload(); }
            else root.downloadError = root.whatWentWrong(d?.erreur ?? "");
        } else if (kind === "act") {
            root.loadTasks();
        } else if (kind === "tasks") {
            const list = d && d.ok ? (d.taches ?? []) : [];
            let landed = false;
            for (const t of list)
                if (t.etat === "fini" && !root.seenDone[t.n]) { root.seenDone[t.n] = true; landed = true; }
            root.tasks = list;
            if (landed) { MusicFiles.lastIndex = 0; MusicFiles.wake(); }
        } else if (kind === "buying") {
            const b = d && d.ok ? d.achat : null;
            const before = root.buying?.importes?.length ?? 0;
            root.buying = b;
            if (b && (b.importes ?? []).length > before) { MusicFiles.lastIndex = 0; MusicFiles.wake(); }
        } else if (kind === "buy") {
            if (d && d.ok) { root.loadTasks(); events.reload(); }
            else root.downloadError = Tr.t("The browser could not be opened.");
        } else if (kind === "folder") {
            if (d && d.ok) {
                root.folder = d.dossier ?? "";
                root.free = Number(d.libre) || 0;
                root.roomy = d.assez === true;
            }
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
            onExited: destroy(1000)
        }
    }

    // Looked at while the sheet is open and something moves (or is awaited).
    Timer {
        interval: root.moving > 0 ? 1000 : 5000
        repeat: true
        running: root.watching && (root.moving > 0 || (root.buying !== null && root.buying.guette))
        onTriggered: root.loadTasks()
    }
    onWatchingChanged: if (root.watching) root.loadTasks()

    // ── Telling, when it is worth it ─────────────────────────────────
    // A concert downloaded or stopped, a purchase come in: the script notes
    // the last such thing in one small file, watched here (inotify, no
    // process); a notification says it, whether the sheet is open or not.
    property real heardUpTo: -1
    function hear(text: string): void {
        const e = root.parse(text);
        if (!e || typeof e.t !== "number") return;
        if (root.heardUpTo < 0 || e.t <= root.heardUpTo) {   // what was already there when the shell started
            root.heardUpTo = Math.max(root.heardUpTo, e.t);
            return;
        }
        root.heardUpTo = e.t;
        const title = String(e.titre ?? "").substring(0, 200), who = String(e.artiste ?? "").substring(0, 120);
        const name = [title, who].filter(x => x !== "").join(", ");
        let head = "", body = "";
        if (e.genre === "fini") { head = Tr.t("Downloaded"); body = Tr.t("%1 is in My files.").replace("%1", name); }
        else if (e.genre === "erreur") { head = Tr.t("Download stopped"); body = Tr.t("%1: open Sillage to resume it.").replace("%1", name); }
        else if (e.genre === "importe") { head = Tr.t("Added to My files"); body = name; }
        else if (e.genre === "sans-tags") { head = Tr.t("No automatic import"); body = Tr.t("Mutagen is not installed: add %1 to your folder yourself.").replace("%1", name); }
        if (e.genre === "fini" || e.genre === "importe") MusicFiles.lastIndex = 0;
        if (root.watching) { root.loadTasks(); if (e.genre !== "erreur") MusicFiles.wake(); }
        if (head !== "")
            // "--": a title starting with "-" is not an option; the body is read as markup.
            Quickshell.execDetached(["notify-send", "-a", "Sillage", "-i", "folder-download",
                                     "-h", "string:x-canonical-private-synchronous:sillage-download", "--", head,
                                     body.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")]);
    }
    FileView {
        id: events
        path: Paths.data + "/archive/evenement.json"
        watchChanges: true
        printErrors: false
        onFileChanged: events.reload()
        onLoaded: root.hear(events.text())
        onLoadFailed: if (root.heardUpTo < 0) root.heardUpTo = 0
    }
}
