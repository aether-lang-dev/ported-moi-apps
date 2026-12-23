# What the port finds missing

Translating moi's apps finds what Aether, its standard library, aether-ui
(AeVG with it) and ae3d have no short way to say. Each gap goes here when it
is met, with the app that found it, what the port did, and where it stands.
A gap fixed upstream stays, marked fixed.

## Aether, the language and compiler

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| A call takes one trailing `callback` block: `run(t) callback { ... } callback \|tag: string\| { ... }` is refused (E0100, "'callback' is a reserved keyword"). moi's `(view/run initial update view)` hands over two functions at once | `moi_ui.ae`'s `run`, on 0.1010.0 | three words: `on_view() callback { ... }`, `on_message() callback \|event\| { ... }`, then `run(title)` | Open: not checked against the language reference, not sent upstream |
| Not a gap: a slice of slices is made empty by `make([]int[], 0)`, each further `[]` after the type. `make([][]int, 0)`, which is refused (E0100), is not how it is written | `moi_ui.ae`, on 0.1010.0 | no list of children is kept: an element's children are found by their parent | Closed: the language reference has it, under Slices |
| A program's module-level `var` takes over a local of the same name in every module it imports: with `var items: int[] = []` in the program, `items = get()` in an imported module's function is refused (E0200, "expected array, got ptr", then E0300 "Undefined variable 'items'"). Renaming the program's var makes it compile. Reproduced in two files of seven lines, apart from aether-ui | `list`'s `(def items ...)`, which broke `vg/grammar/bind.ae`, on 0.1010.0 | every signal and named value the translator makes a module var is `app_` and its name | Open: not checked against the language reference, not sent upstream |
| A module-level `var` of a struct type can not be declared: it must have an initializer (`var m: F` is E0100, "Expected ASSIGN"), the initializer must be a compile-time constant (E0200), and a struct literal is not one. The error says to assign at startup, which needs the declaration first | `form`, whose model is a record, on 0.1010.0 | the model is `var app_model: Form? = none`, filled by `main` and read as `app_model!` | Open: not checked against the language reference, not sent upstream |
| A closure that returns an optional local of its own which owns memory gives back what it has already released: `|| { let r: string? = "abc ${n}"  return r }`, called through a `fn` parameter into a `string?`, prints an empty line where a function with the same body prints `abc 7`. The address sanitizer says heap-use-after-free, for a `string?` and an `int[]?` alike; a `T[]`, and an optional that a call gives, are safe. Reproduced in 14 lines, apart from the ports | `tally`, whose PDF asks a closure for each row, on 0.1010.0 | the closure returns what a function gives, `a_row(row)` or `no_row()` | Open: memory is used after it is freed, with no error. Not sent upstream |
| `-> Doc[]?`, for a struct `Doc`, is refused as a return type (E0100, "Expected actor, struct, function, or main"), though `-> string[]?` and `let r: Doc[]? = none` are taken. Reproduced in 9 lines | `tally`, a folder's documents, on 0.1010.0 | the return type is left out, and told by what is returned | Open: the language reference says a slice type goes wherever a type is written; not sent upstream |

## Aether, the standard library and contrib

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| `std.unicode`'s `grapheme_len` joins a letter to a virama before it whatever is before that: U+0031 U+09CD U+0995 (a digit, a virama, a letter) is 1 and should be 2. UAX #29's rule GB9c joins them only where a consonant is before the virama; utf8proc's `grapheme_break_extended` remembers the virama alone. Of 4,000 strings made at random from awkward characters, 121 are counted otherwise than moi counts them, every one for this | `characters`, which counts graphemes, on 0.1010.0 | `grapheme_len` as it is: ordinary text has no such thing | Open: not sent upstream, nor to utf8proc |
| No CSV but a split at the separator: `std.encoding`'s `csv_split` knows no quotes, says so, and there is nothing to write a record. moi-csv reads quoted fields, says where an error is, and writes records a spreadsheet will not run | `tally`, on 0.1010.0 | `packages/moi_csv`, translated from moi-csv (MIT) | Open: a candidate for `std`, not sent upstream |
| No calendar but the Gregorian: `std.time.calendar` has no Jalali (Solar Hijri) dates, and formats in English only | `tally`, whose PDF is dated in both, on 0.1010.0 | `packages/moi_datetime`, the Gregorian part of it `std.time.calendar`'s | Open: a candidate for `contrib/i18n` or `std.time`, not sent upstream |
| Nothing writes a PDF | `tally`, on 0.1010.0 | `packages/moi_pdf`, translated from moi-pdf (MIT, its font OFL): one table in one font | Open: a candidate for `contrib`, not sent upstream |

## aether-ui, and AeVG

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| No way to keep the display on: nothing in `ui/module.ae` or its backends, nor in Aether's standard library, asks the system for it. moi has `(system/keep-awake! owner enabled?)` | `reading`'s "Keep screen awake", on aether-ui `ac513ec8` | on macOS `/usr/bin/caffeinate -d -w <pid>` run beside the app while anybody asks; elsewhere the answer is no and the switch stays off | Open: found by reading the source, not sent upstream |
| No word for how far a phone's bars, cutout or software keyboard reach into the window, though aether-ui has iOS and Android backends. moi has `(canvas/insets category)` and `(canvas/safe-area)` | `reading`, which makes room for the keyboard, on aether-ui `ac513ec8` | `insets` says none is supported, and the safe part of the window is all of it: right on a desktop, not on a phone | Open: found by reading the source, not sent upstream |
| AeVG keeps some of every path it paints. `shape_path` (`vg/grammar/shapes.ae`) parses and normalizes the path's text at each flush and gives none of it back, so the same path of 200 lines painted again each frame, in a scene `vg.scene_clear` has emptied, adds about 40 KB a frame. Reproduced in 35 lines, apart from the ports | `characters`, whose line goes by for as long as it shows: 65 MB a second, its text being paths, on aether-ui `0a5956f1` | the line stays at its start, as moi's does where motion is reduced, unless `MOI_MARQUEE` is set. Every port paints again only on a change, and loses a little at each | Open: measured with `malloc_history`, not sent upstream |
| A file dialog can not be told which files to offer: `open_file(title, start_dir)` has no types. moi has `(documents/open! '("txt" "md"))` | `tally`, on aether-ui `0a5956f1` | every file is offered | Open: found by reading the source, not sent upstream |
| Nothing says when a window from `window_create` is closed by its own button, or resized: no callback, and `aether_ui_window_is_open_impl`, which every backend has, has no word in `ui/module.ae` | `tally`, whose button says Close preview while the window is open, on aether-ui `0a5956f1` | the backend's function declared in `moi_ui.ae`, and asked four times a second | Open: found by reading the source, not sent upstream |

## ae3d

| Gap | Found by | What the port did | Status |
|---|---|---|---|
