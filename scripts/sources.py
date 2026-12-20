#!/usr/bin/env python3
"""Which music sources are on, and which plugins provide the optional ones.

Reads ~/.config/sillage/sources.json and plugins/*/manifest.json, prints one JSON object:
{"enabled": {id: bool}, "plugins": [{"id", "name", "component", "properties"}]}
A missing or invalid settings file means the defaults. A plugin that is off is not listed.
"""

import json
import os
import re
import sys
from pathlib import Path

DEFAULTS = {"apple": True, "files": True, "archive": True, "youtube": False, "soundcloud": False}
BUILT_IN = ("apple", "files", "archive")
ID = re.compile(r"^[a-z][a-z0-9_-]{0,31}$")
LIMIT = 65536


def config_home():
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "sillage"


def read_json(path):
    try:
        with open(path, "rb") as f:
            raw = f.read(LIMIT + 1)
        return json.loads(raw) if len(raw) <= LIMIT else None
    except (OSError, ValueError, RecursionError):
        return None


def enabled(path):
    """The settings, key by key: anything that is not a boolean under a valid id is ignored."""
    out = dict(DEFAULTS)
    data = read_json(path)
    if isinstance(data, dict):
        for key, value in data.items():
            if ID.match(key) and isinstance(value, bool):
                out[key] = value
    return out


def plugins(root, on):
    found, seen = [], set(BUILT_IN)
    for manifest in sorted(Path(root).glob("*/manifest.json")):
        data = read_json(manifest)
        if not isinstance(data, dict) or data.get("api") != 1 or not isinstance(data.get("sources"), list):
            continue
        folder = manifest.parent.resolve()
        for entry in data["sources"]:
            if not isinstance(entry, dict):
                continue
            key, name, component = entry.get("id"), entry.get("name"), entry.get("component")
            if not (isinstance(key, str) and ID.match(key) and key not in seen and on.get(key) is True):
                continue
            if not (isinstance(name, str) and 0 < len(name) <= 40 and isinstance(component, str)):
                continue
            target = (folder / component).resolve()
            if target.parent != folder or target.suffix != ".qml" or not target.is_file():
                continue
            props = entry.get("properties")
            seen.add(key)
            found.append({"id": key, "name": name, "component": target.as_uri(), "properties": props if isinstance(props, dict) else {}})
    return found


def main():
    if sys.argv[1:2] in (["-h"], ["--help"]):
        print(__doc__.strip())
        return
    root = sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "plugins"
    on = enabled(config_home() / "sources.json")
    print(json.dumps({"enabled": on, "plugins": plugins(root, on)}))


if __name__ == "__main__":
    main()
