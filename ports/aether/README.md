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

## The shape of it

Not built yet; this is the intent.

- `tools/aether.sls` — the translator. It runs inside moi's own pinned Chez
  Scheme, reads a `.moi` app with moi's reader, and writes Aether.
- `ports/aether/moi.ae` — his Scheme built-ins the apps lean on.
- `ports/aether/moi_ui.ae` — his view tree, drawn through AeVG.
- `ports/aether/port.sh <app>` — provenance, translate, `fixups.patch`,
  nothing left untranslated, build, specs.
- `ports/aether/<app>/` — one directory per app, with its `port.inc` (the
  types Scheme leaves to run time) and its drive script.

Each port is held to his app by moi's headless screen tests
(`moi/test/screen`: `mount`, `tap!`, `text`, `role`, node bounds), run in
Chez on the same input.

## Not ported from

`moi-mpv`, `moi-spectrum` and `moi-swatches` are "all rights reserved", not
MIT: nothing is copied or translated from them. `moi-tapsell` wraps a
proprietary SDK. See [GAPS.md](GAPS.md) for what the ports find missing in
Aether, aether-ui and ae3d.
