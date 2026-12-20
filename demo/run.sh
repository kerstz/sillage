#!/bin/sh
# Opens the window against the fake engine, in a throwaway folder: none of your
# files is read and the network is not used.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sillage-demo.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM
mkdir -p "$tmp/config/sillage" "$tmp/data" "$tmp/cache" "$tmp/home"
printf '{"apple": true, "files": false, "archive": false}\n' > "$tmp/config/sillage/sources.json"
python3 -I "$here/covers.py" "$tmp/covers"
HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" \
SILLAGE_HOME="$root" SILLAGE_ENGINE="$here/fake_engine.py" FAKE_COVERS="$tmp/covers" \
    qs -p "$here"
