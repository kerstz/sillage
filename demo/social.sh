#!/bin/sh
# Draws assets/social.png (1280 by 640) from assets/icon.svg and
# assets/hero-dark.png. Needs rsvg-convert.
set -eu
root=$(dirname "$(cd "$(dirname "$0")" && pwd)")
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sillage-social.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
icon=$(base64 -w0 "$root/assets/icon.svg")
{
    cat <<SVG
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1280" height="640">
  <rect width="1280" height="640" fill="#000"/>
  <image x="72" y="188" width="104" height="104" xlink:href="data:image/svg+xml;base64,$icon"/>
  <text x="68" y="386" font-family="sans-serif" font-weight="700" font-size="84" fill="#f5f5f7">Sillage</text>
  <text x="72" y="440" font-family="sans-serif" font-size="25" fill="#a1a1a6">A music window for Quickshell</text>
SVG
    printf '  <image x="440" y="0" width="1200" height="825" xlink:href="data:image/png;base64,'
    base64 -w0 "$root/assets/hero-dark.png"
    printf '"/>\n</svg>\n'
} > "$tmp/social.svg"
# A bare environment: the font is the plain one, as in the other pictures.
env -i PATH="$PATH" HOME="$tmp" rsvg-convert --unlimited "$tmp/social.svg" -o "$root/assets/social.png"
if command -v optipng >/dev/null; then optipng -quiet -strip all -o2 "$root/assets/social.png"; fi
