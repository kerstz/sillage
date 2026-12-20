#!/bin/sh
# Rebuilds every picture of assets/: the brand from its SVG files, then the
# screenshots of the window on a virtual screen, with a stand-in engine and
# invented data. Your screen, your account and your files are not read.
# Needs rsvg-convert, Xvfb, ImageMagick, dbus-run-session and Quickshell.
# Usage: scripts/regenerer-visuels.sh [brand|shots] [name...]
set -eu
root=$(dirname "$(cd "$(dirname "$0")" && pwd)")
what=${1:-all}
[ $# -gt 0 ] && shift
case $what in
    brand) "$root/demo/social.sh" ;;
    shots) "$root/demo/capture.sh" "$root/assets" "$@" ;;
    all)
        "$root/demo/social.sh"
        "$root/demo/capture.sh" "$root/assets"
        ;;
    *)
        echo "usage: scripts/regenerer-visuels.sh [brand|shots] [name...]" >&2
        exit 2
        ;;
esac
