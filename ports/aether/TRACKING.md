# Following moi

moi moves fast: 877 commits between 2026-12-12 and 2026-12-22, one author,
1.0 to 2.0 inside that. It owes this port nothing. The port keeps up.

| | |
|---|---|
| Upstream | https://github.com/moi-meta/moi |
| Ported from | `df43267` (2026-12-22, SDK 2.0.0, Sona 0.10.0) |
| Chez | 10.4.1, as moi's `tools/bootstrap.sh` pins it |

Checked at that commit on macOS arm64: `./moi test` 184 passed; the example
projects' tests all pass (Sona 31, Tally 7, Folio 3, Daybreak 2, Tasks,
Characters, Relay and Palette 1 each).

Aether 0.1010.0 and aether-ui `839446ef` are what the ports were last built
with; nothing is pinned yet.
