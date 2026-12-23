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
ports/aether/port.sh list
ports/aether/port.sh form
ports/aether/port.sh reading
ports/aether/port.sh relay
ports/aether/port.sh characters
ports/aether/port.sh tally
ports/aether/tasks/build/tasks
```

`port.sh` needs moi's pinned Chez (his own `./moi` builds it the first
time), `cmake` and `ninja` (his host is built with them, as for any
`moi build`; SDL3 is fetched and built by his tools the first time), `ae`
on the PATH, and aether-ui at `~/scm/aether-ui` or `AETHER_UI_ROOT`. His
build directory, `build/`, is one for the whole tree: run one `port.sh` at
a time. Where his project pins packages, `port.sh` has his `./moi deps`
fetch them and check them first: Relay's is `moi-channels`, Tally's
`moi-csv`, `moi-datetime` and `moi-pdf`. `pins` names the Aether and aether-ui the ports were last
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
  what may be `#f` is an optional. A function the app's view
  and update never reach has no types, and is left out with a comment.
- `moi_ui.ae` — his view tree, hand-written: laid out by his rules
  (`layout.sls`, `tree.sls`) and painted as his default painter does
  (`view.sls`), through AeVG. So far: inset, surface, column, row, stack,
  scroll view, lazy column, form, field, spacer, label, button, text button, icon button,
  checkbox, checkmark, switch (`switch_button`: `switch` is a word of
  Aether's), radio, slider, progress bar and status; the wrappers size, at,
  offset, keyed, selected, disabled, themed, type style, typography, corner
  radius, content padding, transition, slide (at one place or the other) and
  paint, with what a painter draws by: bounds, clip, label, measured text and
  a line that goes by; the timers `after`, `every` and `cancel`; work done
  off the window's thread, below; and of the host, the window's bounds and insets, `keep_awake`,
  `system_bars`, `supports`, the dialogs that choose a file to open or save or
  a folder, reading, writing and listing what they give, and other windows
  that an app paints itself.
- `packages/` — moi's packages that an app uses, in Aether: see below.
- `moi_theme.ae` — his Night and Day themes, their values read out of moi by
  `tools/aether.ss --theme`. They differ only in colours, and it stops if
  they come to differ in more.
- `port.sh <app>` — theme, translate, `fixups.patch`, nothing left
  untranslated, build, and the check below.
- `<app>/port.inc` — the app's source, and the controls to tap in the
  check. It is where a type the translator can not see goes; the nine apps
  so far need none.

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

No app has a hand-written part or a `fixups.patch`.

## The packages

Tally counts and exports with three of moi's packages. Their code is MIT,
each with his notice, which is here beside what is translated from it. They
are modules of their own, which know nothing of `moi_ui.ae`, and could go
into Aether's library or anybody's program. `port.sh` links into a port those
it imports.

| Module | From | What it is | Not in it |
|---|---|---|---|
| `packages/moi_csv` | `moi-csv` 0.4.0 | records read strictly from UTF-8, quotes and all, each error with its record and field, limits, a stop asked for; records written plainly, or safely for a spreadsheet | reading from a port a piece at a time: it takes all the bytes |
| `packages/moi_datetime` | `moi-datetime` 0.4.0 | Gregorian and Jalali dates from an instant and from each other, in English and Persian, numbers or the month's name. The Gregorian calendar is `std.time.calendar`'s; the Jalali is translated | time zones and their table, times of day, adding days and months, the instant of a date |
| `packages/moi_pdf` | `moi-pdf` 0.4.0 | all of it: a table as an A4 PDF, its font embedded, Persian shaped and laid right to left | nothing; the row that starts a page is an empty one, not the symbol `page-break` |

`std.encoding` has a `csv_split`, which knows no quotes, so it is not used;
Aether's library has nothing for the other two. See [GAPS.md](GAPS.md).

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
  slider.
- `key~v`: the wheel turned `v` steps over it.
- `key=text`: a field tapped, and text typed in it.
- `key^enter`: a key, by his name for it, to whatever has the keyboard; what
  is before the `^` is for the reader.
- `!key`: the timer `key` coming due, if the app has set it. His `update` is
  given the timer's message; the port's timer is made to go.
- `<key`: all that the work or the source `key` sends, given to `update` as it
  comes, until it has given its result or the app has stopped it.
- `>name`: the dialog that is up answered with the file or folder of that
  name in the port's `fixtures/`; `>` alone, cancelled.
- `<key:tag:1:2`: of what it sends, the one message `(tag 1 2)`. Two threads
  send in no order of their own, so a step in the middle says which.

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

His headless tree measures text as his own tests do: three fifths of the
font size for each character, not the host's font. So do the bounds
compared here, on both sides, wherever a width of text decides one.

What that does not hold:

- Pixels. The port draws text in Open Sans, moi in the system font, so
  words differ in width; no element's bounds depend on that yet. Medium is
  drawn regular and semibold bold: there are two weights of the font here.
- Motion. His elements move to a new place along a curve; the oracle lets
  his settle and compares where they end. The port's are there at once, a
  panel that slides among them.
- What an app's own painter draws (Characters' line of code points): neither
  side paints in the check. In the window that line, when it is too long,
  stays at its start, as his does where motion is reduced. `MOI_MARQUEE=1`
  has it go by, by his rule, but AeVG keeps some of all it paints and the app
  then grows by 65 MB a second. See [GAPS.md](GAPS.md).
