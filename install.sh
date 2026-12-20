#!/bin/sh
# Sillage installer. Current user only, no root, no network.
# It writes, and later removes, only the files listed below.
set -eu

MODULE_FILES="
Backdrop.qml FolderRow.qml MusicCover.qml MusicPlaying.qml MusicRow.qml MusicSheet.qml MusicTile.qml
Paths.qml PlayerBar.qml Sillage.qml Theme.qml Tr.qml shell.qml
lang/fr.js
services/Music.qml services/MusicApple.qml services/MusicArchive.qml services/MusicFiles.qml services/Sources.qml
ui/Bars.qml ui/CircleButton.qml ui/Empty.qml ui/Field.qml ui/FocusRing.qml ui/Icon.qml ui/Label.qml
  ui/LoggedProcess.qml ui/PillButton.qml ui/Segments.qml ui/Shadow.qml ui/Slide.qml ui/Spinner.qml
"
DATA_FILES="
engine/engine.py engine/ctl.py
scripts/library.py scripts/archive.py scripts/sources.py
plugins/web/manifest.json plugins/web/web.py plugins/web/WebSource.qml
LICENSE NOTICE.md
"

usage() {
    cat <<'TEXT'
Usage: ./install.sh [--name NAME] [--dry-run] [--uninstall]

  --name NAME   Quickshell config folder to install into (default: sillage)
  --dry-run     print what would happen, change no file
  --uninstall   remove the installed files; your library, downloads and
                Apple session are kept
TEXT
}

fail() {
    echo "install.sh: $1" >&2
    exit 1
}

name=sillage
dry=0
remove=0
while [ $# -gt 0 ]; do
    case $1 in
        --dry-run) dry=1 ;;
        --uninstall) remove=1 ;;
        --name)
            [ $# -ge 2 ] || fail "--name needs a value"
            name=$2
            shift
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *) fail "unknown option: $1 (see --help)" ;;
    esac
    shift
done

case $name in
    "" | . | .. | -* | *[!A-Za-z0-9._-]*) fail "invalid name: use letters, digits, dot, dash, underscore" ;;
esac
[ "$(id -u)" -ne 0 ] || fail "run it as your own user, not as root"
[ -n "${HOME:-}" ] || fail "HOME is not set"

src=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
config=${XDG_CONFIG_HOME:-$HOME/.config}
data=${XDG_DATA_HOME:-$HOME/.local/share}/sillage
module=$config/quickshell/$name/sillage

# A linked folder usually points at a checkout: writing or removing through it
# would change files this script does not own.
for dir in "$config/quickshell/$name" "$module" "$module/lang" "$module/services" "$module/ui" \
    "$data" "$data/engine" "$data/scripts" "$data/plugins" "$data/plugins/web"; do
    [ ! -L "$dir" ] || fail "$dir is a symbolic link, no file was changed"
done

run() {
    if [ "$dry" -eq 1 ]; then
        echo "would run: $*"
    else
        "$@"
    fi
}

if [ "$remove" -eq 1 ]; then
    for f in $MODULE_FILES; do
        run rm -f -- "$module/$f"
    done
    for f in $DATA_FILES; do
        run rm -f -- "$data/$f"
    done
    # rmdir only removes empty folders, so anything of yours stays.
    for dir in "$module/lang" "$module/services" "$module/ui" "$module" "$config/quickshell/$name" \
        "$data/engine" "$data/scripts" "$data/plugins/web" "$data/plugins" "$data"; do
        if [ "$dry" -eq 1 ]; then
            echo "would remove if empty: $dir"
        else
            rmdir -- "$dir" 2>/dev/null || :
        fi
    done
    [ "$dry" -eq 1 ] || echo "Sillage removed. Kept, if present: your data in $data, $config/sillage, ${XDG_CACHE_HOME:-$HOME/.cache}/sillage and $HOME/Music/Sillage."
    exit 0
fi

# Check every source before writing the first file.
for f in $MODULE_FILES; do
    [ -f "$src/quickshell/sillage/$f" ] || fail "missing file in this checkout: quickshell/sillage/$f"
done
for f in $DATA_FILES; do
    [ -f "$src/$f" ] || fail "missing file in this checkout: $f"
done

for f in $MODULE_FILES; do
    run install -D -m 644 -- "$src/quickshell/sillage/$f" "$module/$f"
done
for f in $DATA_FILES; do
    case $f in
        *.py) mode=755 ;;
        *) mode=644 ;;
    esac
    run install -D -m "$mode" -- "$src/$f" "$data/$f"
done
run chmod 700 "$data"

for tool in qs python3 mpv setpriv; do
    command -v "$tool" >/dev/null 2>&1 || echo "note: '$tool' was not found in PATH"
done
[ "$dry" -eq 1 ] || printf 'Installed. Start it with:\n  qs -p "%s"\n' "$module"
