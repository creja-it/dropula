#!/bin/sh
# All the tests. $1: where to leave the pictures of the shelf; a temporary folder by default.
set -eu
cd "$(dirname "$0")/.."
command -v blood >/dev/null || PATH="$HOME/.blood/bin:$PATH"
out=${1:-$(mktemp -d)}
blood test
clang -fobjc-arc -Os -Wall native/tests/bridge.m -o "$out/bridge" -framework AppKit -framework QuartzCore \
  -framework ImageIO -framework ServiceManagement
"$out/bridge" "$out"
