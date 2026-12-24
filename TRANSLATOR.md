# The translator

How [`tools/aether.ss`](tools/aether.ss) turns one of
[Moi's apps](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream/examples) into Aether, and what the runtime
[`moi_ui.ae`](moi_ui.ae) stands in for. The ports themselves are in
[README.md](README.md); how each is checked is in [CHECK.md](CHECK.md).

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
  With the last four, Themes, Editor, Camera and Studio, came: a record's
  default that is worked out each time one is made, `(today)`; a vector of
  things of one kind copied and set in; the choices a control offers,
  `'((loft . "Loft") ...)`, as a list by name or two lists written out, and
  `(cdr (assq key choices))`; a function that only gives what makes a
  message, `(state/event-fn :change i)`, written out where it is called; a
  painter that is a function by name; a part of a message that is `#f` where
  one view makes it and a word where another does; `1/30` as a float; children
  that are those of one list or of another; and, where an app derives a theme
  whose gaps are its own, a gap by name left to be worked out in the theme the
  element is in (`theme_space`).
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
  backdrop, glass and what is behind a box blurred, an SVG of one colour
  drawn in another, pictures made of pixels, fitted and masked ones, and a
  film's frame; work that says how far it is; files in the app's own store;
  the clipboard read; dotted pairs read and written; a window's least size,
  state and place above the others, and files dropped on it; and, where the
  check stands in for them, the window's title bar, the system's media
  session and the network.
  And for the last four: of moi/controls a segmented control, a card, a
  dropdown, a calendar (`date_picker`), a time's two sliders, a grid, two
  things side by side or one under the other (`split_view`), the bar of
  places at the foot of a page, a word at the foot of the page with or
  without a button, and a drawer; of moi/view a grid of cells all of a size,
  a row of a list, a control that shows what is chosen, a field's kind and
  what is wrong with it in up to three lines, what a reader is told (kept,
  read by nothing) and a hint (kept, not shown); the arrow keys round a
  group of controls; a theme with its type scaled; what the user has asked of
  the system, by the environment; and moi/camera, which says there is no
  camera, and under the check is a stand-in.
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
  thirteen need none, nor do the last four. Sona has a `hand.inc` beside it, for what is said of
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

None of the first thirteen, nor of the last four, has a hand-written part
or a `fixups.patch`.
Sona has a hand-written part, some 500 of its 3,300 lines written again in
`sona/hand.ae` ([which, and why](sona/README.md#what-is-written-by-hand)),
and no patch.

## Running the translator

`./port.sh <app>` does all of this. What follows is what it does, so the
translator can be run by hand, or when `port.sh` is not what is wanted.

The translator is Scheme, and it cannot run on its own: it loads Moi's own
libraries (`scheme/`, `tools/language.ss`, the API manifest) by paths from
the root of Moi's tree, and it must be run by the Chez that Moi pins. Moi is
on this repository's `upstream` branch and the translator on `aether-port`,
so the two are brought together for the run and parted after it.

1. **A checkout of Moi.** From the root of this branch's checkout:

   ```sh
   git fetch origin upstream:upstream     # only if there is no local upstream branch
   git worktree add upstream upstream     # Moi's tree, in upstream/, which git ignores here
   ```

   Any other checkout of Moi will do: call it `$ROOT` below (`port.sh` takes
   `MOI_ROOT`). It should be at the commit [`pins`](pins) names, or the
   ports may come out differently.

2. **Moi's Chez.** Moi's own tool fetches and builds the Chez Scheme it
   pins (10.4.1) the first time it is run, under `~/.moi/sdk` (or
   `MOI_SDK`):

   ```sh
   (cd upstream && ./moi --help)
   ```

   The machine type is `tarm64osx` on Apple silicon, `ta6osx` on an Intel
   Mac, `ta6le` on Linux x64.

3. **The translator and the ports, linked into Moi's tree.** The translator
   finds everything by paths from Moi's root, and knows the ports as
   `ports/aether/<app>`, from when they were a directory inside Moi's tree:

   ```sh
   HERE=$PWD; ROOT=$PWD/upstream
   mkdir -p "$ROOT/tools" "$ROOT/ports"
   ln -sfn "$HERE/tools/aether.ss" "$ROOT/tools/aether.ss"
   ln -sfn "$HERE/tools/aether"    "$ROOT/tools/aether"
   ln -sfn "$HERE"                 "$ROOT/ports/aether"
   ```

4. **The packages the app pins**, if its `moi.json` has any. Moi fetches
   them and checks their sums; the translator has Moi load them to learn
   which of the app's words are theirs:

   ```sh
   (cd "$ROOT" && ./moi deps examples/tally)
   ```

5. **Run it**, from Moi's root, in Moi's Chez:

   ```sh
   CHEZ=~/.moi/sdk/csv10.4.1/tarm64osx
   run() { (cd "$ROOT" && SCHEMEHEAPDIRS="$CHEZ/boot/tarm64osx" "$CHEZ/bin/tarm64osx/scheme" --script tools/aether.ss "$@"); }

   run --theme                        # writes moi_theme.ae, from Moi's themes
   run ports/aether/tally             # writes tally/tally.ae
   run --forms ports/aether/tally     # the same, and each body as the translator is given it
   run --oracle ports/aether/tally    # writes tally/build/oracle, Moi's side of the check
   AETHER_SURVEY=1 run ports/aether/tally   # goes on past what it cannot say, and lists it
   ```

   What it is told about an app is `<app>/port.inc`: Moi's source file, the
   module's name, the window's title, the packages, and the steps of the
   check. A form it cannot say is written as `// untranslated: ...`.

6. **Take the links away**, so that nothing of ours is left in Moi's
   checkout to be committed to `upstream` by mistake:

   ```sh
   rm -f "$ROOT/tools/aether.ss" "$ROOT/tools/aether" "$ROOT/ports/aether"; rmdir "$ROOT/ports"
   ```

A new port is a new directory with a `port.inc` in it; the others' are the
examples to go by, smallest first: [`minimal`](minimal/port.inc),
[`tasks`](tasks/port.inc), [`tally`](tally/port.inc),
[`folio`](folio/port.inc). Building the result and holding it to Moi's app
is [CHECK.md](CHECK.md).

Following Moi: fetch moi-meta/moi into the `upstream` branch (it is a plain
mirror, fast-forward only), run every port again, and where they still pass,
`./port.sh --pin`. Where one does not, the difference `port.sh` prints is
between Moi's new behaviour and the port's.
