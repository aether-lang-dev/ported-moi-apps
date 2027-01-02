# How a port is held to Moi's app

Two ways: his app and the port run side by side and compared, which is most
of this file, and his own tests of the app, in Aether.

## What is said of what is drawn

A port says what is on its canvas, by aether-ui's `canvas_semantics`, so that
a test can find a control by its name. After each step the check holds that
list to the one moi gives the system's accessibility (`semantic-items`): what
is in it, in what order and in what group, each one's role, name, value,
states, numbers, description, and how much of it shows. They are the lines
that begin with `said`. moi leaves out what is scrolled out of view; the
ports list it as not showing, and it is not compared.

It is also the first thing to compare where the keyboard is, and it found two
faults in the ports' runtime. A button that goes when it is pressed gave the
keyboard back to the wrong field, or to none; and submit in a field that
nothing submits kept the keyboard.

What is asked of a control by its name (press, set_value, scroll and the
rest) was tried by hand, through the driver, in Tasks, Editor, List, Themes,
Palette and Studio. No check does that by itself.

On macOS the same list goes to the system, for VoiceOver. aether-ui's driver
says what the system was given and told (`/canvas/1/semantics/system`): in
Tasks and List a control pressed the system's way did what it does, and the
system was told of its new value, and of the line in List that says which row
is selected. The focus is told of while the canvas has the keyboard. That was
tried by hand, headless; nobody has yet listened to a port with VoiceOver on.

aether-ui has keys of its own for what is drawn on a canvas, and leaves them
to a canvas that hears its own, as the ports' does. Thirteen keys sent to
Tasks, List, Palette and Studio did with it what they did before it.

## His tests, in Aether

Moi's examples have tests of their own, in `examples/<app>/tests`. Those
ported are in `<app>/tests/`, with his cases and his expected values, and
`port.sh` runs them before it compares the two apps. All 17 of his files are
there, for eight apps. They were written by hand; the translator does not
make them.

A test imports the port itself (`import tasks`), so what it calls is the code
the app runs: `tasks.app_begin()` first, for an app with values it works out
as it starts. Where his mounts a view with `moi/test/screen`, the port's uses
the runtime's `screen`, which lays a view out with no window and presses it:

```aether
screen(360, 84) callback { tasks.task_card(task) }
screen_key("tab")
m = screen_key("space")            // toggle 42
m = screen_tap("icon-button#0")    // favorite 42
```

What is sent goes to the test and not to the app. `screen_again` shows the
next view in the same screen, `screen_advance(0.1)` lets a tenth of a second
go by for the values the view animates, and `screen_await("primes")` waits
for what work or a source sends. There is no word yet for dragging, or for
comparing pixels.

Each was seen to fail on a port broken on purpose. They found three things
that comparing the apps had not: Sona ended when it was given a file with no
dot in its name, a message with more or less in it than its arm names was
taken or ended the app where moi passes it by, and a form in error did not
put the keyboard in the first field that is wrong.

What of his is not in them, which each says at its top:

- `collection` and `apply-names` of Sona, which its app never calls, so the
  translator leaves them out.
- Where Sona's picture is in its frame and its sleeve on its disc, and which
  side Folio's Save is on in Persian: the port has those written out in the
  views, which the comparison below is of.
- Panels half way in, and menus that grow with their list: the port's are
  there at once. The dimming behind them is stopped half way instead.
- In Sona's library, a folder inside itself and one file met twice.
- Relay's channel that holds nothing: the least the port's holds is one.

## Side by side

What [`port.sh`](port.sh) compares, step by step, and what it does not
cover. The ports themselves are in [README.md](README.md); the translator is
in [TRANSLATOR.md](TRANSLATOR.md).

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
  on the clipboard, `&camera=ready` what has become of the stand-in camera.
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
given. An app that keeps its files by a name of its own whatever it is told,
as Camera does, says the name, `(kept "Camera")`, and its fixtures go there.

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

A camera is stood in for too, and more strictly: no camera is opened by the
check, none is looked for, and nobody is asked whether one may be used. His
copy of Camera is given `tools/aether/camera.sls` in place of his
`moi/camera`, so his native camera code is not in what runs, and the port's
runtime has the same stand-in. With nothing said there is no camera;
`MOI_CAMERA=front,back` in a run's `env` is the cameras there are taken to
be, and `MOI_CAMERA_ANSWER` what opening one gives, `pending` where it says
nothing. The steps `&camera=ready`, `&camera=denied`,
`&camera=disconnected` and `&camera=frame` are the user's answer, the camera
gone, and a picture come from it. What the app asks of it is noted and
compared, and the photo it saves is the stand-in's own bytes on both sides.

