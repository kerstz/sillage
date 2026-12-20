"""library.py: index, incremental update, permissions, hostile names, playlists, lyrics, ids. Files are generated."""

import json
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path

import pytest

ICI = Path(__file__).resolve().parent.parent
SCRIPT = ICI / "scripts" / "library.py"


@pytest.fixture
def env(tmp_path, music_files):
    musique = tmp_path / "musique"
    shutil.copytree(music_files, musique)
    home = tmp_path / "home"
    home.mkdir()
    e = {"PATH": "/usr/bin", "HOME": str(home), "SILLAGE_DONNEES": str(tmp_path / "donnees"), "SILLAGE_CACHE": str(tmp_path / "cache"), "XDG_RUNTIME_DIR": str(tmp_path / "run")}

    def run(*a, ok=True):
        r = subprocess.run([sys.executable, "-I", str(SCRIPT), *a], env=e, capture_output=True, text=True, timeout=60)
        d = json.loads(r.stdout.strip().splitlines()[-1])
        if ok:
            assert d.get("ok") is True, (a, r.stdout, r.stderr)
        return d

    assert run("dossier", str(musique))["dossier"] == str(musique)
    return run, tmp_path, musique


def test_index_puis_difference(env):
    run, _, musique = env
    d = run("indexer")
    assert d["titres"] == 9 and d["lus"] == 10  # the unreadable faux.flac is read once and kept as such
    assert run("indexer")["lus"] == 0  # no change, no file read again
    os.utime(musique / "Misc" / "plain.wav", ns=(1, 1))
    assert run("indexer")["lus"] == 1  # one file touched, one read again


def test_droits_prives(env):
    run, tmp, _ = env
    run("indexer")
    for p in [tmp / "cache", tmp / "cache" / "pochettes", tmp / "donnees"]:
        assert stat.S_IMODE(p.stat().st_mode) == 0o700, p
    for p in [tmp / "cache" / "index.json", tmp / "donnees" / "reglages.json", *(tmp / "cache" / "pochettes").iterdir()]:
        assert stat.S_IMODE(p.stat().st_mode) == 0o600, p


def test_qualite_reelle_jamais_supposee(env):
    run, _, _ = env
    run("indexer")
    q = {t["title"]: t["q"] for t in run("titres")["items"]}
    assert q["Last Train North"] == {"f": "FLAC", "b": 24, "r": 96000, "k": q["Last Train North"]["k"]}
    assert q["Slow Weather"]["f"] == "ALAC" and q["Slow Weather"]["b"] == 16
    assert q["Paper Moons"]["f"] == "AAC" and q["Paper Moons"].get("b", 0) == 0 and 240 <= q["Paper Moons"]["k"] <= 270
    assert q["Copper Rooms"]["f"] == "MP3"


def test_noms_hostiles_en_texte_brut(env):
    run, _, _ = env
    run("indexer")
    titres = run("titres")["items"]
    for t in titres:
        for champ in ("title", "sub", "album"):
            assert not any(ord(c) < 32 or 0x202A <= ord(c) <= 0x202E or 0x2066 <= ord(c) <= 0x2069 for c in t[champ]), t
    assert any(t["sub"] == "--ao=null" for t in titres)  # kept as written, never an option
    assert any("$(id)" in t["p"] for t in titres)  # path unchanged (given to mpv as JSON)


def test_liste_m3u_ne_sort_pas_de_l_index(env):
    run, _, _ = env
    run("indexer")
    listes = run("listes")["items"]
    assert len(listes) == 1
    d = run("liste", listes[0]["id"])
    assert len(d["items"]) == 2  # /etc/passwd and the http address are ignored
    assert all(t["p"].startswith("/") and "passwd" not in t["p"] for t in d["items"])


def test_paroles_lrc_synchro(env):
    run, _, _ = env
    run("indexer")
    t = next(t for t in run("titres")["items"] if t["title"] == "Last Train North")
    d = run("paroles", t["id"])
    assert d["synchro"] is True and d["lignes"][0]["t"] == 0.5
    assert d["lignes"][2]["l"] == "<b>You said</b> the north was further then"  # plain text, never HTML


def test_artistes_et_tri(env):
    run, _, _ = env
    run("indexer")
    noms = [a["sub"] for a in run("albums")["items"]]
    assert noms == sorted(noms, key=str.casefold)
    ar = run("artistes")["items"]
    hl = next(a for a in ar if a["title"] == "Harbour Lights")
    d = run("artiste", hl["id"])
    assert [a["title"] for a in d["albums"]] == ["Night Ferry"] and len(d["items"]) == 2


def test_ids_et_dossier_valides(env):
    run, _, _ = env
    assert run("album", "../../etc", ok=False)["erreur"] == "bad id"
    assert run("liste", "f" + "0" * 15 + "x", ok=False)["erreur"] == "bad id"
    assert run("dossier", "relatif/x", ok=False)["ok"] is False
    assert run("dossier", "/nonexistent/x", ok=False)["ok"] is False


def test_reprise(env):
    run, tmp, _ = env
    assert run("reprise", ok=False)["ok"] is False
    etat = {"src": "files", "items": [{"id": "f" + "1" * 15, "title": "x"}], "index": 0, "time": 12}
    run("reprise", "ecrire", json.dumps(etat))
    assert run("reprise", ok=False) == etat
    assert stat.S_IMODE((tmp / "donnees" / "reprise.json").stat().st_mode) == 0o600
    assert run("reprise", "ecrire", '{"src": "ailleurs"}', ok=False)["ok"] is False
    assert run("reprise", "ecrire", "x" * 130_000, ok=False)["ok"] is False


def test_dossier_vide_vide_l_index(env):
    run, tmp, _ = env
    run("indexer")
    vide = tmp / "vide"
    vide.mkdir()
    run("dossier", str(vide))
    assert run("indexer")["titres"] == 0
    assert run("albums")["items"] == []
    assert list((tmp / "cache" / "pochettes").iterdir()) == []  # the old folder's covers are gone


def test_changer_de_dossier_garde_les_autres_reglages(env):
    run, tmp, musique = env
    f = tmp / "donnees" / "reglages.json"
    f.write_text(json.dumps({"dossier": str(musique), "telechargements": str(tmp / "dl")}))
    autre = tmp / "autre"
    autre.mkdir()
    run("dossier", str(autre))
    assert json.loads(f.read_text()) == {"dossier": str(autre), "telechargements": str(tmp / "dl")}


def test_write_error_is_answered_in_json(env):
    run, tmp, _ = env
    (tmp / "donnees" / "volume").mkdir()  # the file cannot be replaced
    d = run("volume", "50", ok=False)
    assert d["ok"] is False and d["erreur"]
    assert [p.name for p in (tmp / "donnees").glob("volume.*")] == []  # no temporary file left


def test_index_without_mutagen(env):
    run, tmp, _ = env
    code = "import sys, runpy; sys.modules['mutagen'] = None; sys.argv = [sys.argv[1], 'indexer']; runpy.run_path(sys.argv[0], run_name='__main__')"
    env_ = {"PATH": "/usr/bin", "HOME": str(tmp / "home"), "SILLAGE_DONNEES": str(tmp / "donnees"), "SILLAGE_CACHE": str(tmp / "cache")}
    r = subprocess.run([sys.executable, "-I", "-c", code, str(SCRIPT)], env=env_, capture_output=True, text=True, timeout=60)
    d = json.loads(r.stdout.strip().splitlines()[-1])
    assert d["ok"] and d["tags"] is False and d["titres"] > 0, r.stderr
    assert run("indexer")["tags"] is True  # installed again: everything is read with tags
