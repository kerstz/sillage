#!/usr/bin/env python3
"""Sillage live archive: free concert recordings from archive.org (etree collection), downloads, and shop links.

https only, archive.org hosts only. Usage: archive.py chercher <text> | concert <id> | telecharger <id> [<name>...] |
taches | annuler <n> | reprendre <n> | oublier <n> | populaires | dossier [<path>] | achat <qobuz|bandcamp> <artist> <album>
"""

import ctypes
import filecmp
import importlib.util
import hashlib
import json
import os
import re
import select
import shutil
import stat
import struct
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

ICI = Path(__file__).resolve().parent
MUSIQUE = ICI / "library.py"
DONNEES = Path(os.environ.get("SILLAGE_DONNEES") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "sillage")
REGLAGES = DONNEES / "reglages.json"
TACHES = DONNEES / "archive"
DEFAUT = str(Path.home() / "Music" / "Sillage")
LIBRE_MINI = 10 << 30
UA = "Sillage/0.1 (+https://github.com/kerstz/sillage)"
ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$")
CTRL = re.compile("[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2066-\u2069]")
AUDIO = {".flac", ".mp3", ".ogg", ".oga", ".m4a", ".opus", ".wav", ".aif", ".aiff"}
IMAGES = {".jpg", ".jpeg", ".png", ".gif"}
ECOUTE = ("Flac", "24bit Flac", "VBR MP3", "Ogg Vorbis", "MP3")
MAX_FICHE = 8 << 20
MAX_FICHIER = 4 << 30
ZIP_MAX_MEMBRES, ZIP_MAX_TOTAL, ZIP_MAX_RATIO = 500, 8 << 30, 200


def sortir(o, code=0):
    print(json.dumps(o, ensure_ascii=False, separators=(",", ":")))
    sys.exit(code)


def echec(m):
    sortir({"ok": False, "erreur": m}, 1)


def propre(s, n=300):
    return CTRL.sub("", unicodedata.normalize("NFC", str(s or ""))).strip()[:n]


def nom_sain(s, n=120):
    s = propre(s, 400).replace("/", "-").replace("\\", "-")
    s = re.sub(r"[<>:\"|?*]", "", s).strip(" .")
    return s[:n].strip(" .") or "sans titre"


def pli(s):
    return "".join(c for c in unicodedata.normalize("NFKD", s or "") if not unicodedata.combining(c)).casefold()


def dossier_prive(p, serrer=True):
    p = Path(p)
    if p.parent != p and not p.parent.exists():
        dossier_prive(p.parent, serrer)
    os.makedirs(p, mode=0o700, exist_ok=True)
    st = os.lstat(p)
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
        echec("unsafe folder")
    if serrer and st.st_mode & 0o077:
        os.chmod(p, 0o700)


