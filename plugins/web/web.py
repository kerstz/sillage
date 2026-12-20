#!/usr/bin/env python3
"""Search and playback for the optional web sources, with yt-dlp and mpv.

    web.py search <youtube|soundcloud> <text>     print {"ok": true, "items": [...]}
    web.py player <youtube|soundcloud> <socket>   become the mpv player listening on <socket>

No cookies are sent unless ~/.config/sillage/web.json names a file: {"cookies_file": "/path/cookies.txt"}.
Browsers are never read. yt-dlp and mpv both run without the user's own configuration files.
The terms of service of the site you use apply to you.
"""

import json
import os
import subprocess
import sys
import threading
from pathlib import Path

SEARCH = {"youtube": "ytsearch20:", "soundcloud": "scsearch20:"}
HOSTS = ("https://www.youtube.com/", "https://youtube.com/", "https://youtu.be/", "https://soundcloud.com/", "https://api.soundcloud.com/", "https://api-v2.soundcloud.com/")

MAX_OUTPUT = 8_000_000


def config_home():
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "sillage"


def cookies_file(path=None):
    """The file the user named, or None. A relative path, a folder or a missing file is refused."""
    path = path or config_home() / "web.json"
    try:
        given = json.loads(Path(path).read_text(encoding="utf-8")).get("cookies_file", "")
    except (OSError, ValueError, AttributeError):
        return None
    if not isinstance(given, str) or not given or any(c in given for c in ",\n\r\0"):
        return None
    return given if os.path.isabs(given) and os.path.isfile(given) else None


def clean(value, limit):
    return "".join(c if c.isprintable() else " " for c in str(value or "")).strip()[:limit]


def item(entry):
    if not isinstance(entry, dict):
        return None
    url = str(entry.get("webpage_url") or entry.get("url") or "")
    if not url.startswith(HOSTS) or len(url) > 2000:
        return None
    art = ""
    thumbs = [t.get("url") for t in entry.get("thumbnails") or [] if isinstance(t, dict)]
    for candidate in [entry.get("thumbnail"), *reversed(thumbs)]:
        if isinstance(candidate, str) and candidate.startswith("https://") and len(candidate) <= 800:
            art = candidate
            break
    duration = entry.get("duration")
    return {
        "id": url,
        "title": clean(entry.get("title"), 200) or url,
        "sub": clean(entry.get("uploader") or entry.get("channel"), 200),
        "art": art,
        "dur": int(duration) if isinstance(duration, (int, float)) and 0 < duration < 86400 else 0,
    }


def search_command(provider, text):
    command = ["yt-dlp", "--ignore-config", "--no-cache-dir", "--no-warnings", "--flat-playlist", "--dump-single-json"]
    jar = cookies_file()
    if jar:
        command += ["--cookies", jar]
    return [*command, "--", SEARCH[provider] + text]


def bounded_output(command, seconds, limit):
    """(exit code, stdout) reading at most limit bytes; a longer or slower program is killed."""
    with subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as p:
        timer = threading.Timer(seconds, p.kill)
        timer.start()
        try:
            out = p.stdout.read(limit + 1)
            if len(out) > limit:
                p.kill()
                raise ValueError("output too long")
        finally:
            timer.cancel()
    return p.returncode, out


def search(provider, text):
    text = clean(text, 200)
    if not text:
        return {"ok": True, "items": []}
    try:
        code, out = bounded_output(search_command(provider, text), 45, MAX_OUTPUT)
        entries = json.loads(out)["entries"]
        if code != 0 or not isinstance(entries, list):
            raise ValueError
    except FileNotFoundError:
        return {"ok": False, "error": "yt-dlp is not installed"}
    except (ValueError, KeyError, TypeError):
        return {"ok": False, "error": "search failed"}
    return {"ok": True, "items": [i for i in map(item, entries) if i]}


def player_command(socket_path):
    command = [
        "mpv",
        "--no-config",
        "--load-scripts=no",
        "--idle=yes",
        "--no-video",
        "--no-terminal",
        "--force-window=no",
        "--audio-display=no",
        "--ytdl=yes",
        "--ytdl-format=bestaudio",
        "--load-unsafe-playlists=no",
        "--input-ipc-server=" + socket_path,
    ]
    options = "ignore-config="
    jar = cookies_file()
    if jar:
        options += ",cookies=" + jar
    command.append("--ytdl-raw-options=" + options)
    mpris = "/usr/lib/mpv-mpris/mpris.so"
    if os.path.isfile(mpris):
        command.append("--script=" + mpris)
    if "1" in (os.environ.get("SILLAGE_MUTE"), os.environ.get("SILLAGE_MUET")):
        command.append("--ao=null")
    return command


def main(argv):
    if len(argv) != 3 or argv[0] not in ("search", "player") or argv[1] not in SEARCH:
        print(json.dumps({"ok": False, "error": "usage: web.py search|player youtube|soundcloud <text|socket>"}))
        return 2
    if argv[0] == "search":
        print(json.dumps(search(argv[1], argv[2])))
        return 0
    path = Path(argv[2])
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    if path.parent.is_symlink() or path.parent.stat().st_uid != os.getuid():
        print("refused socket folder", file=sys.stderr)
        return 1
    path.parent.chmod(0o700)
    path.unlink(missing_ok=True)
    os.umask(0o077)
    command = player_command(str(path))
    os.execvp(command[0], command)  # noqa: S606 (argument list, no shell, on purpose)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
