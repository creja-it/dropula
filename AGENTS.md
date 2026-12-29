# Dropula — Agent instructions

Dropula is an open-source macOS floating file shelf written in [Blood](https://blood-lang.org) (`src/`) with a thin Objective-C AppKit/CoreAnimation/ImageIO bridge (`native/dropula.m`, `native/ink.h`).

## Commands

- Tests (Blood + native bridge): `scripts/test.sh`
- Build `.app` bundle: `scripts/bundle.sh` (outputs `dist/Dropula.app`)
- Regenerate app icon: `scripts/icon.sh`
- Idle benchmark: `scripts/bench.sh dropula`

## Architecture & invariants

- **State lives in Blood (`src/shelf.blood`, `src/shake.blood`)**: native callbacks only push NUL-separated events (`press`, `move`, `settle`, `promise`, `add`, `remove`, `open`, `close`, `restore`, `quit`).
- **Zero idle CPU / wakeups**: never add permanent polling timers in `watch_drags()`. Event-driven global monitors (`LeftMouseDragged`, `LeftMouseUp`, `FlagsChanged`) only arm a short-lived watchdog while `g_carrying` is true.
- **Low memory**: avoid `QuickLookThumbnailing` (XPC/Metal spike) and `drawRect:` Retina backing stores; use `ImageIO` (`CGImageSourceCreateThumbnailAtIndex`) and `CAShapeLayer`/`CATextLayer`.
- **Never touch originals**: drag-out always uses `NSDragOperationCopy`.
- **No network, no permissions**: do not add networking, telemetry, or Accessibility requirements.