What the user has asked of the system, more contrast and larger type, is
not asked of this machine: `MOI_CONTRAST=1` and `MOI_TEXT_SCALE=1.5` in a
run's `env` say it to both sides, and with neither it is no and 1
(`tools/aether/system.sls` for his).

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
  and stars move, the balloon turning a little as his does, the colours
  fade. Nothing in the check is of that. It is not how the port runs because
  of what it costs, for decoration: headless on an Apple silicon Mac, built
  with `AETHER_UI_OPT=-O2`, Daybreak with its sky moving took 18 billion
  instructions in 11 seconds with aether-ui `10c859b4`, which no longer works
  out again what stands still, and 33 billion with `672f4c4c` before it; with
  its sky at rest it takes 1.5 billion.
  (Instructions, since macOS slows the processor where there is little to
  do, and a share of its time then says little.) What looks as it did is kept and not made again;
  the pictures with and without that were the same, byte for byte, in 414
  views of the eighteen ports. Characters' line that is too long
  for its room stays at its start for the same reason, and `MOI_MARQUEE=1`
  has it go by.
- Memory, for long. AeVG kept some of all it painted, 660 MB after a hundred
  repaints of Daybreak; aether-ui mended that between `7e2bac98` and
  `59611574`, and with the port clipping by `vg.clip_rect` Daybreak with its
  sky moving stayed at 330 MB for the 15 seconds it moves. It has not been
  measured for longer.
- The shadow under Add task is drawn as moi's software renderer draws it,
  not blurred as his others do.
- Work that reports on its way or has a lane: `perform` has neither yet, and
  the translator leaves them untranslated. Work that fails or is out of time
  is done, but no step of a check does either. His
  workers run four at a time, the port's as many as there are cores.
- A count of graphemes where Unicode 18 and 17 part: `std.unicode`'s tables
  are 18's, moi's 17's. A virama with no consonant before it, which Aether
  counted wrongly before 0.1024.0, is a step of Characters' check.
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
  trackpad for: in a window the port asks aether-ui's `haptic` for it.
  Nothing checks it, and nobody has felt it.
- The battery and the accelerometer. moi's headless host says there is
  neither, and so does the port with no window, so Hello's charge and its
  three bars of readings are never on show in the check. In a window the
  port asks aether-ui's `battery_level` how full the battery is, every
  fifteen seconds as the app asks; for the accelerometer there is none.
  Nothing checks either.
- A camera, at all: finding one, the system's question, frames, the picture
  turned upright and drawn, and the PNG of it are his native code, which the
  check leaves out and the port has not got. In a window the port says there
  is no camera. See [camera/README.md](camera/README.md) and
  [GAPS.md](GAPS.md).
- What the user has asked of the system in a window: the port asks
  aether-ui's `high_contrast` and `text_scale`, and is told
  `system-changed` when they change, unless `MOI_CONTRAST` or
  `MOI_TEXT_SCALE` says. Tried through aether-ui's driver, not by changing
  a system's settings. macOS has no size of type to ask for there.
- A hint by a control (`tooltip`): shown in a window, and not held to moi's. A panel of the
  theme's glass finish, as Themes's card is: drawn solid, the runtime's own
  surfaces not being blurred yet, though what an app's painter asks for
  (`canvas/glass`, `backdrop-blur`) is, by AeVG's `backdrop_blur`.
- A size or a radius by its name in a theme an app derives, where it is
  given to `typography` or `corner_radius`: it is Night's. A gap or a padding
  by name is the derived theme's, and so are an element's own type, corners
  and height; Themes changes those, and nothing here the others.
- The clipboard failing. In a window Palette says what aether-ui's
  `clipboard_write` answers; moi's headless host never fails, and no step of
  the check has it fail.
- The app being put aside, taken up again and ended, in a window: moi says
  `pause`, `resume` and `stop`, and the port says them when aether-ui's
  `on_app_pause`, `on_app_resume` and `window_on_close` run. In the check
  they are steps, and Folio's answers to them are compared. A link that
  opens the app is a step there too; in a window it comes by
  `on_open_link`, or after `--open`. A real minimise, and a link sent by
  the system to a packaged app, were not tried: only aether-ui's test
  driver, with no window on screen.
- A list scrolled by more than the check scrolls one: a measured lazy
  column keeps the row at the top where it was when its rows become others,
  as his does, by asking each row its key, which it does of lists of up to
  2,048 rows.
