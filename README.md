<img src="assets/icon.png" width="120" alt="">

# Dropula

**Shake to summon the Count: a small floating shelf for files on macOS, written in [Blood](https://blood-lang.org) with a thin AppKit bridge.**

[![Release](https://img.shields.io/github/v/release/creja-it/dropula?color=DC1F3A)](https://github.com/creja-it/dropula/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-DC1F3A)](LICENSE)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-0A0A0A)

[![Animation: a file is shaken, the shelf opens, four files from two folders land on it and are dragged out together](docs/demo.webp)](https://github.com/creja-it/dropula/releases/download/v0.1.0/dropula-release-16x9.mp4)

## Install

```sh
brew install --cask creja-it/tap/dropula
```

Or download the app from the [latest release](https://github.com/creja-it/dropula/releases/latest). It needs macOS 15 on Apple Silicon, and is signed and notarized.

## Use

- **Call it:** while dragging a file, shake the pointer sideways or hold Shift. Opening the app again, its menu bar icon and `open -a Dropula FILE...` work too.
- **Leave files on it:** files, folders, and pictures dragged from other apps.
- **Take them back:** drag one out, drag them all, or copy them. It is always a copy, and they stay on the shelf until you close it.

Dropula only remembers where files are: it never moves or deletes them. The one exception is its own
copies of pictures that were not files yet, kept for a week in `~/Library/Application Support/Dropula/Received`.
The shelf is empty after a restart. There is no network code, and no permission to grant.

## Light

At rest, just started, over the same 30 seconds on an Apple M5 with macOS 27.0.1 (`scripts/bench.sh`):

| | Dropula 0.1.0 | Perch 1.12.7 | Dropover 5.4.2 |
|---|---|---|---|
| Download | 180 KB | 4.7 MB | 37.3 MB |
| App on disk | 356 KB | 15.6 MB | not measured |
| Memory (footprint) | 15 MB | 38 MB | not measured |
| CPU time | 0 ms | 60 ms | not measured |

Dropover's download is the size the App Store listed on 29 December 2026; the others are zips. With five files on the shelf
Dropula takes 19 MB (22 MB peak). The other two do more: Perch has clipboard history and conversions, Dropover has file actions and cloud sharing.

## Build

macOS 15, Blood 0.0.26 and the Xcode Command Line Tools.

```sh
scripts/bundle.sh && open dist/Dropula.app
scripts/test.sh
```

The inked look comes from [Chouse](https://github.com/creja-it/chouse). `scripts/icon.sh` redraws the icon,
`video/` makes the animation, and `scripts/release.sh` builds the signed release.

MIT.
