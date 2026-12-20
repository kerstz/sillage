import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// The window's content: Apple Music, the files of this computer, the live
// archive and whatever optional sources are on. A sidebar, the page beside
// it, the player over the foot of the page. Everything it shows and does comes from
// services/Music.qml; this file only lays it out.
Rectangle {
    id: sheet
    color: Theme.c.bg
    clip: true

    property alias field: field
    property int current: -1
    property bool folderEdit: false
    property bool dlFolderEdit: false
    property bool shops: false             // "Buy a copy" shows its two shops
    onShopsChanged: if (sheet.shops) shopsAway.restart()
    Timer { id: shopsAway; interval: 12000; onTriggered: sheet.shops = false }

    // The sidebar, in three groups. A place with nothing to show is left out.
    readonly property var places: {
        const first = [{ id: "home", icon: "home", label: Tr.tc("music", "Home"), count: -1 }];
        if (Music.query !== "")
            first.push({ id: "search", icon: "search", label: Tr.t("Search"), count: -1 });
        const mine = [
            { id: "library", icon: "library", label: Tr.t("Library"), count: -1 },
            { id: "playlists", icon: "playlist", label: Tr.t("Playlists"), count: -1 }
        ];
        if (MusicArchive.any || Music.page === "downloads")
            mine.push({ id: "downloads", icon: "download", label: Tr.t("Downloads"), count: MusicArchive.moving > 0 ? MusicArchive.moving : -1 });
        const ear = [];
        if (Music.now !== null)
            ear.push({ id: "playing", icon: "wave", label: Tr.t("Now playing"), count: -1 });
        ear.push({ id: "queue", icon: "queue", label: Tr.t("Queue"), count: Music.queueCount > 0 ? Music.queueCount : -1 });
        return [{ title: "", items: first }, { title: Tr.t("Your music"), items: mine }, { title: Tr.t("Listening"), items: ear }];
    }
    // The page under the now playing one, when that one is open.
    readonly property string shownPage: sheet.over ? sheet.origin : Music.page
    readonly property string place: sheet.shownPage === "item" ? Music.back : sheet.shownPage
    readonly property bool chips: ["home", "library", "playlists", "search"].indexOf(sheet.shownPage) >= 0
    readonly property var chipList: {
        const l = [{ id: "all", label: Tr.t("Everything") }];
        if (Sources.on("apple")) l.push({ id: "apple", label: "Apple Music" });
        for (const s of Sources.plugins) l.push({ id: s.sourceId, label: s.name });
        if (Sources.on("files")) l.push({ id: "files", label: Tr.t("My files") });
        if (Sources.on("archive") && (sheet.shownPage === "home" || sheet.shownPage === "search")) l.push({ id: "archive", label: Tr.t("Live archive") });
        return l;
    }
    readonly property bool all: Music.filter === "all"

    readonly property string pageTitle:
        sheet.shownPage === "library" ? Tr.t("Library")
        : sheet.shownPage === "playlists" ? Tr.t("Playlists")
        : sheet.shownPage === "queue" ? Tr.t("Queue")
        : sheet.shownPage === "search" ? Tr.t("Search")
        : sheet.shownPage === "downloads" ? Tr.t("Downloads")
        : Tr.tc("music", "Home")

    // ── The page, as blocks ──────────────────────────────────────────
    // { title, note, type: shelf|rows|grid|notice|empty|folder, items, text, icon, wait, action, actionText }
    function noticeApple(out: var): void {
        const s = MusicApple.state;
        if (MusicApple.offline && s !== "error")
            out.push({ type: "notice", text: Tr.t("Apple Music cannot be reached. It comes back by itself.") });
        else if (s === "starting")
            out.push({ type: "notice", wait: true, text: Tr.t("Apple Music is starting…") });
        else if (s === "error")
            out.push({ type: "notice", text: MusicApple.error, actionText: Tr.t("Try again"), action: "retry" });
        else if (s === "ready" && !MusicApple.signedIn && MusicApple.loginOpen)
            out.push({ type: "notice", text: Tr.t("Sign in in Apple's window: it closes by itself once done.") });
        else if (s === "ready" && !MusicApple.signedIn)
            out.push({ type: "notice", text: MusicApple.expired ? Tr.t("Your Apple Music session has ended: previews only until you sign in again.")
                                                                : Tr.t("Apple Music is not signed in: previews only."),
                       actionText: Tr.t("Sign in"), action: "signin" });
        else if (s === "ready" && MusicApple.noCdm)
            out.push({ type: "notice", text: Tr.t("Full titles need Widevine: install Chrome, Chromium with Widevine, Brave or Vivaldi, or set SILLAGE_WIDEVINE.") });
    }

    function noticeFiles(out: var, withFolder: bool): void {
        if (!MusicFiles.folderExists)
            out.push({ type: "folder", text: Tr.t("No folder at ") + MusicFiles.folder });
        else if (withFolder)
            out.push({ type: "folder", text: MusicFiles.folder });
        if (MusicFiles.indexing && !MusicFiles.indexed)
            out.push({ type: "notice", wait: true, text: Tr.t("Reading your files…") });
        else if (MusicFiles.error !== "")
            out.push({ type: "notice", text: MusicFiles.error });
        else if (MusicFiles.indexed && MusicFiles.folderExists && MusicFiles.count === 0)
            out.push({ type: "notice", text: Tr.t("No music in this folder yet."), actionText: withFolder ? "" : Tr.t("Change folder"), action: withFolder ? "" : "folder" });
    }

    // An empty page: what is missing and the one thing to do about it.
    function nothing(icon: string, text: string, action: string): var {
        const words = { library: Tr.t("Open the library"), live: Tr.t("Browse live recordings"),
                        all: Tr.t("Search everywhere"), field: Tr.t("Search again") };
        const can = action !== "live" || Sources.on("archive");
        return { type: "empty", icon: icon, text: text, action: can ? action : "", actionText: can ? words[action] : "" };
    }

    readonly property var blocks: {
        const out = [];
        const p = sheet.shownPage;
        const A = Music.wants("apple"), F = Music.wants("files");
        const W = Sources.plugins.filter(s => Music.wants(s.sourceId));
        const note = s => sheet.all ? Music.sourceName(s) : "";
        if (p === "home" && Music.filter === "archive") {
            const pop = MusicArchive.popular;
            if (pop && pop.length) out.push({ title: Tr.t("Free to download, in FLAC"), type: "grid", items: pop });
            else out.push({ type: "notice", wait: pop === null, text: pop === null ? Tr.t("Loading…") : Tr.t("archive.org cannot be reached right now.") });
        } else if (p === "home") {
            if (A) sheet.noticeApple(out);
            if (F) sheet.noticeFiles(out, false);
            const ah = MusicApple.home ?? [];
            const fh = MusicFiles.home ?? [];
            const lists = [];
            if (A) lists.push(Music.fromAppleList((ah.find(r => r.cle === "recent") ?? {}).items));
            if (F) lists.push((fh.find(r => r.cle === "recent") ?? {}).items ?? []);
            const lately = [];
            for (let i = 0; i < 15; i++)
                for (const l of lists) if (l[i] && lately.length < 15) lately.push(l[i]);
            if (lately.length) out.push({ title: Tr.t("Played lately"), type: "shelf", items: lately });
            if (A) {
                const recos = ah.filter(r => r.cle === "reco");
                for (const r of recos)
                    out.push({ title: recos.length === 1 || (r.titre ?? "") === "" ? Tr.t("Made for you") : r.titre,
                               note: note("apple"), type: "shelf", items: Music.fromAppleList(r.items) });
            }
            if (F) {
                const added = (fh.find(r => r.cle === "ajoutes") ?? {}).items ?? [];
                if (added.length) out.push({ title: sheet.all ? Tr.t("From your files") : Tr.t("Recently added"), type: "shelf", items: added });
            }
            if (A)
                for (const r of ah.filter(r => String(r.cle).startsWith("top_"))) {
                    // the chart's own name comes in the store's language: ours instead
                    const t = ({ top_albums: "Top albums", top_playlists: "Top playlists", top_songs: "Top songs",
                                 "top_music-videos": "Top videos" })[r.cle];
                    if (t === "Top videos") continue;
                    out.push({ title: t ? Tr.t(t) : (r.titre ?? ""), note: note("apple"), type: "shelf", items: Music.fromAppleList(r.items) });
                }
            const loading = (A && MusicApple.state === "ready" && MusicApple.home === null)
                || (F && MusicFiles.home === null && MusicFiles.indexing);
            if (loading) out.push({ type: "notice", wait: true, text: Tr.t("Loading…") });
        } else if (p === "library") {
            if (A) {
                sheet.noticeApple(out);
                const lib = MusicApple.library;
                if (MusicApple.signedIn && lib) {
                    const al = Music.fromAppleList(lib.albums), so = Music.fromAppleList(lib.songs);
                    if (al.length) out.push({ title: Tr.t("Albums"), note: note("apple"), type: "grid", items: al });
                    if (so.length) out.push({ title: Tr.t("Songs"), note: note("apple"), type: "rows", items: so });
                }
            }
            if (F) {
                sheet.noticeFiles(out, true);
                const ar = MusicFiles.artists ?? [];
                if (ar.length > 1) out.push({ title: Tr.t("Artists"), note: note("files"), type: "shelf", items: ar });
                const al = MusicFiles.albums ?? [];
                if (al.length) out.push({ title: Tr.t("Albums"), note: note("files"), type: "grid", items: al });
            }
            if (!out.some(b => (b.items && b.items.length) || b.type === "notice")) {
                const loading = (A && MusicApple.signedIn && MusicApple.library === null) 
                    || (F && (MusicFiles.albums === null || MusicFiles.indexing));
                out.push(loading ? { type: "notice", wait: true, text: Tr.t("Loading…") } : sheet.nothing("library", Tr.t("Your library is empty."), "live"));
            }
        } else if (p === "playlists") {
            if (A) {
                sheet.noticeApple(out);
                const pl = Music.fromAppleList(MusicApple.playlists);
                if (pl.length) out.push({ title: "Apple Music", type: "grid", items: pl });
            }
            if (F) {
                const pl = MusicFiles.playlists ?? [];
                if (pl.length) out.push({ title: Tr.t("My files"), type: "grid", items: pl });
            }
            if (!out.some(b => b.type === "grid" || b.type === "notice"))
                out.push(sheet.nothing("playlist", Tr.t("No playlists yet."), "library"));
        } else if (p === "queue") {
            const s = Music.source;
            let items = [];
            if (s === "apple") items = MusicApple.queue.map(x => ({ src: "apple", kind: "song", id: String(x.id), title: x.titre ?? "", sub: x.artiste ?? "", art: x.art ?? "", dur: x.duree ?? 0 }));
            else if (s === "files") items = MusicFiles.queue;
            else items = Sources.byId(s)?.queue ?? [];
            if (items.length) out.push({ title: "", note: "", type: "rows", items: items, queue: true });
            else out.push(sheet.nothing("queue", Tr.t("The queue is empty."), "library"));
        } else if (p === "search") {
            if (F) {
                const r = MusicFiles.results;
                if (r) {
                    if ((r.titres ?? []).length) out.push({ title: Tr.t("Songs"), note: note("files"), type: "rows", items: r.titres.slice(0, 12) });
                    if ((r.albums ?? []).length) out.push({ title: Tr.t("Albums"), note: note("files"), type: "shelf", items: r.albums });
                }
            }
            if (A) {
                sheet.noticeApple(out);
                const r = MusicApple.results;
                if (r) {
                    const so = Music.fromAppleList(r.songs);
                    if (so.length) out.push({ title: Tr.t("Songs"), note: note("apple"), type: "rows", items: so.slice(0, 8) });
                    for (const [k, t] of [["albums", "Albums"], ["playlists", "Playlists"], ["artists", "Artists"]]) {
                        const l = Music.fromAppleList(r[k]);
                        if (l.length) out.push({ title: Tr.t(t), note: note("apple"), type: "shelf", items: l });
                    }
                }
            }
            for (const w of W) {
                if ((w.results ?? []).length) out.push({ title: w.name, type: "rows", items: w.results.slice(0, 8) });
                else if (w.error !== "") out.push({ type: "notice", text: w.name + ": " + Tr.t(w.error) });
            }
            const R = Music.wants("archive");
            if (R) {
                const r = MusicArchive.results ?? [];
                if (r.length) out.push({ title: Tr.t("Live recordings"), note: note("archive"), type: Music.filter === "archive" ? "grid" : "shelf", items: r });
                else if (MusicArchive.results !== null && MusicArchive.error !== "" && Music.filter === "archive")
                    out.push({ type: "notice", text: MusicArchive.error });
            }
            const busy = (F && MusicFiles.results === null) || (A && MusicApple.state === "ready" && MusicApple.results === null)
                || W.some(w => w.results === null) || (R && MusicArchive.results === null);
            if (busy) out.push({ type: "notice", wait: true, text: Tr.t("Loading…") });
            else if (!out.some(b => b.items && b.items.length)) out.push(sheet.nothing("search", Tr.t("No results for %1.").replace("%1", Music.query), Music.filter === "all" ? "field" : "all"));
        } else if (p === "downloads") {
            out.push({ type: "dlfolder" });
            if (MusicArchive.folder !== "" && !MusicArchive.roomy)
                out.push({ type: "notice", text: Tr.t("Not enough room: 10 GB must stay free where downloads go.") });
            if (MusicArchive.downloadError !== "") out.push({ type: "notice", text: MusicArchive.downloadError });
            const b = MusicArchive.buying;
            if (b && (b.guette || b.etat === "importe")) out.push({ type: "buying" });
            for (const t of MusicArchive.tasks.slice().reverse()) out.push({ type: "task", task: t });
            if (!b && MusicArchive.tasks.length === 0) out.push(sheet.nothing("download", Tr.t("No downloads yet."), "live"));
        } else if (p === "item") {
            const it = Music.item;
            if (it) {
                out.push({ type: "itemhead" });
                if (it.src === "archive" && MusicArchive.downloadError !== "") out.push({ type: "notice", text: MusicArchive.downloadError });
                const b = MusicArchive.buying;
                if (it.src === "apple" && b && b.guette && b.album === (it.title ?? "").substring(0, 200))
                    out.push({ type: "notice", text: Tr.t("Buy it in the browser: once it is in your downloads folder, it comes into My files by itself.") });
                if (Music.itemBusy) out.push({ type: "notice", wait: true, text: Tr.t("Loading…") });
                else if (Music.itemError !== "") out.push({ type: "notice", text: Music.itemError });
                if (it.kind === "artist" && Music.itemAlbums.length)
                    out.push({ title: Tr.t("Albums"), type: "shelf", items: Music.itemAlbums });
                if (Music.itemTracks.length)
                    out.push({ title: it.kind === "artist" ? Tr.t("Songs") : "", type: "rows", items: Music.itemTracks, numbered: it.kind === "album" });
                if (it.kind !== "artist" && Music.itemAlbums.length)
                    out.push({ title: Tr.t("Albums"), type: "shelf", items: Music.itemAlbums });
            }
        }
        return out;
    }

    // ── One flat list out of the blocks ──────────────────────────────
    // Covers fill the width: as many as fit at 160 px or more, then stretched.
    readonly property int tileGap: Theme.px(20)
    readonly property real room: list.width - Theme.z.bleed * 2
    readonly property int cols: Math.max(2, Math.floor((sheet.room + sheet.tileGap) / (Theme.px(160) + sheet.tileGap)))
    readonly property int tile: Math.max(Theme.px(80), Math.floor((sheet.room - (sheet.cols - 1) * sheet.tileGap) / sheet.cols))

    readonly property var flat: {
        const out = [];
        for (const b of sheet.blocks) {
            if ((b.title ?? "") !== "") out.push({ t: "head", title: b.title, note: b.note ?? "" });
            if (b.type === "shelf") out.push({ t: "shelf", items: b.items });
            else if (b.type === "grid")
                for (let i = 0; i < b.items.length; i += sheet.cols) out.push({ t: "grid", items: b.items.slice(i, i + sheet.cols), all: b.items });
            else if (b.type === "rows")
                for (let i = 0; i < b.items.length; i++) out.push({ t: "row", item: b.items[i], list: b.items, i: i, numbered: b.numbered === true, queue: b.queue === true });
            else out.push({ t: b.type, text: b.text ?? "", action: b.action ?? "", actionText: b.actionText ?? "", icon: b.icon ?? "", wait: b.wait === true, task: b.task ?? null });
        }
        return out;
    }
    onFlatChanged: sheet.current = -1

    // A line's button (Sign in, Try again, Close), by the mouse or by the keys.
    function act(a: string): void {
        if (a === "signin") MusicApple.signIn();
        else if (a === "retry") MusicApple.retry();
        else if (a === "library") Music.go("library");
        else if (a === "live") { Music.go("home"); Music.setFilter("archive"); }
        else if (a === "all") Music.setFilter("all");
        else if (a === "field") field.selectAll();
        else if (a === "folder") { Music.go("library"); sheet.folderEdit = true; }
    }

    function activate(e: var): void {
        if ((e?.t === "notice" || e?.t === "empty") && e.action !== "") { sheet.act(e.action); return; }
        if (!e || e.t !== "row") return;
        if (e.queue) Music.jump(e.i);
        else if (e.item.kind === "song" || e.item.kind === "station") Music.playItem(e.item, e.list, e.i, false);
        else Music.openItem(e.item);
    }

    function step(d: int): void {
        let i = sheet.current;
        for (let n = 0; n < sheet.flat.length; n++) {
            i += d;
            if (i < 0 || i >= sheet.flat.length) return;
            const f = sheet.flat[i];
            if (f.t === "row" || ((f.t === "notice" || f.t === "empty") && f.action !== "")) { sheet.current = i; sheet.reveal(i); return; }
        }
    }

    function isNow(it: var, queueRow: bool, index: int): bool {
        const n = Music.now;
        if (!n || !it) return false;
        if (queueRow) {
            const pos = Music.source === "apple" ? (MusicApple.snap?.index ?? -1)
                : Music.source === "files" ? MusicFiles.pos : (Sources.byId(Music.source)?.pos ?? -1);
            return index === pos;
        }
        return it.src === n.src && it.kind === "song" && (it.id === n.id || (it.cid ?? "") === n.id);
    }

    function tap(it: var, list: var, i: int): void {
        if (it.kind === "song" || it.kind === "station") Music.playItem(it, list, i, false);
        else Music.openItem(it);
    }

    // Sizes and the line under a download.
    function bytes(x: real): string {
        const g = x >= 1e9;
        const v = g ? (x / 1e9).toFixed(1) : String(Math.max(1, Math.round(x / 1e6)));
        return (Tr.fr ? v.replace(".", ",") : v) + (g ? Tr.t(" GB") : Tr.t(" MB"));
    }
    function taskLine(t: var): string {
        const f = t.fichiers ?? [];
        const done = f.filter(x => x.etat === "fini").length;
        const got = f.reduce((a, x) => a + (Number(x.fait) || 0), 0), size = f.reduce((a, x) => a + (Number(x.taille) || 0), 0);
        const titles = Tr.t("%1 of %2 titles").replace("%1", String(done)).replace("%2", String(f.length));
        if (t.etat === "en_cours") return titles + (size > 0 ? ", " + Tr.t("%1 of %2").replace("%1", sheet.bytes(got)).replace("%2", sheet.bytes(size)) : "");
        if (t.etat === "fini") return Tr.t("In My files") + (size > 0 ? ", " + sheet.bytes(size) : "");
        if (t.etat === "annule") return Tr.t("Cancelled");
        const e = String(t.erreur ?? "");
        if (e.indexOf("sha1") >= 0) return Tr.t("Stopped: a file came damaged. Resume fetches it again.");
        if (e.indexOf("space") >= 0) return Tr.t("Stopped: not enough room.");
        if (t.etat === "erreur") return Tr.t("Stopped: archive.org stopped answering.") + " " + titles;
        return Tr.t("Stopped") + ", " + titles;
    }

    function clock(s: real): string {
        const t = Math.max(0, Math.floor(s));
        const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : String(m)) + ":" + String(sec).padStart(2, "0");
    }

    onVisibleChanged: if (visible) sheet.over ? playing.forceActiveFocus() : field.takeFocus()
    // A search asked from elsewhere (IPC) shows its words in the field.
    Connections {
        target: Music
        function onQueryChanged(): void { if (field.text.trim() !== Music.query) field.text = Music.query; }
    }
    Connections {
        target: Music
        function onPageChanged(): void {
            if (Music.page !== "playing") sheet.origin = Music.page;
            if (Music.page === "queue" && Music.source === "apple") MusicApple.loadQueue();
        }
    }
    Connections {
        target: MusicApple
        function onSnapChanged(): void { if (Music.page === "queue" && Music.source === "apple" && (MusicApple.snap?.taille ?? 0) !== MusicApple.queue.length) MusicApple.loadQueue(); }
    }

    // ── Pages and focus ──────────────────────────────────────────────
    // The now playing page lies over the others: closing it goes back to the
    // one it was opened from.
    property string origin: "home"
    readonly property bool over: Music.page === "playing"
    onOverChanged: sheet.over ? playing.forceActiveFocus() : field.takeFocus()
    function closePlaying(): void {
        Music.page = sheet.origin;
        Music.load();
    }

    function reveal(i: int): void {
        list.positionViewAtIndex(i, ListView.Contain);
        const it = list.itemAtIndex(i);
        const hidden = it && bar.visible ? it.y + it.height - (list.contentY + list.height - bar.height - Theme.px(32)) : 0;
        if (hidden > 0) list.contentY += hidden;
    }

    MouseArea { anchors.fill: parent }

    // ── The sidebar: the name, the search, the places ────────────────
    Rectangle {
        id: side
        enabled: !sheet.over
        width: Theme.z.side
        height: parent.height
        color: Theme.c.side

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.px(12)
            anchors.topMargin: Theme.px(20)
            spacing: Theme.px(2)

            Label {
                Layout.leftMargin: Theme.px(8)
                text: "Sillage"
                font.pixelSize: Theme.f.head
                font.weight: Font.Bold
            }

            Field {
                id: field
                Layout.fillWidth: true
                Layout.topMargin: Theme.px(16)
                passEscape: true
                inset: Theme.px(32)
                placeholder: "Title, artist, album…"
                keepHint: true
                onSubmitted: {
                    if (sheet.current >= 0) sheet.activate(sheet.flat[sheet.current]);
                    else if (field.text.trim() !== "") Music.search(field.text);
                }
                onTextChanged: sheet.current = -1
                onEscaped: Music.hide()
                Keys.onDownPressed: sheet.step(1)
                Keys.onUpPressed: sheet.step(-1)
                Icon {
                    x: Theme.px(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search"
                    size: Theme.z.iconM
                    color: Theme.c.onDim
                }
            }

            Repeater {
                model: sheet.places
                ColumnLayout {
                    id: section
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.px(16)
                    spacing: Theme.px(2)
                    Label {
                        visible: section.modelData.title !== ""
                        Layout.leftMargin: Theme.px(8)
                        Layout.bottomMargin: Theme.px(4)
                        text: section.modelData.title
                        font.pixelSize: Theme.f.tiny
                        font.weight: Font.DemiBold
                        color: Theme.c.onDim
                    }
                    Repeater {
                        model: section.modelData.items
                        Rectangle {
                            id: place
                            required property var modelData
                            readonly property bool on: sheet.place === place.modelData.id
                            Layout.fillWidth: true
                            implicitHeight: Theme.px(32)
                            radius: Theme.r.card
                            color: place.on ? Theme.c.surface3 : pma.containsMouse ? Theme.c.surface2 : "transparent"
                            activeFocusOnTab: true
                            Accessible.role: Accessible.PageTab
                            Accessible.name: place.modelData.label
                            Accessible.selected: place.on
                            Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
                            Keys.onReturnPressed: Music.go(place.modelData.id)
                            Keys.onSpacePressed: Music.go(place.modelData.id)
                            FocusRing { anchors.margins: 0; around: place.radius - Theme.px(3) }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.px(8)
                                anchors.rightMargin: Theme.px(12)
                                spacing: Theme.px(8)
                                Icon { text: place.modelData.icon; size: Theme.z.iconL; color: Theme.c.accent }
                                Label {
                                    Layout.fillWidth: true
                                    text: place.modelData.label
                                    font.weight: place.on ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                Label {
                                    visible: place.modelData.count >= 0
                                    text: String(place.modelData.count)
                                    color: Theme.c.onDim
                                }
                            }
                            MouseArea {
                                id: pma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Music.go(place.modelData.id)
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // ── The page ─────────────────────────────────────────────────────
    Item {
        id: page
        enabled: !sheet.over
        anchors.left: side.right
        anchors.right: parent.right
        height: parent.height

        Item {
            id: header
            readonly property bool item: sheet.shownPage === "item"
            // The sources go under the title when they do not fit beside it.
            readonly property bool split: sheet.chips && Theme.z.pageSide + bigTitle.implicitWidth + Theme.px(32) + segs.implicitWidth + Theme.px(72) > width
            width: parent.width
            height: header.item ? Theme.px(64) : header.split ? Theme.px(120) : Theme.px(80)

            Label {
                id: bigTitle
                visible: !header.item
                x: Theme.z.pageSide
                y: Theme.px(40) - height / 2
                text: sheet.pageTitle
                font.pixelSize: Theme.f.display
                font.weight: Font.Bold
            }
            Segments {
                id: segs
                visible: sheet.chips
                width: Math.min(implicitWidth, header.width - Theme.z.pageSide * 2)
                x: header.split ? Theme.z.pageSide : closer.x - width - Theme.px(16)
                y: header.split ? Theme.px(76) : Theme.px(24)
                model: sheet.chipList
                value: Music.filter
                onChosen: id => Music.setFilter(id)
            }
            CircleButton {
                visible: header.item
                x: Theme.z.pageSide - Theme.px(8)
                y: Theme.px(24)
                icon: "chevron-left"
                name: Tr.t("Back")
                onActivated: Music.leave()
            }
            CircleButton {
                id: closer
                anchors.right: parent.right
                anchors.rightMargin: Theme.px(20)
                y: Theme.px(24)
                icon: "close"
                name: Tr.t("Close")
                ink: Theme.c.onDim
                onActivated: Music.hide()
            }
        }

        ListView {
            id: list
            anchors.top: header.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            // A row's lit ground reaches past its text, so every text of the
            // page starts on the title's own line.
            anchors.leftMargin: Theme.z.pageSide - Theme.z.bleed
            anchors.rightMargin: Theme.z.pageSide - Theme.z.bleed
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: Theme.px(600)
            model: sheet.flat
            footer: Item { width: 1; height: bar.visible ? bar.height + Theme.px(48) : Theme.px(32) }

            delegate: Loader {
                id: entry
                required property var modelData
                required property int index
                width: ListView.view.width
                onActiveFocusChanged: if (activeFocus) sheet.reveal(entry.index)
                sourceComponent: ({ head: headC, shelf: shelfC, grid: gridC, row: rowC, notice: noticeC, empty: emptyC,
                                    folder: folderC, itemhead: itemHeadC, task: taskC, buying: buyingC,
                                    dlfolder: dlFolderC })[entry.modelData.t] ?? null

                Component {
                    id: headC
                    Item {
                        implicitHeight: entry.index === 0 ? Theme.px(40) : Theme.px(60)
                        Label {
                            id: headTitle
                            x: Theme.z.bleed
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Theme.px(12)
                            text: entry.modelData.title
                            font.pixelSize: Theme.f.head
                            font.weight: Font.Bold
                        }
                        Label {
                            visible: text !== ""
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.z.bleed
                            anchors.baseline: headTitle.baseline
                            text: entry.modelData.note ?? ""
                            color: Theme.c.onDim
                        }
                    }
                }
                Component {
                    id: shelfC
                    Item {
                        implicitHeight: sheet.tile + Theme.px(52)
                        HoverHandler { id: near }
                        ListView {
                            id: shelf
                            anchors.fill: parent
                            anchors.topMargin: -Theme.px(4)
                            orientation: ListView.Horizontal
                            spacing: sheet.tileGap
                            leftMargin: Theme.z.bleed
                            rightMargin: Theme.z.bleed
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: entry.modelData.items
                            readonly property real first: -leftMargin
                            readonly property real last: Math.max(first, contentWidth + rightMargin - width)
                            function turn(d: int): void {
                                const by = (sheet.tile + sheet.tileGap) * Math.max(1, sheet.cols - 1);
                                glide.to = Math.max(first, Math.min(last, contentX + d * by));
                                glide.restart();
                            }
                            NumberAnimation { id: glide; target: shelf; property: "contentX"; duration: Theme.slow; easing.type: Theme.ease }
                            delegate: MusicTile {
                                id: one
                                required property var modelData
                                required property int index
                                y: Theme.px(4)
                                item: modelData
                                size: sheet.tile
                                onActivated: sheet.tap(modelData, entry.modelData.items, index)
                                onActiveFocusChanged: if (activeFocus) shelf.positionViewAtIndex(one.index, ListView.Contain)
                            }
                        }
                        Repeater {
                            model: [-1, 1]
                            CircleButton {
                                required property int modelData
                                readonly property bool more: modelData < 0 ? shelf.contentX > shelf.first + 1 : shelf.contentX < shelf.last - 1
                                x: modelData < 0 ? 0 : parent.width - width
                                y: (sheet.tile - height) / 2
                                visible: opacity > 0
                                opacity: near.hovered && more ? 1 : 0
                                activeFocusOnTab: false
                                icon: modelData < 0 ? "chevron-left" : "chevron-right"
                                name: modelData < 0 ? Tr.t("Previous") : Tr.t("Next")
                                size: Theme.px(36)
                                filled: true
                                fill: Theme.c.raised
                                ink: Theme.c.on
                                border.width: 1
                                border.color: Theme.c.outline
                                onActivated: shelf.turn(modelData)
                                Behavior on opacity { NumberAnimation { duration: Theme.fast; easing.type: Theme.ease } }
                            }
                        }
                    }
                }
                Component {
                    id: gridC
                    Item {
                        implicitHeight: sheet.tile + Theme.px(68)
                        Row {
                            x: Theme.z.bleed
                            spacing: sheet.tileGap
                            Repeater {
                                model: entry.modelData.items
                                MusicTile {
                                    required property var modelData
                                    item: modelData
                                    size: sheet.tile
                                    onActivated: sheet.tap(modelData, entry.modelData.all, 0)
                                }
                            }
                        }
                    }
                }
                Component {
                    id: rowC
                    MusicRow {
                        item: entry.modelData.item
                        numbered: entry.modelData.numbered
                        striped: entry.modelData.i % 2 === 0
                        current: entry.index === sheet.current
                        isNow: sheet.isNow(entry.modelData.item, entry.modelData.queue, entry.modelData.i)
                        canAdd: !entry.modelData.queue
                        canDownload: !entry.modelData.queue && entry.modelData.item.src === "archive"
                            && Music.page === "item" && Music.item?.telechargeable === true
                        onActivated: isNow ? Music.playPause() : sheet.activate(entry.modelData)
                        onAdded: Music.addToQueue(entry.modelData.item)
                        onDownloaded: MusicArchive.download(entry.modelData.item.concert, [entry.modelData.item.nom])
                    }
                }
                Component {
                    id: noticeC
                    // Something to know; on a ground of its own when there is something to do.
                    Item {
                        implicitHeight: nbox.height + Theme.px(12)
                        Rectangle {
                            id: nbox
                            readonly property bool acts: entry.modelData.actionText !== ""
                            x: Theme.z.bleed
                            width: parent.width - Theme.z.bleed * 2
                            height: Math.max(Theme.px(nbox.acts ? 60 : 36), nrow.implicitHeight + Theme.px(nbox.acts ? 24 : 8))
                            radius: Theme.r.panel
                            color: nbox.acts ? Theme.c.surface2 : "transparent"
                            RowLayout {
                                id: nrow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: nbox.acts ? Theme.px(16) : 0
                                anchors.rightMargin: nbox.acts ? Theme.px(12) : 0
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.px(12)
                                Spinner { visible: entry.modelData.wait; size: Theme.px(16); color: Theme.c.onDim }
                                Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: entry.modelData.text
                                    color: nbox.acts ? Theme.c.on : Theme.c.onDim
                                }
                                PillButton {
                                    visible: nbox.acts
                                    text: entry.modelData.actionText
                                    marked: entry.index === sheet.current
                                    onActivated: sheet.act(entry.modelData.action)
                                }
                            }
                        }
                    }
                }
                Component {
                    id: emptyC
                    Item {
                        implicitHeight: Math.max(Theme.px(260), list.height * 0.7)
                        Empty {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, Theme.px(440))
                            icon: entry.modelData.icon
                            text: entry.modelData.text
                            actionText: entry.modelData.actionText
                            marked: entry.index === sheet.current
                            onActivated: sheet.act(entry.modelData.action)
                        }
                    }
                }
                Component {
                    id: folderC
                    FolderRow {
                        shown: entry.modelData.text
                        path: MusicFiles.folder
                        hint: "~/Music"
                        editing: sheet.folderEdit
                        onEditingAsked: on => sheet.folderEdit = on
                        onKept: p => MusicFiles.setFolder(p)
                    }
                }
                Component {
                    id: dlFolderC
                    // Where downloads go, and the room left there.
                    FolderRow {
                        shown: MusicArchive.folder === "" ? "" : MusicArchive.folder + (MusicArchive.free > 0 ? ", " + sheet.bytes(MusicArchive.free) + Tr.t(" free") : "")
                        path: MusicArchive.folder
                        hint: "~/Music/Sillage"
                        editing: sheet.dlFolderEdit
                        onEditingAsked: on => sheet.dlFolderEdit = on
                        onKept: p => MusicArchive.setFolder(p)
                    }
                }
                Component {
                    id: taskC
                    // A download: the concert, how far it is, one action.
                    Rectangle {
                        id: tk
                        readonly property var t: entry.modelData.task ?? ({})
                        readonly property real got: (tk.t.fichiers ?? []).reduce((a, x) => a + (Number(x.fait) || 0), 0)
                        readonly property real size: (tk.t.fichiers ?? []).reduce((a, x) => a + (Number(x.taille) || 0), 0)
                        implicitHeight: Theme.px(72)
                        radius: Theme.r.card
                        color: tma.containsMouse ? Theme.c.surface2 : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.ease } }
                        MouseArea {
                            id: tma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Music.openItem({ src: "archive", kind: "album", id: tk.t.id, title: tk.t.titre ?? "", sub: tk.t.artiste ?? "", art: tk.t.art ?? "" })
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.z.bleed
                            anchors.rightMargin: Theme.z.bleed
                            spacing: Theme.px(12)
                            MusicCover {
                                Layout.preferredWidth: Theme.px(48)
                                Layout.preferredHeight: Theme.px(48)
                                radius: Theme.r.thumb
                                source: tk.t.art ?? ""
                                kind: "album"
                                load: 128
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Theme.px(2)
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: tk.t.titre ?? ""
                                    font.weight: Font.Medium
                                }
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: sheet.taskLine(tk.t)
                                    color: Theme.c.onDim
                                }
                                Rectangle {
                                    visible: tk.t.etat !== "fini" && tk.t.etat !== "annule" && tk.size > 0
                                    Layout.fillWidth: true
                                    Layout.topMargin: Theme.px(4)
                                    implicitHeight: Theme.z.rail
                                    radius: height / 2
                                    color: Theme.c.track
                                    Rectangle {
                                        height: parent.height
                                        radius: height / 2
                                        width: tk.size > 0 ? parent.width * Math.min(1, tk.got / tk.size) : 0
                                        color: Theme.c.accent
                                        Behavior on width { NumberAnimation { duration: Theme.slow } }
                                    }
                                }
                            }
                            PillButton {
                                visible: tk.t.etat !== "fini"
                                text: tk.t.etat === "en_cours" ? Tr.t("Cancel") : Tr.t("Resume")
                                onActivated: tk.t.etat === "en_cours" ? MusicArchive.cancel(tk.t.n) : MusicArchive.resume(tk.t.n)
                            }
                            CircleButton {
                                visible: tk.t.etat !== "en_cours"
                                icon: "close"
                                name: Tr.t("Close")
                                size: Theme.px(28)
                                ink: Theme.c.onDim
                                onActivated: MusicArchive.forget(tk.t.n)
                            }
                        }
                    }
                }
                Component {
                    id: buyingC
                    // After "Buy a copy": the album awaited in the browser's downloads.
                    Item {
                        id: bc
                        readonly property var b: MusicArchive.buying ?? ({})
                        implicitHeight: Theme.px(72)
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.z.bleed
                            anchors.rightMargin: Theme.z.bleed
                            spacing: Theme.px(12)
                            MusicCover {
                                Layout.preferredWidth: Theme.px(48)
                                Layout.preferredHeight: Theme.px(48)
                                radius: Theme.r.thumb
                                source: ""
                                kind: "album"
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Theme.px(2)
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: [bc.b.album ?? "", bc.b.artiste ?? ""].filter(x => x !== "").join(", ")
                                    font.weight: Font.Medium
                                }
                                Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: {
                                        const b = bc.b;
                                        const n = (b.importes ?? []).length;
                                        if (n > 0) return Tr.t("In My files") + ", " + n + Tr.t(n > 1 ? " files" : " file");
                                        return Tr.t("Waiting for it in your downloads folder, for two hours.");
                                    }
                                    color: Theme.c.onDim
                                }
                            }
                            CircleButton {
                                icon: "close"
                                name: Tr.t("Close")
                                size: Theme.px(28)
                                ink: Theme.c.onDim
                                onActivated: MusicArchive.stopBuying()
                            }
                        }
                    }
                }
                Component {
                    id: itemHeadC
                    // An album, a playlist, an artist: its cover, its names,
                    // where it comes from and in what format.
                    Item {
                        id: ih
                        readonly property var it: Music.item
                        readonly property bool person: ih.it?.kind === "artist"
                        readonly property real art: Theme.px(width < Theme.px(680) ? 176 : 240)
                        implicitHeight: Math.max(ih.art, words.implicitHeight) + Theme.px(44)
                        Shadow { anchors.fill: big; radius: big.radius; drop: Theme.px(10); strength: Theme.light ? 0.28 : 0.5 }
                        MusicCover {
                            id: big
                            x: Theme.z.bleed
                            y: Theme.px(4)
                            width: ih.art
                            height: ih.art
                            source: ih.it?.art ?? ""
                            kind: ih.it?.kind ?? "album"
                            load: 480
                        }
                        Column {
                            id: words
                            anchors.left: big.right
                            anchors.leftMargin: Theme.px(32)
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.z.bleed
                            y: big.y + Math.max(0, (ih.art - implicitHeight) / 2)
                            spacing: Theme.px(4)
                            Label {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                text: (ih.it?.title ?? "") !== "" ? ih.it.title : ih.person ? Tr.t("Unknown artist") : ""
                                font.pixelSize: Theme.f.display
                                font.weight: Font.Bold
                                lineHeight: 0.95
                            }
                            Label {
                                width: parent.width
                                elide: Text.ElideRight
                                visible: text !== ""
                                text: {
                                    const i = ih.it;
                                    if (!i) return "";
                                    return [i.sub ?? "", ((i.y ?? 0) > 0 || (typeof i.y === "string" && i.y !== "")) && String(i.title ?? "").indexOf(String(i.y)) < 0 ? String(i.y) : "",
                                            (i.lieu ?? "") !== "" && String(i.title ?? "").indexOf(i.lieu) < 0 ? i.lieu : ""].filter(x => x !== "").join(", ");
                                }
                                font.pixelSize: Theme.f.head
                                color: Theme.c.onDim
                            }
                            Label {
                                width: parent.width
                                topPadding: Theme.px(4)
                                elide: Text.ElideRight
                                text: {
                                    const i = ih.it;
                                    if (!i) return "";
                                    const from = i.src === "files" ? Tr.t("From your files") : Music.sourceName(i.src);
                                    const q = i.src === "files" ? Music.qualityText(i.q)
                                        : i.src === "apple" ? Music.qualityText(MusicApple.quality)
                                        : i.src === "archive" ? Music.qualityText(Music.itemTracks[0]?.q) : "";
                                    const n = Music.itemTracks.length;
                                    return [from, q, n > 0 ? n + Tr.t(n > 1 ? " titles" : " title") : ""].filter(x => x !== "").join(", ");
                                }
                                color: Theme.c.onDim
                            }
                            // a live recording: under what terms, and from what tape
                            Label {
                                width: parent.width
                                elide: Text.ElideRight
                                visible: text !== ""
                                text: {
                                    const i = ih.it;
                                    if (!i || i.src !== "archive") return "";
                                    const lic = Music.licenceText(i.licence ?? "");
                                    return [lic !== "" ? Tr.t("Licence: ") + lic : "", (i.source ?? "") !== "" ? Tr.t("Source: ") + i.source : ""]
                                        .filter(x => x !== "").join(". ");
                                }
                                color: Theme.c.onDim
                            }
                            Item { width: 1; height: Theme.px(12) }
                            Flow {
                                width: parent.width
                                spacing: Theme.px(8)
                                PillButton {
                                    primary: true
                                    icon: "play"
                                    text: Tr.t("Play")
                                    onActivated: Music.itemTracks.length > 0 ? Music.playItem(Music.itemTracks[0], Music.itemTracks, 0, false) : Music.playWhole(Music.item, false)
                                }
                                PillButton {
                                    visible: !ih.person || Music.itemTracks.length > 1
                                    icon: "shuffle"
                                    text: Tr.t("Shuffle")
                                    onActivated: Music.playWhole(Music.item, true)
                                }
                                PillButton {
                                    quiet: true
                                    visible: Music.itemTracks.length > 0
                                    text: Tr.t("Add to queue")
                                    onActivated: Music.addToQueue(Music.item)
                                }
                                // a live recording its band lets go: the whole concert, kept
                                PillButton {
                                    quiet: true
                                    readonly property var task: MusicArchive.tasks.find(t => t.id === Music.item?.id) ?? null
                                    visible: ih.it?.src === "archive" && ih.it?.telechargeable === true && Music.itemTracks.length > 0
                                    text: !task ? Tr.t("Download") : task.etat === "en_cours" ? Tr.t("Downloading…")
                                        : task.etat === "fini" ? Tr.t("Downloaded") : Tr.t("Download")
                                    onActivated: {
                                        if (task && (task.etat === "en_cours" || task.etat === "fini")) Music.go("downloads");
                                        else if (task) MusicArchive.resume(task.n);
                                        else MusicArchive.download(Music.item.id, []);
                                    }
                                }
                                // an album of Apple Music: bought once, without DRM, at a shop
                                PillButton {
                                    quiet: true
                                    visible: !sheet.shops && ih.it?.kind === "album" && ih.it?.src === "apple"
                                    text: Tr.t("Buy a copy")
                                    onActivated: sheet.shops = true
                                }
                                Repeater {
                                    model: sheet.shops && ih.it?.kind === "album" ? [{ id: "qobuz", label: "Qobuz" }, { id: "bandcamp", label: "Bandcamp" }] : []
                                    PillButton {
                                        required property var modelData
                                        text: modelData.label
                                        onActivated: {
                                            sheet.shops = false;
                                            MusicArchive.buy(modelData.id, Music.item?.sub ?? "", Music.item?.title ?? "");
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Where one is in a long page, while it moves.
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: Theme.px(4)
            y: list.y + list.visibleArea.yPosition * (list.height - Theme.px(8)) + Theme.px(4)
            width: Theme.px(6)
            height: Math.max(Theme.px(32), list.visibleArea.heightRatio * (list.height - Theme.px(8)))
            radius: width / 2
            color: Theme.c.onFaint
            opacity: list.moving && list.visibleArea.heightRatio < 1 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }
        }

        // The list fades out under the player, so no text is cut by its edge.
        Rectangle {
            visible: bar.visible
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: bar.height + Theme.px(48)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.c.bg, 0) }
                GradientStop { position: 0.6; color: Qt.alpha(Theme.c.bg, 0.94) }
                GradientStop { position: 1; color: Theme.c.bg }
            }
        }
        PlayerBar {
            id: bar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Theme.px(16)
        }
    }

    // ── Now playing, over the whole window ───────────────────────────
    MusicPlaying {
        id: playing
        anchors.fill: parent
        visible: opacity > 0
        enabled: sheet.over
        opacity: sheet.over ? 1 : 0
        onClosed: sheet.closePlaying()
        Behavior on opacity { NumberAnimation { duration: Theme.slow; easing.type: Theme.ease } }
    }
}