- Upper case of letters other than A to Z (`string-upcase`): `std.string`
  knows those, and `std.unicode` folds case but has no upper. Folio writes a
  folder's name so, and its three are plain.
- A script Open Sans has no letters for, Persian among them: in a window it
  is drawn by the system's own text (`vg.text_line_in`), joined and in its
  own order. No window, no check.
- The host. `insets` says none is supported and the safe part of the window
  is all of it, as on a desktop; on a phone the keyboard's is aether-ui's
  `keyboard_inset`, tried through its driver and not on a phone.
  `system_bars` does nothing; his does
  nothing but on Android. `keep_awake` asks aether-ui's `keep_screen_on`, and
  says what that answers; his lets the display sleep while another app is in
  front, this does not. The check opens no window, so it sees only that the
  request is taken, on both sides.
- The system's dialogs themselves. aether-ui's wait where they are called, so
  one is put up just after the message that asks for it, and the answer
  waits to be asked for, as his does. They are told which files to offer, in
  his two groups, the types asked for and every file, and Sona's lets several
  be chosen. Seen through aether-ui's driver, which answers in a dialog's
  place and says what was asked; the system's own panels were not put up.
- A second window's events. Its being closed by its own button is told to the
  app as it happens, and its being resized; its being moved or exposed is
  not. The first was seen through aether-ui's driver. moi ends the app
  when its first window closes; here, on macOS, it goes on until the second
  has been closed too.
