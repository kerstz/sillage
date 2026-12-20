#!/usr/bin/env python3
"""Sillage local library: a small index of one music folder, and the mpv player for its files.

Usage: library.py reglages | dossier <path> | indexer | accueil | albums | titres | listes | album <id> |
liste <id> | chercher <text> | paroles <id> | artistes | artiste <id> | noter <id> | reprise | lecteur | volume <0-100>
SILLAGE_MUTE=1 starts the player without sound.
"""

import base64
import hashlib
import importlib.util
import json
import os
import re
import resource
import socket
import stat
import subprocess
import sys
import tempfile
import time
import unicodedata
from pathlib import Path
from urllib.parse import quote

# Without Mutagen files are indexed by their names and folders, without tags or covers.
MUTAGEN = importlib.util.find_spec("mutagen") is not None
DONNEES = Path(os.environ.get("SILLAGE_DONNEES") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "sillage")
CACHE = Path(os.environ.get("SILLAGE_CACHE") or Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "sillage")
COURSE = Path(os.environ.get("XDG_RUNTIME_DIR") or "/nonexistent") / "sillage"
PRISE = COURSE / "mpv.sock"
INDEX = CACHE / "index.json"
POCHETTES = CACHE / "pochettes"
REGLAGES = DONNEES / "reglages.json"
ECOUTES = DONNEES / "ecoutes.json"
VOLUME = DONNEES / "volume"
REPRISE = DONNEES / "reprise.json"
MPRIS = Path("/usr/lib/mpv-mpris/mpris.so")
DEFAUT = str(Path.home() / "Music")


def dossier_defaut():
    cands = [DEFAUT]
    try:
        with open(Path.home() / ".config/user-dirs.dirs", encoding="utf-8") as f:
            for ligne in f:
                m = re.match(r'^XDG_MUSIC_DIR="(.{1,900})"\s*$', ligne)
                if m:
                    cands.append(m.group(1).replace("$HOME", str(Path.home()), 1))
    except OSError:
        pass
    cands += [str(Path.home() / "Musique"), str(Path.home() / "Music")]
    for c in cands:
        if c.startswith("/") and os.path.isdir(c) and os.path.realpath(c) != str(Path.home()):
            return os.path.realpath(c)
    return DEFAUT


AUDIO = {".flac", ".m4a", ".mp4", ".aac", ".opus", ".ogg", ".oga", ".mp3", ".wav", ".wave", ".aif", ".aiff"}
LISTES = {".m3u", ".m3u8"}
IMAGES = ("cover", "folder", "front", "album")
SANS_PERTE = {"FLAC", "ALAC", "WAV", "AIFF"}
MAX_FICHIERS = 200_000
MAX_POCHETTE = 8 * 1024 * 1024
ID_RE = re.compile(r"^[famr][0-9a-f]{15}$")
CTRL = re.compile("[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2066-\u2069]")
VERSION = 1


def sortir(objet, code=0):
    print(json.dumps(objet, ensure_ascii=False, separators=(",", ":")))
    sys.exit(code)


def echec(message):
    sortir({"ok": False, "erreur": message}, 1)


def propre(v, n=300):
    if isinstance(v, (list, tuple)):
        v = v[0] if v else ""
    return CTRL.sub("", str(v if v is not None else "")).strip()[:n]


def cle(*parts):
    return hashlib.sha1("\x00".join(parts).encode("utf-8", "surrogatepass"), usedforsecurity=False).hexdigest()[:15]


def url(chemin):
    return "file://" + quote(str(chemin).encode("utf-8", "surrogateescape"))


def dossier_prive(d):
    d = Path(d)
    d.mkdir(mode=0o700, parents=True, exist_ok=True)
    st = os.lstat(d)
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
        echec("refused folder")
    if st.st_mode & 0o077:
        os.chmod(d, 0o700)
    return d


