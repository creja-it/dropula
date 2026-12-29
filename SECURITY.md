# Security

Dropula handles file paths dragged from other apps and writes temporary copies of unsaved images to `~/Library/Application Support/Dropula/Received`.

**Please don't open a public issue for security bugs.** Use [Report a vulnerability](https://github.com/creja-it/dropula/security/advisories/new) or contact us through [creja.it](https://creja.it) with reproduction steps.

## Security guarantees

- **No network access:** Dropula makes no outbound connections and does not include telemetry or auto-updaters.
- **No permissions required:** Dropula does not request Accessibility, Screen Recording, or Full Disk Access.
- **Read-only on originals:** Dropula only stores file references and always exports copies when dragging out.
- **Scoped temp storage:** Only promised or in-memory images dragged from browsers/apps are saved under `~/Library/Application Support/Dropula/Received/<UUID>`, and UUID folders older than 7 days are automatically cleaned up on startup.
