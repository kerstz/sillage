#!/bin/sh
# Draws the pictures of the brand from their SVG sources: the card for shared
# links (1280 by 640) and the app icon as PNG. Needs rsvg-convert.
set -eu
root=$(dirname "$(cd "$(dirname "$0")" && pwd)")
rsvg-convert -w 1280 -h 640 "$root/assets/social.svg" -o "$root/assets/social.png"
rsvg-convert -w 512 -h 512 "$root/assets/icon.svg" -o "$root/assets/icon.png"
if command -v optipng >/dev/null; then
    optipng -quiet -strip all -o2 "$root/assets/social.png" "$root/assets/icon.png"
fi
