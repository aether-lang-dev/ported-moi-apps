# What the port finds missing

Translating moi's apps finds what Aether, its standard library, aether-ui
(AeVG with it) and ae3d have no short way to say. Each gap goes here when it
is met, with the app that found it, what the port did, and where it stands.
A gap fixed upstream stays, marked fixed.

## Aether, the language and compiler

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| A call takes one trailing `callback` block: `run(t) callback { ... } callback \|tag: string\| { ... }` is refused (E0100, "'callback' is a reserved keyword"). moi's `(view/run initial update view)` hands over two functions at once | `moi_ui.ae`'s `run`, on 0.1010.0 | three words: `on_view() callback { ... }`, `on_message() callback \|tag\| { ... }`, then `run(title)` | Open: not checked against the language reference, not sent upstream |
| A slice of slices can not be made empty again: `make([][]int, 0)` is refused (E0100, "expected an enum name inside `[...]`"), though `var kids: int[][] = []` declares one | `moi_ui.ae`, the elements made fresh for each view, on 0.1010.0 | no list of children kept: an element's children are found by their parent | Open: not checked against the language reference, not sent upstream |
| A program's module-level `var` takes over a local of the same name in every module it imports: with `var items: int[] = []` in the program, `items = get()` in an imported module's function is refused (E0200, "expected array, got ptr", then E0300 "Undefined variable 'items'"). Renaming the program's var makes it compile. Reproduced in two files of seven lines, apart from aether-ui | `list`'s `(def items ...)`, which broke `vg/grammar/bind.ae`, on 0.1010.0 | every signal and named value the translator makes a module var is `app_` and its name | Open: not checked against the language reference, not sent upstream |
| A module-level `var` of a struct type can not be declared: it must have an initializer (`var m: F` is E0100, "Expected ASSIGN"), the initializer must be a compile-time constant (E0200), and a struct literal is not one. The error says to assign at startup, which needs the declaration first | `form`, whose model is a record, on 0.1010.0 | the model is `var app_model: Form? = none`, filled by `main` and read as `app_model!` | Open: not checked against the language reference, not sent upstream |

## Aether, the standard library and contrib

| Gap | Found by | What the port did | Status |
|---|---|---|---|

## aether-ui, and AeVG

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| No way to keep the display on: nothing in `ui/module.ae` or its backends, nor in Aether's standard library, asks the system for it. moi has `(system/keep-awake! owner enabled?)` | `reading`'s "Keep screen awake", on aether-ui `ac513ec8` | on macOS `/usr/bin/caffeinate -d -w <pid>` run beside the app while anybody asks; elsewhere the answer is no and the switch stays off | Open: found by reading the source, not sent upstream |
| No word for how far a phone's bars, cutout or software keyboard reach into the window, though aether-ui has iOS and Android backends. moi has `(canvas/insets category)` and `(canvas/safe-area)` | `reading`, which makes room for the keyboard, on aether-ui `ac513ec8` | `insets` says none is supported, and the safe part of the window is all of it: right on a desktop, not on a phone | Open: found by reading the source, not sent upstream |

## ae3d

| Gap | Found by | What the port did | Status |
|---|---|---|---|
