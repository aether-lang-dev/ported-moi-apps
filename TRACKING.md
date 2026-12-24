# Following moi

moi moves fast: 877 commits between 2026-12-12 and 2026-12-22, one author,
1.0 to 2.0 inside that. It owes this port nothing. The port keeps up.

| | |
|---|---|
| Upstream | https://github.com/moi-meta/moi |
| Ported from | `df43267` (2026-12-22, SDK 2.0.0, Sona 0.10.0) |
| Chez | 10.4.1, as moi's `tools/bootstrap.sh` pins it |
| Host | built by `./moi build --target macos` with CMake 4.5.2 and Ninja 1.13.2; SDL3 3.4.22 as his tools fetch it |

Checked at that commit on macOS arm64: `./moi test` 184 passed; the example
projects' tests all pass (Sona 31, Tally 7, Folio 3, Daybreak 2, Tasks,
Characters, Relay and Palette 1 each).

`pins` names the Aether and aether-ui the ports were last
built and checked with. `port.sh` says so when those here are others, and
still runs: the check is what says whether they will do. `port.sh --pin`
after a run that passes makes those here the ones.

## When he changes an app

Update the `upstream` branch from moi-meta/moi and run `port.sh <app>`. The generated
file's header names, for each of the app's files, the last of his commits
to change it, so `git diff` on the `.ae` shows which app moved and why.
