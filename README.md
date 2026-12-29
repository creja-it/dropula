# Dropula

Shake to summon the Count: a small floating shelf for macOS, written in [Blood](https://blood-lang.org) with a thin AppKit bridge.

![The shelf empty, and with five files](docs/preview.png)

- **Call it:** while dragging a file, shake the pointer sideways or hold Shift. Opening the app again, its menu bar icon and `open -a Dropula FILE...` work too.
- **Leave files on it:** files, folders, and pictures dragged from other apps.
- **Take them back:** drag one out, drag them all, or copy them. It is always a copy, and they stay on the shelf until you close it.

Dropula only remembers where files are: it never moves or deletes them. The one exception is its own
copies of pictures that were not files yet, kept for a week in `~/Library/Application Support/Dropula/Received`.
The shelf is empty after a restart. There is no network code, and no permission to grant.

## Light

At rest, just started, over the same 30 seconds on an Apple M5 with macOS 27.0.1 (`scripts/bench.sh`):

| | Dropula 0.1.0 | Perch 1.12.7 |
|---|---|---|
| Memory (footprint) | 15 MB | 38 MB |
| CPU time | 0 ms | 60 ms |
| App on disk | 336 KB | 15.6 MB |
| Download (zip) | 168 KB | 4.7 MB |

With five files on the shelf Dropula takes 19 MB (22 MB peak). Perch does more: clipboard history, conversions, updates.

## Build

macOS 15, Blood 0.0.26 and the Xcode Command Line Tools.

```sh
scripts/bundle.sh && open dist/Dropula.app
scripts/test.sh
```

The inked look comes from [Chouse](https://github.com/creja-it/chouse). `scripts/icon.sh` redraws the icon.

MIT.
