#!/bin/sh
# Redraws assets/icon.icns.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
mkdir -p "$tmp/icon.iconset" assets
clang -fobjc-arc scripts/icon.m -o "$tmp/icon" -framework AppKit
"$tmp/icon" "$tmp/icon.iconset"
rm -f "$tmp/icon.iconset/icon_64x64.png" "$tmp/icon.iconset/icon_32x32@2x@2x.png"
iconutil -c icns "$tmp/icon.iconset" -o assets/icon.icns
rm -r "$tmp"
