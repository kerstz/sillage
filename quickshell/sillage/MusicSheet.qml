import QtQuick
import QtQuick.Layouts
import "services"
import "ui"

// The window's content: Apple Music, the files of this computer, the live
// archive and whatever optional sources are on. A sidebar, the page beside
// it and the player bar under both. Everything it shows and does comes from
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

    readonly property var places: {
        const out = [
            { id: "home", icon: "home", label: Tr.tc("music", "Home"), count: -1 },
            { id: "library", icon: "library", label: Tr.t("Library"), count: -1 },
            { id: "playlists", icon: "playlist", label: Tr.t("Playlists"), count: -1 }
        ];
        if (Music.query !== "")
            out.push({ id: "search", icon: "search", label: Tr.t("Search"), count: -1 });
        out.push({ id: "queue", icon: "queue", label: Tr.t("Queue"), count: Music.queueCount > 0 ? Music.queueCount : -1 });
        if (MusicArchive.any || Music.page === "downloads")
            out.push({ id: "downloads", icon: "download", label: Tr.t("Downloads"), count: MusicArchive.moving > 0 ? MusicArchive.moving : -1 });
        return out;
    }
    readonly property string place: Music.page === "item" ? Music.back : Music.page
    readonly property bool chips: ["home", "library", "playlists", "search"].indexOf(Music.page) >= 0
    readonly property var chipList: {
        const l = [{ id: "all", label: Tr.t("Everything") }];
        if (Sources.on("apple")) l.push({ id: "apple", label: "Apple Music" });
        for (const s of Sources.plugins) l.push({ id: s.sourceId, label: s.name });
        if (Sources.on("files")) l.push({ id: "files", label: Tr.t("My files") });
        if (Sources.on("archive") && (Music.page === "home" || Music.page === "search")) l.push({ id: "archive", label: Tr.t("Live archive") });
        return l;
    }
    readonly property bool all: Music.filter === "all"

    readonly property string pageTitle:
        Music.page === "library" ? Tr.t("Library")
        : Music.page === "playlists" ? Tr.t("Playlists")
        : Music.page === "queue" ? Tr.t("Queue")
        : Music.page === "search" ? Tr.t("Search")
        : Music.page === "downloads" ? Tr.t("Downloads")
        : Tr.tc("music", "Home")

    // ── The page, as blocks ──────────────────────────────────────────
    // { title, note, type: shelf|rows|grid|notice|folder, items, text, action, actionText }
    function noticeApple(out: var): void {
        const s = MusicApple.state;
        if (MusicApple.offline && s !== "error")
            out.push({ type: "notice", text: Tr.t("Apple Music cannot be reached. It comes back by itself.") });
        else if (s === "starting")
            out.push({ type: "notice", text: Tr.t("Apple Music is starting…") });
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
            out.push({ type: "notice", text: Tr.t("Reading your files…") });
        else if (MusicFiles.error !== "")
            out.push({ type: "notice", text: MusicFiles.error });
        else if (MusicFiles.indexed && MusicFiles.folderExists && MusicFiles.count === 0)
            out.push({ type: "notice", text: Tr.t("No music in this folder yet.") });
    }

    readonly property var blocks: {
        const out = [];
        const p = Music.page;
        const A = Music.wants("apple"), F = Music.wants("files");
        const W = Sources.plugins.filter(s => Music.wants(s.sourceId));
        const note = s => sheet.all ? Music.sourceName(s) : "";
        if (p === "home" && Music.filter === "archive") {
            const pop = MusicArchive.popular;
            if (pop && pop.length) out.push({ title: Tr.t("Free to download, in FLAC"), type: "grid", items: pop });
            else out.push({ type: "notice", text: pop === null ? Tr.t("Loading…") : Tr.t("archive.org cannot be reached right now.") });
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
            if (loading) out.push({ type: "notice", text: Tr.t("Loading…") });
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
                out.push({ type: "notice", text: loading ? Tr.t("Loading…") : Tr.t("Your library is empty.") });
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
                out.push({ type: "notice", text: Tr.t("No playlists yet.") });
        } else if (p === "queue") {
            const s = Music.source;
            let items = [];
            if (s === "apple") items = MusicApple.queue.map(x => ({ src: "apple", kind: "song", id: String(x.id), title: x.titre ?? "", sub: x.artiste ?? "", art: x.art ?? "", dur: x.duree ?? 0 }));
            else if (s === "files") items = MusicFiles.queue;
            else items = Sources.byId(s)?.queue ?? [];
            if (items.length) out.push({ title: "", note: "", type: "rows", items: items, queue: true });
            else out.push({ type: "notice", text: Tr.t("The queue is empty.") });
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
            if (busy) out.push({ type: "notice", text: Tr.t("Loading…") });
            else if (!out.some(b => b.items && b.items.length)) out.push({ type: "notice", text: Tr.t("No results.") });
        } else if (p === "downloads") {
            out.push({ type: "dlfolder" });
            if (MusicArchive.folder !== "" && !MusicArchive.roomy)
                out.push({ type: "notice", text: Tr.t("Not enough room: 10 GB must stay free where downloads go.") });
            if (MusicArchive.downloadError !== "") out.push({ type: "notice", text: MusicArchive.downloadError });
            const b = MusicArchive.buying;
            if (b && (b.guette || b.etat === "importe")) out.push({ type: "buying" });
            for (const t of MusicArchive.tasks.slice().reverse()) out.push({ type: "task", task: t });
            if (!b && MusicArchive.tasks.length === 0) out.push({ type: "notice", text: Tr.t("No downloads yet.") });
        } else if (p === "item") {
            const it = Music.item;
            if (it) {
                out.push({ type: "itemhead" });
                if (it.src === "archive" && MusicArchive.downloadError !== "") out.push({ type: "notice", text: MusicArchive.downloadError });
                const b = MusicArchive.buying;
                if (it.src === "apple" && b && b.guette && b.album === (it.title ?? "").substring(0, 200))
                    out.push({ type: "notice", text: Tr.t("Buy it in the browser: once it is in your downloads folder, it comes into My files by itself.") });
                if (Music.itemBusy) out.push({ type: "notice", text: Tr.t("Loading…") });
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
    readonly property int tile: Theme.px(148)
    readonly property int tileGap: Theme.px(18)
    readonly property int cols: Math.max(1, Math.floor((list.width - Theme.z.bleed + sheet.tileGap) / (sheet.tile + sheet.tileGap)))

    readonly property var flat: {
        const out = [];
        for (const b of sheet.blocks) {
            if ((b.title ?? "") !== "") out.push({ t: "head", title: b.title, note: b.note ?? "" });
            if (b.type === "shelf") out.push({ t: "shelf", items: b.items });
            else if (b.type === "grid")
                for (let i = 0; i < b.items.length; i += sheet.cols) out.push({ t: "grid", items: b.items.slice(i, i + sheet.cols), all: b.items });
            else if (b.type === "rows")
                for (let i = 0; i < b.items.length; i++) out.push({ t: "row", item: b.items[i], list: b.items, i: i, numbered: b.numbered === true, queue: b.queue === true });
            else out.push({ t: b.type, text: b.text ?? "", action: b.action ?? "", actionText: b.actionText ?? "", task: b.task ?? null });
        }
        return out;
    }
    onFlatChanged: sheet.current = -1

    // A line's button (Sign in, Try again, Close), by the mouse or by the keys.
    function act(a: string): void {
        if (a === "signin") MusicApple.signIn();
        else if (a === "retry") MusicApple.retry();
    }

    function activate(e: var): void {
        if (e?.t === "notice" && e.action !== "") { sheet.act(e.action); return; }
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
            if (f.t === "row" || (f.t === "notice" && f.action !== "")) { sheet.current = i; return; }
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

    onVisibleChanged: if (visible) field.takeFocus()
    // A search asked from elsewhere (IPC) shows its words in the field.
    Connections {
        target: Music
        function onQueryChanged(): void { if (field.text.trim() !== Music.query) field.text = Music.query; }
    }
    Connections {
        target: Music
        function onPageChanged(): void { if (Music.page === "queue" && Music.source === "apple") MusicApple.loadQueue(); }
    }
    Connections {
        target: MusicApple
        function onSnapChanged(): void { if (Music.page === "queue" && Music.source === "apple" && (MusicApple.snap?.taille ?? 0) !== MusicApple.queue.length) MusicApple.loadQueue(); }
    }

    MouseArea { anchors.fill: parent }

    RowLayout {
        anchors.fill: parent
        anchors.bottomMargin: bar.visible ? bar.height : 0
        spacing: 0

        // ── The plate: name, search, places, what is playing ──────────
        Rectangle {
            Layout.preferredWidth: Theme.z.side
            Layout.maximumWidth: Theme.z.side
            Layout.fillHeight: true
            color: Theme.c.surface

            Rectangle {
                anchors.right: parent.right
                width: 0.5
                height: parent.height
                color: Theme.c.outline
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.px(12)
                spacing: Theme.px(2)

                Label {
                    Layout.leftMargin: Theme.px(10)
                    Layout.topMargin: Theme.px(6)
                    text: Tr.t("Sillage")
                    font.family: Theme.f.sans
                    font.pixelSize: Theme.px(22)
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.px(12)
                    Layout.bottomMargin: Theme.px(10)
                    implicitHeight: Theme.px(36)
                    radius: height / 2
                    color: Theme.c.surface3
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.px(13)
                        anchors.rightMargin: Theme.px(8)
                        spacing: Theme.px(6)
                        Icon { text: "search"; size: Theme.z.iconM; color: field.text !== "" ? Theme.c.on : Theme.c.onDim }
                        Field {
                            id: field
                            Layout.fillWidth: true
                            implicitWidth: 0
                            implicitHeight: Theme.px(32)
                            color: "transparent"
                            border.width: 0
                            passEscape: true
                            onSubmitted: {
                                if (sheet.current >= 0) sheet.activate(sheet.flat[sheet.current]);
                                else if (field.text.trim() !== "") Music.search(field.text);
                            }
                            onTextChanged: sheet.current = -1
                            onEscaped: Music.hide()
                            Keys.onDownPressed: sheet.step(1)
                            Keys.onUpPressed: sheet.step(-1)
                            // The field takes the keys on opening, and Field
                            // drops its hint then: this one stays until a letter.
                            Label {
                                anchors.left: parent.left
                                anchors.leftMargin: Theme.px(8)
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: field.text === ""
                                text: Tr.t("Title, artist, album…")
                                color: Theme.c.onDim
                                elide: Text.ElideRight
                                font.pixelSize: Theme.f.body
                            }
                        }
                    }
                }

                Repeater {
                    model: sheet.places
                    // Where one is, lit the way every chosen thing of the
                    // system is: a wash of the light of the hour.
                    Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool on: sheet.place === chip.modelData.id
                        Layout.fillWidth: true
                        implicitHeight: Theme.z.bar / 2
                        radius: Theme.r.row
                        color: chip.on ? Theme.c.wash : (pma.containsMouse ? Theme.c.surface2 : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.fast } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.px(14)
                            anchors.rightMargin: Theme.px(14)
                            spacing: Theme.px(10)
                            Icon {
                                text: chip.modelData.icon
                                size: Theme.z.iconM
                                color: Theme.c.accent
                            }
                            Label {
                                Layout.fillWidth: true
                                text: chip.modelData.label
                                font.pixelSize: Theme.f.text
                                color: chip.on ? Theme.c.accent : Theme.c.on
                                elide: Text.ElideRight
                            }
                            Label {
                                visible: chip.modelData.count >= 0
                                text: String(chip.modelData.count)
                                font.pixelSize: Theme.f.note
                                color: chip.on ? Theme.c.accent : Theme.c.onFaint
                            }
                        }
                        MouseArea {
                            id: pma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Music.go(chip.modelData.id)
                        }
                    }
                }

                Item { Layout.fillWidth: true; Layout.fillHeight: true }
            }
        }

        // ── The page, on the glass ───────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            MusicPlaying {
                anchors.fill: parent
                visible: Music.page === "playing"
            }

            ColumnLayout {
                visible: Music.page !== "playing"
                anchors.fill: parent
                anchors.topMargin: Theme.px(20)
                anchors.bottomMargin: Theme.px(10)
                spacing: Theme.px(12)

                RowLayout {
                    visible: Music.page !== "item"
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.z.pageSide
                    Layout.rightMargin: Theme.px(18)
                    spacing: Theme.px(12)
                    Label {
                        Layout.fillWidth: true
                        text: sheet.pageTitle
                        elide: Text.ElideRight
                        font.family: Theme.f.sans
                        font.pixelSize: Theme.f.title
                        font.weight: Font.DemiBold
                    }
                    Item { width: Theme.px(28); height: Theme.px(28) }
                }

                // The sources: everything, or one of them.
                Row {
                    visible: sheet.chips
                    Layout.leftMargin: Theme.z.pageSide
                    Layout.topMargin: -Theme.px(4)
                    spacing: Theme.px(8)
                    Repeater {
                        model: sheet.chipList
                        Rectangle {
                            id: src
                            required property var modelData
                            readonly property bool on: Music.filter === src.modelData.id
                            implicitWidth: srcText.implicitWidth + Theme.px(26)
                            implicitHeight: Theme.px(30)
                            radius: height / 2
                            color: src.on ? Theme.c.wash : (sma.containsMouse ? Theme.c.surface3 : Theme.c.surface2)
                            Behavior on color { ColorAnimation { duration: Theme.fast } }
                            Label {
                                id: srcText
                                anchors.centerIn: parent
                                text: src.modelData.label
                                font.pixelSize: Theme.f.note
                                color: src.on ? Theme.c.accent : (sma.containsMouse ? Theme.c.on : Theme.c.onDim)
                            }
                            MouseArea {
                                id: sma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Music.setFilter(src.modelData.id)
                            }
                        }
                    }
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // A row's lit ground reaches past its text, so every text
                    // of the page starts on the title's own line.
                    Layout.leftMargin: Theme.z.pageSide - Theme.z.bleed
                    Layout.rightMargin: Theme.px(12)
                    clip: true
                    spacing: Theme.px(2)
                    boundsBehavior: Flickable.StopAtBounds
                    cacheBuffer: Theme.px(600)
                    model: sheet.flat
                    currentIndex: sheet.current
                    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                    delegate: Loader {
                        id: entry
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        sourceComponent: ({ head: headC, shelf: shelfC, grid: gridC, row: rowC, notice: noticeC,
                                            folder: folderC, itemhead: itemHeadC, task: taskC, buying: buyingC,
                                            dlfolder: dlFolderC })[entry.modelData.t] ?? null
                        Component {
                            id: headC
                            Item {
                                implicitHeight: entry.index === 0 ? Theme.px(40) : Theme.px(48)
                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Theme.px(8)
                                    spacing: Theme.px(10)
                                    Label { id: headTitle; text: entry.modelData.title; font.pixelSize: Theme.f.head; font.weight: Font.DemiBold }
                                    Label {
                                        visible: text !== ""
                                        anchors.baseline: headTitle.baseline
                                        text: entry.modelData.note ?? ""
                                        font.pixelSize: Theme.f.note
                                        color: Theme.c.onDim
                                    }
                                }
                            }
                        }
                        Component {
                            id: shelfC
                            ListView {
                                implicitHeight: sheet.tile + Theme.px(58)
                                orientation: ListView.Horizontal
                                spacing: sheet.tileGap
                                leftMargin: Theme.z.bleed
                                rightMargin: Theme.z.bleed
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: entry.modelData.items
                                delegate: MusicTile {
                                    required property var modelData
                                    required property int index
                                    item: modelData
                                    size: sheet.tile
                                    onActivated: sheet.tap(modelData, entry.modelData.items, index)
                                }
                            }
                        }
                        Component {
                            id: gridC
                            Item {
                                implicitHeight: sheet.tile + Theme.px(64)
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
                                current: entry.index === sheet.current
                                isNow: sheet.isNow(entry.modelData.item, entry.modelData.queue, entry.modelData.i)
                                canAdd: !entry.modelData.queue
                                canDownload: !entry.modelData.queue && entry.modelData.item.src === "archive"
                                    && Music.page === "item" && Music.item?.telechargeable === true
                                onActivated: sheet.activate(entry.modelData)
                                onAdded: Music.addToQueue(entry.modelData.item)
                                onDownloaded: MusicArchive.download(entry.modelData.item.concert, [entry.modelData.item.nom])
                            }
                        }
                        Component {
                            id: noticeC
                            Rectangle {
                                implicitHeight: Math.max(Theme.px(52), nrow.implicitHeight + Theme.px(20))
                                // Reached by the arrow keys when it has a button: Enter presses it.
                                radius: Theme.r.row
                                color: entry.index === sheet.current ? Theme.c.surface2 : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.fast } }
                                RowLayout {
                                    id: nrow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.rightMargin: Theme.z.bleed
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Theme.px(14)
                                    Label {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: entry.modelData.text
                                        color: Theme.c.onDim
                                        font.pixelSize: Theme.f.text
                                    }
                                    PillButton {
                                        visible: entry.modelData.actionText !== ""
                                        text: entry.modelData.actionText
                                        onActivated: sheet.act(entry.modelData.action)
                                    }
                                }
                            }
                        }
                        Component {
                            id: folderC
                            Item {
                                implicitHeight: Theme.px(52)
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.rightMargin: Theme.z.bleed
                                    spacing: Theme.px(12)
                                    Icon { text: "folder"; size: Theme.z.iconL; color: Theme.c.onDim }
                                    Label {
                                        visible: !sheet.folderEdit
                                        Layout.fillWidth: true
                                        elide: Text.ElideMiddle
                                        text: entry.modelData.text
                                        color: Theme.c.onDim
                                        font.pixelSize: Theme.f.text
                                    }
                                    Field {
                                        id: pathField
                                        visible: sheet.folderEdit
                                        Layout.fillWidth: true
                                        implicitHeight: Theme.px(34)
                                        radius: height / 2
                                        border.width: 0
                                        placeholder: "~/Music"
                                        text: MusicFiles.folder
                                        passEscape: false
                                        onSubmitted: { MusicFiles.setFolder(pathField.text); sheet.folderEdit = false; }
                                        onEscaped: sheet.folderEdit = false
                                        onVisibleChanged: if (visible) takeFocus()
                                    }
                                    PillButton {
                                        text: sheet.folderEdit ? Tr.t("Keep") : Tr.t("Change folder")
                                        onActivated: {
                                            if (sheet.folderEdit) MusicFiles.setFolder(pathField.text);
                                            sheet.folderEdit = !sheet.folderEdit;
                                        }
                                    }
                                }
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
                                implicitHeight: Theme.px(74)
                                radius: Theme.r.row
                                color: tma.containsMouse ? Theme.c.surface2 : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.fast } }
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
                                        Layout.preferredWidth: Theme.px(46)
                                        Layout.preferredHeight: Theme.px(46)
                                        radius: Theme.r.tiny
                                        source: tk.t.art ?? ""
                                        kind: "album"
                                        load: 128
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.px(3)
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: tk.t.titre ?? ""
                                            font.pixelSize: Theme.f.text
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: sheet.taskLine(tk.t)
                                            font.pixelSize: Theme.f.note
                                            color: Theme.c.onDim
                                        }
                                        Rectangle {
                                            visible: tk.t.etat !== "fini" && tk.t.etat !== "annule" && tk.size > 0
                                            Layout.fillWidth: true
                                            Layout.topMargin: Theme.px(4)
                                            implicitHeight: Theme.px(3)
                                            radius: height / 2
                                            color: Theme.c.surface3
                                            Rectangle {
                                                height: parent.height
                                                radius: height / 2
                                                width: tk.size > 0 ? parent.width * Math.min(1, tk.got / tk.size) : 0
                                                color: Theme.c.accent
                                                Behavior on width { NumberAnimation { duration: 400 } }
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
                                        size: Theme.px(28)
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
                                implicitHeight: Theme.px(68)
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.rightMargin: Theme.z.bleed
                                    spacing: Theme.px(12)
                                    MusicCover {
                                        Layout.preferredWidth: Theme.px(46)
                                        Layout.preferredHeight: Theme.px(46)
                                        radius: Theme.r.tiny
                                        source: ""
                                        kind: "album"
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.px(3)
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: [bc.b.album ?? "", bc.b.artiste ?? ""].filter(x => x !== "").join(", ")
                                            font.pixelSize: Theme.f.text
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
                                            font.pixelSize: Theme.f.note
                                            color: Theme.c.onDim
                                        }
                                    }
                                    CircleButton {
                                        icon: "close"
                                        size: Theme.px(28)
                                        onActivated: MusicArchive.stopBuying()
                                    }
                                }
                            }
                        }
                        Component {
                            id: dlFolderC
                            // Where downloads go, and the room left there.
                            Item {
                                implicitHeight: Theme.px(52)
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.rightMargin: Theme.z.bleed
                                    spacing: Theme.px(12)
                                    Icon { text: "folder"; size: Theme.z.iconL; color: Theme.c.onDim }
                                    Label {
                                        visible: !sheet.dlFolderEdit
                                        Layout.fillWidth: true
                                        elide: Text.ElideMiddle
                                        text: MusicArchive.folder === "" ? "" : MusicArchive.folder + (MusicArchive.free > 0 ? ", " + sheet.bytes(MusicArchive.free) + Tr.t(" free") : "")
                                        color: Theme.c.onDim
                                        font.pixelSize: Theme.f.text
                                    }
                                    Field {
                                        id: dlField
                                        visible: sheet.dlFolderEdit
                                        Layout.fillWidth: true
                                        implicitHeight: Theme.px(34)
                                        radius: height / 2
                                        border.width: 0
                                        placeholder: "~/Music/Sillage"
                                        text: MusicArchive.folder
                                        passEscape: false
                                        onSubmitted: { MusicArchive.setFolder(dlField.text); sheet.dlFolderEdit = false; }
                                        onEscaped: sheet.dlFolderEdit = false
                                        onVisibleChanged: if (visible) takeFocus()
                                    }
                                    PillButton {
                                        text: sheet.dlFolderEdit ? Tr.t("Keep") : Tr.t("Change folder")
                                        onActivated: {
                                            if (sheet.dlFolderEdit) MusicArchive.setFolder(dlField.text);
                                            sheet.dlFolderEdit = !sheet.dlFolderEdit;
                                        }
                                    }
                                }
                            }
                        }
                        Component {
                            id: itemHeadC
                            // An album, a playlist, an artist: its cover, its
                            // names, where it comes from and in what format.
                            Item {
                                id: ih
                                readonly property var it: Music.item
                                implicitHeight: Theme.px(184) + Theme.px(24)
                                RowLayout {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: Theme.z.bleed
                                    anchors.rightMargin: Theme.px(80)
                                    anchors.top: parent.top
                                    spacing: Theme.px(24)
                                    MusicCover {
                                        Layout.preferredWidth: Theme.px(184)
                                        Layout.preferredHeight: Theme.px(184)
                                        source: ih.it?.art ?? ""
                                        kind: ih.it?.kind ?? "album"
                                        load: 400
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.px(2)
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: (Music.item?.title ?? "") !== "" ? Music.item.title : Music.item?.kind === "artist" ? Tr.t("Unknown artist") : ""
                                            font.family: Theme.f.sans
                                            font.pixelSize: Theme.f.title
                                            font.weight: Font.DemiBold
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            visible: text !== ""
                                            text: {
                                                const i = Music.item;
                                                if (!i) return "";
                                                return [i.sub ?? "", ((i.y ?? 0) > 0 || (typeof i.y === "string" && i.y !== "")) && String(i.title ?? "").indexOf(String(i.y)) < 0 ? String(i.y) : "",
                                                        (i.lieu ?? "") !== "" && String(i.title ?? "").indexOf(i.lieu) < 0 ? i.lieu : ""].filter(x => x !== "").join(", ");
                                            }
                                            font.pixelSize: Theme.f.text
                                            color: Theme.c.onDim
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: {
                                                const i = Music.item;
                                                if (!i) return "";
                                                const from = i.src === "files" ? Tr.t("From your files") : Music.sourceName(i.src);
                                                const q = i.src === "files" ? Music.qualityText(i.q)
                                                    : i.src === "apple" ? Music.qualityText(MusicApple.quality)
                                                    : i.src === "archive" ? Music.qualityText(Music.itemTracks[0]?.q) : "";
                                                const n = Music.itemTracks.length;
                                                return [from, q, n > 0 ? n + Tr.t(n > 1 ? " titles" : " title") : ""].filter(x => x !== "").join(", ");
                                            }
                                            font.pixelSize: Theme.f.note
                                            color: Theme.c.onDim
                                        }
                                        // a live recording: under what terms, and from what tape
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            visible: text !== ""
                                            text: {
                                                const i = Music.item;
                                                if (!i || i.src !== "archive") return "";
                                                const lic = Music.licenceText(i.licence ?? "");
                                                return [lic !== "" ? Tr.t("Licence: ") + lic : "", (i.source ?? "") !== "" ? Tr.t("Source: ") + i.source : ""]
                                                    .filter(x => x !== "").join(". ");
                                            }
                                            font.pixelSize: Theme.f.note
                                            color: Theme.c.onFaint
                                        }
                                        RowLayout {
                                            Layout.topMargin: Theme.px(16)
                                            spacing: Theme.px(10)
                                            CircleButton {
                                                icon: "play"; filled: true; size: Theme.px(40)
                                                onActivated: Music.itemTracks.length > 0 ? Music.playItem(Music.itemTracks[0], Music.itemTracks, 0, false) : Music.playWhole(Music.item, false)
                                            }
                                            PillButton {
                                                visible: Music.item?.kind !== "artist" || Music.itemTracks.length > 1
                                                text: Tr.t("Shuffle")
                                                onActivated: Music.playWhole(Music.item, true)
                                            }
                                            PillButton {
                                                visible: Music.itemTracks.length > 0
                                                text: Tr.t("Add to queue")
                                                onActivated: Music.addToQueue(Music.item)
                                            }
                                            // a live recording its band lets go: the whole concert, kept
                                            PillButton {
                                                readonly property var task: MusicArchive.tasks.find(t => t.id === Music.item?.id) ?? null
                                                visible: Music.item?.src === "archive" && Music.item?.telechargeable === true && Music.itemTracks.length > 0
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
                                                visible: !sheet.shops && Music.item?.kind === "album" && Music.item?.src === "apple"
                                                text: Tr.t("Buy a copy")
                                                onActivated: sheet.shops = true
                                            }
                                            Repeater {
                                                model: sheet.shops && Music.item?.kind === "album" ? [{ id: "qobuz", label: "Qobuz" }, { id: "bandcamp", label: "Bandcamp" }] : []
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
                }
            }

            CircleButton {
                visible: Music.page === "item"
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: Theme.px(18 + 28 + 10)
                anchors.topMargin: Theme.px(20)
                icon: "back"
                size: Theme.px(28)
                onActivated: Music.leave()
            }
            CircleButton {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: Theme.px(18)
                anchors.topMargin: Theme.px(20)
                icon: "close"
                size: Theme.px(28)
                onActivated: Music.hide()
            }
        }
    }

    PlayerBar {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
    }
}
