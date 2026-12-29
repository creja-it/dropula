#!/bin/sh
# Memory and CPU of running apps at rest, all over the same 30 seconds.
# usage: scripts/bench.sh PROCESS...    e.g. scripts/bench.sh dropula Dropover Perch
# Memory is the "footprint" Activity Monitor shows, not RSS, which counts what macOS shares between apps.
set -eu
secs=30
secs_of() { ps -o time= -p "$1" | awk -F'[:.]' '{ print ($1 * 60 + $2) * 100 + $3 }'; }
tmp=$(mktemp -d)
one() {
  pid=$(pgrep -x "$1" | head -1) || { echo "$1: not running" > "$tmp/$1"; return; }
  app=$(ps -o comm= -p "$pid" | sed 's|/Contents/MacOS/.*||')
  a=$(secs_of "$pid")
  sleep $secs
  b=$(secs_of "$pid")
  mem=$(footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([^(]*\) (.*/\1/p' | head -1)
  threads=$(ps -M -p "$pid" | tail -n +2 | wc -l | tr -d ' ')
  size=$(du -sk "$app" | cut -f1)
  printf '%-10s memory %-8s cpu %s ms in %ss   threads %s   on disk %s KB   up %s\n' \
    "$1" "$mem" $(( (b - a) * 10 )) $secs "$threads" "$size" "$(ps -o etime= -p "$pid" | tr -d ' ')" > "$tmp/$1"
}
for p in "$@"; do one "$p" & done
wait
for p in "$@"; do cat "$tmp/$p"; done
rm -r "$tmp"