def ecrire(chemin, texte):
    dossier_prive(chemin.parent)
    tmp = chemin.with_name(chemin.name + ".tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(texte)
    os.replace(tmp, chemin)


def lire_json(chemin, defaut):
    try:
        fd = os.open(chemin, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as f:
            return json.loads(f.read(4 << 20))
    except (OSError, ValueError):
        return defaut


def hote_permis(url):
    u = urllib.parse.urlsplit(url)
    h = (u.hostname or "").lower()
    return u.scheme == "https" and (h == "archive.org" or h.endswith(".archive.org"))


class Redirection(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not hote_permis(newurl):
            raise urllib.error.URLError("redirect refused")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


OUVREUR = urllib.request.build_opener(Redirection(), urllib.request.HTTPSHandler())


def ouvre(url, entetes=None, delai=30):
    if not hote_permis(url):
        raise urllib.error.URLError("host refused")
    q = urllib.request.Request(url, headers={"User-Agent": UA, **(entetes or {})})  # noqa: S310
    r = OUVREUR.open(q, timeout=delai)
    if not hote_permis(r.geturl()):
        r.close()
        raise urllib.error.URLError("host refused")
    return r


def json_de(url):
    with ouvre(url) as r:
        d = json.loads(r.read(MAX_FICHE))
    if not isinstance(d, dict):
        raise ValueError("bad response")
    return d


def objet(v):
    return v if isinstance(v, dict) else {}


def liste(v):
    return v if isinstance(v, list) else []


def entier(v):
    try:
        return int(float(v or 0))
    except (ValueError, TypeError, OverflowError):
        return 0


def annee(d):
    m = re.match(r"^(\d{4})", str(d or ""))
    return int(m.group(1)) if m else 0


def requete(texte):
    t = propre(texte, 200)
    t = re.sub(r"[\"():\[\]{}^~*?\\/!+&|-]", " ", t)
    t = re.sub(r"\b(AND|OR|NOT|TO)\b", lambda m: m.group(1).lower(), t)
    t = re.sub(r"\s+", " ", t).strip()
    return "collection:etree AND mediatype:etree AND (%s)" % t if t else ""


def titre_court(titre, artiste):
    t, a = propre(titre, 200), propre(artiste, 120)
    if a and t.casefold().startswith(a.casefold() + " live"):
        t = t[len(a) :].strip() or t
    m = re.match(r"^Live at (.+?) on (\d{4}-\d{2}-\d{2})$", t)
    return "%s, %s" % (m.group(2), m.group(1)) if m else t


def vignette(ident, formats):
    return "https://archive.org/services/img/" + ident if "JPEG" in (formats or []) else ""


def chercher(texte, populaires=False):
    q = "collection:etree AND mediatype:etree AND format:Flac AND NOT collection:stream_only" if populaires else requete(texte)
    if not q:
        sortir({"ok": True, "items": []})
    champs = ["identifier", "title", "creator", "date", "venue", "downloads", "format"]
    params = [("q", q), *(("fl[]", c) for c in champs), ("sort[]", "downloads desc"), ("rows", "40"), ("output", "json")]
    d = json_de("https://archive.org/advancedsearch.php?" + urllib.parse.urlencode(params))
    out = []
    for x in liste(objet(d.get("response")).get("docs")):
        x = objet(x)
        i = str(x.get("identifier") or "")
        if not ID.match(i):
            continue
        cr = x.get("creator")
        cr = cr[0] if isinstance(cr, list) and cr else cr
        out.append(
            {
                "src": "archive",
                "kind": "album",
                "id": i,
                "title": titre_court(x.get("title"), cr),
                "sub": propre(cr, 120),
                "y": annee(x.get("date")),
                "lieu": propre(x.get("venue"), 120),
                "art": vignette(i, x.get("format")),
            }
        )
    sortir({"ok": True, "items": out})


def duree(v):
    v = str(v or "")
    try:
        if ":" in v:
            t = 0.0
            for p in v.split(":"):
                t = t * 60 + float(p)
            return t
        return float(v)
    except ValueError:
        return 0.0


def fiche(ident):
    if not ID.match(ident):
        echec("bad id")
    d = json_de("https://archive.org/metadata/" + ident)
    md = objet(d.get("metadata"))
    if not md:
        echec("not found")
    cr = md.get("creator")
    cr = cr[0] if isinstance(cr, list) and cr else cr
    entete = {
        "src": "archive",
        "kind": "album",
        "id": ident,
        "title": titre_court(md.get("title"), cr),
        "sub": propre(cr, 120),
        "y": annee(md.get("date")),
        "lieu": propre(md.get("venue"), 120),
        "art": vignette(ident, [str(f.get("format")) for f in liste(d.get("files")) if isinstance(f, dict)]),
        "licence": propre(md.get("licenseurl"), 300),
        "source": propre(md.get("source"), 300),
        "page": "https://archive.org/details/" + ident,
    }
    coll = md.get("collection")
    coll = coll if isinstance(coll, list) else [coll]
    entete["telechargeable"] = "stream_only" not in coll and str(md.get("access-restricted-item")).lower() != "true"
    fichiers = [f for f in liste(d.get("files")) if isinstance(f, dict)]
    par_format = {}
    for f in fichiers:
        par_format.setdefault(str(f.get("format") or ""), []).append(f)
    choix = next((par_format[k] for k in ECOUTE if par_format.get(k)), [])
    titres = []
    for n, f in enumerate(sorted(choix, key=lambda f: str(f.get("name"))), 1):
        nom = str(f.get("name") or "")
        if not nom or ".." in nom.split("/") or nom.startswith("/") or CTRL.search(nom) or len(nom) > 300:
            continue
        if os.path.splitext(nom)[1].lower() not in AUDIO:
            continue
        fmt = str(f.get("format") or "")
        q = {"f": "FLAC", "b": 24} if fmt == "24bit Flac" else {"f": "FLAC"} if fmt == "Flac" else {"f": "MP3" if "MP3" in fmt else "Vorbis", "k": entier(f.get("bitrate"))}
        taille = entier(f.get("size"))
        titres.append(
            {
                "src": "archive",
                "kind": "song",
                "id": ident + "/" + nom,
                "nom": nom,
                "concert": ident,
                "title": propre(f.get("title") or os.path.splitext(os.path.basename(nom))[0], 200),
                "sub": entete["sub"],
                "album": entete["title"],
                "n": n,
                "dur": round(duree(f.get("length")), 1),
                "q": q,
                "taille": taille,
                "sha1": str(f.get("sha1") or "")[:40],
                "p": "https://archive.org/download/%s/%s" % (ident, urllib.parse.quote(nom)),
                "art": entete["art"],
            }
        )
    return entete, titres


def concert(ident):
    entete, titres = fiche(ident)
    sortir({"ok": True, "entete": entete, "items": titres})


def destination():
    r = lire_json(REGLAGES, {})
    t = r.get("telechargements") if isinstance(r, dict) else None
    return t if isinstance(t, str) and t.startswith("/") else DEFAUT


def libre(chemin):
    p = Path(chemin)
    while not p.exists() and p != p.parent:
        p = p.parent
    return shutil.disk_usage(p).free


def prepare_destination():
    d = destination()
    if libre(d) < LIBRE_MINI:
        echec("space")
    dossier_prive(d, serrer=False)
    return d


def dossier_permis(c):
    parts = [x for x in c.split("/") if x]
    if len(parts) < 2 or c == str(Path.home()):
        return False
    return parts[0] not in ("proc", "sys", "dev", "etc", "usr", "boot", "bin", "sbin", "lib", "lib64", "var", "opt", "root", "tmp")


def dossier(chemin=None):
    if chemin is not None:
        c = os.path.expanduser(propre(chemin, 1000))
        if not c.startswith("/") or ".." in c.split("/") or not dossier_permis(os.path.realpath(c)):
            echec("not a folder")
        r = lire_json(REGLAGES, {})
        r = r if isinstance(r, dict) else {}
        r["telechargements"] = os.path.realpath(c)
        ecrire(REGLAGES, json.dumps(r))
    d = destination()
    sortir({"ok": True, "dossier": d, "existe": os.path.isdir(d), "libre": libre(d), "assez": libre(d) >= LIBRE_MINI})


def evenement(genre, titre, artiste):
    try:
        ecrire(TACHES / "evenement.json", json.dumps({"genre": genre, "titre": propre(titre, 200), "artiste": propre(artiste, 120), "t": time.time()}, ensure_ascii=False))
    except OSError:
        pass


def tache_chemin(n):
    return TACHES / ("%d.json" % n)


def taches_lues():
    out = []
    try:
        noms = os.listdir(TACHES)
    except OSError:
        return out
    for nom in noms:
        if re.fullmatch(r"\d{1,9}\.json", nom):
            d = lire_json(TACHES / nom, None)
            if isinstance(d, dict):
                if d.get("etat") == "en_cours" and not vivant(d.get("pid"), d.get("n")):
                    d["etat"] = "interrompu"
                out.append(d)
    return sorted(out, key=lambda d: d.get("n", 0))


def vivant(pid, n):
    try:
        with open("/proc/%d/cmdline" % int(pid), "rb") as f:
            c = f.read().split(b"\0")
        return str(ICI / "archive.py").encode() in c and b"_travail" in c and str(n).encode() in c
    except (OSError, ValueError, TypeError):
        return False


def telecharger(ident, noms):
    entete, titres = fiche(ident)
    if not entete["telechargeable"]:
        echec("stream only")
    if noms:
        voulus = set(noms)
        titres = [t for t in titres if t["nom"] in voulus]
    if not titres:
        echec("no files to download")
    d = prepare_destination()
    dossier_prive(TACHES)
    n = int(time.time() * 1000) % 1_000_000_000
    rep = os.path.join(d, nom_sain(entete["sub"] or "Live archive"), nom_sain(entete["title"] or ident))
    t = {
        "n": n,
        "id": ident,
        "titre": entete["title"],
        "artiste": entete["sub"],
        "art": entete["art"],
        "dossier": rep,
        "etat": "en_cours",
        "fichiers": [{"nom": x["nom"], "title": x["title"], "taille": x["taille"], "sha1": x["sha1"], "fait": 0, "etat": "attente"} for x in titres],
    }
    ecrire(tache_chemin(n), json.dumps(t, ensure_ascii=False))
    evenement("debut", t["titre"], t["artiste"])
    lance(n)
    sortir({"ok": True, "n": n})


def lance(n):
    p = subprocess.Popen(
        [sys.executable, "-I", str(ICI / "archive.py"), "_travail", str(n)],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        cwd="/",
    )
    return p.pid


def travail(n):
    os.umask(0o077)
    chemin = tache_chemin(n)
    t = lire_json(chemin, None)
    if not isinstance(t, dict):
        return
    t["pid"], t["etat"], t["erreur"] = os.getpid(), "en_cours", ""
    ecrire(chemin, json.dumps(t, ensure_ascii=False))
    annule = TACHES / ("%d.annule" % n)
    rep = t["dossier"]
    try:
        os.makedirs(rep, mode=0o700, exist_ok=True)
        for f in t["fichiers"]:
            if f["etat"] == "fini":
                continue
            if annule.exists():
                break
            if libre(rep) < LIBRE_MINI // 10:
                raise OSError("space")
            f["etat"] = "en_cours"
            un_fichier(t, f, rep, chemin, annule)
        t["etat"] = "annule" if annule.exists() else ("fini" if all(f["etat"] == "fini" for f in t["fichiers"]) else "erreur")
        if t["etat"] == "fini" and t.get("art"):
            pochette(t["id"], rep)
    except (OSError, urllib.error.URLError, ValueError) as e:
        t["etat"], t["erreur"] = "erreur", propre(str(e), 160)
    if t["etat"] == "annule":
        for f in t["fichiers"]:
            if f["etat"] != "fini":
                try:
                    os.unlink(os.path.join(rep, nom_local(f["nom"])) + ".part")
                except OSError:
                    pass
                f["etat"], f["fait"] = "attente", 0
        try:
            annule.unlink()
        except OSError:
            pass
    t["pid"] = 0
    ecrire(chemin, json.dumps(t, ensure_ascii=False))
    if any(f["etat"] == "fini" for f in t["fichiers"]):
        subprocess.run([sys.executable, "-I", str(MUSIQUE), "indexer"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600, check=False)
    if t["etat"] in ("fini", "erreur"):
        evenement(t["etat"], t.get("titre", ""), t.get("artiste", ""))


def nom_local(nom):
    return nom_sain(nom.replace("/", " - "), 200)


def un_fichier(t, f, rep, chemin, annule):
    nom = nom_local(f["nom"])
    if os.path.splitext(nom)[1].lower() not in AUDIO | IMAGES:
        f["etat"] = "refuse"
        return
    final = os.path.join(rep, nom)
    part = final + ".part"
    deja = os.lstat(part).st_size if os.path.lexists(part) and stat.S_ISREG(os.lstat(part).st_mode) else 0
    url = "https://archive.org/download/%s/%s" % (t["id"], urllib.parse.quote(f["nom"]))
    h = hashlib.sha1(usedforsecurity=False)
    with ouvre(url, {"Range": "bytes=%d-" % deja} if deja else None, delai=60) as r:
        if deja and r.status != 206:
            deja = 0
        if deja:
            with open(part, "rb") as g:
                for bloc in iter(lambda: g.read(1 << 20), b""):
                    h.update(bloc)
        fd = os.open(part, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW | (os.O_APPEND if deja else os.O_TRUNC), 0o600)
        with os.fdopen(fd, "ab" if deja else "wb") as g:
            fait, vu = deja, 0.0
            while True:
                bloc = r.read(1 << 18)
                if not bloc:
                    break
                fait += len(bloc)
                if fait > MAX_FICHIER or (f["taille"] and fait > f["taille"] + (1 << 20)):
                    raise ValueError("too big")
                g.write(bloc)
                h.update(bloc)
                if time.monotonic() - vu > 0.5:
                    vu = time.monotonic()
                    f["fait"] = fait
                    ecrire(chemin, json.dumps(t, ensure_ascii=False))
                    if annule.exists():
                        return
    f["fait"] = fait
    if f["sha1"] and h.hexdigest() != f["sha1"].lower():
        os.unlink(part)
        f["etat"], f["fait"] = "erreur", 0
        raise ValueError("sha1 mismatch: " + nom)
    if os.path.lexists(final) and not stat.S_ISREG(os.lstat(final).st_mode):
        raise OSError("unsafe target")
    os.replace(part, final)
    f["etat"] = "fini"
    ecrire(chemin, json.dumps(t, ensure_ascii=False))


def pochette(ident, rep):
    if any(os.path.lexists(os.path.join(rep, "cover" + e)) for e in (".jpg", ".png")):
        return
    try:
        with ouvre("https://archive.org/services/img/" + ident) as r:
            octets = r.read(5 << 20)
    except (OSError, urllib.error.URLError, ValueError):
        return
    ext = ".jpg" if octets[:3] == b"\xff\xd8\xff" else ".png" if octets[:8] == b"\x89PNG\r\n\x1a\n" else ""
    if ext:
        cible = os.path.join(rep, "cover" + ext)
        fd = os.open(cible + ".part", os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(octets)
        os.replace(cible + ".part", cible)


def annuler(n):
    t = lire_json(tache_chemin(n), None)
    if not isinstance(t, dict):
        echec("no task")
    dossier_prive(TACHES)
    with open(TACHES / ("%d.annule" % n), "w", opener=lambda p, fl: os.open(p, fl | os.O_NOFOLLOW, 0o600)):
        pass
    if not vivant(t.get("pid"), n):
        travail_annule = dict(t, etat="annule")
        ecrire(tache_chemin(n), json.dumps(travail_annule, ensure_ascii=False))
        (TACHES / ("%d.annule" % n)).unlink()
    sortir({"ok": True})


def reprendre(n):
    t = lire_json(tache_chemin(n), None)
    if not isinstance(t, dict):
        echec("no task")
    if vivant(t.get("pid"), n):
        sortir({"ok": True})
    prepare_destination()
    lance(n)
    sortir({"ok": True})


def oublier(n):
    t = lire_json(tache_chemin(n), None)
    if isinstance(t, dict) and vivant(t.get("pid"), n):
        echec("running")
    try:
        tache_chemin(n).unlink()
    except OSError:
        pass
    sortir({"ok": True})


BOUTIQUES = {"qobuz": "https://www.qobuz.com/%s/search?q=%s", "bandcamp": "https://bandcamp.com/search?item_type=a&q=%s"}
QOBUZ = {
    "fr": "fr-fr",
    "be": "be-fr",
    "ch": "ch-fr",
    "lu": "lu-fr",
    "de": "de-de",
    "at": "at-de",
    "it": "it-it",
    "es": "es-es",
    "nl": "nl-nl",
    "gb": "gb-en",
    "ie": "ie-en",
    "us": "us-en",
    "au": "au-en",
    "nz": "nz-en",
    "ca": "ca-en",
    "se": "se-en",
    "dk": "dk-en",
    "no": "no-en",
    "fi": "fi-en",
    "pt": "pt-en",
}
OUTREMER = {"gp", "mq", "gf", "re", "yt", "pm", "bl", "mf", "nc", "pf", "wf", "tf"}


def pays(env=None, localtime="/etc/localtime", table="/usr/share/zoneinfo/zone.tab"):
    env = os.environ if env is None else env
    zone = env.get("TZ", "").lstrip(":")
    if not zone:
        cible = os.path.realpath(localtime)
        zone = cible.split("/zoneinfo/", 1)[1] if "/zoneinfo/" in cible else ""
    zone = zone.removeprefix("posix/").removeprefix("right/")
    if zone:
        try:
            with open(table, encoding="utf-8") as f:
                for ligne in f:
                    c = ligne.rstrip("\n").split("\t")
                    if not ligne.startswith("#") and len(c) >= 3 and c[2] == zone and re.fullmatch(r"[A-Z]{2}", c[0]):
                        return "fr" if c[0].lower() in OUTREMER else c[0].lower()
        except OSError:
            pass
    for v in ("LC_ALL", "LC_MESSAGES", "LANG"):
        m = re.match(r"^[a-z]{2,3}_([A-Z]{2})\b", env.get(v, ""))
        if m:
            return m.group(1).lower()
    return "us"


def adresse_boutique(boutique, artiste, album):
    q = urllib.parse.quote(" ".join(x for x in (artiste, album) if x))
    if boutique == "qobuz":
        return BOUTIQUES["qobuz"] % (QOBUZ.get(pays(), "us-en"), q)
    return BOUTIQUES["bandcamp"] % q


IN_CLOSE_WRITE, IN_MOVED_TO, IN_CLOEXEC, IN_NONBLOCK = 0x8, 0x80, 0o2000000, 0o4000


def dossier_navigateur():
    try:
        with open(Path.home() / ".config/user-dirs.dirs", encoding="utf-8") as f:
            for ligne in f:
                m = re.match(r'^XDG_DOWNLOAD_DIR="(.{1,900})"\s*$', ligne)
                if m:
                    return m.group(1).replace("$HOME", str(Path.home()), 1)
    except OSError:
        pass
    for c in (Path.home() / "Téléchargements", Path.home() / "Downloads"):
        if c.is_dir():
            return str(c)
    return str(Path.home() / "Downloads")


def achat(boutique, artiste, album):
    if boutique not in BOUTIQUES:
        echec("bad shop")
    artiste, album = propre(artiste, 200), propre(album, 200)
    if not album:
        echec("no album")
    url = adresse_boutique(boutique, artiste, album)
    subprocess.Popen(["xdg-open", url], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True, cwd="/")
    if importlib.util.find_spec("mutagen") is None:
        # Without tags an arriving file cannot be recognised.
        evenement("sans-tags", album, artiste)
        sortir({"ok": True, "url": url, "guet": 0})
    dossier_prive(TACHES)
    d = lire_json(TACHES / "achat.json", None)
    if isinstance(d, dict):
        try:
            with open("/proc/%d/cmdline" % int(d.get("pid") or 0), "rb") as f:
                if b"_guet" in f.read().split(b"\0"):
                    os.kill(int(d["pid"]), 15)
        except (OSError, ValueError, TypeError):
            pass
    evenement("attente", album, artiste)
    p = subprocess.Popen(
        [sys.executable, "-I", str(ICI / "archive.py"), "_guet", artiste, album, "7200"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        cwd="/",
    )
    sortir({"ok": True, "url": url, "guet": p.pid})


def etiquettes(chemin):
    try:
        import mutagen

        a = mutagen.File(chemin, easy=True)
    except Exception:
        return None
    if a is None or not a.tags:
        return None
    g = lambda k: str((a.tags.get(k) or [""])[0])
    return {"artiste": g("albumartist") or g("artist"), "album": g("album"), "titre": g("title")}


def proche(a, b, seuil):
    """Equal, or one inside the other when both are long enough to mean something."""
    return a == b or (min(len(a), len(b)) >= seuil and (a in b or b in a))


def correspond(tags, artiste, album):
    if not tags:
        return False
    a, b = pli(re.sub(r"\W+", " ", album)).strip(), pli(re.sub(r"\W+", " ", tags["album"])).strip()
    if not a or not b or not proche(a, b, 8):
        return False
    x, y = pli(artiste), pli(tags["artiste"])
    return not x or not y or proche(x, y, 4)


def cree_exclusif(dossier, nom):
    """An empty private file of this name, or "name (2)"...: existing files are kept."""
    base, ext = os.path.splitext(nom)
    for n in range(1, 1000):
        cible = os.path.join(dossier, nom if n == 1 else "%s (%d)%s" % (base, n, ext))
        try:
            os.close(os.open(cible, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600))
            return cible
        except FileExistsError:
            continue
    raise OSError("too many files of the same name")


def deja_la(source, dossier, nom):
    """The file of this name, or a numbered one, that has the same bytes; "" if none."""
    base, ext = os.path.splitext(nom)
    for n in range(1, 1000):
        cible = os.path.join(dossier, nom if n == 1 else "%s (%d)%s" % (base, n, ext))
        if not os.path.lexists(cible):
            return ""
        if not os.path.islink(cible) and os.path.isfile(cible) and filecmp.cmp(source, cible, shallow=False):
            return cible
    return ""


def importe_audio(chemin, artiste, album, dest):
    rep = os.path.join(dest, nom_sain(artiste or "Unknown artist"), nom_sain(album))
    os.makedirs(rep, mode=0o700, exist_ok=True)
    nom = nom_sain(os.path.basename(chemin), 200)
    meme = deja_la(chemin, rep, nom)
    if meme:
        return meme
    final = cree_exclusif(rep, nom)
    tmp = final + ".part"
    try:
        shutil.copyfile(chemin, tmp, follow_symlinks=False)
        os.chmod(tmp, 0o600)
        os.replace(tmp, final)
    except OSError:
        for reste in (tmp, final):
            if os.path.lexists(reste):
                os.unlink(reste)
        raise
    return final


def importe_zip(chemin, artiste, album, dest):
    with zipfile.ZipFile(chemin) as z:
        infos = [i for i in z.infolist() if not i.is_dir()]
        if len(infos) > ZIP_MAX_MEMBRES or sum(i.file_size for i in infos) > ZIP_MAX_TOTAL:
            return []
        if any(i.compress_size and i.file_size / i.compress_size > ZIP_MAX_RATIO for i in infos):
            return []
        voulus = [i for i in infos if os.path.splitext(i.filename)[1].lower() in AUDIO | IMAGES]
        if not any(os.path.splitext(i.filename)[1].lower() in AUDIO for i in voulus):
            return []
        tmp = os.path.join(dest, ".import-%d" % os.getpid())
        os.makedirs(tmp, mode=0o700, exist_ok=True)
        sortis = []
        try:
            for i in voulus:
                nom = nom_sain(i.filename.replace("\\", "/").rsplit("/", 1)[-1], 200)
                cible = cree_exclusif(tmp, nom)  # CD1/01 and CD2/01 are two tracks
                with z.open(i) as src, open(cible, "wb", opener=lambda p, fl: os.open(p, fl | os.O_NOFOLLOW, 0o600)) as dst:
                    copie = 0
                    for bloc in iter(lambda: src.read(1 << 20), b""):
                        copie += len(bloc)
                        if copie > i.file_size + 1:
                            raise ValueError("zip lies about sizes")
                        dst.write(bloc)
                sortis.append(cible)
            premier = next(p for p in sortis if os.path.splitext(p)[1].lower() in AUDIO)
            if not correspond(etiquettes(premier), artiste, album):
                return []
            return [importe_audio(p, artiste, album, dest) for p in sortis]
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


def guet(artiste, album, duree):
    os.umask(0o077)
    rep = dossier_navigateur()
    libc = ctypes.CDLL(None, use_errno=True)
    fd = libc.inotify_init1(IN_CLOEXEC | IN_NONBLOCK)
    if fd < 0 or libc.inotify_add_watch(fd, os.fsencode(rep), IN_CLOSE_WRITE | IN_MOVED_TO) < 0:
        return
    etat = TACHES / "achat.json"
    ecrire(etat, json.dumps({"artiste": artiste, "album": album, "etat": "attente", "importes": [], "pid": os.getpid(), "fin": time.time() + duree}, ensure_ascii=False))
    fin = time.monotonic() + max(10, min(int(duree), 7200))
    try:
        while time.monotonic() < fin:
            if not select.select([fd], [], [], max(0.1, fin - time.monotonic()))[0]:
                continue
            brut = os.read(fd, 65536)
            k = 0
            while k + 16 <= len(brut):
                _, _, _, lg = struct.unpack_from("iIII", brut, k)
                nom = brut[k + 16 : k + 16 + lg].split(b"\0", 1)[0].decode("utf-8", "replace")
                k += 16 + lg
                ext = os.path.splitext(nom)[1].lower()
                if "/" in nom or ext not in AUDIO | {".zip"}:
                    continue
                chemin = os.path.join(rep, nom)
                try:
                    st = os.lstat(chemin)
                except OSError:
                    continue
                if not stat.S_ISREG(st.st_mode) or st.st_size > MAX_FICHIER:
                    continue
                try:
                    dest = prepare_dest_silencieux()
                    if ext == ".zip":
                        faits = importe_zip(chemin, artiste, album, dest)
                    else:
                        faits = [importe_audio(chemin, artiste, album, dest)] if correspond(etiquettes(chemin), artiste, album) else []
                except (OSError, ValueError, zipfile.BadZipFile, StopIteration):
                    faits = []
                if faits:
                    d = lire_json(etat, {})
                    d["etat"] = "importe"
                    d.setdefault("importes", []).extend(os.path.basename(x) for x in faits)
                    ecrire(etat, json.dumps(d, ensure_ascii=False))
                    subprocess.run([sys.executable, "-I", str(MUSIQUE), "indexer"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600, check=False)
                    evenement("importe", album, artiste)
    finally:
        os.close(fd)


def achat_etat():
    d = lire_json(TACHES / "achat.json", None)
    if not isinstance(d, dict):
        sortir({"ok": True, "achat": None})
    try:
        with open("/proc/%d/cmdline" % int(d.get("pid") or 0), "rb") as f:
            c = f.read().split(b"\0")
        vif = str(ICI / "archive.py").encode() in c and b"_guet" in c
    except (OSError, ValueError, TypeError):
        vif = False
    sortir(
        {
            "ok": True,
            "achat": {
                "artiste": propre(d.get("artiste"), 200),
                "album": propre(d.get("album"), 200),
                "etat": d.get("etat") if d.get("etat") in ("attente", "importe") else "attente",
                "importes": [propre(x, 200) for x in (d.get("importes") or [])[:500]],
                "guette": vif,
            },
        }
    )


def oublier_achat():
    d = lire_json(TACHES / "achat.json", None)
    if isinstance(d, dict):
        try:
            with open("/proc/%d/cmdline" % int(d.get("pid") or 0), "rb") as f:
                if b"_guet" in f.read().split(b"\0"):
                    os.kill(int(d["pid"]), 15)
        except (OSError, ValueError, TypeError):
            pass
    try:
        (TACHES / "achat.json").unlink()
    except OSError:
        pass
    sortir({"ok": True})


def prepare_dest_silencieux():
    d = destination()
    if libre(d) < LIBRE_MINI:
        raise OSError("space")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def main():
    os.umask(0o077)
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
        return
    q = a[0]
    try:
        if q == "chercher":
            chercher(" ".join(a[1:]))
        if q == "populaires":
            chercher("", populaires=True)
        if q == "achat-etat":
            achat_etat()
        if q == "achat-oublier":
            oublier_achat()
        if q == "concert" and len(a) == 2:
            concert(a[1])
        if q == "telecharger" and len(a) >= 2:
            if not ID.match(a[1]) or len(a) > 2002:
                echec("bad id")
            telecharger(a[1], a[2:])
        if q == "taches":
            sortir({"ok": True, "taches": taches_lues()})
        if q in ("annuler", "reprendre", "oublier") and len(a) == 2 and a[1].isdigit():
            {"annuler": annuler, "reprendre": reprendre, "oublier": oublier}[q](int(a[1]))
        if q == "dossier":
            dossier(a[1] if len(a) > 1 else None)
        if q == "achat" and len(a) == 4:
            achat(a[1], a[2], a[3])
        if q == "_travail" and len(a) == 2 and a[1].isdigit():
            travail(int(a[1]))
            return
        if q == "_guet" and len(a) == 4 and a[3].isdigit():
            guet(propre(a[1], 200), propre(a[2], 200), int(a[3]))
            return
    except (urllib.error.URLError, OSError, ValueError, TimeoutError) as e:
        echec("network" if isinstance(e, (urllib.error.URLError, TimeoutError)) else propre(str(e), 120))
    echec("unknown command")


if __name__ == "__main__":
    main()