- A document the system lends (Android's `content://`), and one of over 16
  MiB, which is refused on both sides and is not in a step.
- A slider of anything but whole numbers: it is translated, and no app here
  has one to check it by.
- What `moi_ui.ae` does not do at all yet: the bar that shows how far a
  view is scrolled, scrolling by the keyboard, a window that changes its size while it is open, cutting what is in an element to it (`clip-children`), cutting text
  too long for its box, and a
  form putting the keyboard in its first field in error.

## What each port's check goes through

| App | His source | State |
|---|---|---|
| [`minimal`](minimal/) | `examples/minimal.moi` | translated, no fixups; 6 elements as his, at first and after three taps |
| [`signals`](signals/) | `examples/signals.moi` | translated, no fixups; 5 elements as his, at first and after three taps |
| [`tasks`](tasks/) | `examples/tasks` (`main.moi`, `tasks/card.moi`) | translated, no fixups; 24 elements as his, at first and after each of four taps: a task completed, one starred, the order reversed, one cleared |
| [`list`](list/) | `examples/list.moi` | translated, no fixups; 32 elements as his, at first and after each of: a row picked, the wheel turned down the 10,000 rows, a row there picked, the wheel turned back |
| [`form`](form/) | `examples/form.moi` | translated, no fixups; 8 elements as his, at first and after each of nine steps: Enter in the empty field (refused, the error shown), a name typed, the box ticked and unticked from the keyboard, Enter (saving, the form faint), the save's timer, Reset |
| [`reading`](reading/) | `examples/reading.moi` | translated, no fixups; 14 elements as his, at first and after each of nineteen steps: the theme and the unit changed, the slider pressed and moved by keys, pages and minutes added, by the pointer and Enter, up to the goal and against it, the radios moved by arrow keys |
| [`relay`](relay/) | `examples/relay` (`main.moi`, `relay/count.moi`) | translated, no fixups; 6 elements as his, at first and after each of seven steps: a count started, the first two partial counts arriving, Cancel with both threads at work, a second count, one of its partial counts, and all the rest up to Finished, 78,498 |
| [`characters`](characters/) | `examples/characters` (`main.moi`, `characters/model.moi`) | translated, no fixups; 8 elements as his, at first and after each of twenty steps: the settle timer, the worker's result bringing the panel in, typing, BackSpace over a letter and an emoji of two code points, Clear, a result dropped because of a later letter, a text longer than the preview, and a digit, a virama and a consonant, which are two graphemes |
| [`tally`](tally/) | `examples/tally` (`main.moi`, `tally/words.moi`, `tally/exports.moi`) | translated, no fixups, with three packages; 18 elements as his, the dialog and the second window too, at first and after each of seventy-one steps: words counted, records and a folder's files; the report popped out, followed and closed; a report saved as text, as CSV and as PDF, each file his byte for byte; a save over the source and one to nowhere refused, one cancelled; three CSV errors; text that is not UTF-8, none at all, and a file that is not there |
| [`palette`](palette/) | `examples/palette` (`main.moi`, `palette/model.moi`) | translated, no fixups, with one package written afresh; 18 elements as his, and the clipboard, at first and after each of 48 steps: Copy, each shade picked and some copied, the hue turned all the way round by +15 and half way back by -15, through 0 both ways, so that all 120 colours are compared |
| [`hello`](hello/) | `examples/hello.moi`, with `examples/demo/model.moi` | translated, no fixups, its painters too; 16 elements as his, what each paints and what is logged, at first and after each of 44 steps: the three themes, taps and the timer after them, the robot dragged, held and let go, a long press, the battery's timer, Motion with no accelerometer and its timer, and Tab, Enter and Escape round all four controls |
| [`folio`](folio/) | `examples/folio` (`main.moi`, `folio/`: `model`, `view`, `messages`) | translated, no fixups, its card's painter too, with one package and moi's SQLite library; some 20 to 60 elements as his, and what each card paints, at first and after each of 190 steps in seven runs: a link followed when the notebook has opened, and six not taken; folders, search with accents, an emoji and Persian, a note typed, moved by the sheet, saved, left with the dialog; Persian and back, everywhere; the edge dragged back; the draft's timer, pause and stop; a list scrolled; Tab and Enter; a notebook kept with a note open, one whose place is gone, one of a later version and a file that is none. What is in the two SQLite files is the same after every step |
| [`daybreak`](daybreak/) | `examples/daybreak` (`main.moi`, `day/`: `model`, `store`, `view`, `agenda`, `sheets`, `editor`, `sky`, `art`) | translated, no fixups, its painters too, with two packages; some 40 elements as his, and what each paints, at first and after each of 117 steps in four runs: tasks done, starred, added with a date, a category and a time refused and then taken, edited, deleted, brought back by Undo or not in time, sorted, filtered, cleared; the calendar; day and night; the timers; the sound; the wheel, a long press, a sheet dragged away, Escape and Tab; a file of version 1, one that is broken with its backup good, and both broken. The files are his byte for byte |
| [`sona`](sona/) | `examples/sona` (`main.moi`, and the 22 files of `sona/`) | translated, no fixups, its painters too, but for some 500 of its 3,300 lines, written again by hand in `hand.ae`; with five packages, the player written afresh on libmpv; some 60 to 110 elements as his, what each paints and what is asked of the player, the window, the media session and the network, at first and after each of 461 steps in nine runs: the library scanned, browsed and searched; a track played, sought, ended, shuffled and repeated by a stand-in player; the queue and playlists; every menu, closed three ways; subtitles, from a file and from OpenSubtitles off the disk; volume and its settling; day, the panel pinned; full screen, taps, drags and the wheel; drops, the system's controls; Linux's window buttons; three smaller windows; settings damaged, lost, kept and old. The files are his byte for byte, and `library.db` row for row. In a window it plays music and video, by libmpv |
| [`themes`](themes/) | `examples/themes.moi` | translated, no fixups; 18 elements as his, at first and after each of 29 steps in two runs: Night, Day and High contrast by the pointer and by the arrow keys, round the end; a name typed; square corners and larger type, each a theme derived from the one chosen, in each palette, with the type's size, the corners and the gaps his; Tab, Enter, Reset; and a window too narrow for the three names |
| [`editor`](editor/) | `examples/editor.moi` | translated, no fixups; 10 to 12 elements as his, and what is in each field, at first and after each of 30 steps in three runs: text typed in a field of several lines, Enter there and in a field that is wrong; an email with no @, told so, and emptied by the button in it, the keyboard left in the field; a password as dots; BackSpace, Tab, Reset; High contrast and type half as large again, the message in two lines; a narrow window, scrolled. What the system is asked is told to both |
| [`camera`](camera/) | `examples/camera.moi` | translated, no fixups, its painter too; 6 elements as his, what the preview paints and what is asked of the camera, at first and after each of 50 steps in five runs, with a stand-in camera on both sides and none opened: no camera; two, waiting, answered, a picture, the photo saved, closed, refused, gone, the app put aside and ended; one that answers at once; one refused; a save that fails. The photo's file is his byte for byte, and is the stand-in's |
| [`studio`](studio/) | `examples/studio.moi` | translated, no fixups; some 90 elements as his, at first and after each of 89 steps in three runs: a day picked, the months each way, the time by two sliders and the keyboard, the room's list opened, scrolled and chosen from, Undo and the timer after it, the Rooms page, the drawer, the sheet and the dialog each opened and closed three ways, Reset, Tab and Enter with the keyboard going where his does; a window of 900 by 700, where it is two columns, and one of 300 by 420 |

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
