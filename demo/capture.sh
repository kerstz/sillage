#!/usr/bin/env bash
# Takes the screenshots of assets/ on a virtual screen: your own screen is
# never touched. Needs Xvfb, ImageMagick and dbus-run-session.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$(dirname "$here")/assets}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sillage-shot.XXXXXX")
xvfb=
cleanup() { [ -n "$xvfb" ] && kill "$xvfb" 2>/dev/null || true; rm -rf "$tmp"; }
trap cleanup EXIT INT TERM
mkdir -p "$out" "$tmp/run"
chmod 700 "$tmp/run"

n=190
while [ -e "/tmp/.X11-unix/X$n" ]; do n=$((n + 1)); done
Xvfb ":$n" -screen 0 1440x900x24 -nolisten tcp >/dev/null 2>&1 &
xvfb=$!
sleep 1

# name, page, theme, background behind the window
shot() {
    local name=$1 page=$2 theme=$3 back=$4 log="$tmp/$1.log"
    env -i PATH="$PATH" LANG=C.UTF-8 DISPLAY=":$n" QT_QPA_PLATFORM=xcb XDG_RUNTIME_DIR="$tmp/run" TMPDIR="$tmp" \
        PULSE_SERVER=unix:/nonexistent PIPEWIRE_REMOTE=/nonexistent \
        SILLAGE_DEMO_PAGE="$page" SILLAGE_THEME="$theme" SILLAGE_LANG=en \
        setsid dbus-run-session -- "$here/run.sh" >"$log" 2>&1 &
    local pid=$!
    for _ in $(seq 60); do grep -q "demo ready" "$log" && break; sleep 0.5; done
    if ! grep -q "demo ready" "$log"; then
        echo "capture $name: the demo did not get ready" >&2
        cat "$log" >&2
        kill -- "-$pid" 2>/dev/null || true
        return 1
    fi
    sleep 2
    import -display ":$n" -window root "$tmp/raw.png"
    kill -- "-$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    # rounded corners (12 px), soft shadow, plain background
    magick "$tmp/raw.png" -alpha set \( +clone -alpha transparent -fill white -draw "roundrectangle 0,0 1439,899 12,12" \) \
        -compose DstIn -composite "$tmp/round.png"
    magick "$tmp/round.png" \( +clone -background black -shadow 45x28+0+18 \) +swap -background none -layers merge +repage -strip -define png:exclude-chunks=date,time \
        -background "$back" -gravity center -extent 1600x1060 -flatten -strip "$out/$name.png"
    echo "$out/$name.png"
}

shot hero-dark album dark '#000000'
shot hero-light album light '#f5f5f7'
shot home home dark '#000000'
shot now-playing playing dark '#000000'
shot library library dark '#000000'
