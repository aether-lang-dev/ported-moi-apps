# moi apps in Aether

Mohammadreza Hajianpour's [moi](https://github.com/moi-meta/moi) example apps,
ported to [Aether](https://github.com/aether-lang-dev/aether), their views
drawn by AeVG in an [aether-ui](https://github.com/aether-lang-dev/aether-ui)
window. moi is MIT; so is everything here, and his copyright notice stays on
what is translated from his source.

## Branches

- `main` mirrors `upstream` (moi-meta/moi). Never commit to it.
- `aether-port` is the port: this directory, the translator and no file of
  his. `port.sh` works on a checkout of `main` beside it, `upstream/` at the
  root unless `MOI_ROOT` names another, made the first time as a worktree.
  To follow his changes, update `main`, run the ports again, and
  `port.sh --pin`.

Nothing is sent back upstream. The `upstream` remote's push URL is disabled.

## Running it

```sh
ports/aether/port.sh minimal     # translate, patch, build, hold to moi
ports/aether/port.sh signals
ports/aether/port.sh tasks
ports/aether/port.sh list
ports/aether/port.sh form
ports/aether/port.sh reading
ports/aether/port.sh relay
ports/aether/port.sh characters
ports/aether/port.sh tally
ports/aether/port.sh daybreak
ports/aether/port.sh palette
ports/aether/port.sh hello
ports/aether/port.sh folio
ports/aether/port.sh sona
ports/aether/tasks/build/tasks
```

Daybreak keeps its tasks where moi's does, in the user's own preferences
directory (`~/Library/Application Support/moi/Daybreak/` on macOS), unless
`DAYBREAK_DATA` names a directory that is there already. It finds its
pictures, fonts and sound in `examples/daybreak/assets` of moi's checkout
(`upstream/` at the root of this repository), so it is run from where it was
built, with that checkout there.

Folio keeps its notebook where moi's does too, `data/folio.db` in the
preferences directory of `Folio`, or of another name that `FOLIO_STORE`
gives. `port.sh` gives each side a home of its own for the check, so the
user's is not touched (below).

Sona keeps its settings, its library's index and its subtitles the same way,
in the preferences directory of `Sona` or of the name `SONA_STORE` gives. To
play anything it needs libmpv where it runs (`brew install mpv`, or
`MOI_MPV_LIB`); `port.sh` does not, since the check stands in for a player.

`port.sh` needs moi's pinned Chez (his own `./moi` builds it the first
time), `cmake` and `ninja` (his host is built with them, as for any
`moi build`; SDL3 is fetched and built by his tools the first time), `ae`
on the PATH, and aether-ui at `~/scm/aether-ui` or `AETHER_UI_ROOT`. His
tools work from the root of his tree, so `port.sh` links `tools/aether.ss`,
`tools/aether` and `ports` into his checkout while it runs. His
build directory, `build/` there, is one for the whole tree: run one `port.sh` at
a time. Where his project pins packages, `port.sh` has his `./moi deps`
fetch them and check them first: Relay's is `moi-channels`, Tally's
`moi-csv`, `moi-datetime` and `moi-pdf`, Daybreak's `moi-forms` and
`moi-sound`, Palette's `moi-swatches` and the `moi-spectrum` that brings:
those two for moi's side of the check only, see below; Folio's is `moi-i18n`,
and its check needs the `sqlite3` command, as Sona's does, whose packages are
`moi-settings`, `moi-metadata`, `moi-icons`, `moi-playback` and `moi-mpv`. A
package here that has C of its own (`@source` in its `module.ae`) is
compiled by `port.sh` with the C compiler and handed to aether-ui's build. `pins` names the Aether, aether-ui and moi the ports were last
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
  called; a function that gives one signal or another, two functions, one
  that reads it and one that sets it), given types from how the app uses its values, and written: a
  record is a `struct`, a list a slice, `map` and `filter` loops, a `let`
  that goes round by its own name a `while`, an `update` and those it is
  made of (`extend-effects`, a `defevent` that helps another) functions, a
  view a function of builder calls. A form it can not say is left as
  `// untranslated:`, and `port.sh` stops on it. What may be one thing or
  another, as what a worker gives often is, is a `Part`, asked which it is;
  what may be `#f` is an optional. A number that is whole in one call and
  not in another is a `float`, one that is made of a date's seconds a
  `long`. A function inside another that is called more than once is a
  function of its own, given what it used of the other's names; one that is
  handed an element, or a function to draw it with, is written out where it
  is called, so an app's painters are its own code in Aether too. What
  Scheme's `read` and `write` keep in a file is a `Part` as well. A function the app's view
  and update never reach has no types, and is left out with a comment.
  With Sona came: a function written for two counts of arguments, and one
  whose parameter is taken apart where it is named; three values or more
  given at once (the function is written out where they are taken); a
  `defevent` inside a function; tables of things by name (two lists side by
  side); a pair of two things that differ, and a list of just so many, as
  `Part`s; what may be one record or another, by a name `hand.inc` gives it;
  a name that starts as `#f` and is given something later; `fold-right`,
  `remq`, `substq`, `list-head`, a map over two lists, and comparison
  whatever the case; a function of the app's that is asked after before it
  is defined; and words that are never true on a desktop
  (`playback/document-provider?`), with what hangs on them left out.