- Work that reports on its way or has a lane: `perform` has neither yet, and
  the translator leaves them untranslated. Work that fails or is out of time
  is done, but no step of a check does either. His
  workers run four at a time, the port's as many as there are cores.
- A count of graphemes, where a virama has no consonant before it, which
  ordinary text has not: `std.unicode` counts one fewer. Its tables are Unicode 18's, moi's
  17's. Emoji are drawn as boxes: Open Sans has none.
- A field's editing. The port's caret is at the end of the text: typing
  adds there and BackSpace takes from there. His editor moves the caret,
  selects, pastes and composes.
- The wheel in a real window. The check turns it in moi's steps; how far
  the host's own wheel units move the view is a guess nobody has yet
  tried by hand.
- Dragging a slider, which the port does and the check does not: it presses
  and lets go in one place.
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
- The High contrast theme, whose spaces and corners are not Night's.
- What `moi_ui.ae` does not do at all yet: the bar that shows how far a
  view is scrolled, scrolling by the keyboard, Tab between controls, the
  pressed state, a window of another size than 360 by 640, cutting text
  too long for its box, an error message of more than one line, and a
  form putting the keyboard in its first field in error.

## The apps

| App | His source | State |
|---|---|---|
| `minimal` | `examples/minimal.moi` | translated, no fixups; 6 elements as his, at first and after three taps |
| `signals` | `examples/signals.moi` | translated, no fixups; 5 elements as his, at first and after three taps |
| `tasks` | `examples/tasks` (`main.moi`, `tasks/card.moi`) | translated, no fixups; 24 elements as his, at first and after each of four taps: a task completed, one starred, the order reversed, one cleared |
| `list` | `examples/list.moi` | translated, no fixups; 32 elements as his, at first and after each of: a row picked, the wheel turned down the 10,000 rows, a row there picked, the wheel turned back |
| `form` | `examples/form.moi` | translated, no fixups; 8 elements as his, at first and after each of nine steps: Enter in the empty field (refused, the error shown), a name typed, the box ticked and unticked from the keyboard, Enter (saving, the form faint), the save's timer, Reset |
| `reading` | `examples/reading.moi` | translated, no fixups; 14 elements as his, at first and after each of nineteen steps: the theme and the unit changed, the slider pressed and moved by keys, pages and minutes added, by the pointer and Enter, up to the goal and against it, the radios moved by arrow keys |
| `relay` | `examples/relay` (`main.moi`, `relay/count.moi`) | translated, no fixups; 6 elements as his, at first and after each of seven steps: a count started, the first two partial counts arriving, Cancel with both threads at work, a second count, one of its partial counts, and all the rest up to Finished, 78,498 |
| `characters` | `examples/characters` (`main.moi`, `characters/model.moi`) | translated, no fixups; 8 elements as his, at first and after each of seventeen steps: the settle timer, the worker's result bringing the panel in, typing, BackSpace over a letter and an emoji of two code points, Clear, a result dropped because of a later letter, a text longer than the preview |
| `tally` | `examples/tally` (`main.moi`, `tally/words.moi`, `tally/exports.moi`) | translated, no fixups, with three packages; 18 elements as his, the dialog and the second window too, at first and after each of seventy-one steps: words counted, records and a folder's files; the report popped out, followed and closed; a report saved as text, as CSV and as PDF, each file his byte for byte; a save over the source and one to nowhere refused, one cancelled; three CSV errors; text that is not UTF-8, none at all, and a file that is not there |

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
