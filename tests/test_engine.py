"""engine.py: pure functions (TTML lyrics, clock, arguments, country, Widevine). No network, no page."""

import importlib.util
import re
from pathlib import Path
from types import SimpleNamespace

import pytest

ICI = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("engine", ICI / "engine" / "engine.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

TTML = """<tt xmlns="http://www.w3.org/ns/ttml"><body><div>
<p begin="00:00:01.500" end="00:00:03">Hello <span>there</span></p>
<p begin="1:02.25" end="1:04">Second &amp; line</p>
</div></body></tt>"""


def test_horloge():
    assert m.horloge("1:02.5") == 62.5
    assert m.horloge("00:01:02.500") == 62.5
    assert m.horloge("62.5s") == 62.5
    assert m.horloge("x") is None


def test_ttml_synchro_texte_brut():
    d = m.lignes_ttml(TTML)
    assert d["synchro"] is True
    assert [x["t"] for x in d["lignes"]] == [1.5, 62.25]
    assert d["lignes"][1]["l"] == "Second & line"


@pytest.mark.parametrize(
    "hostile",
    [
        '<!DOCTYPE x [<!ENTITY a "b">]><tt>&a;</tt>',
        "<tt>" + "x" * 600_000 + "</tt>",
        "pas du xml",
        None,
    ],
)
def test_ttml_hostile_refuse(hostile):
    assert m.lignes_ttml(hostile)["lignes"] == []


def test_arguments_valides():
    assert m.v_jouer({"kind": "songs", "ids": ["123"], "index": 5})["index"] == 5
    assert m.v_jouer({"kind": "songs", "ids": ["1"], "attente": True, "pos": 99999})["pos"] == 86400
    for mauvais in ({"kind": "x", "ids": ["1"]}, {"ids": []}, {"ids": ["a b"]}, {"ids": ["1"] * 301}, {"ids": ["1"], "index": "3"}, {"ids": ["1"], "index": True}):
        with pytest.raises((ValueError, TypeError)):
            m.v_jouer(mauvais)
    with pytest.raises(ValueError):
        m.v_contenu({"kind": "albums", "id": "../x"})
    assert m.v_contenu({"kind": "albums", "id": "l.abc123"}) == {"kind": "albums", "id": "l.abc123"}


def test_pays_sans_reglage(tmp_path):
    tab = tmp_path / "zone.tab"
    tab.write_text("# c\nDE\t+5230+01322\tEurope/Berlin\nMQ\t+1436-06105\tAmerica/Martinique\n")
    assert m.pays_auto({"TZ": "Europe/Berlin"}, table=str(tab)) == "de"
    assert m.pays_auto({"TZ": ":America/Martinique"}, table=str(tab)) == "fr"  # overseas territory: French storefront
    assert m.pays_auto({"TZ": "Nulle/Part", "LANG": "it_IT.UTF-8"}, table=str(tab)) == "it"
    assert m.pays_auto({"TZ": "Nulle/Part"}, table=str(tab)) == "us"


def fake_cdm(folder, version=None):
    lib = Path(folder) / (version or ".") / m.SUB
    lib.parent.mkdir(parents=True)
    lib.write_bytes(b"\x7fELF" + b"\0" * (2 << 20))
    return str(lib)


def test_widevine_order(tmp_path):
    user = tmp_path / "browser" / "WidevineCdm"
    fake_cdm(user, "4.10.100.0")
    newest = fake_cdm(user, "4.10.3112.0")
    system = fake_cdm(tmp_path / "opt")
    named = fake_cdm(tmp_path / "named")
    patterns = (str(user) + "/*",)
    assert Path(m.cdm_trouve({}, system=(), user=patterns)) == Path(newest)
    assert Path(m.cdm_trouve({}, system=(str(tmp_path / "opt"),), user=patterns)) == Path(system)
    assert m.cdm_trouve({"SILLAGE_WIDEVINE": named}, system=(str(tmp_path / "opt"),), user=patterns) == named
    assert m.cdm_trouve({"SILLAGE_WIDEVINE": str(tmp_path / "missing")}, system=(str(tmp_path / "opt"),), user=patterns) == ""


def test_widevine_refuses_what_is_not_a_library(tmp_path):
    lib = tmp_path / "w" / m.SUB
    lib.parent.mkdir(parents=True)
    lib.write_bytes(b"#!/bin/sh\n" * 300_000)
    assert m.cdm_trouve({"SILLAGE_WIDEVINE": str(tmp_path / "w")}) == ""
    assert m.cdm_trouve({}, system=(), user=()) == ""


def test_version():
    assert m.cdm_version("/a/WidevineCdm/4.10.3112.0/x") == [4, 10, 3112, 0]


def test_only_apple_cookies_persist():
    def cookie(host):
        return SimpleNamespace(origin=SimpleNamespace(host=lambda: host))

    assert m.cookie_autorise(cookie(".apple.com")) is True
    assert m.cookie_autorise(cookie("music.apple.com")) is True
    assert m.cookie_autorise(cookie("apple.com.example.net")) is False
    assert m.cookie_autorise(cookie("notapple.com")) is False


def test_page_messages_carry_the_marker_python_expects():
    source = (Path(__file__).resolve().parent.parent / "engine" / "engine.py").read_text(encoding="utf-8")
    name = re.search(r'^MARQUE = "\\x01(\w+)"', source, re.M).group(1)
    sent = re.findall(r"console\.debug\('\\{1,2}x01(\w+)", source)
    assert len(sent) == source.count("console.debug(") > 0
    assert all(tag.startswith(name) and tag[len(name) :] in ("V", "E", "P", "R") for tag in sent)