- `moi_ui.ae` — his view tree, hand-written: laid out by his rules
  (`layout.sls`, `tree.sls`) and painted as his default painter does
  (`view.sls`), through AeVG. So far: inset, surface, column, row, stack,
  scroll view, lazy column, form, field, spacer, label, button, text button, icon button,
  checkbox, checkmark, switch (`switch_button`: `switch` is a word of
  Aether's), radio, slider, progress bar and status; the wrappers size, at,
  offset, keyed, selected, disabled, inert, themed, type style, typography,
  corner radius, content padding, transition, slide (at one place or the
  other), presence (there or not), animate, gestures, on back, on submit,
  autofocus, a request to scroll, and paint; themes made from Night and Day
  with some of their tokens other; with what a painter draws by: bounds,
  translate, scale, rotate, opacity, clip, rounded rectangles, paths, pictures,
  shadows, labels in the app's own fonts, measured and fitted text, a line
  that goes by, the values the view is animated by, and whether what it paints
  is pressed, has the keyboard or is under the pointer, the theme an element
  is in with its colours and sizes, a box filled from one colour to another,
  and an element that is nothing but what is painted; High contrast, the
  third of moi's themes; the timers `after`,
  `every` and `cancel`; work done off the window's thread, below; dates, and
  Scheme's data read from a file and written to one; and of the host, the
  window's bounds and insets, `keep_awake`, `system_bars`, `supports`, the
  clipboard, the battery, an accelerometer that is not there, the host's log, the
  preferences directory and an app's own directory in it, the dialogs that choose a file to open or save or a
  folder, reading, writing and listing what they give, and other windows that
  an app paints itself.
  And for Folio: moi/navigation, its tabs and visits, what is kept of
  them and a link taken apart; of moi/navigation/ui the host of a visit with
  the one it came from beside it and an edge to drag it back by, the tabs, a
  dialog and a bottom sheet over a page, with a scrim that dismisses; of
  moi/controls the safe part of the window, a loading page, a sheet's panel, a
  chip, a field with a button that empties it and a field of more than one
  line; a lazy column whose rows are as high as they measure; work done in
  the order it was asked for, and waited for as an app ends; and Scheme's
  vectors, read and written.
  And for Sona: a window of the size the app asks for; of moi/view a panel
  over a page that gives the keyboard back when it goes (`modal-layer`), a
  field with something after what is typed, the wheel where nothing scrolls,
  a slider that says where it is while it is dragged; of moi/canvas
  gradients of any number of stops, down, across or round a point, a
  backdrop, glass (not blurred), an SVG of one colour drawn in another,
  pictures made of pixels, fitted and masked ones (not cut), and a film's
  frame; work that says how far it is; files in the app's own store; the
  clipboard read; dotted pairs read and written; and, where the check
  stands in for them, the window's title bar and buttons, the system's
  media session and the network.
- `packages/` — moi's packages that an app uses, in Aether: see below.
- `moi_theme.ae` — his Night, Day and High contrast themes, their values read
  out of moi by `tools/aether.ss --theme`. Night and Day differ only in
  colours, and it stops if they come to differ in more; High contrast's sizes
  that are not Night's, its ring and two of its corners, are written out.
- `port.sh <app>` — theme, translate, `fixups.patch`, nothing left
  untranslated, build, and the check below.
- `<app>/port.inc` — the app's source, and the controls to tap in the
  check. It is where a type the translator can not see goes: Folio says what
  four of its words give, which take a note apart, a note being a vector of
  four things that its Scheme does not name; the other twelve of the first
  thirteen need none. Sona has a `hand.inc` beside it, for what is said of
  it at more length: which of its functions are written by hand (`hand.ae`,
  which the translator puts in before `main`), what its records' fields
  hold, a name for what may be one record or another, and what some
  messages carry.

A message is a tag and its parts, as moi's is a list: a part is a number,
some text, true or not, or a list of those (`Msg` and `Part`). Which of them
each part of a message is, the translator finds from where the app makes it:
in its view, by what its work gives, or by what is sent through its channel.

Work is really done beside the window's thread, on Aether's `std.worker`,
and nothing but that thread touches the app's model, its view or the
elements:

- `(async/perform key ...)` is `perform`: the work runs on a pool thread, and
  `(worker key done value)` comes back to the window's. Asking again, or
  `(async/cancel key)`, drops what has not come. Work that panics comes back
  as `(worker key failed why)`. `perform_for` is the same with a time limit,
  after which it is `(worker key timeout #f)`, for work that is given a
  function to ask whether to stop.
- What Relay uses of `moi-channels` is `make_scope`, `scope_spawn`,
  `channel`, `channel_send`, `listen` and `scope_shutdown`: each spawn is a
  thread of its own; a channel is a ring of so many places on `std.sync`'s
  atomic numbers, in which a sender waits while it is full; and the window's
  thread is told when there is something, and takes up to sixteen at a time.
  Cancel stops the threads, one waiting to send among them, and waits for
  them to end, as his does. This is written afresh: nothing is copied or
  translated from the package, whose names the translator only maps to these.
  A thread finds its scope in his by a parameter of the thread; here a
  function that asks for it is handed it, `scope`, by the translator.

None of the first thirteen has a hand-written part or a `fixups.patch`.
Sona has a hand-written part, some 500 of its 3,300 lines written again in
`sona/hand.ae` ([which, and why](sona/README.md#what-is-written-by-hand)),
and no patch.

## The packages

Tally counts and exports with three of moi's packages, and Daybreak asks
what is typed in it to keep the rules of a fourth. Their code is MIT, each
with his notice, which is here beside what is translated from it. They
are modules of their own, which know nothing of `moi_ui.ae`, and could go
into Aether's library or anybody's program. `port.sh` links into a port those
it imports. Palette's two are another matter, not MIT and not translated:
the sixth module here is written afresh for it, and does know `moi_ui.ae`.
Folio translates with a seventh of his, `moi-i18n`, MIT as the first four
are. The eighth module is no package of his but moi's own library for
SQLite, of which it has what Folio uses; it knows `moi_ui.ae` too, a row
being a `Part`.

| Module | From | What it is | Not in it |
|---|---|---|---|
| `packages/moi_csv` | `moi-csv` 0.4.0 | records read strictly from UTF-8, quotes and all, each error with its record and field, limits, a stop asked for; records written plainly, or safely for a spreadsheet | reading from a port a piece at a time: it takes all the bytes |
| `packages/moi_datetime` | `moi-datetime` 0.4.0 | Gregorian and Jalali dates from an instant and from each other, in English and Persian, numbers or the month's name. The Gregorian calendar is `std.time.calendar`'s; the Jalali is translated | time zones and their table, times of day, adding days and months, the instant of a date |
| `packages/moi_pdf` | `moi-pdf` 0.4.0 | all of it: a table as an A4 PDF, its font embedded, Persian shaped and laid right to left | nothing; the row that starts a page is an empty one, not the symbol `page-break` |
| `packages/moi_forms` | `moi-forms` 0.6.0 | all of it: rules for what is typed in a form, the first of a field's that objects, and what is wrong field by field | nothing; a rule is a value that `check` asks, not a function, and two fields of one key are not refused |
| `packages/moi_sound` | written afresh, for what Daybreak uses of `moi-sound` 0.4.0 | a sound loaded, played at a volume, over itself if it is asked for again, and let go of, on `std.audio` | pitch, pan, looping, fades, groups, and stopping one: `std.audio` has them |
| `packages/moi_swatches` | written afresh, for what Palette uses of `moi-swatches` 7.0.0 and `moi-spectrum` 5.0.0, which are not MIT: see below | five shades of a hue, a colour as `#RRGGBB`, and a button that is a swatch of one | all else of theirs, which was not looked at |
| `packages/moi_i18n` | `moi-i18n` 0.6.0 | all of it: a message in the reader's language or the nearest that has it, which way the language is written and a list turned to suit, the form a count takes, and numbers and dates in the language's digits | nothing; a catalog is one list of text, three at a time, and a fraction to be written is a float where his is exact |
| `packages/moi_database` | moi's own `moi/database` and `moi/private/sqlite`, in part, on Aether's `contrib.sqlite` | a file opened and brought up to date by the migrations it has not had, statements with values bound to them, rows as vectors, and a transaction, one inside another a savepoint | blobs, `define-entity` and what is made of it, `last-insert-id`, and his refusal of a linked path |

Sona's five each have a `check.sh` of their own beside the port's check,
which plays nothing: three of them have a stand-in for it (`stand_in`), as
`moi_sound` has `silent`, and their own checks play moi's test media to no
speaker.

| Module | From | What it is | Not in it |
|---|---|---|---|
| `packages/moi_settings` | `moi-settings` 0.4.0 | a schema of fields with defaults and rules, a revision and a migration; the text of some settings; a file saved with the one before it kept as `.prev`, and restored from either. Written by his Scheme and by this, 48 files are the same byte for byte | `open`, `get`, `set!` and `snapshot`, and the save done off the thread; numbers Scheme reads and Sona does not write (`1/2`, `#x1F`, more than 64 bits). It could sit on Aether's `std.recoverable`, which no release has yet |
| `packages/moi_metadata` | `moi-metadata` 0.5.0 | a folder's entries, with a version of each; a file's title, artist, album and length; its cover as pixels. His native code for macOS and Linux, unchanged, behind an Aether module | Windows and Android; a bitmap of the cover, which is the runtime's to make. Linux is not tried |
| `packages/moi_icons` | `moi-icons` 0.5.0 | his 32 icons, where each is, and each drawn about a point in a colour, by the runtime's `canvas_svg` | nothing |
| `packages/moi_playback` | `moi-playback` 0.6.0 | a file loaded, played, paused, sought and closed, how far and how long, volume, speed, the picture's size, over `moi_mpv` | the pickers, which are `moi/documents`'; `video!` and `fullscreen!`, which are a window's; Android's documents |
| `packages/moi_mpv` | written afresh on libmpv, for what Sona uses of `moi-mpv` 6.0.0, which is not MIT: see below | one mpv player: load, play, pause, seek, the end of a file, volume, mute, speed, tags, audio and subtitle tracks, keys for mpv's own bindings, the video as RGBA frames in memory, and OpenSubtitles' hash of a file | `rounded-video!`, `player-action` and the rest of what is a window's or a document provider's; all else of theirs, which was not looked at |

`moi-mpv` is "All rights reserved". Its source was not opened, read, copied
or translated: of the package only its README and the names in its
`moi-editor.json` were looked at. `packages/moi_mpv` is written from
libmpv's own public headers, `mpv/client.h` and `mpv/render.h` of mpv 0.42.0.
libmpv is not linked: the module's C finds it when the program runs, and
where there is none says what to install. Its `check.sh`, and
`moi_playback`'s, play moi's test media to no speaker (`ao=null`) and no
window.

`moi-swatches` and `moi-spectrum` are "All rights reserved". Their source
was not read, copied or translated; moi's own tools fetch and load them, to
run his Palette for the check and to tell the translator which of the app's
words are theirs. `packages/moi_swatches` was written from what his Palette
shows when it runs: each button's size, name and state in the check, the five
colours of each of the 24 hues the app steps through, and a picture of its
first frame for how a swatch is drawn. The colours are the textbook's HSV to
RGB, with a saturation and a value for each shade that were fitted to those
120 colours and give every one of them. Unlike the others this module imports
`moi_ui.ae`, because it makes an element; Aether looks for a module's imports
beside it, so `port.sh` links `moi_ui.ae` and `moi_theme.ae` there
([GAPS.md](GAPS.md)).

`std.encoding` has a `csv_split`, which knows no quotes, so it is not used;
Aether's library has nothing for a calendar but the Gregorian, for a PDF,
for a form or for a catalog of messages. See [GAPS.md](GAPS.md).

Daybreak's own files are not copied. Its landscape, balloon and icons were
drawn for it, and its sound is what `tests/tone.ss` of moi-sound writes, byte
for byte, all of it MIT; its fonts, Outfit and DM Serif Display, are under the SIL Open
Font License, whose text is beside them in `examples/daybreak/assets/fonts`.
The port reads them from there.

`packages/moi_pdf/vazirmatn.ttf` is Vazirmatn Regular 33.003, unmodified, and
`metrics.bin` the table moi-pdf makes from it, both copied from the package.
They are under the SIL Open Font License 1.1, Copyright 2015 The Vazirmatn
Project Authors; the whole of it is in `packages/moi_pdf/LICENSE`, which must
go wherever they do. A PDF made with the font is not under it.

An error these raise in his is a panic here, whose reason `moi_csv.error_of`
takes apart, so that his `(guard ...)` is a `try` and `catch`.

The generated file's header says where it is from: moi's commit, and for
each of the app's files the last of his commits to change it.

## How a port is held to his app

`tools/aether.ss --oracle` writes a copy of his app whose `(view/run ...)`
is a call of `tools/aether/oracle.sls`, and his own `./moi build` builds
that into his native host. Run there, it mounts his view in his headless
tree (`moi/test/screen`) and writes a line for each element: key, role,
bounds, state (a checkbox, switch or radio on or off, a slider or progress
bar's value, ends and step, what is in a field, a control selected, disabled
or slid away), font size, corner radius, text colour and name. Because it is
his build and his host, the app has what it has when it runs: the screen's
insets, his packages, the host's services. The port, run with `MOI_DUMP` set, writes
the same lines without opening a window. `port.sh` diffs the two, as the
app opens and again after each of the steps `port.inc` names, in turn. A
step is one of:

- `key`, or `above/key` where a key is not the only one: a press and
  release in the middle of that control. His tree finds his control and
  gives its message to his `update`; the port's finds its own.
- `key@f`: the same, the fraction `f` of the way across it: where on a
  slider. `key@f:g` is so far across and the fraction `g` of the way down.
- `key%hold`: a press held for a second. `key%dx:dy`: a drag that far, from
  the middle or, `key@f:g%dx:dy`, from there. `key%dx:dy:down` is the drag
  not let go of, so that what is on screen while it is held is compared, and
  `%up` lets go.
- `key~v`: the wheel turned `v` steps over it.
- `key=text`: a field tapped, and text typed in it, `␣` standing for a
  space.
- `key^enter`: a key, by his name for it, to whatever has the keyboard; what
  is before the `^` is for the reader.
- `+seconds`: the time it is, so much later. No timer goes for it.
- `!key`: the timer `key` coming due, if the app has set it. His `update` is
  given the timer's message; the port's timer is made to go.
- `<key`: all that the work or the source `key` sends, given to `update` as it
  comes, until it has given its result or the app has stopped it.
- `>name`: the dialog that is up answered with the file or folder of that
  name in the port's `fixtures/`; `>` alone, cancelled.
- `<key:tag:1:2`: of what it sends, the one message `(tag 1 2)`. Two threads
  send in no order of their own, so a step in the middle says which.
- `|key`: the work `key` waited for until its result is there, and not given
  to the app: before a step that stops it.
- In a name `␣` is a space and `″` a `"`, `above/key` is cut at its last `/`,
  and `*0.m4a` is any key that ends so: Sona's keys are files' paths, and
  lists as Scheme writes them. `>*name` answers a dialog with a file of the
  directory `(shared ...)` names in `port.inc`, `>*` with that directory,
  and `>a,b` with more than one.
- `&drop=a,b` files let go of over the window, `&open-file=` one the system
  opens the app with, `&window=maximized` what the window has become,
  `&media=next` and `&media=seek:30` the system's media controls,
  `&player=name` a key in the player's own window, `&clipboard=text` what is
  on the clipboard.
- `&pause`, `&resume`, `&stop`: what his host tells an app that is put aside,
  taken up again and ended. What `stop` asks for is done as his loop does it
  while it closes, work waited for included. `&open-url=moi-folio://note/2`
  is a link the app is opened by.

The work is done on both sides, not made up: his by his own workers and
channels, on Chez's threads, run by the oracle as his loop runs them; the
port's on Aether's. Only the messages wait, on both sides, for the step that
asks for them, and a message that never comes stops the check.

Nobody is there to answer a system dialog, on either side, so there the
check stands in, the same for both: his app's copy is given
`tools/aether/documents.sls`, which is his `moi/documents` but for the four
words that ask for a dialog and its answer, and the port's runtime notes the
dialog instead of putting it up. Which dialog is up, for what types or with
what name suggested, is a line of what is compared. What is done with the
answer is not stood in for: his documents and the port's read, list and write
real files, each a fresh copy of `fixtures/`, and after every step the two
directories must be the same, byte for byte. A step that sets work going does
not take its message, but both sides let it finish before they end, so that a
file being saved is there on both. So the reports they save are
compared too, as text, as CSV and as PDF. Both are told the same time,
`MOI_CLOCK`, since a report has its date in it.

A second window his host opens, under SDL's dummy driver, which shows none.
`tools/aether/window.sls` and `canvas.sls` note what the app paints in it, as
the port's runtime does: size, title, background, and each label's place,
size, colour and words, which are lines of the comparison.

An app may keep files of its own, as Daybreak does. `(data "NAME")` in
`port.inc` is the variable that tells it where, and each side is given a
directory of its own, compared after every step like any other. `(from
"fixtures-kept" step ...)` is a run that starts with the files in that
directory of the port's; and after the last step of each run the app is
started again on what that run left, on both sides.

Folio keeps its notebook in the user's preferences directory, by a name.
`(store "FOLIO_STORE")` is the variable that gives the name, which in the
check is `check`; and each side is given a home of its own for the run, in
its directory of files: `CFFIXED_USER_HOME`, which CoreFoundation, and so
SDL, which moi's host asks, takes for the user's home on macOS, and
`XDG_DATA_HOME` elsewhere. Nothing of the user's is read or written. A
fixture there goes where the app keeps its files, and one named `x.db.sql`
is the SQL that makes the SQLite file `x.db`, which the `sqlite3` command is
given.

An SQLite file is the one thing that is not compared byte for byte: SQLite
writes its own version into the file, and moi's host has another than
Aether's `contrib.sqlite`. What is in it is compared after every step, as
`sqlite3`'s `.dump` writes it, every table and every row, with the version
of its schema. What Folio keeps of where the reader was is a row of text
there, written by Scheme's `write` in his and by the runtime's in the port,
and must be the same to the letter.

The window is 360 by 640, or what `(size 1040 762)` in `port.inc` says; a
file `env` in a fixtures directory is lines `NAME=value` that both sides are
run with, for that run: `MOI_ORACLE_SIZE=420 700`, `MOI_PLATFORM=linux`.
`(shared "dir")` is a directory of moi's that both read where it is, and
`(documents "dir")` one of the port's whose files are put where a dialog's
answers are looked for; with it both sides are run in one place, turn about,
since an app may keep a file's path. `(settled)` has the work a step sets
going finish before the next step, on both sides.

What needs a device or the network is stood in for, the same on both sides,
and what it was asked is noted and compared, line for line and in order: a
player (`tools/aether/player.sls`, `playback.sls`, `mpv.sls`; the port's is
`stand_in` of `packages/moi_mpv`), a file's tags (`metadata.sls`), the
system's media session, the window's title bar and buttons (`window.sls`),
and the network (`http.sls`: the answer to a request is a file of the port's
`http/`, and nothing is sent). Time for these is the seconds the steps
`+seconds` let go by, and `(random n)` gives the same numbers every run.

What an app paints itself is compared too. When the elements have been
written, each of them that has a painter of its own is asked to paint, on
both sides, and what it draws is noted and not drawn: a line for each box,
path, picture, shadow and label, with where the transforms around it put
three of its corners, its colour and how faint it is; a gradient with each
of its stops; and, for Sona, glass, a backdrop, an SVG and a fitted or
masked picture. moi's painters call
`tools/aether/canvas.sls`, which is his `moi/canvas` but for the words that
draw and those that measure; the transforms are his. They are told that
motion is reduced, as the port's are. And what is played: his `moi-sound`
goes on doing its work, for SDL's dummy driver, and `tools/aether/sound.sls`
notes what was loaded, played, how loud, and let go of; the port's is mixed
by `std.audio` with no device.

What an app writes in the host's log with `moi/log-line` is compared, line
for line: his host's is on its standard error, after the lines his host
writes itself as it starts, and the port's the same. And what it puts on the
clipboard: under SDL's dummy driver that is SDL's own and not the system's,
and his copy of the app says what is there as it ends; the port, with no
window, keeps the text and leaves the system's clipboard alone.

A package's own painter draws by moi's canvas itself, not the check's
stand-in, so of a swatch of Palette's the check sees that it paints and not
what. The port's says the same and no more.

His headless tree measures text as his own tests do: three fifths of the
font size for each character, not the host's font. So do the bounds
compared here, on both sides, wherever a width of text decides one, and so
do the painters.

What that does not hold:

- Pixels. The port draws text in Open Sans, moi in the system font, so
  words differ in width; no element's bounds depend on that yet. Each weight
  is a file of its own: `fonts/` has moi's four, regular, medium, semibold and
  bold, and where one is not found the port draws medium regular and
  semibold bold. The medium (from Google Fonts) and the semibold (from the
  font's project) are of the Open Sans of 2020, under the Open Font License
  beside them; the other two are the older, under Apache's.
  Daybreak has fonts of its own, and is drawn in them. moi's default
  painter's work, for the elements that have none of their own, is not
  compared, only that of an app's painters.
- Motion. His elements move to a new place along a curve; the oracle lets
  his settle and compares where they end. The port's are there at once, a
  panel or a sheet that slides among them, and a list let go of in passing
  stops. The port tells its painters that motion is reduced, so Daybreak's
  sky rests, its day and night change at once and no sparks fly from a task
  that is done, as in moi for somebody who has asked for that. `MOI_MOTION=1`
  has the values an app is animated by go by his curves: the balloon, birds
  and stars move, the colours fade. Nothing in the check is of that. It is
  not how the port runs because AeVG keeps some of all it paints: Daybreak
  with its sky moving grew by 165 MB a second and took all of a processor,
  measured on an Apple silicon Mac. Characters' line that is too long for its
  room stays at its start for the same reason, and `MOI_MARQUEE=1` has it go
  by, at 65 MB a second.
- Memory. Each time Daybreak is painted again, which is when anything in it
  looks other than it did, the pointer over another control included, AeVG
  keeps 4 to 7 MB for good; a hundred such came to 660 MB. Left alone it does
  not grow. See [GAPS.md](GAPS.md).
  Those figures are of aether-ui before `7e2bac98`, which mends most of it.
  With that, measured once in a window: Daybreak starts at some 325 MB, does
  not grow left alone, grew 8 MB over a hundred clicks, and with
  `MOI_MOTION=1` grew some 4 MB a second with a processor nearly all taken.
  With `42349446` the hundred clicks were 5 MB and motion some 3 MB a
  second, all of it what `vg.defs` keeps of each clip path.
  With `59611574`, and the port clipping by `vg.clip_rect`, Daybreak with
  its sky moving stayed at 330 MB for the 15 seconds it moves, with a
  processor still nearly all taken. Motion is still not how the port runs:
  that has not been decided, nor measured for longer.
  With `e72effa2`, which keeps the points of a path that is drawn again
  unchanged, the moving sky takes half a processor where it took nearly all.
- A picture that is turned, as the balloon is, a little, when it moves: it is
  drawn unturned. The shadow under Add task is drawn as moi's
  software renderer draws it, not blurred as his others do.
- Work that reports on its way or has a lane: `perform` has neither yet, and
  the translator leaves them untranslated. Work that fails or is out of time
  is done, but no step of a check does either. His
  workers run four at a time, the port's as many as there are cores.
- A count of graphemes, where a virama has no consonant before it, which
  ordinary text has not: `std.unicode` counts one fewer. Its tables are Unicode 18's, moi's
  17's.
- Emoji are drawn by the system's own text (`vg.text_sized`), in colour on
  macOS, in runs between the letters, which are paths as before. On Linux
  and Windows that has not been tried, and they may be boxes. Seen in a
  window; the check has no window, and compares none of it.
- A field's editing. The port's caret is at the end of the text: typing
  adds there and BackSpace takes from there. His editor moves the caret,
  selects, pastes and composes.
- The wheel in a real window. The check turns it in moi's steps; how far
  the host's own wheel units move the view is a guess nobody has yet
  tried by hand.
- Dragging a slider, which the port does and the check does not: it presses
  and lets go in one place.
- What Scheme can write that Daybreak does not: a task file edited by hand
  may have comments, brackets, `#x1F` and names in bars, and is read as moi
  reads it; one with a whole number of ten figures or more, which moi would
  take for a next task, is refused.
- A tap felt in the hand when a task is done, which moi asks a Mac's
  trackpad for: `haptic` does nothing.
- The battery and the accelerometer. moi's headless host says there is
  neither, and so does the port with no window, so Hello's charge and its
  three bars of readings are never on show in the check. In a window on macOS
  the port asks `pmset` how full the battery is, every fifteen seconds as
  the app asks; elsewhere, and for the accelerometer everywhere, there is
  none. Nothing checks either.
- The clipboard failing. aether-ui's word says nothing of whether the text
  was put there, so Palette always says Copied; moi's headless host never
  fails either.
- The app being put aside, taken up again and ended, in a window: moi says
  `pause`, `resume` and `stop`, and the port, having nobody to tell it,
  none of them. In the check they are steps, and Folio's answers to them
  are compared. A link that opens the app is a step there too; in a window
  the port takes one only as it starts, after `--open`.
- A list scrolled by more than the check scrolls one: a measured lazy
  column keeps the row at the top where it was when its rows become others,
  as his does, by asking each row its key, which it does of lists of up to
  2,048 rows.
- Upper case of letters other than A to Z (`string-upcase`): `std.string`
  knows those, and `std.unicode` folds case but has no upper. Folio writes a
  folder's name so, and its three are plain.
- A script Open Sans has no letters for, Persian among them: in a window it
  is drawn by the system's own text, a run at a time, joined and in its own
  direction, but a line of two scripts is not reordered. No window, no
  check.
- The host. `insets` says none is supported and the safe part of the window
  is all of it, as on a desktop. `system_bars` does nothing; his does
  nothing but on Android. `keep_awake` runs macOS's `caffeinate`, and says no
  anywhere else; his lets the display sleep while another app is in front,
  this does not. The check opens no window, so it sees only that the request
  is taken, on both sides. See [GAPS.md](GAPS.md).
- The system's dialogs themselves. aether-ui's wait where they are called, so
  one is put up just after the message that asks for it, and the answer
  waits to be asked for, as his does. They can not be told which files to
  offer: his Text offers `.txt` and `.md` first, this every file.
- A second window's events. Its being closed by its own button is told to the
  app, up to a quarter of a second late; its being resized, moved or exposed
  is not, as the port paints it larger than it can get. moi ends the app
  when its first window closes; here, on macOS, it goes on until the second
  has been closed too.
- A document the system lends (Android's `content://`), and one of over 16
  MiB, which is refused on both sides and is not in a step.
- A slider of anything but whole numbers: it is translated, and no app here
  has one to check it by.
- What `moi_ui.ae` does not do at all yet: the bar that shows how far a
  view is scrolled, scrolling by the keyboard, a window that changes its size while it is open, cutting what is in an element to it (`clip-children`), cutting text
  too long for its box, an error message of more than one line, and a
  form putting the keyboard in its first field in error.

## The apps

Each has a README of its own, with a picture of the port; `shot.sh` makes
the picture.

| App | His source | State |
|---|---|---|
| [`minimal`](minimal/) | `examples/minimal.moi` | translated, no fixups; 6 elements as his, at first and after three taps |
| [`signals`](signals/) | `examples/signals.moi` | translated, no fixups; 5 elements as his, at first and after three taps |
| [`tasks`](tasks/) | `examples/tasks` (`main.moi`, `tasks/card.moi`) | translated, no fixups; 24 elements as his, at first and after each of four taps: a task completed, one starred, the order reversed, one cleared |
| [`list`](list/) | `examples/list.moi` | translated, no fixups; 32 elements as his, at first and after each of: a row picked, the wheel turned down the 10,000 rows, a row there picked, the wheel turned back |
| [`form`](form/) | `examples/form.moi` | translated, no fixups; 8 elements as his, at first and after each of nine steps: Enter in the empty field (refused, the error shown), a name typed, the box ticked and unticked from the keyboard, Enter (saving, the form faint), the save's timer, Reset |
| [`reading`](reading/) | `examples/reading.moi` | translated, no fixups; 14 elements as his, at first and after each of nineteen steps: the theme and the unit changed, the slider pressed and moved by keys, pages and minutes added, by the pointer and Enter, up to the goal and against it, the radios moved by arrow keys |
| [`relay`](relay/) | `examples/relay` (`main.moi`, `relay/count.moi`) | translated, no fixups; 6 elements as his, at first and after each of seven steps: a count started, the first two partial counts arriving, Cancel with both threads at work, a second count, one of its partial counts, and all the rest up to Finished, 78,498 |
| [`characters`](characters/) | `examples/characters` (`main.moi`, `characters/model.moi`) | translated, no fixups; 8 elements as his, at first and after each of seventeen steps: the settle timer, the worker's result bringing the panel in, typing, BackSpace over a letter and an emoji of two code points, Clear, a result dropped because of a later letter, a text longer than the preview |
| [`tally`](tally/) | `examples/tally` (`main.moi`, `tally/words.moi`, `tally/exports.moi`) | translated, no fixups, with three packages; 18 elements as his, the dialog and the second window too, at first and after each of seventy-one steps: words counted, records and a folder's files; the report popped out, followed and closed; a report saved as text, as CSV and as PDF, each file his byte for byte; a save over the source and one to nowhere refused, one cancelled; three CSV errors; text that is not UTF-8, none at all, and a file that is not there |
| [`palette`](palette/) | `examples/palette` (`main.moi`, `palette/model.moi`) | translated, no fixups, with one package written afresh; 18 elements as his, and the clipboard, at first and after each of 48 steps: Copy, each shade picked and some copied, the hue turned all the way round by +15 and half way back by -15, through 0 both ways, so that all 120 colours are compared |
| [`hello`](hello/) | `examples/hello.moi`, with `examples/demo/model.moi` | translated, no fixups, its painters too; 16 elements as his, what each paints and what is logged, at first and after each of 44 steps: the three themes, taps and the timer after them, the robot dragged, held and let go, a long press, the battery's timer, Motion with no accelerometer and its timer, and Tab, Enter and Escape round all four controls |
| [`folio`](folio/) | `examples/folio` (`main.moi`, `folio/`: `model`, `view`, `messages`) | translated, no fixups, its card's painter too, with one package and moi's SQLite library; some 20 to 60 elements as his, and what each card paints, at first and after each of 190 steps in seven runs: a link followed when the notebook has opened, and six not taken; folders, search with accents, an emoji and Persian, a note typed, moved by the sheet, saved, left with the dialog; Persian and back, everywhere; the edge dragged back; the draft's timer, pause and stop; a list scrolled; Tab and Enter; a notebook kept with a note open, one whose place is gone, one of a later version and a file that is none. What is in the two SQLite files is the same after every step |
| [`daybreak`](daybreak/) | `examples/daybreak` (`main.moi`, `day/`: `model`, `store`, `view`, `agenda`, `sheets`, `editor`, `sky`, `art`) | translated, no fixups, its painters too, with two packages; some 40 elements as his, and what each paints, at first and after each of 117 steps in four runs: tasks done, starred, added with a date, a category and a time refused and then taken, edited, deleted, brought back by Undo or not in time, sorted, filtered, cleared; the calendar; day and night; the timers; the sound; the wheel, a long press, a sheet dragged away, Escape and Tab; a file of version 1, one that is broken with its backup good, and both broken. The files are his byte for byte |
| [`sona`](sona/) | `examples/sona` (`main.moi`, and the 22 files of `sona/`) | translated, no fixups, its painters too, but for some 500 of its 3,300 lines, written again by hand in `hand.ae`; with five packages, the player written afresh on libmpv; some 60 to 110 elements as his, what each paints and what is asked of the player, the window, the media session and the network, at first and after each of 461 steps in nine runs: the library scanned, browsed and searched; a track played, sought, ended, shuffled and repeated by a stand-in player; the queue and playlists; every menu, closed three ways; subtitles, from a file and from OpenSubtitles off the disk; volume and its settling; day, the panel pinned; full screen, taps, drags and the wheel; drops, the system's controls; Linux's window buttons; three smaller windows; settings damaged, lost, kept and old. The files are his byte for byte, and `library.db` row for row. In a window it plays music and video, by libmpv |

Daybreak's model was held to his in moi's Chez as well: some half a million
events made at random, 1,500 lists of them at a time, each followed by all
that the two then hold and show, and 6,000 task files at a time with
something in them changed at random, read by both. And 300 lists of steps
made at random, of whatever was on show, put through the check. They agree,
but for numbers too large for an `int`. That is not part of `port.sh`.
Daybreak's own `tests/model.moi` is not translated, nor is Folio's.

A signal is a module `var`, a computed value a function, and a memoized
view an ordinary function: the port describes the whole view again after
every message, so nothing is memoized.

Tasks has a second card, `explicit-task-card`, that its own parity test
mounts and its app does not. It is not in the port, and neither is that
test: `port.sh` holds the port to the app, not to his tests.

## Not ported from

`moi-mpv`, `moi-spectrum` and `moi-swatches` are "all rights reserved", not
MIT: nothing is copied or translated from them. Palette, which uses the last
two, is ported all the same, its own code being MIT: what it uses of them is
written afresh in `packages/moi_swatches`, from what the running app shows
and not from their source (The packages, above). `moi-mpv` was not read:
`packages/moi_mpv` is our own binding to libmpv, from libmpv's public
headers, and Sona is ported on it. `moi-tapsell` wraps a
proprietary SDK. See [GAPS.md](GAPS.md) for what the ports find missing in
Aether, aether-ui and ae3d.
