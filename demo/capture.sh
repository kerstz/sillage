#!/usr/bin/env bash
# Takes the screenshots of assets/ on a virtual screen, at twice the size: your
# own screen is never touched. Needs Xvfb, ImageMagick and dbus-run-session.
# Usage: demo/capture.sh [folder] [name...]
# To look at other states: SHOT_SIZE=860x560, SHOT_LANG=fr, SHOT_POINTER=600,400,
# SHOT_PAGE=downloads, SHOT_SIGNED_OUT=1.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$(dirname "$here")/assets}
shift || true
only=" $* "
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sillage-shot.XXXXXX")
xvfb=
cleanup() { [ -n "$xvfb" ] && kill "$xvfb" 2>/dev/null || true; rm -rf "$tmp"; }
trap cleanup EXIT INT TERM
mkdir -p "$out" "$tmp/run"
chmod 700 "$tmp/run"

# The window, then the image around it, in pixels.
size=${SHOT_SIZE:-1200x750}
w=$((${size%x*} * 2)) h=$((${size#*x} * 2))
W=$((w + 480)) H=$((h + 480))

# Xvfb picks a free display itself, so two captures can run side by side.
Xvfb -displayfd 3 -noreset -screen 0 "${w}x${h}x24" -nolisten tcp 3>"$tmp/display" >/dev/null 2>&1 &
xvfb=$!
for _ in $(seq 50); do [ -s "$tmp/display" ] && break; sleep 0.1; done
n=$(cat "$tmp/display")

# The pointer waits in the top left corner, so nothing is lit under it. Xvfb
# keeps it inside 1280 by 1024, so it cannot wait outside the window.
park() {
    DISPLAY=":$n" python3 -I - "$1" "$2" <<'PY'
import ctypes, sys
x = ctypes.CDLL("libX11.so.6")
x.XOpenDisplay.restype = ctypes.c_void_p
d = ctypes.c_void_p(x.XOpenDisplay(None))
x.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
x.XDefaultRootWindow.restype = ctypes.c_ulong
x.XWarpPointer.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong] + [ctypes.c_int] * 2 + [ctypes.c_uint] * 2 + [ctypes.c_int] * 2
x.XWarpPointer(d, 0, x.XDefaultRootWindow(d), 0, 0, 0, 0, int(sys.argv[1]), int(sys.argv[2]))
x.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
x.XSync(d, 0)
PY
}

# The grounds: black with a trace of the accent behind the window, or pale grey.
magick -size "${W}x${H}" xc:black \( -size "${W}x${H}" radial-gradient:'#ff5533-#000000' -evaluate multiply 0.16 \) \
    -compose screen -composite "$tmp/dark.png"
magick -size "${W}x${H}" xc:'#f5f5f7' "$tmp/light.png"
magick -size "${w}x${h}" xc:black -fill white -draw "roundrectangle 0,0 $((w - 1)),$((h - 1)) 32,32" "$tmp/mask.png"

# name, page, theme, words (1 or 0)
shot() {
    local name=$1 page=$2 theme=$3 words=${4:-1} log="$tmp/$1.log" deep=60
    [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
    park 0 0
    env -i PATH="$PATH" LANG=C.UTF-8 DISPLAY=":$n" QT_QPA_PLATFORM=xcb XDG_RUNTIME_DIR="$tmp/run" TMPDIR="$tmp" \
        PULSE_SERVER=unix:/nonexistent PIPEWIRE_REMOTE=/nonexistent FAKE_LYRICS="$words" FAKE_SIGNED_OUT="${SHOT_SIGNED_OUT:-0}" \
        SILLAGE_DEMO_SIZE="$size" SILLAGE_DEMO_PAGE="${SHOT_PAGE:-$page}" SILLAGE_THEME="$theme" SILLAGE_LANG="${SHOT_LANG:-en}" SILLAGE_SCALE=2 \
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
    if [ -n "${SHOT_POINTER:-}" ]; then park "$((${SHOT_POINTER%,*} * 2))" "$((${SHOT_POINTER#*,} * 2))"; fi
    sleep 1
    import -display ":$n" -window root "$tmp/raw.png"
    kill -- "-$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    [ "$theme" = light ] && deep=30
    # Corners of 16 px, a hairline on the edge, a wide soft shadow.
    magick "$tmp/raw.png" "$tmp/mask.png" -alpha off -compose CopyOpacity -composite \
        -compose over -fill none -stroke "$([ "$theme" = light ] && echo '#00000020' || echo '#ffffff24')" -strokewidth 2 \
        -draw "roundrectangle 1,1 $((w - 2)),$((h - 2)) 31,31" "$tmp/window.png"
    magick "$tmp/window.png" \( +clone -background black -shadow "${deep}x60+0+44" \) +swap \
        -background none -layers merge +repage "$tmp/lifted.png"
    magick "$tmp/$theme.png" "$tmp/lifted.png" -gravity center -geometry +0+22 -compose over -composite \
        -resize 2400x -depth 8 -strip -define png:exclude-chunks=all -define png:compression-level=9 "PNG24:$out/$name.png"
    if command -v optipng >/dev/null; then optipng -quiet -strip all -o2 "$out/$name.png"; fi
    grep -E "WARN|ERROR" "$log" | grep -v ServerNotFoundError | sed "s/^/$name: /" >&2 || true
    echo "$out/$name.png"
}

shot hero-dark album dark
shot hero-light album light
shot home-dark home dark
shot home-light home light
shot playing-dark playing dark 0
shot playing-light playing light 0
shot lyrics playing dark
shot library-dark library dark
shot library-light library light

# Both themes in one picture: the light half, then the dark half.
if [ "$only" = "  " ] || [[ $only == *" themes "* ]]; then
    magick \( "$out/home-light.png" -gravity west -crop 50%x100%+0+0 +repage \) \
        \( "$out/home-dark.png" -gravity east -crop 50%x100%+0+0 +repage \) +append \
        -depth 8 -strip -define png:exclude-chunks=all -define png:compression-level=9 "PNG24:$out/themes.png"
    if command -v optipng >/dev/null; then optipng -quiet -strip all -o2 "$out/themes.png"; fi
    echo "$out/themes.png"
fi
