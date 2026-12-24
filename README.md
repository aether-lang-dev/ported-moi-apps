# Moi's apps, ported to Aether

Fourteen of the example apps from [Moi](https://github.com/moi-meta/moi), ported
to [Aether](https://github.com/aether-lang-dev/aether) and drawn in an
[aether-ui](https://github.com/aether-lang-dev/aether-ui) window.

Moi is Mohammadreza Hajianpour's reactive UI toolkit in Chez Scheme, and it
is where everything here is ported from. Its sources are not in this branch.
They are on the `main` branch, which mirrors Moi upstream:

- [Moi's README, on `main`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/README.md)
- [Moi's example apps, on `main`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples), the Chez Scheme the ports are made from
- [Moi upstream](https://github.com/moi-meta/moi)

The ports are not written by hand. A translator reads each Moi app and
writes Aether, and every port is then checked against the original app
running in Moi's own host.

## What is here

| Where | What |
|---|---|
| [`ports/aether/`](ports/aether/) | The ports, the runtime they share, and the script that builds and checks them |
| [`ports/aether/README.md`](ports/aether/README.md) | The full write-up: how the translator works, how a port is checked, and what the check does not cover |
| [`ports/aether/GAPS.md`](ports/aether/GAPS.md) | What the ports found missing in Aether, aether-ui and ae3d, and what has since been fixed |
| [`ports/aether/packages/`](ports/aether/packages/) | Seven of Moi's packages in Aether, for the apps that use them: CSV, dates, PDF, form rules, sound, swatches and translation; and Moi's own SQLite library |
| [`tools/aether.ss`](tools/aether.ss) | The translator. It runs inside Moi's own Chez Scheme and uses Moi's reader and macros |
| [`tools/aether/`](tools/aether/) | What the check gives Moi's side in place of a window, dialogs and sound |

That is all of it. The translator and the check need Moi itself, which
`port.sh` checks out beside them the first time it runs.

## The apps

| Port | Moi's source | What it shows |
|---|---|---|
| [`minimal`](ports/aether/minimal/) | [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/minimal.moi) | A counter |
| [`signals`](ports/aether/signals/) | [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/signals.moi) | Signals and computed values |
| [`tasks`](ports/aether/tasks/) | [`examples/tasks`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/tasks) | A task list: complete, star, reorder, clear |
| [`list`](ports/aether/list/) | [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/list.moi) | A lazy list of 10,000 rows |
| [`form`](ports/aether/form/) | [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/form.moi) | A form with validation and a timed save |
| [`reading`](ports/aether/reading/) | [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/reading.moi) | Themes, a slider, radios, keyboard control |
| [`relay`](ports/aether/relay/) | [`examples/relay`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/relay) | Threads and channels, with cancel |
| [`characters`](ports/aether/characters/) | [`examples/characters`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/characters) | Text typed and counted on a worker, emoji included |
| [`tally`](ports/aether/tally/) | [`examples/tally`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/tally) | File dialogs, a second window, export as text, CSV and PDF |
| [`daybreak`](ports/aether/daybreak/) | [`examples/daybreak`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/daybreak) | A full app: tasks with dates, sheets, its own painters, sound, saved files |
| [`palette`](ports/aether/palette/) | [`examples/palette`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/palette) | Shades of a hue from a package, and the clipboard |
| [`hello`](ports/aether/hello/) | [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/hello.moi), with [`examples/demo/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/demo/model.moi) | Moi's demo: a mascot to tap and drag, three themes, battery and motion, all painted by the app |
| [`folio`](ports/aether/folio/) | [`examples/folio`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/folio) | A notebook: folders and search, pages with a way back, a sheet and a dialog, English and Persian, notes kept in SQLite |
| [`sona`](ports/aether/sona/) | [`examples/sona`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/sona) | A music and video player, the largest of the apps: a library scanned from a folder, a queue and playlists, subtitles, day and night, wide and narrow layouts, played by libmpv |

None of the first thirteen has a hand-written part or a patch over the
translator's output. Of Sona some 500 of its 3,300 lines are written again
by hand ([what, and why](ports/aether/sona/README.md#what-is-written-by-hand));
the rest is the translator's. Its player is written afresh on libmpv, since
Moi's `moi-mpv` is not MIT and was not read; to play anything it wants `mpv`
installed for its libmpv, and says so where it is not. `port.sh` does not
need it: in the check a player is stood in for on both sides.

## Running a port

```sh
ports/aether/port.sh tasks        # translate, build, and check against Moi
ports/aether/tasks/build/tasks    # run it
```

`port.sh` needs:

- Moi. It is looked for where `MOI_ROOT` says, or else in `upstream/` here,
  which `port.sh` makes the first time as a git worktree of this
  repository's `main` branch. It is not part of this branch and git ignores
  it.
- Moi's pinned Chez Scheme. Moi's own `./moi` builds it the first time.
- `cmake` and `ninja`, which Moi's host is built with.
- `ae` on the `PATH`, and aether-ui at `~/scm/aether-ui` or wherever
  `AETHER_UI_ROOT` says.
- For Folio, the `sqlite3` command, by which what is in the two notebooks is
  compared.

[`ports/aether/pins`](ports/aether/pins) names the Aether, aether-ui and Moi
versions the ports were last checked with. Run one `port.sh` at a time: Moi's
build directory is shared by all the ports.

While it runs, `port.sh` links the translator and `ports/` into the Moi
checkout, because Moi's tools work from the root of its own tree. Daybreak
reads its pictures, fonts and sound from Moi's `examples/daybreak/assets`, so
it needs that checkout to run as well as to build.

So far the ports have been built and checked on macOS on Apple silicon only.

## How a port is checked

`port.sh` builds the original app into Moi's native host and the port into
Aether, runs both without a window, and compares them: every element's key,
role, bounds, state, font size, corner radius and colour, when the app opens
and again after each step of a script of taps, typing, timers and worker
results. Where an app saves files, the two sets of files must match byte for
byte; an SQLite file, which has its writer's version in it, must hold the
same tables and rows. Where an app paints for itself, what each side draws is
compared too.

What the check does not hold is listed in the
[write-up](ports/aether/README.md): pixels and fonts, motion, some host
services, and parts of text editing.

## Branches

- `aether-port` is this branch: `ports/`, the translator under `tools/`,
  this README and the licence. None of Moi's own files are in it.
- `main` mirrors Moi upstream and is never committed to. To follow Moi,
  update `main`, run the ports again, and record the new commit with
  `ports/aether/port.sh --pin`. Nothing is merged between the two branches.

Nothing is sent back upstream.

## Licence

Moi is MIT, copyright Mohammadreza Hajianpour ([LICENSE](LICENSE)), and so is
everything added here. His copyright notice stays on what is translated from
his source.

The fonts are under their own licences, each beside its files: Open Sans in
`ports/aether/fonts/`, and Vazirmatn in `ports/aether/packages/moi_pdf/`.

Three Moi packages are "all rights reserved" and not MIT: `moi-mpv`,
`moi-spectrum` and `moi-swatches`. Nothing is copied or translated from them.
Palette uses the last two; what it needs of them is written afresh in
`ports/aether/packages/moi_swatches`, from what the running app shows and
without reading their source.