def ecrire(chemin, contenu):
    dossier_prive(chemin.parent)
    fd, tmp = tempfile.mkstemp(dir=chemin.parent, prefix=chemin.name + ".")  # 0600, one per writer
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(contenu if isinstance(contenu, bytes) else contenu.encode())
        os.replace(tmp, chemin)
    finally:
        if os.path.lexists(tmp):
            os.unlink(tmp)


def lire_json(chemin, defaut):
    try:
        fd = os.open(chemin, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as f:
            return json.loads(f.read(64 * 1024 * 1024))
    except (OSError, ValueError):
        return defaut


TELECHARGEMENTS = str(Path.home() / "Music" / "Sillage")


def reglages():
    r = lire_json(REGLAGES, {})
    r = r if isinstance(r, dict) else {}
    d, t = r.get("dossier"), r.get("telechargements")
    return {"dossier": d if isinstance(d, str) and d.startswith("/") else dossier_defaut(), "telechargements": t if isinstance(t, str) and t.startswith("/") else TELECHARGEMENTS}


def racines():
    r = reglages()
    d, t = os.path.realpath(r["dossier"]), r["telechargements"]
    out = [(d, False)] if os.path.isdir(d) else []
    if os.path.isdir(t):
        t = os.path.realpath(t)
        if not (t + "/").startswith(d + "/") or not out:
            out.append((t, True))
    return out


def racine():
    d = reglages()["dossier"]
    return d, os.path.isdir(d)


def qualite(audio, ext, taille):
    info = getattr(audio, "info", None)
    nom = type(audio).__name__
    f = {"FLAC": "FLAC", "MP3": "MP3", "OggOpus": "Opus", "OggVorbis": "Vorbis", "WAVE": "WAV", "AIFF": "AIFF", "AAC": "AAC"}.get(nom)
    if nom in ("MP4", "EasyMP4"):
        codec = str(getattr(info, "codec", "") or "")
        f = "ALAC" if codec.startswith("alac") else ("AAC" if codec.startswith("mp4a") else codec.upper()[:8] or "MP4")
    if nom == "EasyMP3":
        f = "MP3"
    duree = float(getattr(info, "length", 0) or 0)
    bits = int(getattr(info, "bits_per_sample", 0) or 0) if f in SANS_PERTE else 0
    taux = int(getattr(info, "sample_rate", 0) or 0)
    if f == "Opus":
        taux = 48000
    kbps = int(round((getattr(info, "bitrate", 0) or 0) / 1000))
    if f == "Opus" or (not kbps and duree > 0 and f not in SANS_PERTE):
        kbps = int(round(taille * 8 / duree / 1000)) if duree > 0 else 0
    return {"f": f or ext.lstrip(".").upper()[:8], "b": bits, "r": taux, "k": 0 if f in SANS_PERTE else kbps}, duree


def etiquettes(chemin):
    if not MUTAGEN:
        return None
    import mutagen

    try:
        a = mutagen.File(chemin, easy=True)
    except Exception:
        return None
    return a


def tag(a, *noms):
    t = getattr(a, "tags", None)
    if not t:
        return ""
    for n in noms:
        try:
            v = t.get(n)
        except Exception:
            v = None
        if v:
            return propre(v)
    return ""


def nombre(v):
    m = re.match(r"\s*(\d{1,4})", v or "")
    return int(m.group(1)) if m else 0


def lire_piste(chemin, rel, st):
    ext = os.path.splitext(chemin)[1].lower()
    a = etiquettes(chemin)
    if MUTAGEN and (a is None or getattr(a, "info", None) is None):
        return None
    q, duree = qualite(a, ext, st.st_size)
    titre = tag(a, "title") or propre(os.path.splitext(os.path.basename(chemin))[0])
    artiste = tag(a, "artist")
    if not artiste and rel.startswith("/"):
        artiste = propre(os.path.basename(os.path.dirname(os.path.dirname(chemin))))
    if not artiste and not MUTAGEN and rel.count(os.sep) >= 2:
        artiste = propre(os.path.basename(os.path.dirname(os.path.dirname(chemin))))
    return {
        "m": st.st_mtime_ns,
        "s": st.st_size,
        "t": titre,
        "a": artiste,
        "aa": tag(a, "albumartist") or artiste,
        "al": tag(a, "album") or propre(os.path.basename(os.path.dirname(chemin)) or ""),
        "n": nombre(tag(a, "tracknumber")),
        "d": nombre(tag(a, "discnumber")) or 1,
        "y": nombre(tag(a, "date", "year", "originaldate")),
        "du": round(duree, 2),
        "q": q,
    }


def image_ok(octets):
    return octets[:3] == b"\xff\xd8\xff" or octets[:8] == b"\x89PNG\r\n\x1a\n"


def pochette_integree(chemin):
    if not MUTAGEN:
        return None
    import mutagen

    try:
        a = mutagen.File(chemin)
    except Exception:
        return None
    if a is None:
        return None
    images = []
    try:
        images += [p.data for p in getattr(a, "pictures", []) or []]
        t = a.tags or {}
        if hasattr(t, "getall"):
            images += [f.data for f in t.getall("APIC")]
        if "covr" in t:
            images += [bytes(c) for c in t["covr"]]
        if "metadata_block_picture" in t:
            from mutagen.flac import Picture

            for b in t["metadata_block_picture"][:2]:
                try:
                    images.append(Picture(base64.b64decode(b)).data)
                except Exception:
                    pass
    except Exception:
        return None
    for octets in images:
        if 0 < len(octets) <= MAX_POCHETTE and image_ok(octets):
            return octets
    return None


def image_du_dossier(dossier):
    try:
        noms = os.listdir(dossier)
    except OSError:
        return ""
    for nom in sorted(noms):
        base, ext = os.path.splitext(nom.lower())
        if base in IMAGES and ext in (".jpg", ".jpeg", ".png"):
            p = os.path.join(dossier, nom)
            try:
                st = os.stat(p)
            except OSError:
                continue
            if stat.S_ISREG(st.st_mode) and st.st_size <= 16 * 1024 * 1024:
                return p
    return ""


def charger_index():
    i = lire_json(INDEX, {})
    if not isinstance(i, dict) or i.get("v") != VERSION:
        return {"v": VERSION, "dossier": "", "pistes": {}, "listes": {}, "pochettes": {}}
    return i


def album_de(p, rel):
    return "a" + cle((p.get("aa") or "").lower(), (p.get("al") or "").lower(), os.path.dirname(rel) if not p.get("al") else "")


def indexer():
    dossier, existe = racine()
    roots = racines()
    if not roots:
        sortir({"ok": True, "dossier": dossier, "existe": False, "titres": 0, "albums": 0})
    cle_racines = "|".join(r for r, _ in roots) + ("" if MUTAGEN else "|no-tags")  # read again once installed
    resource.setrlimit(resource.RLIMIT_AS, (2 << 30, 2 << 30))
    debut = time.monotonic()
    idx = charger_index()
    autre = idx.get("racines", idx.get("dossier")) != cle_racines
    if autre:
        for vieux in idx.get("pochettes", {}).values():
            if isinstance(vieux, str) and vieux.startswith(str(POCHETTES) + "/"):
                try:
                    os.unlink(vieux)
                except OSError:
                    pass
        idx = {"v": VERSION, "dossier": dossier, "pistes": {}, "listes": {}, "pochettes": {}}
    anciennes, nouvelles, listes = idx["pistes"], {}, {}
    lus = n = 0
    for base, dirs, fichiers, absolu in ((b, d, f, a) for r, a in roots for b, d, f in os.walk(r, followlinks=False)):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        if base.count(os.sep) > 24:
            dirs[:] = []
        for nom in sorted(fichiers):
            ext = os.path.splitext(nom)[1].lower()
            if ext not in AUDIO and ext not in LISTES:
                continue
            n += 1
            if n > MAX_FICHIERS:
                break
            chemin = os.path.join(base, nom)
            rel = chemin if absolu else os.path.relpath(chemin, dossier)
            if ext in LISTES and absolu:
                continue
            try:
                st = os.stat(chemin)
            except OSError:
                continue
            if not stat.S_ISREG(st.st_mode):
                continue
            if ext in LISTES:
                listes[rel] = {"m": st.st_mtime_ns, "nom": propre(os.path.splitext(nom)[0])}
                continue
            vieux = anciennes.get(rel)
            if vieux and vieux.get("m") == st.st_mtime_ns and vieux.get("s") == st.st_size:
                nouvelles[rel] = vieux
                continue
            p = lire_piste(chemin, rel, st)
            lus += 1
            nouvelles[rel] = p or {"m": st.st_mtime_ns, "s": st.st_size, "x": 1}
    pochettes = idx.get("pochettes", {})
    avant = dict(pochettes)
    vus = set()
    for rel, p in nouvelles.items():
        if p.get("x"):
            continue
        aid = album_de(p, rel)
        vus.add(aid)
        if aid in pochettes and (not pochettes[aid] or os.path.exists(pochettes[aid])):
            continue
        img = image_du_dossier(os.path.join(dossier, os.path.dirname(rel)))
        if not img:
            octets = pochette_integree(os.path.join(dossier, rel))
            if octets:
                img = str(POCHETTES / (aid + (".png" if octets[:1] == b"\x89" else ".jpg")))
                ecrire(Path(img), octets)
        pochettes[aid] = img
    for aid in list(pochettes):
        if aid not in vus:
            vieux = pochettes.pop(aid)
            if vieux.startswith(str(POCHETTES) + "/"):
                try:
                    os.unlink(vieux)
                except OSError:
                    pass
    change = autre or lus > 0 or set(nouvelles) != set(anciennes) or listes != idx.get("listes") or pochettes != avant
    idx.update({"dossier": dossier, "racines": cle_racines, "pistes": nouvelles, "listes": listes, "pochettes": pochettes})
    if change or not INDEX.exists():
        ecrire(INDEX, json.dumps(idx, ensure_ascii=False, separators=(",", ":")))
    sortir(
        {
            "ok": True,
            "dossier": dossier,
            "existe": existe,
            "tags": MUTAGEN,
            "titres": sum(1 for p in nouvelles.values() if not p.get("x")),
            "lus": lus,
            "albums": len(vus),
            "listes": len(listes),
            "ms": int((time.monotonic() - debut) * 1000),
        }
    )


def vue():
    idx = charger_index()
    dossier = idx.get("dossier") or racine()[0]
    pistes, albums = [], {}
    for rel, p in idx.get("pistes", {}).items():
        if p.get("x"):
            continue
        aid = album_de(p, rel)
        t = {
            "src": "files",
            "kind": "song",
            "id": "f" + cle(rel),
            "title": p["t"],
            "sub": p["a"],
            "album": p["al"],
            "albumId": aid,
            "n": p["n"],
            "d": p["d"],
            "dur": p["du"],
            "q": p["q"],
            "p": os.path.join(dossier, rel),
            "m": p["m"],
            "y": p["y"],
        }
        pistes.append(t)
        a = albums.setdefault(aid, {"src": "files", "kind": "album", "id": aid, "title": p["al"], "sub": p["aa"], "y": p["y"], "n": 0, "m": 0, "q": p["q"], "dur": 0})
        a["n"] += 1
        a["m"] = max(a["m"], p["m"])
        a["dur"] += p["du"]
        if (p["q"].get("b", 0), p["q"].get("r", 0)) > (a["q"].get("b", 0), a["q"].get("r", 0)):
            a["q"] = p["q"]
    poch = idx.get("pochettes", {})
    for aid, a in albums.items():
        a["art"] = url(poch[aid]) if poch.get(aid) else ""
        a["dur"] = round(a["dur"])
    for t in pistes:
        t["art"] = albums[t["albumId"]]["art"]
    pistes.sort(key=lambda t: (pli(albums[t["albumId"]]["sub"]), pli(t["album"]), t["d"], t["n"], pli(t["title"])))
    return idx, dossier, pistes, albums


def pli(s):
    return "".join(c for c in unicodedata.normalize("NFKD", s or "") if not unicodedata.combining(c)).casefold()


def ecoutes():
    e = lire_json(ECOUTES, [])
    return [x for x in e if isinstance(x, dict) and isinstance(x.get("id"), str)] if isinstance(e, list) else []


def accueil():
    _, dossier, pistes, albums = vue()
    par_id = {t["id"]: t for t in pistes}
    recents, vus = [], set()
    for e in ecoutes():
        t = par_id.get(e["id"])
        if t and t["albumId"] not in vus:
            vus.add(t["albumId"])
            recents.append(albums[t["albumId"]])
        if len(recents) >= 12:
            break
    ajoutes = sorted(albums.values(), key=lambda a: -a["m"])[:12]
    rangs = []
    if recents:
        rangs.append({"cle": "recent", "items": recents})
    if ajoutes:
        rangs.append({"cle": "ajoutes", "items": ajoutes})
    sortir({"ok": True, "dossier": dossier, "rangs": rangs, "titres": len(pistes), "albums": len(albums)})


def borne(a, i, defaut, maxi):
    try:
        return max(0, min(maxi, int(a[i])))
    except (IndexError, ValueError):
        return defaut


def artistes_de(albums):
    out = {}
    for a in sorted(albums.values(), key=lambda x: (x["y"] or 9999, pli(x["title"]))):
        nom = a["sub"] or ""
        rid = "r" + cle("artiste", pli(nom))
        r = out.setdefault(rid, {"src": "files", "kind": "artist", "id": rid, "title": nom, "n": 0, "art": "", "albums": []})
        r["n"] += 1
        r["albums"].append(a["id"])
        if not r["art"] and a["art"]:
            r["art"] = a["art"]
    return out


def ouvrir_artiste(rid):
    _, _, pistes, albums = vue()
    r = artistes_de(albums).get(rid)
    if not r:
        echec("not found")
    siens = set(r.pop("albums"))
    al = sorted((albums[x] for x in siens), key=lambda x: (x["y"] or 9999, pli(x["title"])))
    sortir({"ok": True, "entete": r, "albums": al, "items": [t for t in pistes if t["albumId"] in siens]})


def ouvrir_album(aid):
    _, _, pistes, albums = vue()
    a = albums.get(aid)
    if not a:
        echec("not found")
    items = [t for t in pistes if t["albumId"] == aid]
    sortir({"ok": True, "entete": a, "items": items})


def lire_liste(chemin_liste, dossier, par_rel):
    out = []
    try:
        fd = os.open(chemin_liste, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as f:
            brut = f.read(2 * 1024 * 1024)
    except OSError:
        return out
    base = os.path.dirname(chemin_liste)
    for ligne in brut.decode("utf-8", "replace").splitlines()[:10000]:
        ligne = ligne.strip().lstrip("\ufeff")
        if not ligne or ligne.startswith("#") or "://" in ligne:
            continue
        p = os.path.normpath(ligne if os.path.isabs(ligne) else os.path.join(base, ligne))
        rel = os.path.relpath(p, dossier)
        if rel in par_rel:
            out.append(par_rel[rel])
    return out


def listes():
    idx, _, _, _ = vue()
    out = []
    for rel, li in sorted(idx.get("listes", {}).items(), key=lambda kv: pli(kv[1]["nom"])):
        out.append({"src": "files", "kind": "playlist", "id": "m" + cle(rel), "title": li["nom"], "sub": "", "art": ""})
    sortir({"ok": True, "items": out})


def ouvrir_liste(lid):
    idx, dossier, pistes, _ = vue()
    par_rel = {os.path.relpath(t["p"], dossier): t for t in pistes}
    for rel, li in idx.get("listes", {}).items():
        if "m" + cle(rel) == lid:
            items = lire_liste(os.path.join(dossier, rel), dossier, par_rel)
            entete = {
                "src": "files",
                "kind": "playlist",
                "id": lid,
                "title": li["nom"],
                "sub": "",
                "art": items[0]["art"] if items else "",
                "n": len(items),
                "dur": round(sum(t["dur"] for t in items)),
            }
            sortir({"ok": True, "entete": entete, "items": items})
    echec("not found")


def chercher(texte):
    q = pli(propre(texte, 200))
    if not q:
        sortir({"ok": True, "titres": [], "albums": []})
    _, _, pistes, albums = vue()
    mots = q.split()

    def va(*champs):
        h = " ".join(pli(c) for c in champs)
        return all(m in h for m in mots)

    titres = [t for t in pistes if va(t["title"], t["sub"], t["album"])][:50]
    albs = [a for a in albums.values() if va(a["title"], a["sub"])][:12]
    sortir({"ok": True, "titres": titres, "albums": albs})


LRC = re.compile(r"\[(\d{1,3}):(\d{1,2}(?:[.,]\d{1,3})?)\]")


def lignes_lrc(texte):
    out, synchro = [], False
    for brut in texte.splitlines()[:4000]:
        temps = [int(m.group(1)) * 60 + float(m.group(2).replace(",", ".")) for m in LRC.finditer(brut)]
        ligne = propre(LRC.sub("", brut))
        if re.match(r"^\[[a-z]+:.*\]$", brut.strip(), re.IGNORECASE) and not temps:
            continue
        if temps:
            synchro = True
            out += [{"t": t, "l": ligne} for t in temps]
        elif ligne:
            out.append({"t": -1, "l": ligne})
    if synchro:
        out = sorted((x for x in out if x["t"] >= 0), key=lambda x: x["t"])
    return {"synchro": synchro, "lignes": out[:2000]}


def paroles(tid):
    _, _, pistes, _ = vue()
    t = next((x for x in pistes if x["id"] == tid), None)
    if not t:
        sortir({"ok": True, "synchro": False, "lignes": []})
    texte = ""
    lrc = os.path.splitext(t["p"])[0] + ".lrc"
    try:
        fd = os.open(lrc, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as f:
            texte = f.read(256 * 1024).decode("utf-8", "replace")
    except OSError:
        import mutagen

        try:
            a = mutagen.File(t["p"])
            tags = (a.tags if a is not None else None) or {}
            if hasattr(tags, "getall"):
                us = tags.getall("USLT")
                texte = us[0].text if us else ""
            elif "\xa9lyr" in tags:
                texte = str(tags["\xa9lyr"][0])
            else:
                for k in ("lyrics", "unsyncedlyrics", "LYRICS"):
                    if k in tags:
                        texte = str(tags[k][0])
                        break
        except Exception:
            texte = ""
    sortir(dict({"ok": True}, **lignes_lrc(texte[: 256 * 1024])))


def mpv_vivant():
    s = socket.socket(socket.AF_UNIX)
    s.settimeout(0.5)
    try:
        s.connect(str(PRISE))
        return True
    except OSError:
        return False
    finally:
        s.close()


def volume_garde():
    try:
        return str(max(0.0, min(100.0, float(VOLUME.read_text().strip()))))
    except (OSError, ValueError):
        return "100"


def lecteur():
    os.umask(0o077)
    dossier_prive(COURSE)
    if mpv_vivant():
        sortir({"ok": True, "prise": str(PRISE)})
    try:
        PRISE.unlink()
    except OSError:
        pass
    args = [
        "mpv",
        "--no-config",
        "--load-scripts=no",
        "--idle=once",
        "--no-video",
        "--no-terminal",
        "--force-window=no",
        "--audio-display=no",
        "--gapless-audio=weak",
        "--prefetch-playlist=yes",
        "--cover-art-auto=no",
        "--sub-auto=no",
        "--audio-file-auto=no",
        "--ytdl=no",
        "--load-unsafe-playlists=no",
        "--replaygain=no",
        "--volume=" + volume_garde(),
        "--title=Sillage",
        "--input-ipc-server=" + str(PRISE),
    ]
    if "1" in (os.environ.get("SILLAGE_MUTE"), os.environ.get("SILLAGE_MUET")):
        args.append("--ao=null")
    if MPRIS.is_file() and os.environ.get("SILLAGE_SANS_MPRIS") != "1":
        args.append("--script=" + str(MPRIS))
    subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True, cwd="/")
    for _ in range(100):
        if mpv_vivant():
            sortir({"ok": True, "prise": str(PRISE)})
        time.sleep(0.05)
    echec("mpv does not start")


def noter(tid):
    e = [x for x in ecoutes() if x["id"] != tid]
    ecrire(ECOUTES, json.dumps([{"id": tid, "t": int(time.time())}, *e[:199]]))
    sortir({"ok": True})


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
        return
    quoi = a[0]
    if quoi == "reglages":
        r = reglages()
        sortir({"ok": True, "dossier": r["dossier"], "existe": os.path.isdir(r["dossier"])})
    if quoi == "dossier" and len(a) >= 2:
        d = propre(a[1], 1000)
        d = os.path.expanduser(d) if d.startswith("~/") else d
        if not d.startswith("/") or not os.path.isdir(d):
            echec("not a folder")
        r = lire_json(REGLAGES, {})
        r = r if isinstance(r, dict) else {}
        r["dossier"] = os.path.realpath(d)
        ecrire(REGLAGES, json.dumps(r))
        sortir({"ok": True, "dossier": os.path.realpath(d), "existe": True})
    if quoi == "indexer":
        indexer()
    if quoi == "accueil":
        accueil()
    if quoi == "albums":
        _, _, _, albums = vue()
        al = sorted(albums.values(), key=lambda x: (pli(x["sub"]), x["y"] or 9999, pli(x["title"])))
        o, n = borne(a, 1, 0, 1_000_000), borne(a, 2, 500, 5000)
        sortir({"ok": True, "items": al[o : o + n], "total": len(al)})
    if quoi == "artistes":
        _, _, _, albums = vue()
        ar = sorted(artistes_de(albums).values(), key=lambda x: pli(x["title"]))
        for r in ar:
            del r["albums"]
        sortir({"ok": True, "items": ar[:5000], "total": len(ar)})
    if quoi == "reprise":
        if len(a) >= 3 and a[1] == "ecrire":
            if len(a[2]) > 120_000:
                echec("too big")
            try:
                d = json.loads(a[2])
            except ValueError:
                echec("bad json")
            if not isinstance(d, dict) or d.get("src") not in ("files", "apple"):
                echec("bad state")
            ecrire(REPRISE, json.dumps(d, ensure_ascii=False, separators=(",", ":")))
            sortir({"ok": True})
        d = lire_json(REPRISE, None)
        sortir(d if isinstance(d, dict) else {"ok": False})
    if quoi == "titres":
        _, _, pistes, _ = vue()
        o, n = borne(a, 1, 0, 1_000_000), borne(a, 2, 500, 5000)
        sortir({"ok": True, "items": pistes[o : o + n], "total": len(pistes)})
    if quoi == "listes":
        listes()
    if quoi in ("album", "artiste", "liste", "paroles", "noter") and len(a) >= 2:
        if not ID_RE.match(a[1]):
            echec("bad id")
        {"album": ouvrir_album, "artiste": ouvrir_artiste, "liste": ouvrir_liste, "paroles": paroles, "noter": noter}[quoi](a[1])
    if quoi == "chercher":
        chercher(" ".join(a[1:]))
    if quoi == "lecteur":
        lecteur()
    if quoi == "volume" and len(a) >= 2:
        try:
            v = max(0.0, min(100.0, float(a[1])))
        except ValueError:
            echec("bad volume")
        ecrire(VOLUME, str(v))
        sortir({"ok": True, "volume": v})
    echec("unknown command")


if __name__ == "__main__":
    try:
        main()
    except OSError as e:  # disk full, unexpected file type: the window reads JSON
        echec("cannot write or read: " + (e.strerror or "error"))
