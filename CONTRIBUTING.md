# Contributing

Thanks for looking. Small fixes can go straight to a pull request; for anything bigger, open an issue first so we can agree on the direction before you spend time on it.

## Set up

You need macOS 15+ on Apple Silicon, the Xcode Command Line Tools, and [Blood](https://github.com/anomalyco/blood#get-started) 0.0.26.

```sh
scripts/test.sh
scripts/bundle.sh
open dist/Dropula.app
```

## Layout

| Path | Role |
|---|---|
| `src/shelf.blood` | Shelf state machine (pure Blood, no macOS calls) |
| `src/shake.blood` | Mouse-shake detector |
| `src/main.blood` | Event loop bridging Blood and AppKit |
| `src/shelf_tests.blood` | Unit tests for shelf and shake logic |
| `native/dropula.m` | Thin AppKit / CoreAnimation / ImageIO bridge |
| `native/ink.h` | Hand-inked path helpers (ported from Chouse) |
| `native/tests/bridge.m` | Native bridge & drag/drop tests |
| `scripts/` | Build (`bundle.sh`), test (`test.sh`), icon (`icon.sh`), benchmark (`bench.sh`) |

## House rules

- Logic that doesn't need macOS belongs in `src/*.blood`, with tests.
- Native callbacks only enqueue events; the Blood loop owns the shelf state.
- Zero polling at rest, zero network calls, zero permissions required.
- Never move, modify, or delete the user's original files: Dropula only holds paths and always copies on drag-out.

## Pull requests

- One change per pull request, following [Conventional Commits](https://www.conventionalcommits.org) (`feat:`, `fix:`, `docs:`, `perf:`, `refactor:`, `test:`, `chore:`).
- Run `scripts/test.sh` and `scripts/bundle.sh` on macOS before opening a PR.
- If users will notice the change, add a line under "Unreleased" in [CHANGELOG.md](CHANGELOG.md).

Contributions are released under the [MIT License](LICENSE). The [Code of Conduct](CODE_OF_CONDUCT.md) applies everywhere in the project.
