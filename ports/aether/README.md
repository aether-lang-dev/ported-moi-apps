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
ports/aether/minimal/build/minimal
```

`port.sh` needs moi's pinned Chez (his own `./moi` builds it the first
time), `ae` on the PATH, and aether-ui at `~/scm/aether-ui` or
`AETHER_UI_ROOT`.

## The shape of it

- `tools/aether.ss` — the translator. It runs inside moi's own Chez, with
  moi's libraries loaded, and leans on them: moi's reader reads the app;
  moi's own macros expand each body, so `ui/` properties, automatic keys,
  `@cell` reads and `:literals` arrive as plain calls of `moi/view/tree`'s
  constructors; the API manifest says which arguments are elements. A form
  it can not say is left as `// untranslated:`, and `port.sh` stops on it.
- `moi_ui.ae` — his view tree, hand-written: laid out by his rules
  (`layout.sls`, `tree.sls`) and painted as his default painter does
  (`view.sls`), through AeVG. So far: inset, column, spacer, label, button.
- `moi_theme.ae` — his Night theme, its values read out of moi by
  `tools/aether.ss --theme`.
- `port.sh <app>` — theme, translate, `fixups.patch`, nothing left
  untranslated, build, and the check below.
- `<app>/port.inc` — the app's source, and the buttons to tap in the check.
  It is where the types Scheme leaves to run time will go; the two apps so
  far need none.

## How a port is held to his app

`tools/aether.ss --oracle` mounts his view in his own headless tree
(`moi/test/screen`) and writes each element's key, role, bounds and name.
The port, run with `MOI_DUMP` set, writes the same lines without opening a
window. `port.sh` diffs the two, as the app opens and again after the taps
`port.inc` names: each tap gives his `update` his button's message, and the
port's its own.

What that does not hold: pixels. The port draws text in Open Sans, moi in
the system font, so words differ in width; no element's bounds depend on
that yet.

## The apps

| App | His source | State |
|---|---|---|
| `minimal` | `examples/minimal.moi` | translated, no fixups; 6 elements as his, at first and after three taps |
| `signals` | `examples/signals.moi` | translated, no fixups; 5 elements as his, at first and after three taps |

A signal is a module `var`, a computed value a function, and a memoized
view an ordinary function: the port describes the whole view again after
every message, so nothing is memoized.

## Not ported from

`moi-mpv`, `moi-spectrum` and `moi-swatches` are "all rights reserved", not
MIT: nothing is copied or translated from them. `moi-tapsell` wraps a
proprietary SDK. See [GAPS.md](GAPS.md) for what the ports find missing in
Aether, aether-ui and ae3d.
