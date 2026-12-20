"""archive.py: network and file guards, import after a purchase. No network: generated files (ffmpeg)."""

import importlib.util
import io
import json
import os
import shutil
import subprocess
import threading
import time
import urllib.error
import zipfile
from pathlib import Path

import pytest

ICI = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("archive", ICI / "scripts" / "archive.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def flac(chemin, artiste="Test Band", album="Night Set", titre="One", duree="0.5"):
    subprocess.run(
        [
            "ffmpeg",
            "-v",
            "error",
            "-y",
            "-f",
            "lavfi",
            "-i",
            "sine=d=" + duree,
            "-metadata",
            "artist=" + artiste,
            "-metadata",
            "album=" + album,
            "-metadata",
            "title=" + titre,
            str(chemin),
        ],
        check=True,
    )
    return chemin


@pytest.fixture
def lieu(tmp_path, monkeypatch):
    """A fake HOME: the browser's download folder, the app's download folder, the tasks."""
    home = tmp_path / "home"
    nav = home / "Telechargements"
    dest = tmp_path / "Musique"
    (home / ".config").mkdir(parents=True)
    nav.mkdir()
    (home / ".config/user-dirs.dirs").write_text('XDG_DOWNLOAD_DIR="$HOME/Telechargements"\n')
    reg = tmp_path / "reglages.json"
    reg.write_text(json.dumps({"telechargements": str(dest)}))
    faux = tmp_path / "indexer.py"
    faux.write_text("")
    monkeypatch.setenv("HOME", str(home))
    monkeypatch.setattr(m, "REGLAGES", reg)
    monkeypatch.setattr(m, "TACHES", tmp_path / "run/sillage/archive")
    monkeypatch.setattr(m, "MUSIQUE", faux)
    monkeypatch.setattr(m, "LIBRE_MINI", 0)
    return {"nav": nav, "dest": dest, "taches": tmp_path / "run/sillage/archive"}


# network
@pytest.mark.parametrize(
    ("url", "ok"),
    [
        ("https://archive.org/metadata/x", True),
        ("https://ia800106.us.archive.org/1/items/x/y.flac", True),
        ("http://archive.org/metadata/x", False),
        ("https://archive.org.evil.com/x", False),
        ("https://evilarchive.org/x", False),
        ("https://user@evil.com/archive.org", False),
        ("file:///etc/passwd", False),
        ("ftp://archive.org/x", False),
    ],
)
def test_hotes(url, ok):
    assert m.hote_permis(url) is ok


def test_redirection_hors_liste_refusee():
    r = m.Redirection()
    with pytest.raises(urllib.error.URLError):
        r.redirect_request(None, None, 302, "", {}, "https://evil.example/x")
    with pytest.raises(urllib.error.URLError):
        m.ouvre("https://evil.example/x")


@pytest.mark.parametrize(
    ("texte", "attendu"),
    [
        ("grateful dead 1977", "collection:etree AND mediatype:etree AND (grateful dead 1977)"),
        ('x" OR collection:* (', "collection:etree AND mediatype:etree AND (x or collection)"),
        ("a AND NOT b", "collection:etree AND mediatype:etree AND (a and not b)"),
        ("  \x00\x1b[31m ", "collection:etree AND mediatype:etree AND (31m)"),
        ("", ""),
        ("***", ""),
    ],
)
def test_requete_texte_seul(texte, attendu):
    assert m.requete(texte) == attendu


# names
@pytest.mark.parametrize("hostile", ["../../etc/passwd", "a/b", "..", ".", "\x00x\x1b", "‮gnp.exe", "", "-rf", "a\\b"])
def test_noms_sains(hostile):
    n = m.nom_sain(hostile)
    assert n and "/" not in n and "\\" not in n and n not in (".", "..") and not n.startswith(".")
    assert not m.CTRL.search(n)


def test_ids():
    assert m.ID.match("gd77-05-08.sbd.hicks.4982.sbeok.shnf")
    for x in ("../x", "-x", "a/b", "a b", "x" * 101, ""):
        assert not m.ID.match(x)


# download folder
def test_dossier_place_libre(lieu, monkeypatch, capsys):
    monkeypatch.setattr(m, "LIBRE_MINI", 1 << 60)
    with pytest.raises(SystemExit):
        m.prepare_destination()
    assert json.loads(capsys.readouterr().out)["erreur"] == "space"
    assert not lieu["dest"].exists()
    monkeypatch.setattr(m, "LIBRE_MINI", 0)
    d = m.prepare_destination()
    assert os.stat(d).st_mode & 0o777 == 0o700


@pytest.mark.parametrize("mauvais", ["/", "/etc/x", "/usr", "/proc/1", "/tmp/x", "~"])  # noqa: S108  (refused, never created)
def test_dossier_refuse(lieu, capsys, mauvais):
    with pytest.raises(SystemExit):
        m.dossier(mauvais)
    assert json.loads(capsys.readouterr().out)["ok"] is False


def test_noms_de_disques():
    assert m.nom_local("d2/t01.flac") == "d2 - t01.flac"
    assert "/" not in m.nom_local("../../x.flac") and not m.nom_local("../../x.flac").startswith(".")


def test_dossier_reglage(lieu, tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(m, "dossier_permis", lambda c: True)  # tmp_path is under /tmp, refused outside tests
    with pytest.raises(SystemExit):
        m.dossier(str(tmp_path / "ailleurs"))
    assert json.loads(capsys.readouterr().out)["dossier"] == str(tmp_path / "ailleurs")
    with pytest.raises(SystemExit):
        m.dossier("relatif/x")
    assert json.loads(capsys.readouterr().out)["ok"] is False


# importing a purchase
def test_boutiques(tmp_path):
    tab = tmp_path / "zone.tab"
    tab.write_text("# x\nFR\t+4852+00220\tEurope/Paris\nMQ\t+1436-06105\tAmerica/Martinique\nGB\t+513030-0000731\tEurope/London\n")
    assert m.pays({"TZ": "Europe/Paris"}, table=tab) == "fr"
    assert m.pays({"TZ": "America/Martinique"}, table=tab) == "fr"
    assert m.pays({"TZ": "", "LANG": "en_GB.UTF-8"}, localtime="/nonexistent", table=tab) == "gb"
    assert m.pays({}, localtime="/nonexistent", table=tab) == "us"
    u = m.adresse_boutique("bandcamp", "A & B", "C/D?e")
    assert u.startswith("https://bandcamp.com/search?item_type=a&q=") and "&" not in u.split("q=", 1)[1] and "?" not in u.split("q=", 1)[1]
    assert m.adresse_boutique("qobuz", "", "X").startswith("https://www.qobuz.com/")


def test_correspondance():
    t = {"artiste": "Test Band", "album": "Night Set (Deluxe)", "titre": "x"}
    assert m.correspond(t, "Test Band", "Night Set")
    assert m.correspond(t, "", "night set")
    assert not m.correspond(t, "Test Band", "Day Set")
    assert not m.correspond(t, "Other", "Night Set")
    assert not m.correspond(None, "Test Band", "Night Set")
    assert not m.correspond({"artiste": "", "album": "", "titre": ""}, "", "Night Set")


def fait_zip(chemin, membres):
    with zipfile.ZipFile(chemin, "w", zipfile.ZIP_DEFLATED) as z:
        for nom, octets in membres:
            z.writestr(nom, octets)
    return chemin


def test_zip_bon_et_traversee(lieu, tmp_path):
    f = flac(tmp_path / "x.flac").read_bytes()
    z = fait_zip(tmp_path / "a.zip", [("../../evil.flac", f), ("Night Set/cover.jpg", b"\xff\xd8\xff" + b"0" * 64), ("/abs/notes.txt", b"hello"), ("run.sh", b"#!/bin/sh")])
    lieu["dest"].mkdir(mode=0o700)
    faits = m.importe_zip(str(z), "Test Band", "Night Set", str(lieu["dest"]))
    assert sorted(os.path.basename(x) for x in faits) == ["cover.jpg", "evil.flac"]
    for x in faits:
        assert os.path.realpath(x).startswith(str(lieu["dest"] / "Test Band" / "Night Set") + "/")
    assert not (tmp_path / "evil.flac").exists() and not list(lieu["dest"].rglob("*.txt")) and not list(lieu["dest"].rglob("*.sh"))
    assert not list(lieu["dest"].glob(".import-*"))


def test_zip_mauvais_album(lieu, tmp_path):
    f = flac(tmp_path / "x.flac", album="Something Else").read_bytes()
    z = fait_zip(tmp_path / "a.zip", [("01.flac", f)])
    lieu["dest"].mkdir(mode=0o700)
    assert m.importe_zip(str(z), "Test Band", "Night Set", str(lieu["dest"])) == []
    assert not list(lieu["dest"].rglob("*.flac"))


def test_zip_bombe_et_nombre(lieu, tmp_path, monkeypatch):
    lieu["dest"].mkdir(mode=0o700)
    z = fait_zip(tmp_path / "b.zip", [("01.flac", b"\0" * (20 << 20))])  # taux ~1000:1
    assert m.importe_zip(str(z), "Test Band", "Night Set", str(lieu["dest"])) == []
    monkeypatch.setattr(m, "ZIP_MAX_MEMBRES", 3)
    z = fait_zip(tmp_path / "c.zip", [("%d.flac" % i, os.urandom(64)) for i in range(5)])
    assert m.importe_zip(str(z), "Test Band", "Night Set", str(lieu["dest"])) == []
    assert not list(lieu["dest"].rglob("*.flac"))


def test_guet_seulement_les_arrivees(lieu, tmp_path):
    """A file already there is left alone; a matching file that arrives is imported;
    one that does not match is ignored, and so is a .txt."""
    deja = flac(lieu["nav"] / "deja.flac")  # there before the click
    hors = tmp_path / "hors"
    hors.mkdir()
    t = threading.Thread(target=m.guet, args=("Test Band", "Night Set", 10))
    t.start()
    time.sleep(0.7)
    flac(hors / "bon.flac", titre="Good")
    os.rename(hors / "bon.flac", lieu["nav"] / "bon.flac")  # comme un navigateur : .part puis renommage
    flac(lieu["nav"] / "autre.flac", album="Other Album")  # written in place, another album
    (lieu["nav"] / "lisez.txt").write_text("x")
    os.utime(deja)  # touching is not arriving
    fin = time.monotonic() + 9
    etat = lieu["taches"] / "achat.json"
    while time.monotonic() < fin:
        d = json.loads(etat.read_text()) if etat.exists() else {}
        if d.get("etat") == "importe":
            break
        time.sleep(0.2)
    t.join(timeout=12)
    importes = sorted(p.name for p in lieu["dest"].rglob("*") if p.is_file())
    assert importes == ["bon.flac"]
    assert (lieu["dest"] / "Test Band" / "Night Set" / "bon.flac").stat().st_mode & 0o777 == 0o600
    assert (lieu["nav"] / "deja.flac").exists() and (lieu["nav"] / "bon.flac").exists()  # no file taken from the browser
    assert json.loads(etat.read_text())["importes"] == ["bon.flac"]


# tasks
def test_taches_interrompues_et_pid_verifie(lieu):
    m.dossier_prive(lieu["taches"])
    t = {"n": 7, "id": "x", "etat": "en_cours", "pid": os.getpid(), "fichiers": []}  # this PID is not a worker
    (lieu["taches"] / "7.json").write_text(json.dumps(t))
    (lieu["taches"] / "../../evil.json").write_text("{}")
    (lieu["taches"] / "x.json").write_text("{}")
    d = m.taches_lues()
    assert [x["n"] for x in d] == [7] and d[0]["etat"] == "interrompu"


def test_fichier_sha1_et_part(lieu, tmp_path, monkeypatch):
    """A simulated transfer: .part then rename; a wrong checksum deletes the .part and raises."""
    corps = b"fLaC" + os.urandom(4096)

    class Rep(io.BytesIO):
        status = 200

        def __enter__(self):
            return self

        def __exit__(self, *a):
            return False

    monkeypatch.setattr(m, "ouvre", lambda *a, **k: Rep(corps))
    rep = tmp_path / "concert"
    rep.mkdir()
    chemin = tmp_path / "t.json"
    import hashlib

    bon = {"nom": "d1t01.flac", "taille": len(corps), "sha1": hashlib.sha1(corps, usedforsecurity=False).hexdigest(), "fait": 0, "etat": "attente"}
    t = {"id": "x", "fichiers": [bon]}
    m.un_fichier(t, bon, str(rep), chemin, tmp_path / "jamais")
    assert bon["etat"] == "fini" and (rep / "d1t01.flac").read_bytes() == corps and not (rep / "d1t01.flac.part").exists()
    faux = dict(bon, nom="d1t02.flac", sha1="0" * 40, etat="attente")
    with pytest.raises(ValueError, match="sha1"):
        m.un_fichier({"id": "x", "fichiers": [faux]}, faux, str(rep), chemin, tmp_path / "jamais")
    assert not (rep / "d1t02.flac").exists() and not (rep / "d1t02.flac.part").exists()
    mauvais = dict(bon, nom="run.sh", etat="attente")
    m.un_fichier({"id": "x", "fichiers": [mauvais]}, mauvais, str(rep), chemin, tmp_path / "jamais")
    assert mauvais["etat"] == "refuse" and not (rep / "run.sh").exists()


def test_rien_de_shutil_sur_le_navigateur():
    """The code never lists the browser folder: no listdir, glob or scandir on it."""
    src = (ICI / "scripts" / "archive.py").read_text()
    corps = src.split("def dossier_navigateur")[1].split("\ndef achat")[0]
    corps += src.split("def guet")[1].split("\ndef prepare_dest_silencieux")[0]
    for interdit in ("listdir", "scandir", "glob", "iterdir", "os.walk"):
        assert interdit not in corps
    assert shutil.which("ffmpeg")


def test_zip_with_two_discs_keeps_both_first_tracks(tmp_path):
    flac(tmp_path / "a.flac", titre="Disc one", duree="0.5")
    flac(tmp_path / "b.flac", titre="Disc two", duree="0.8")
    z = tmp_path / "album.zip"
    with zipfile.ZipFile(z, "w") as f:
        f.write(tmp_path / "a.flac", "CD1/01.flac")
        f.write(tmp_path / "b.flac", "CD2/01.flac")
    dest = tmp_path / "dest"
    dest.mkdir()
    done = m.importe_zip(str(z), "Test Band", "Night Set", str(dest))
    assert sorted(os.path.basename(p) for p in done) == ["01 (2).flac", "01.flac"]
    assert len({Path(p).read_bytes() for p in done}) == 2


def test_import_never_overwrites(tmp_path):
    source, dest = tmp_path / "01.flac", tmp_path / "dest"
    kept = dest / "Band" / "Album" / "01.flac"
    kept.parent.mkdir(parents=True)
    kept.write_bytes(b"mine")
    source.write_bytes(b"other")
    new = m.importe_audio(str(source), "Band", "Album", str(dest))
    assert kept.read_bytes() == b"mine" and Path(new).read_bytes() == b"other"
    assert m.importe_audio(str(source), "Band", "Album", str(dest)) == new  # same bytes: no third copy


def test_short_title_must_match_exactly():
    tags = {"artiste": "Test Band", "album": "Gold Rush Stories", "titre": ""}
    assert not m.correspond(tags, "Test Band", "Go")
    assert m.correspond(dict(tags, album="Go"), "Test Band", "Go")


class Answer(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


@pytest.mark.parametrize("body", [b"[1, 2]", b'"text"'])
def test_answer_that_is_not_an_object(monkeypatch, body):
    monkeypatch.setattr(m, "ouvre", lambda url: Answer(body))
    with pytest.raises(ValueError):
        m.json_de("https://archive.org/metadata/x")


def test_wrong_field_types_do_not_lose_the_concert(monkeypatch):
    files = [{"name": "a.mp3", "format": "VBR MP3", "bitrate": "lots", "size": []}, "junk"]
    monkeypatch.setattr(m, "json_de", lambda url: {"metadata": {"title": "Show", "collection": 3}, "files": files})
    _, titres = m.fiche("some-show")
    assert [t["id"] for t in titres] == ["some-show/a.mp3"]
    assert titres[0]["q"]["k"] == 0


def test_answer_with_a_list_for_metadata_is_an_error_not_a_crash(monkeypatch, capsys):
    monkeypatch.setattr(m, "json_de", lambda url: {"metadata": [1], "files": "x"})
    with pytest.raises(SystemExit):
        m.fiche("some-show")
    assert json.loads(capsys.readouterr().out) == {"ok": False, "erreur": "not found"}
