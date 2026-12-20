"""Optional sources: the settings file, the plugin list, and the web plugin with a fake yt-dlp."""

import importlib.util
import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sources = load("sources", ROOT / "scripts" / "sources.py")
web = load("web", ROOT / "plugins" / "web" / "web.py")

FAKE_YTDLP = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_LOG"
cat <<'JSON'
{"entries": [
 {"url": "https://www.youtube.com/watch?v=abc", "title": "One\\u0007", "uploader": "Band", "duration": 61.5,
  "thumbnails": [{"url": "http://insecure/x.jpg"}, {"url": "https://i.example/x.jpg"}]},
 {"url": "file:///etc/passwd", "title": "refused"},
 {"url": "https://youtu.be/def", "title": "Two"}
]}
JSON
"""


@pytest.fixture
def config(tmp_path, monkeypatch):
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path / "config"))
    folder = tmp_path / "config" / "sillage"
    folder.mkdir(parents=True)
    return folder


def listed(config):
    run = subprocess.run(
        [sys.executable, "-I", str(ROOT / "scripts" / "sources.py"), str(ROOT / "plugins")],
        env={"XDG_CONFIG_HOME": str(config.parent), "PATH": "/usr/bin"},
        capture_output=True,
        text=True,
        check=True,
        timeout=30,
    )
    return json.loads(run.stdout)


def test_defaults_load_no_plugin(config):
    out = listed(config)
    assert out["enabled"] == {"apple": True, "files": True, "archive": True, "youtube": False, "soundcloud": False}
    assert out["plugins"] == []


@pytest.mark.parametrize("text", ["", "{", "[1, 2]", '"youtube"', '{"youtube": "yes"}', '{"youtube": 1}', "x" * 70_000, "[" * 60_000])
def test_invalid_settings_mean_defaults(config, text):
    (config / "sources.json").write_text(text)
    assert sources.enabled(config / "sources.json") == sources.DEFAULTS


def test_only_the_source_turned_on_is_listed(config):
    (config / "sources.json").write_text('{"soundcloud": true}')
    out = listed(config)
    assert [p["id"] for p in out["plugins"]] == ["soundcloud"]
    assert out["plugins"][0]["component"].endswith("/plugins/web/WebSource.qml")


def test_manifest_cannot_leave_its_folder(tmp_path):
    folder = tmp_path / "bad"
    folder.mkdir()
    (tmp_path / "outside.qml").write_text("")
    (folder / "manifest.json").write_text(
        json.dumps({"api": 1, "sources": [{"id": "x", "name": "X", "component": "../outside.qml"}, {"id": "apple", "name": "Fake", "component": "../outside.qml"}]})
    )
    assert sources.plugins(tmp_path, {"x": True, "apple": True}) == []


def test_the_core_does_not_know_the_web_tools():
    core = [*(ROOT / "quickshell").rglob("*.qml"), ROOT / "scripts" / "library.py", ROOT / "scripts" / "sources.py", ROOT / "engine" / "engine.py"]
    for path in core:
        text = path.read_text()
        assert "web.py" not in text, path
        if path.suffix == ".qml":
            assert "yt-dlp" not in text.replace('Tr.t("yt-dlp is not installed")', ""), path


def test_search_with_a_fake_yt_dlp(config, tmp_path, monkeypatch):
    fake = tmp_path / "bin" / "yt-dlp"
    fake.parent.mkdir()
    fake.write_text(FAKE_YTDLP)
    fake.chmod(0o755)
    log = tmp_path / "log"
    monkeypatch.setenv("PATH", f"{fake.parent}:/usr/bin")
    monkeypatch.setenv("FAKE_LOG", str(log))
    out = web.search("youtube", "--exec rm")
    assert out["ok"] is True
    assert out["items"][0] == {"id": "https://www.youtube.com/watch?v=abc", "title": "One", "sub": "Band", "art": "https://i.example/x.jpg", "dur": 61}
    assert [i["title"] for i in out["items"]] == ["One", "Two"]
    args = log.read_text()
    assert "--ignore-config" in args and "cookies" not in args
    assert "-- ytsearch20:--exec rm" in args


def test_search_without_yt_dlp(config, monkeypatch, tmp_path):
    monkeypatch.setenv("PATH", str(tmp_path))
    assert web.search("soundcloud", "x") == {"ok": False, "error": "yt-dlp is not installed"}


def test_cookies_only_from_a_named_file(config, tmp_path):
    assert web.cookies_file() is None
    jar = tmp_path / "cookies.txt"
    jar.write_text("# Netscape HTTP Cookie File\n")
    for bad in ("relative.txt", str(tmp_path), str(tmp_path / "missing"), str(jar) + ",exec=x", 3):
        (config / "web.json").write_text(json.dumps({"cookies_file": bad}))
        assert web.cookies_file() is None, bad
    (config / "web.json").write_text(json.dumps({"cookies_file": str(jar)}))
    assert web.cookies_file() == str(jar)
    command = web.search_command("youtube", "x")
    assert command[command.index("--cookies") + 1] == str(jar)
    assert not any("from-browser" in part for part in command + web.player_command("s"))


def test_player_reads_no_user_configuration(config):
    command = web.player_command("x.sock")
    assert command[0] == "mpv" and "--no-config" in command
    assert "--ytdl-raw-options=ignore-config=" in command


def test_bad_command_line_is_refused():
    assert web.main(["search", "elsewhere", "x"]) == 2
    assert web.main(["rm"]) == 2


def test_source_folder_is_private(config, tmp_path, monkeypatch):
    seen = []
    monkeypatch.setattr(os, "execvp", lambda *a: seen.append(a))
    target = tmp_path / "run" / "web-youtube.sock"
    old = os.umask(0o022)
    try:
        web.main(["player", "youtube", str(target)])
    finally:
        os.umask(old)
    assert seen and target.parent.stat().st_mode & 0o777 == 0o700


def test_endless_output_is_cut():
    with pytest.raises(ValueError):
        web.bounded_output(["yes"], 20, 100_000)
