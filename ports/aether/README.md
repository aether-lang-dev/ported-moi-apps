# moi apps in Aether

Mohammadreza Hajianpour's [moi](https://github.com/moi-meta/moi) example apps,
ported to [Aether](https://github.com/aether-lang-dev/aether), their views
drawn by AeVG in an [aether-ui](https://github.com/aether-lang-dev/aether-ui)
window. moi is MIT; so is everything here, and his copyright notice stays on
what is translated from his source.

## Branches

- `main` mirrors `upstream` (moi-meta/moi). Never commit to it.
- `aether-port` is the port: upstream's history plus this directory and the
  translator. Merge `main` in, then run the port again, to follow his changes.

Nothing is sent back upstream. The `upstream` remote's push URL is disabled.

## Running it

```sh
ports/aether/port.sh minimal     # translate, patch, build, hold to moi
ports/aether/port.sh signals
ports/aether/port.sh tasks
ports/aether/tasks/build/tasks
```

`port.sh` needs moi's pinned Chez (his own `./moi` builds it the first
time), `ae` on the PATH, and aether-ui at `~/scm/aether-ui` or
`AETHER_UI_ROOT`. `pins` names the Aether and aether-ui the ports were last
checked with; `port.sh` says when those here are others, and
`port.sh --pin` makes those here the ones.

## The shape of it

- `tools/aether.ss` — the translator. It runs inside moi's own Chez, with
  moi's libraries loaded, and leans on them: moi's reader reads the app;
  moi's own macros expand each body, so `ui/` properties, automatic keys,
  `@cell` reads, `:literals`, `record.field` and `{.field value}` arrive
  as plain calls; the API manifest says which of a constructor's arguments
  are elements. What is left is made what the app said again (a record's
  fields, a function the app passes a function written out where it is
  called), given types from how the app uses its values, and written: a
  record is a `struct`, a list a slice, `map` and `filter` loops, a view a
  function of builder calls. A form it can not say is left as
  `// untranslated:`, and `port.sh` stops on it. A function the app's view
  and update never reach has no types, and is left out with a comment.
- `moi_ui.ae` — his view tree, hand-written: laid out by his rules
  (`layout.sls`, `tree.sls`) and painted as his default painter does
  (`view.sls`), through AeVG. So far: inset, surface, column, row, scroll
  view, spacer, label, button, icon button and checkmark, and the wrappers
  size, keyed, selected, typography, corner radius and transition.
- `moi_theme.ae` — his Night theme, its values read out of moi by
  `tools/aether.ss --theme`.
- `port.sh <app>` — theme, translate, `fixups.patch`, nothing left
  untranslated, build, and the check below.
- `<app>/port.inc` — the app's source, and the controls to tap in the
  check. It is where a type the translator can not see goes; the three apps
  so far need none.

The generated file's header says where it is from: moi's commit, and for
each of the app's files the last of his commits to change it.

## How a port is held to his app

`tools/aether.ss --oracle` mounts his view in his own headless tree
(`moi/test/screen`) and writes a line for each element: key, role, bounds,
state (a checkbox on or off, a control selected), font size, corner radius,
text colour and name. The port, run with `MOI_DUMP` set, writes the same
lines without opening a window. `port.sh` diffs the two, as the app opens
and again after the taps `port.inc` names. A tap is a press and release in
the middle of a control: his tree finds his control and gives its message to
his `update`, the port's finds its own.

What that does not hold:

- Pixels. The port draws text in Open Sans, moi in the system font, so
  words differ in width; no element's bounds depend on that yet. Medium is
  drawn regular and semibold bold: there are two weights of the font here.
- Motion. His elements move to a new place along a curve; the oracle lets
  his settle and compares where they end. The port's are there at once.
- What `moi_ui.ae` does not do at all yet: scrolling (a scroll view shows
  its content from the top), keyboard focus, the pressed state, a window of
  another size than 360 by 640, and cutting text too long for its box.

## The apps

| App | His source | State |
|---|---|---|
| `minimal` | `examples/minimal.moi` | translated, no fixups; 6 elements as his, at first and after three taps |
| `signals` | `examples/signals.moi` | translated, no fixups; 5 elements as his, at first and after three taps |
| `tasks` | `examples/tasks` (`main.moi`, `tasks/card.moi`) | translated, no fixups; 24 elements as his, at first and after four taps: a task completed, one starred, the order reversed, one cleared |

A signal is a module `var`, a computed value a function, and a memoized
view an ordinary function: the port describes the whole view again after
every message, so nothing is memoized.

Tasks has a second card, `explicit-task-card`, that its own parity test
mounts and its app does not. It is not in the port, and neither is that
test: `port.sh` holds the port to the app, not to his tests.

## Not ported from

`moi-mpv`, `moi-spectrum` and `moi-swatches` are "all rights reserved", not
MIT: nothing is copied or translated from them. `moi-tapsell` wraps a
proprietary SDK. See [GAPS.md](GAPS.md) for what the ports find missing in
Aether, aether-ui and ae3d.
