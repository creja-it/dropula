# Changelog

All notable changes to Dropula are documented in this file.

## Unreleased

## 0.1.0 — 2026-12-29

- Initial release: floating file shelf for macOS written in Blood with a thin AppKit / CoreAnimation / ImageIO bridge.
- Summon by shaking the pointer while dragging a file, holding Shift during a drag, or clicking the menu bar icon.
- Always copies on drag-out; never moves or deletes original files.
- Zero idle timers, zero idle wakeups, 15 MB footprint at rest, 19 MB with five files, 356 KB app, 180 KB download.
