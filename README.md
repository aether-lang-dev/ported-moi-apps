# Moi's apps, ported to Aether

Ten of the example apps from [Moi](https://github.com/moi-meta/moi), ported
to [Aether](https://github.com/aether-lang-dev/aether) and drawn in an
[aether-ui](https://github.com/aether-lang-dev/aether-ui) window.

Moi is Mohammadreza Hajianpour's reactive UI toolkit in Chez Scheme, and it
is where everything here is ported from. Its own README, which this branch
replaces at the top level, is on the `main` branch:

- [Moi's README, as mirrored here](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/README.md)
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
| [`ports/aether/packages/`](ports/aether/packages/) | Five of Moi's packages in Aether, for the apps that use them: CSV, dates, PDF, form rules and sound |
| [`tools/aether.ss`](tools/aether.ss) | The translator. It runs inside Moi's own Chez Scheme and uses Moi's reader and macros |
| `examples/`, `scheme/`, and the rest | Moi itself, unchanged from upstream. The translator and the check need it |

## The apps

| Port | Moi's source | What it shows |
|---|---|---|
| `minimal` | `examples/minimal.moi` | A counter |
| `signals` | `examples/signals.moi` | Signals and computed values |
| `tasks` | `examples/tasks` | A task list: complete, star, reorder, clear |
| `list` | `examples/list.moi` | A lazy list of 10,000 rows |
| `form` | `examples/form.moi` | A form with validation and a timed save |
| `reading` | `examples/reading.moi` | Themes, a slider, radios, keyboard control |
| `relay` | `examples/relay` | Threads and channels, with cancel |
| `characters` | `examples/characters` | Text typed and counted on a worker, emoji included |
| `tally` | `examples/tally` | File dialogs, a second window, export as text, CSV and PDF |
| `daybreak` | `examples/daybreak` | A full app: tasks with dates, sheets, its own painters, sound, saved files |

None of them has a hand-written part or a patch over the translator's
output.

## Running a port

```sh
ports/aether/port.sh tasks        # translate, build, and check against Moi
ports/aether/tasks/build/tasks    # run it
```

`port.sh` needs:

- Moi's pinned Chez Scheme. Moi's own `./moi` builds it the first time.
- `cmake` and `ninja`, which Moi's host is built with.
- `ae` on the `PATH`, and aether-ui at `~/scm/aether-ui` or wherever
  `AETHER_UI_ROOT` says.

[`ports/aether/pins`](ports/aether/pins) names the Aether and aether-ui
versions the ports were last checked with. Run one `port.sh` at a time: Moi's
build directory is shared by the whole tree.

So far the ports have been built and checked on macOS on Apple silicon only.

## How a port is checked

`port.sh` builds the original app into Moi's native host and the port into
Aether, runs both without a window, and compares them: every element's key,
role, bounds, state, font size, corner radius and colour, when the app opens
and again after each step of a script of taps, typing, timers and worker
results. Where an app saves files, the two sets of files must match byte for
byte. Where an app paints for itself, what each side draws is compared too.

What the check does not hold is listed in the
[write-up](ports/aether/README.md): pixels and fonts, motion, some host
services, and parts of text editing.

## Branches

- `aether-port` is this branch: Moi's history, plus `ports/`, the translator
  under `tools/`, and this README.
- `main` mirrors Moi upstream and is never committed to. To follow Moi, merge
  `main` in and run the ports again. This README will conflict with Moi's in
  that merge; keep this one.

Nothing is sent back upstream.

## Licence

Moi is MIT, copyright Mohammadreza Hajianpour ([LICENSE](LICENSE)), and so is
everything added here. His copyright notice stays on what is translated from
his source.

The fonts are under their own licences, each beside its files: Open Sans in
`ports/aether/fonts/`, and Vazirmatn in `ports/aether/packages/moi_pdf/`.

Three Moi packages are "all rights reserved" and not MIT: `moi-mpv`,
`moi-spectrum` and `moi-swatches`. Nothing is copied or translated from them.
