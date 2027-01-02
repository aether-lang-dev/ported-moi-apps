# Moi's apps in Aether

Eighteen apps in [Aether](https://github.com/aether-lang-dev/aether), their
views drawn by AeVG in an
[aether-ui](https://github.com/aether-lang-dev/aether-ui) window. Each is a
port of one of the example apps of Mohammadreza Hajianpour's Moi.

This page is about the Aether side. What Moi is, and what each app is for,
is in Moi's own pages on the [`upstream` branch](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream) of this
repository: [Moi's README](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/README.md) and
[its examples](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream/examples).

## The apps

Each has a README of its own with the port's source, how to run it and how
it was checked. "Screenshots" is how many pictures of the running port that
README shows.

| Port | Screenshots | What it uses of Aether and aether-ui | Steps checked | Moi's own page or source |
|---|---|---|---|---|
| [`minimal`](minimal/) | 1 | the runtime alone: a model, an update, a view | 3 | [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/minimal.moi) |
| [`signals`](signals/) | 1 | a signal as a module `var`, a computed value as a function | 3 | [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/signals.moi) |
| [`tasks`](tasks/) | 1 | keyed cards that keep their state when the order changes | 4 | [`examples/tasks/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/README.md) |
| [`list`](list/) | 1 | a lazy column: 10,000 rows, only those in view built | 4 | [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/list.moi) |
| [`form`](form/) | 1 | a text field, validation, a timer | 9 | [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/form.moi) |
| [`reading`](reading/) | 1 | two themes, switch, radios, slider, progress, all by keyboard | 19 | [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/reading.moi) |
| [`relay`](relay/) | 1 | two worker threads feeding one inbox, with cancel | 7 | [`examples/relay/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/relay/README.md) |
| [`characters`](characters/) | 1 | `std.unicode`'s graphemes, counted on a worker | 20 | [`examples/characters/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/characters/README.md) |
| [`tally`](tally/) | 1 | file dialogs, a second window, `moi_csv`, `moi_datetime`, `moi_pdf` | 71 | [`examples/tally/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tally/README.md) |
| [`daybreak`](daybreak/) | 1 | AeVG painters, sheets, a calendar, kept files, `moi_forms`, `moi_sound` | 117 | [`examples/daybreak/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/daybreak/README.md) |
| [`palette`](palette/) | 1 | the clipboard, and `moi_swatches`, written afresh | 48 | [`examples/palette/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/README.md) |
| [`hello`](hello/) | 1 | a canvas, drag, three themes, timers | 44 | [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/hello.moi) |
| [`folio`](folio/) | 1 | `contrib.sqlite` on a worker, a navigation stack, English and Persian by `moi_i18n` | 190 | [`examples/folio/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/README.md) |
| [`sona`](sona/) | 1 | audio and video through libmpv, a wide window, `moi_settings`, `moi_metadata`, `moi_icons`, `moi_playback`, `moi_mpv` | 461 | [`examples/sona/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/README.md) |
| [`themes`](themes/) | 1 | themes made as the view runs, their gaps and sizes read by the blocks inside; a segmented control | 29 | [`examples/themes.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/themes.moi) |
| [`editor`](editor/) | 1 | a field of several lines, a password, a message under a field, a button inside one | 30 | [`examples/editor.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/editor.moi) |
| [`camera`](camera/) | 1 | a canvas and its painter. No camera: aether-ui has none, and the port says so | 50 | [`examples/camera.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/camera.moi) |
| [`studio`](studio/) | 1 | a calendar, a dropdown, a grid, a drawer, a sheet and a dialog; one view for a phone and a wide window | 89 | [`examples/studio.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/studio.moi) |

Every port is `<app>/<app>.ae`, written by a translator from Moi's source and
not by hand. Sona is the one exception in part: about 500 of its 3,300 lines
are hand-written, in [`sona/hand.ae`](sona/hand.ae).

## Views as blocks

A port's view is written in the style aether-ui calls a
[DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md): nested blocks that read like a description of the
screen and are ordinary code that runs. It is the builder style of
Smalltalk, Ruby's Shoes, Groovy's SwingBuilder, Compose and SwiftUI
([the same calculator in each of them](https://paulhammant.com/2024/02/14/that-ruby-and-groovy-language-feature.html)), and it is what Moi's nested
view forms become in Aether. This is Tasks, in
[Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/main.moi) and in [the port](tasks/tasks.ae):

```scheme
(view/inset :page :lg
  (view/scroll-view :tasks
    (ui/column (options (gap :md))
      (ui/text "Today" (font-size :display) (font-weight :bold))
      (ui/each [task tasks] (key task.id)
        (view/size (layout/flex 1 0 520) #f (task-card task)))
      (view/size 190 52
        (ui/button "Reverse order" (corner-radius :pill) (on-click '(reverse-order)))))))
```

```aether
inset("page", space("lg")) {
    scroll_view("tasks") {
        column("column", space("md"), "center") {
            typography(type_size("display"), "bold", "") {
                label("text#0", "Today")
            }
            for task in tasks {
                keyed("${task.id}") {
                    size(flex(1.0, 0.0, 520.0), fill()) {
                        task_card(task)
                    }
                }
            }
            size(fixed(190.0), fixed(52.0)) {
                corner_radius(radius("pill")) {
                    button("button", "Reverse order", msg("reverse-order"))
                }
            }
        }
    }
}
```

(One label, the count of tasks done, is left out of both.)

Nothing there is markup that is parsed and acted on later. Each word is a
function call; the block after it runs at once, inside the element the call
made; and a child finds its parent without being handed it. That is two
things of Aether's: a [trailing block](https://github.com/aether-lang-dev/aether/blob/main/docs/closures-and-builder-dsl.md) after any call, and a hidden
first parameter, `_ctx`, that a block fills in for the calls inside it. So
Moi's `ui/each` is a plain `for`, a condition a plain `if`, and a part of a
view a plain function, `task_card(task)`, that adds to whatever block it is
called in.

The words themselves (`inset`, `column`, `keyed`, `button`) are Moi's, and
[`moi_ui.ae`](moi_ui.ae) defines them: it lays the elements out as Moi does
and draws them with AeVG on an aether-ui canvas. aether-ui's own widgets
(`vstack`, `text`, `button` as native controls) are the same style on the
same two language features, and are not what these ports use: Moi draws its
own controls, and so do they.

## Running it

From the root of this repository:

```sh
./port.sh tasks        # translate, build, and check against Moi
tasks/build/tasks    # open the window
```

`./port.sh --skipTests tasks` translates and builds without the check, which
is nearly all of the time a large port takes: Sona builds in seconds and its
check runs for about three minutes. A port built that way has not been held
to Moi's app.

A port is built without optimising, which is quickest. To use one rather than
check it, build it with `AETHER_UI_OPT=-O2 ./port.sh --skipTests daybreak`:
that takes some ten seconds longer, and Daybreak's moving sky then asks a
little over half as much of the processor.

`port.sh` needs:

- `ae` on the `PATH`, and aether-ui at `~/scm/aether-ui` or where
  `AETHER_UI_ROOT` says. [`pins`](pins) names the versions the ports were
  last checked with, and `port.sh --pin` makes those here the ones. An `ae`
  that is not the installed one, a release built from its source, needs
  `AETHER_HOME` to name its tree as well: aether-ui's `build.sh` compiles
  with `aetherc`, which reads the standard library of `AETHER_HOME` first,
  and that of an older Aether has not what a newer one's has.
- No OpenSSL. Nothing here uses it, but an Aether built where OpenSSL is
  installed links it into every program, the ports with them. To be without
  it, build Aether from its source with `make OPENSSL=0 compiler ae stdlib`:
  all eighteen ports pass their checks on one built so.
- aether-ui's own submodule, `ae2d`, which AeVG draws with: `git submodule
  update --init` in aether-ui's checkout, if `deps/ae2d` is empty.
- A checkout of Moi, for the translator and for the check. `port.sh` makes
  one the first time, as a git worktree of the `upstream` branch in `upstream/`
  at the root, or uses the one `MOI_ROOT` names. Moi's own needs (its pinned
  Chez Scheme, `cmake`, `ninja`) are in
  [Moi's README](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/README.md).
- The `sqlite3` command, for Folio's and Sona's checks.

Run one `port.sh` at a time: Moi's build directory is shared by all of them.
To play anything Sona needs libmpv where it runs (`brew install mpv`, or
`MOI_MPV_LIB`); without it Sona says so and carries on.

Four apps keep files, each where Moi's own does, in the user's preferences
directory, unless told otherwise:

| App | Keeps | Elsewhere with |
|---|---|---|
| Daybreak | its tasks | `DAYBREAK_DATA`, a directory |
| Folio | its notebook, `data/folio.db` | `FOLIO_STORE`, a name |
| Sona | settings, the library's index, subtitles | `SONA_STORE`, a name |
| Camera | a directory, `Camera/data`, made as it starts; its photo, were there a camera | nothing of its own: on macOS `CFFIXED_USER_HOME`, a home |

So far the ports have been built and checked on macOS on Apple silicon only.
Folio needs Aether 0.1060.0 or newer, whose `std.language` says which way a
language is written. The other ports do not.

## Was it worth doing?

The aim was to help complete Aether, aether-ui and ae3d, by making them carry
apps that somebody else designed. What that gave, and what it cost:

**For**

- **It found what was missing by needing it.** Aether gained `std.csv`,
  `std.recoverable`, `std.time.jalali` and `time.local_offset` from this work,
  plurals for every language, Persian and Arabic numbers, and the direction
  of writing.
  aether-ui gained an app's own title bar, text in any script, rules for
  forms, contrast checks, motion that can change its mind, icons, and faster
  drawing of what has not changed.
- **It found faults that small examples had not,** in the compiler, in AeVG's
  handling of memory and in the ports themselves. Moi's own tests, done last,
  still found three in the ports.
- **There is an answer to compare with.** Moi's app runs beside each port, so
  "right" is not a matter of opinion.
- **The apps are real.** Sona, a media player, is the size at which slow
  drawing and awkward code begin to show.
- **It can be run again.** The translator makes most of each port, so a new
  Aether, aether-ui or Moi is tried by running a script.

**Against**

- **The ports show that Aether can do this, not how best to do it.** The code
  follows Moi's shape, and most of it was written by a translator. Somebody
  learning Aether should start with aether-ui's own examples.
- **They go round aether-ui's widgets.** All is drawn on one canvas by
  `moi_ui.ae`, over 7,000 lines that do again much of what aether-ui does. So
  the widgets were tried less than AeVG was, and what a screen reader is told
  had to be built for it: on macOS so far, and not yet tried by ear
  ([how](DESIGN-snapshot.md)).
- **ae3d gained nothing.** None of Moi's apps is in three dimensions.
- **It is a lot to keep.** There is a translator in Scheme, a runtime, thirteen
  packages and a check that needs all of Moi's own tools. Each release of
  Aether or aether-ui means running it all again.
- **It has been built and checked on one kind of machine,** macOS on Apple
  silicon. Nothing here is known of Linux or Windows.
- **Agreeing with Moi has limits.** Places, states and behaviour are compared
  and pixels are not; where Moi has a fault, a port that agrees has it too.
- **Some of it is still only here.** PDF, media tags, playback and settings
  would be of use in Aether, and have not been offered to it.

## What is here

| Where | What |
|---|---|
| `<app>/` | A port: `<app>.ae`, its README and picture, `port.inc`, which names Moi's source and the steps of the check, and in eight of them `tests/`, [Moi's own tests in Aether](CHECK.md#his-tests-in-aether) |
| [`moi_ui.ae`](moi_ui.ae) | The runtime every port imports: layout, elements, input, timers, workers, navigation, painters, over aether-ui and AeVG |
| [`moi_theme.ae`](moi_theme.ae) | Moi's themes as Aether constants, generated from Moi's |
| [`packages/`](packages/) | Moi's packages the apps use, as Aether modules: [what each has, and their licences](packages/README.md) |
| [`port.sh`](port.sh) | Translate, build and check one port |
| [`shot.sh`](shot.sh) | Make a port's picture, through aether-ui's test driver |
| [`GAPS.md`](GAPS.md) | What the ports find missing in Aether, aether-ui and ae3d, as of the versions in `pins`; what was found and since fixed is in its history |
| [`tools/aether.ss`](tools/aether.ss), [`tools/aether/`](tools/aether/) | The translator, in Scheme: it runs inside Moi's own Chez and uses Moi's reader and macros. With it, what the check gives Moi's side in place of a window, dialogs, sound and a player |
| [`TRANSLATOR.md`](TRANSLATOR.md) | How the translator makes Aether of a Moi app, and [how to run it](TRANSLATOR.md#running-the-translator), which takes both branches |
| [`DESIGN-snapshot.md`](DESIGN-snapshot.md) | A proposal, built but for its last step: what is on screen as a list that tests, an inspector and, on macOS, a screen reader can read |
| [`CHECK.md`](CHECK.md) | How a port is held to Moi's app, and what that does not cover |

## The packages

| Module | What it is | Used by |
|---|---|---|
| [`moi_csv`](packages/moi_csv/) | CSV read strictly and written safely | Tally |
| [`moi_datetime`](packages/moi_datetime/) | Gregorian and Jalali dates, in English and Persian | Tally |
| [`moi_pdf`](packages/moi_pdf/) | a PDF of a table, with an embedded font | Tally |
| [`moi_forms`](packages/moi_forms/) | rules for what is typed in a form | Daybreak |
| [`moi_sound`](packages/moi_sound/) | a sound loaded and played, on `std.audio` | Daybreak |
| [`moi_swatches`](packages/moi_swatches/) | a ramp of five shades of a hue; written afresh | Palette |
| [`moi_i18n`](packages/moi_i18n/) | a catalog of messages, mirroring, dates, on Aether's `std.language` | Folio |
| [`moi_database`](packages/moi_database/) | SQLite on a worker, over `contrib.sqlite` | Folio |
| [`moi_settings`](packages/moi_settings/) | settings with defaults, rules, revisions and a `.prev` | Sona |
| [`moi_metadata`](packages/moi_metadata/) | tags and covers of media files | Sona |
| [`moi_icons`](packages/moi_icons/) | 32 icons as SVG paths | Sona |
| [`moi_playback`](packages/moi_playback/) | load, play, pause, seek, volume, speed | Sona |
| [`moi_mpv`](packages/moi_mpv/) | our own binding to libmpv; written afresh | Sona |

Most are Moi's MIT packages translated by hand, with his notice kept. Two
are written afresh because the packages they stand for are not MIT and were
not read: `moi_swatches` and `moi_mpv`. The detail, and the fonts' licences, are in
[packages/README.md](packages/README.md).

## How a port is checked

`port.sh` runs Moi's own app with no window, and the port, through the same
scripted steps, and compares what each has on screen after every step: each
element's place, size, state and name, and what each painter draws. Files
the app writes must be the same byte for byte; a SQLite database is compared
by what is in it. A port passes only when nothing differs.

That is a check of layout and behaviour, not of pixels. What it leaves out,
app by app, is in [CHECK.md](CHECK.md).

## Branches

- [`upstream`](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream) is Moi as its author has it, a mirror of
  [moi-meta/moi](https://github.com/moi-meta/moi). Nothing of ours is
  committed to it and nothing is sent back to Moi.
- `aether-port` is this: the ports, the runtime, the packages and the
  translator. None of Moi's files are in it.

To follow Moi's changes, update `upstream`, run the ports again, and
`port.sh --pin`. [`TRACKING.md`](TRACKING.md) says which commit of Moi's the
ports are made from.

## Licence

Moi is MIT, copyright Mohammadreza Hajianpour ([LICENSE](LICENSE)), and so is
everything added here. His copyright notice stays on what is translated from
his source.

Sona plays through libmpv, which is not in this tree and is usually GPL: see
[`packages/README.md`](packages/README.md) before giving Sona out with it.

The fonts are under their own licences, each beside its files: Open Sans in
[`fonts/`](fonts/), and Vazirmatn in [`packages/moi_pdf/`](packages/moi_pdf/).

Three Moi packages are "all rights reserved" and not MIT: `moi-mpv`,
`moi-spectrum` and `moi-swatches`. Nothing is copied or translated from them
and their source was not read. What the apps need of them is written afresh,
in `packages/moi_swatches` and `packages/moi_mpv`.
