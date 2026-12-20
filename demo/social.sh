#!/bin/sh
# Draws assets/social.png (1280 by 640) from assets/icon.svg. Needs rsvg-convert.
set -eu
root=$(dirname "$(cd "$(dirname "$0")" && pwd)")
tmp=$(mktemp "${TMPDIR:-/tmp}/sillage-social.XXXXXX")
trap 'rm -f "$tmp"' EXIT
icon=$(base64 -w0 "$root/assets/icon.svg")
cat > "$tmp" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1280" height="640">
  <rect width="1280" height="640" fill="#000"/>
  <image x="540" y="108" width="200" height="200" xlink:href="data:image/svg+xml;base64,$icon"/>
  <text x="640" y="434" text-anchor="middle" font-family="system-ui, sans-serif" font-weight="600" font-size="92" fill="#f5f5f7">Sillage</text>
  <text x="640" y="510" text-anchor="middle" font-family="system-ui, sans-serif" font-size="32" fill="#a1a1a6">A music window for Quickshell.</text>
</svg>
SVG
rsvg-convert "$tmp" -o "$root/assets/social.png"
