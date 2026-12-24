# Sona

**Not ported yet.** moi's [Sona](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/sona/README.md),
a local music and video player
([`main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/sona/main.moi),
and the 22 files of
[`sona/`](https://github.com/aether-lang-dev/ported-moi-apps/tree/main/examples/sona/sona),
some 3,300 lines), is the largest of his apps, and the translator does not
write it yet. `port.sh sona` stops where it translates. There is no
`sona.ae`, no check against his app, and so no picture here. What there is:
the five packages it pins, in Aether and each with a check of its own, and
the translator a few steps further on.

## Where the translator stops

`AETHER_SURVEY=1`, given to `tools/aether.ss`, has it say what it can not
make ready of each form and go on, and list the words the app calls that it
never names. Of Sona that is, today:

- four forms it can not make ready: `scan` (functions inside a function that
  call one another and change what is around them), `prefs/defsettings` and
  the `preferences` made of it (moi-settings' macro), and `entry-key` (a
  parameter taken apart where it is named, `(fn [(list _ action _)] ...)`);
- some 110 of moi's words it has no Aether for: all of `moi-playback`,
  `moi-mpv`, `moi-metadata`, `moi-settings`, `moi-icons`, `moi/media-session`,
  `moi/http` and `moi/json`; of `moi/window` the title bar, minimum size,
  maximize, restore, on top and dropped files; of `moi/canvas` gradients of
  more than two colours and round ones, `backdrop`, `backdrop-blur`, `glass`,
  `svg`, `masked-image`, `fitted-image`, a bitmap made of pixels, and the
  window's size; of `moi/view` `modal-layer`, `clip-children`, `on-wheel`,
  `slider-preview`, `memo` with something kept in it, and the nodes'
  painters;
- of Scheme: bytevectors, hashtables, ports of text, `values` of more than a
  function gives, `random`, comparison whatever the case, and lists whose
  things differ (a menu's rows are a title, a message and whether it is
  chosen; a track's picture is a number, pixels, a bitmap or nothing);
- after those, the types, which the survey does not reach: it stops at the
  first word it has no type for, `build/app-version`.

What was added to the translator on the way is general: a function's
description in its `defn`, one written for two counts of arguments
(`(defn name case ([a] ...) ([a b] ...))`), an app whose `(view/run-viewport
...)` is in a library's function that `main.moi` calls, a record's defaults
left to a library before the one being read, and the survey.

`moi_ui.ae` lays out a window of 360 by 640 and no other; Sona asks for
1,040 by 762 and has a wide and a compact layout, so the check would need to
size the window too.

## Playback

What is ours, and what needs libmpv:

- [`packages/moi_mpv`](../packages/moi_mpv) is written afresh on libmpv's
  public C API, from the headers mpv 0.42.0 installs (`mpv/client.h`,
  `mpv/render.h`). `moi-mpv`, which Sona pins, is "All rights reserved": its
  source was not opened, read or translated; its README and the names in
  its `moi-editor.json` are all that was looked at. libmpv is not linked: the
  C beside the module finds it when the program runs (`MOI_MPV_LIB`, the
  directory `pkg-config` gives, the loader's own places, Homebrew's), and
  where there is none `available()` is false, `why()` says what to install
  and nothing crashes. A file is loaded, played, paused, sought and played to
  its end; volume, mute, speed; tags; audio and subtitle tracks listed,
  chosen and a subtitle file added; keys handed to mpv's own bindings; the
  hash OpenSubtitles asks for; and the video as RGBA frames in memory, by
  libmpv's software render API, which needs no window and no GL.
  `packages/moi_mpv/check.sh` plays moi's own test media
  (`examples/sona/tests/media`, four `.m4a` and an `.mp4`) with `ao=null` and
  frames rendered off screen, so nothing is heard or shown: 71 checks, and
  one more run as on a machine with no libmpv.
- [`packages/moi_playback`](../packages/moi_playback) is moi-playback's
  words (MIT) over that: `load_file`, `play`, `pause`, `seek`, `volume`,
  `speed`, `position`, `duration`, `status`, the picture's size, `close`.
  `check.sh` there: 16 checks, on the same media, as quietly.
- Frames in the window: aether-ui's `vg.image_pixels` draws an RGBA buffer,
  and `moi_mpv.frame(w, h)` gives one, so nothing more seems to be wanted of
  aether-ui to show a video in the port's window. That is from reading the
  two, not from doing it: there is no app yet to do it in. Rounded corners on the picture, subtitles drawn on it
  (mpv draws them into the frame), full screen and brightness are not done.

Not covered: how playback would be stood in for in the check. moi's host
plays through its own provider; a check wants a player that is the same on
both sides whatever the machine, as `tools/aether/sound.sls` is for sounds:
a `tools/aether/playback.sls` and `mpv.sls` for his side, and the same
answers from `moi_playback` when `MOI_DUMP` is set. Neither is written.

## The other packages

- [`packages/moi_settings`](../packages/moi_settings), from moi-settings
  0.4.0 (MIT): a schema of fields with defaults and rules, a revision and a
  migration, the text of it, and a file saved with the one before it kept
  as `.prev`, restored from either. 62 checks; and 48 files, written by his
  own Scheme in moi's Chez and by the port for 24 sets of values, are the
  same byte for byte. A damaged `settings.scm` with a good `.prev`, and both
  damaged, are among the checks.
- [`packages/moi_metadata`](../packages/moi_metadata), from moi-metadata
  0.5.0 (MIT): a folder's entries with their versions, a file's tags and
  length, its cover as pixels. His own native code for macOS and Linux is
  used unchanged, so that what it gives is what moi's host gives. 38 checks
  on macOS; the Linux part is not tried. moi's test media have no tags and
  no covers: the titles his screenshots show are from his test's fixture.
- [`packages/moi_icons`](../packages/moi_icons), from moi-icons 0.5.0 (MIT):
  the 32 icons, as he has them, and where each is. `draw` draws nothing yet:
  `moi_ui.ae` has no word for an SVG file tinted in a box (`canvas/svg`), and
  AeVG has none either, only a parser to build one from.

## Running what there is

```sh
ports/aether/packages/moi_mpv/check.sh
ports/aether/packages/moi_playback/check.sh
ports/aether/packages/moi_settings/check.sh
ports/aether/packages/moi_metadata/check.sh
```
